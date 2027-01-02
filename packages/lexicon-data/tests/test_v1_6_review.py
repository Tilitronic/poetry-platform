"""V1.6 review cases: unknown sizes, free disk space, manifest conflicts and empty manifests."""

import hashlib
import io
import shutil
import types
from pathlib import Path

import pytest
from conftest import declared_sources

from lexicon_data import fetch as fetch_module
from lexicon_data.build import build
from lexicon_data.contract import LimitError, RawFileError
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


def rewrite_manifest_row(sources: Path, changes: dict[str, str]) -> Path:
    manifest = sources / SOURCE_ID / "manifest.tsv"
    lines = manifest.read_text(encoding="utf-8").splitlines()
    header = lines[0].split("\t")
    values = dict(zip(header, lines[1].split("\t")))
    values.update(changes)
    row = "\t".join(values[column] for column in header)
    manifest.write_text(lines[0] + "\n" + row + "\n", encoding="utf-8")
    return manifest


def test_a_response_without_announced_length_stops_at_the_download_limit(tmp_path, monkeypatch):
    sources, data = source_folder_without_record(tmp_path)
    monkeypatch.setattr(fetch_module, "MAX_DOWNLOAD_BYTES", 10)

    with pytest.raises(LimitError):
        fetch(sources, data, SOURCE_ID, open_url=lambda url: io.BytesIO(b"0123456789x"))

    assert not any(path.is_file() for path in data.rglob("*"))


def test_a_download_that_does_not_fit_on_the_drive_stops_before_reading(tmp_path, monkeypatch):
    sources, data = source_folder_without_record(tmp_path)
    body = b"0123456789"
    response = AnnouncedResponse(body, announced_bytes=len(body))
    monkeypatch.setattr(
        shutil,
        "disk_usage",
        lambda path: types.SimpleNamespace(total=100, used=95, free=5),
    )

    with pytest.raises(LimitError):
        fetch(sources, data, SOURCE_ID, open_url=lambda url: response)

    assert not any(path.is_file() for path in data.rglob("*"))


def test_an_unknown_size_stops_when_free_disk_space_cannot_be_established(tmp_path, monkeypatch):
    sources, data = source_folder_without_record(tmp_path)

    def no_disk_usage(path):
        raise OSError("no disk statistics")

    monkeypatch.setattr(shutil, "disk_usage", no_disk_usage)

    with pytest.raises(LimitError):
        fetch(sources, data, SOURCE_ID, open_url=lambda url: io.BytesIO(b"0123456789"))

    assert not any(path.is_file() for path in data.rglob("*"))


def test_fetch_stops_when_the_manifest_url_differs_from_the_declaration(tmp_path):
    raw_text = "мо\u0301ва\n".encode("utf-8")
    sources, data = declared_sources(tmp_path, SOURCE_ID, raw_text)
    rewrite_manifest_row(sources, {"url": "https://example.invalid/changed"})

    with pytest.raises(RawFileError):
        fetch(sources, data, SOURCE_ID, open_url=lambda url: pytest.fail("download started"))


def test_fetch_stops_when_the_manifest_row_is_incomplete(tmp_path):
    raw_text = "мо\u0301ва\n".encode("utf-8")
    sources, data = declared_sources(tmp_path, SOURCE_ID, raw_text)
    rewrite_manifest_row(sources, {"date": ""})

    with pytest.raises(RawFileError):
        fetch(sources, data, SOURCE_ID, open_url=lambda url: pytest.fail("download started"))


def test_build_stops_when_the_manifest_byte_count_differs_from_the_raw_file(tmp_path):
    raw_text = "мо\u0301ва\n".encode("utf-8")
    sources, data = declared_sources(tmp_path, SOURCE_ID, raw_text)
    rewrite_manifest_row(sources, {"bytes": str(len(raw_text) + 1)})
    raw_path = data / "downloads" / SOURCE_ID / SOURCE_VERSION / "stress.txt"
    export_path = tmp_path / "export.sqlite"

    with pytest.raises(RawFileError) as error:
        build(sources, data, [SOURCE_ID], export_path)

    assert raw_path.name in str(error.value)
    assert not export_path.exists()


