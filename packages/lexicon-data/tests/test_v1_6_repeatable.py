"""V1.6: a broken or changed download stops the run; the same input gives the same data."""

import hashlib
import io
import shutil
import stat
from pathlib import Path

import pytest
import yaml
from conftest import declared_sources

from lexicon_data.build import build
from lexicon_data.contract import RawFileError
from lexicon_data.fetch import fetch

PACKAGE = Path(__file__).parent.parent
SOURCE_ID = "uk-stress-txt"
SOURCE_VERSION = "9254422"
MANIFEST_HEADER = "file\tversion\turl\tdate\tbytes\tsha256\n"


class AnnouncedResponse(io.BytesIO):
    """A response body with the size the server announced in Content-Length."""

    def __init__(self, body: bytes, announced_bytes: int):
        super().__init__(body)
        self.headers = {"Content-Length": str(announced_bytes)}


def source_folder_without_record(tmp_path: Path) -> tuple[Path, Path]:
    """A copied source folder with an empty manifest, and an empty data folder."""
    sources = tmp_path / "sources"
    shutil.copytree(PACKAGE / "sources" / SOURCE_ID, sources / SOURCE_ID)
    (sources / SOURCE_ID / "manifest.tsv").write_text(MANIFEST_HEADER, encoding="utf-8")
    return sources, tmp_path / "data"


def test_a_complete_download_puts_the_file_and_its_record_in_place(tmp_path):
    sources, data = source_folder_without_record(tmp_path)
    declaration = yaml.safe_load((sources / SOURCE_ID / "source.yaml").read_text(encoding="utf-8"))
    body = "мо\u0301ва\nсло\u0301во\n".encode("utf-8")
    response = AnnouncedResponse(body, announced_bytes=len(body))

    raw_path = fetch(sources, data, SOURCE_ID, open_url=lambda url: response)

    expected_path = data / "downloads" / SOURCE_ID / declaration["version"] / declaration["file"]
    assert raw_path == expected_path
    assert raw_path.read_bytes() == body
    assert (stat.S_IMODE(raw_path.stat().st_mode) & 0o222) == 0
    manifest_lines = (sources / SOURCE_ID / "manifest.tsv").read_text(encoding="utf-8").splitlines()
    assert len(manifest_lines) == 2
    row = dict(zip(manifest_lines[0].split("\t"), manifest_lines[1].split("\t")))
    assert row["file"] == declaration["file"]
    assert row["version"] == declaration["version"]
    assert row["url"] == declaration["url"]
    assert row["date"].strip()
    assert row["bytes"] == str(len(body))
    assert row["sha256"] == hashlib.sha256(body).hexdigest()


def test_a_cut_download_leaves_no_file(tmp_path):
    sources, data = source_folder_without_record(tmp_path)
    body = "мо\u0301ва\n".encode("utf-8")
    cut_response = AnnouncedResponse(body, announced_bytes=len(body) + 100)

    with pytest.raises(RawFileError):
        fetch(sources, data, SOURCE_ID, open_url=lambda url: cut_response)

    assert not any(path.is_file() for path in data.rglob("*"))
    assert (sources / SOURCE_ID / "manifest.tsv").read_text(encoding="utf-8") == MANIFEST_HEADER


def test_a_download_longer_than_announced_leaves_no_file(tmp_path):
    sources, data = source_folder_without_record(tmp_path)
    body = "мо\u0301ва\n".encode("utf-8")
    long_response = AnnouncedResponse(body + b"extra", announced_bytes=len(body))

    with pytest.raises(RawFileError):
        fetch(sources, data, SOURCE_ID, open_url=lambda url: long_response)

    assert not any(path.is_file() for path in data.rglob("*"))
    assert (sources / SOURCE_ID / "manifest.tsv").read_text(encoding="utf-8") == MANIFEST_HEADER


def test_a_changed_raw_file_stops_the_run(tmp_path):
    original = "мо\u0301ва\n".encode("utf-8")
    changed = "но\u0301ва\n".encode("utf-8")
    assert len(changed) == len(original)
    sources, data = declared_sources(tmp_path, SOURCE_ID, original)
    raw_path = data / "downloads" / SOURCE_ID / SOURCE_VERSION / "stress.txt"
    raw_path.write_bytes(changed)
    export_path = tmp_path / "export.sqlite"

    with pytest.raises(RawFileError) as error:
        build(sources, data, [SOURCE_ID], export_path)

    assert raw_path.name in str(error.value)
    assert not export_path.exists()


def test_a_missing_raw_file_stops_the_run(tmp_path):
    raw_text = "мо\u0301ва\n".encode("utf-8")
    sources, data = declared_sources(tmp_path, SOURCE_ID, raw_text)
    raw_path = data / "downloads" / SOURCE_ID / SOURCE_VERSION / "stress.txt"
    raw_path.unlink()
    export_path = tmp_path / "export.sqlite"

    with pytest.raises(RawFileError) as error:
        build(sources, data, [SOURCE_ID], export_path)

    assert raw_path.name in str(error.value)
    assert not export_path.exists()


def test_a_raw_file_missing_from_the_manifest_stops_the_run(tmp_path):
    raw_text = "мо\u0301ва\n".encode("utf-8")
    sources, data = declared_sources(tmp_path, SOURCE_ID, raw_text)
    raw_path = data / "downloads" / SOURCE_ID / SOURCE_VERSION / "stress.txt"
    (sources / SOURCE_ID / "manifest.tsv").write_text(MANIFEST_HEADER, encoding="utf-8")
    export_path = tmp_path / "export.sqlite"

    with pytest.raises(RawFileError) as error:
        build(sources, data, [SOURCE_ID], export_path)

    assert raw_path.name in str(error.value)
    assert not export_path.exists()


def test_two_builds_give_the_same_content_checksum(tmp_path):
    raw_text = "мо\u0301ва\nсло\u0301во\n".encode("utf-8")
    sources, data = declared_sources(tmp_path, SOURCE_ID, raw_text)

    first = build(sources, data, [SOURCE_ID], tmp_path / "first.sqlite")
    second = build(sources, data, [SOURCE_ID], tmp_path / "second.sqlite")

    assert first
    assert first == second


def test_different_raw_lines_give_a_different_content_checksum(tmp_path):
    first_raw = "мо\u0301ва\nсло\u0301во\n".encode("utf-8")
    second_raw = "мо\u0301ва\nно\u0301ва\n".encode("utf-8")
    first_sources, first_data = declared_sources(tmp_path / "first", SOURCE_ID, first_raw)
    second_sources, second_data = declared_sources(tmp_path / "second", SOURCE_ID, second_raw)

    first = build(first_sources, first_data, [SOURCE_ID], tmp_path / "first.sqlite")
    second = build(second_sources, second_data, [SOURCE_ID], tmp_path / "second.sqlite")

    assert first and second
    assert first != second
