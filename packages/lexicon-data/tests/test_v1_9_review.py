import hashlib
import io
import json
import shutil
import types
from pathlib import Path

import pytest
import yaml

import lexicon_data.build as build_module
import lexicon_data.fetch as fetch_module
from lexicon_data.build import Limits, configuration_sha256
from lexicon_data.contract import LimitError
from lexicon_data.fetch import fetch

PACKAGE = Path(__file__).parent.parent
SOURCE_ID = "uk-stress-txt"
MANIFEST_HEADER = "file\tversion\turl\tdate\tbytes\tsha256\n"


def write_configuration(root: Path, references: bytes, declaration: bytes) -> Path:
    sources = root / "sources"
    source = sources / "named-source"
    source.mkdir(parents=True)
    (sources / "references.tsv").write_bytes(references)
    (source / "source.yaml").write_bytes(declaration)
    return sources


def test_configuration_hash_distinguishes_file_boundaries(tmp_path):
    first = write_configuration(tmp_path / "first", b"ab", b"c")
    second = write_configuration(tmp_path / "second", b"a", b"bc")

    assert configuration_sha256(first, ["named-source"]) != configuration_sha256(
        second, ["named-source"]
    )


def test_configuration_hash_records_an_empty_optional_file(tmp_path):
    sources = write_configuration(tmp_path, b"references", b"declaration")
    without_tag_map = configuration_sha256(sources, ["named-source"])

    (sources / "named-source" / "tag_map.tsv").write_bytes(b"")

    with_empty_tag_map = configuration_sha256(sources, ["named-source"])
    assert with_empty_tag_map != without_tag_map


def test_configuration_hash_has_an_exact_framed_value(tmp_path):
    sources = write_configuration(tmp_path, b"ab", b"c")

    assert (
        configuration_sha256(sources, ["named-source"])
        == "c7b69f6a9f3907d41d0fcbc0aaa999ee6df435c07424521e44b9cacc94800f91"
    )


@pytest.fixture
def conda_prefix(tmp_path, monkeypatch):
    """An environment whose only record is a conda package without Python metadata."""
    (tmp_path / "conda-meta").mkdir()
    (tmp_path / "conda-meta" / "tool-1.0-build_0.json").write_text(
        json.dumps({"name": "tool", "version": "1.0"}), encoding="utf-8"
    )
    monkeypatch.setattr(build_module.sys, "prefix", str(tmp_path))


def test_a_conda_package_gets_the_version_of_its_record(conda_prefix):
    assert build_module.distribution_version("tool") == "1.0"


def test_a_tool_with_no_record_stops_the_build(conda_prefix):
    with pytest.raises(build_module.metadata.PackageNotFoundError):
        build_module.distribution_version("absent-tool")


def prepared_source(tmp_path: Path, raw_text: str) -> tuple[Path, Path]:
    sources = tmp_path / "sources"
    source = shutil.copytree(PACKAGE / "sources" / SOURCE_ID, sources / SOURCE_ID)
    shutil.copy(PACKAGE / "sources" / "references.tsv", sources / "references.tsv")
    declaration = yaml.safe_load((source / "source.yaml").read_text(encoding="utf-8"))
    raw = raw_text.encode("utf-8")
    raw_path = (
        tmp_path
        / "data"
        / "downloads"
        / SOURCE_ID
        / declaration["version"]
        / declaration["file"]
    )
    raw_path.parent.mkdir(parents=True)
    raw_path.write_bytes(raw)
    row = "\t".join(
        (
            declaration["file"],
            declaration["version"],
            declaration["url"],
            "2027-01-02",
            str(len(raw)),
            hashlib.sha256(raw).hexdigest(),
        )
    )
    (source / "manifest.tsv").write_text(
        MANIFEST_HEADER + row + "\n", encoding="utf-8"
    )
    return sources, tmp_path / "data"


def test_build_stops_when_memory_crosses_between_records(tmp_path, monkeypatch):
    sources, data = prepared_source(tmp_path, "мо\u0301ва\nсло\u0301во\n")
    original_parser = build_module.load_parser(sources, SOURCE_ID)
    parsed_refs = []

    def parser(raw_path):
        for parsed in original_parser(raw_path):
            parsed_refs.append(parsed.record.record_ref)
            yield parsed

    monkeypatch.setattr(build_module, "load_parser", lambda sources_dir, source_id: parser)
    memory_reads = iter((0, 2))
    monkeypatch.setattr(
        build_module.resource,
        "getrusage",
        lambda resource_kind: types.SimpleNamespace(ru_maxrss=next(memory_reads)),
    )

    with pytest.raises(LimitError):
        build_module.build(
            sources,
            data,
            [SOURCE_ID],
            tmp_path / "export.sqlite",
            limits=Limits(memory_bytes=1024),
        )

    assert parsed_refs == ["line:1"]


class AnnouncedResponse(io.BytesIO):
    def __init__(self, body: bytes):
        super().__init__(body)
        self.headers = {"Content-Length": str(len(body))}


def unrecorded_source(tmp_path: Path) -> tuple[Path, Path]:
    sources = tmp_path / "sources"
    source = shutil.copytree(PACKAGE / "sources" / SOURCE_ID, sources / SOURCE_ID)
    (source / "manifest.tsv").write_text(MANIFEST_HEADER, encoding="utf-8")
    return sources, tmp_path / "data"


def test_fetch_accepts_an_over_default_download_with_explicit_permission(
    tmp_path, monkeypatch
):
    sources, data = unrecorded_source(tmp_path)
    body = b"0123456789x"
    monkeypatch.setattr(fetch_module, "MAX_DOWNLOAD_BYTES", 10)

    raw_path = fetch(
        sources,
        data,
        SOURCE_ID,
        open_url=lambda url: AnnouncedResponse(body),
        permitted_bytes=len(body),
    )

    assert raw_path.read_bytes() == body