def test_build_stops_when_the_manifest_url_differs_from_the_declaration(tmp_path):
    raw_text = "мо\u0301ва\n".encode("utf-8")
    sources, data = declared_sources(tmp_path, SOURCE_ID, raw_text)
    rewrite_manifest_row(sources, {"url": "https://example.invalid/changed"})
    export_path = tmp_path / "export.sqlite"

    with pytest.raises(RawFileError):
        build(sources, data, [SOURCE_ID], export_path)

    assert not export_path.exists()


def test_build_stops_when_the_manifest_row_is_incomplete(tmp_path):
    raw_text = "мо\u0301ва\n".encode("utf-8")
    sources, data = declared_sources(tmp_path, SOURCE_ID, raw_text)
    rewrite_manifest_row(sources, {"date": ""})
    export_path = tmp_path / "export.sqlite"

    with pytest.raises(RawFileError):
        build(sources, data, [SOURCE_ID], export_path)

    assert not export_path.exists()


def test_an_existing_empty_manifest_gets_a_header_before_the_new_row(tmp_path):
    sources, data = source_folder_without_record(tmp_path)
    manifest = sources / SOURCE_ID / "manifest.tsv"
    manifest.write_text("", encoding="utf-8")
    body = "мо\u0301ва\n".encode("utf-8")
    response = AnnouncedResponse(body, announced_bytes=len(body))

    fetch(sources, data, SOURCE_ID, open_url=lambda url: response)

    lines = manifest.read_text(encoding="utf-8").splitlines()
    assert len(lines) == 2
    assert lines[0] + "\n" == MANIFEST_HEADER
    row = dict(zip(lines[0].split("\t"), lines[1].split("\t")))
    assert row["sha256"] == hashlib.sha256(body).hexdigest()


def test_a_recorded_file_is_downloaded_on_a_machine_without_it(tmp_path):
    body = "мо\u0301ва\n".encode("utf-8")
    sources, _ = declared_sources(tmp_path, SOURCE_ID, body)
    manifest = sources / SOURCE_ID / "manifest.tsv"
    recorded = manifest.read_text(encoding="utf-8")
    new_data = tmp_path / "new-machine"

    raw_path = fetch(sources, new_data, SOURCE_ID, open_url=lambda url: io.BytesIO(body))

    assert raw_path.read_bytes() == body
    assert manifest.read_text(encoding="utf-8") == recorded


def test_a_download_that_differs_from_its_record_is_not_kept(tmp_path):
    sources, _ = declared_sources(tmp_path, SOURCE_ID, "мо\u0301ва\n".encode("utf-8"))
    new_data = tmp_path / "new-machine"
    changed = "мо\u0301во\n".encode("utf-8")

    with pytest.raises(RawFileError):
        fetch(sources, new_data, SOURCE_ID, open_url=lambda url: io.BytesIO(changed))

    assert not any(path.is_file() for path in new_data.rglob("*"))


def test_a_known_size_stops_when_free_disk_space_cannot_be_established(tmp_path, monkeypatch):
    sources, data = source_folder_without_record(tmp_path)

    def no_disk_usage(path):
        raise OSError("no disk statistics")

    monkeypatch.setattr(shutil, "disk_usage", no_disk_usage)
    response = AnnouncedResponse(b"0123456789", announced_bytes=10)

    with pytest.raises(LimitError):
        fetch(sources, data, SOURCE_ID, open_url=lambda url: response)

    assert not any(path.is_file() for path in data.rglob("*"))


def test_a_manifest_with_a_wrong_header_stops_before_the_download(tmp_path):
    sources, data = source_folder_without_record(tmp_path)
    (sources / SOURCE_ID / "manifest.tsv").write_text("file\tsha256\n", encoding="utf-8")

    with pytest.raises(RawFileError):
        fetch(sources, data, SOURCE_ID, open_url=lambda url: pytest.fail("download started"))
