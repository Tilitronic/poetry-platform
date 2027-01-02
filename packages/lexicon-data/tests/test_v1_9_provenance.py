"""V1.9: a build records what made it, and stops before it takes too much memory or disk."""

import hashlib
import platform
import shutil
import subprocess
import tomllib
from pathlib import Path

import pydantic
import pytest
import yaml
from conftest import declared_sources

from lexicon_data.build import Limits, build
from lexicon_data.contract import LimitError, SourceDeclaration
from lexicon_data.fetch import fetch

PACKAGE = Path(__file__).parent.parent
SOURCE_ID = "uk-stress-txt"
SOURCE_VERSION = "9254422"
SAMPLE_LINES = ["мо\u0301ва", "сло\u0301во"]
MANIFEST_HEADER = "file\tversion\turl\tdate\tbytes\tsha256\n"
# Bigger than any drive, so the free-disk check must stop the run.
MORE_DISK_THAN_ANY_DRIVE_HAS = 10**18
# The download limit of design.md, decision 9, in bytes.
OVER_2GB_BYTES = 2_000_000_001


class UnreadResponse:
    """A response whose body must not be read before the size limit is checked."""

    def __init__(self, announced_bytes: int):
        self.headers = {"Content-Length": str(announced_bytes)}

    def __enter__(self):
        return self

    def __exit__(self, *exc_info):
        return False

    def read(self, size: int = -1):
        raise AssertionError("the download body was read before its announced size was checked")


def direct_dependency_keywords() -> list[str]:
    """Words that name each library pixi.toml declares directly."""
    dependencies = tomllib.loads((PACKAGE / "pixi.toml").read_text(encoding="utf-8"))["dependencies"]
    aliases = {
        "python-duckdb": "duckdb",
        "pyyaml": "yaml",
        "marisa-trie": "marisa",
        "snakemake-minimal": "snakemake",
    }
    return [aliases.get(name, name).lower() for name in dependencies if name != "python"]


def test_the_export_names_its_sources_commit_and_tool_versions(export_of):
    export = export_of(["мо\u0301ва"])
    raw_text = "мо\u0301ва\n".encode("utf-8")
    declaration = yaml.safe_load((PACKAGE / "sources" / SOURCE_ID / "source.yaml").read_text(encoding="utf-8"))

    source_rows = export.execute("SELECT * FROM source").fetchall()
    assert len(source_rows) == 1
    source = source_rows[0]
    for field in SourceDeclaration.model_fields:
        expected = int(declaration[field]) if field == "release_allowed" else declaration[field]
        assert source[field] == expected
    assert source["sha256"] == hashlib.sha256(raw_text).hexdigest()

    build_rows = {row["key"]: row["value"] for row in export.execute("SELECT key, value FROM build")}
    assert all(str(value).strip() for value in build_rows.values())
    head = subprocess.run(
        ["git", "rev-parse", "HEAD"], cwd=PACKAGE, capture_output=True, text=True, check=True
    ).stdout.strip()
    assert build_rows["commit"] == head
    python_versions = [str(value) for key, value in build_rows.items() if "python" in key.lower()]
    assert platform.python_version() in python_versions
    pydantic_versions = [str(value) for key, value in build_rows.items() if "pydantic" in key.lower()]
    assert pydantic.VERSION in pydantic_versions
    for keyword in direct_dependency_keywords():
        assert any(keyword in key.lower() for key in build_rows)


def test_a_download_over_two_gigabytes_stops_before_reading(tmp_path):
    sources = tmp_path / "sources"
    shutil.copytree(PACKAGE / "sources" / SOURCE_ID, sources / SOURCE_ID)
    manifest = sources / SOURCE_ID / "manifest.tsv"
    manifest.write_text(MANIFEST_HEADER, encoding="utf-8")
    data = tmp_path / "data"
    response = UnreadResponse(OVER_2GB_BYTES)

    with pytest.raises(LimitError) as error:
        fetch(sources, data, SOURCE_ID, open_url=lambda url: response)

    assert str(error.value).strip()
    assert not any(path.is_file() for path in data.rglob("*"))
    assert manifest.read_text(encoding="utf-8") == MANIFEST_HEADER


def test_a_run_over_the_memory_limit_stops_with_a_message(tmp_path):
    raw_text = "".join(f"{line}\n" for line in SAMPLE_LINES).encode("utf-8")
    sources, data = declared_sources(tmp_path, SOURCE_ID, raw_text)
    export_path = tmp_path / "export.sqlite"

    with pytest.raises(LimitError) as error:
        build(sources, data, [SOURCE_ID], export_path, limits=Limits(memory_bytes=1))

    message = str(error.value).lower()
    assert "memory" in message or "ram" in message
    assert not export_path.exists()


def test_a_run_that_lacks_free_disk_stops_with_a_message(tmp_path):
    raw_text = "".join(f"{line}\n" for line in SAMPLE_LINES).encode("utf-8")
    sources, data = declared_sources(tmp_path, SOURCE_ID, raw_text)
    export_path = tmp_path / "export.sqlite"
    limits = Limits(free_disk_bytes=MORE_DISK_THAN_ANY_DRIVE_HAS)

    with pytest.raises(LimitError) as error:
        build(sources, data, [SOURCE_ID], export_path, limits=limits)

    message = str(error.value).lower()
    assert "disk" in message or "space" in message or "drive" in message
    assert not export_path.exists()
