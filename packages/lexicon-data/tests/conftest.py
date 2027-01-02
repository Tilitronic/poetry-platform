"""The one door the tests use: sample lines in, the export out."""

import hashlib
import shutil
import sqlite3
from pathlib import Path

import pytest
import yaml

from lexicon_data.build import build

PACKAGE = Path(__file__).parent.parent


def declared_sources(tmp_path: Path, source_id: str, raw_text: bytes) -> tuple[Path, Path]:
    """A copy of the source's folder and a data folder whose raw file holds `raw_text`, recorded in its manifest."""
    sources, data = tmp_path / "sources", tmp_path / "data"
    folder = shutil.copytree(PACKAGE / "sources" / source_id, sources / source_id)
    declaration = yaml.safe_load((folder / "source.yaml").read_text(encoding="utf-8"))
    raw = data / "downloads" / source_id / declaration["version"] / declaration["file"]
    raw.parent.mkdir(parents=True)
    raw.write_bytes(raw_text)
    row = [declaration["file"], declaration["version"], declaration["url"], "2027-01-02", str(len(raw_text)),
           hashlib.sha256(raw_text).hexdigest()]
    (folder / "manifest.tsv").write_text("file\tversion\turl\tdate\tbytes\tsha256\n" + "\t".join(row) + "\n")
    return sources, data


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
