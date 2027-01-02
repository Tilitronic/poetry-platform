"""The one door the tests use: sample lines in, the export out."""

import bz2
import csv
import hashlib
import shutil
import sqlite3
from pathlib import Path

import pytest
import yaml

from lexicon_data.build import build
from lexicon_data.paths import data_dir

PACKAGE = Path(__file__).parent.parent


def declared_sources(tmp_path: Path, source_id: str, raw_text: bytes) -> tuple[Path, Path]:
    """A copy of the source's folder and a data folder whose raw file holds `raw_text`, recorded in its manifest."""
    sources, data = tmp_path / "sources", tmp_path / "data"
    folder = shutil.copytree(PACKAGE / "sources" / source_id, sources / source_id)
    declaration = yaml.safe_load((folder / "source.yaml").read_text(encoding="utf-8"))
    raw = data / "downloads" / source_id / declaration["version"] / declaration["file"]
    raw.parent.mkdir(parents=True)
    if declaration["file"].endswith(".bz2"):  # the tests give plain lines; the source publishes them compressed
        raw_text = bz2.compress(raw_text, compresslevel=9)
    raw.write_bytes(raw_text)
    row = [declaration["file"], declaration["version"], declaration["url"], "2027-01-02", str(len(raw_text)),
           hashlib.sha256(raw_text).hexdigest()]
    (folder / "manifest.tsv").write_text("file\tversion\turl\tdate\tbytes\tsha256\n" + "\t".join(row) + "\n")
    copy_references(sources, data)
    return sources, data


def copy_references(sources: Path, data: Path) -> None:
    """The real reference files named in sources/references.tsv, so a test build reads the same ones as a real run."""
    shutil.copy(PACKAGE / "sources" / "references.tsv", sources / "references.tsv")
    with open(sources / "references.tsv", encoding="utf-8") as file:
        for row in csv.DictReader(file, delimiter="\t"):
            place = Path("downloads") / row["id"] / row["version"] / row["file"]
            (data / place).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(data_dir() / place, data / place)


@pytest.fixture
def export_of(tmp_path):
    """export_of(lines) builds the stress list from those lines and returns the open export."""

    def build_export(lines: list[str], source_id: str = "uk-stress-txt") -> sqlite3.Connection:
        raw_text = "".join(f"{line}\n" for line in lines).encode("utf-8")
        sources, data = declared_sources(tmp_path, source_id, raw_text)
        build(sources, data, [source_id], tmp_path / "export.sqlite")
        connection = sqlite3.connect(tmp_path / "export.sqlite")
        connection.row_factory = sqlite3.Row
        return connection

    return build_export
