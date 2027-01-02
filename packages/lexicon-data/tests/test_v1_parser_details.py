"""Parser and build details found in review that the task tests do not cover."""

import json
from pathlib import Path

import pytest
from conftest import declared_sources

from lexicon_data.build import build
from lexicon_data.contract import AccountingError, RawFileError

SOURCE_ID = "uk-stress-txt"


def test_a_parser_that_drops_a_record_stops_the_build(tmp_path: Path):
    raw_text = "мо\u0301ва\nсло\u0301во\n".encode("utf-8")
    sources, data = declared_sources(tmp_path, SOURCE_ID, raw_text)
    (sources / SOURCE_ID / "parse.py").write_text(
        "from lexicon_data.contract import ParsedRecord, Record\n"
        "def parse(raw_file):\n"
        "    yield ParsedRecord(record=Record(record_ref='line:1', raw_text='мо\u0301ва'))\n",
        encoding="utf-8",
    )
    export_path = tmp_path / "export.sqlite"

    with pytest.raises(AccountingError):
        build(sources, data, [SOURCE_ID], export_path)

    assert not export_path.exists()


def test_written_keeps_the_source_spelling_without_the_stress_mark(export_of):
    export = export_of(["мо\u0301и\u0306", "мо\u0301і\u0308"])
    rows = export.execute(
        "SELECT form, written, marked_syllables FROM claim ORDER BY record_ref"
    ).fetchall()
    assert [row["written"] for row in rows] == ["мои\u0306", "моі\u0308"]
    assert [row["form"] for row in rows] == ["мой", "мої"]
    assert [json.loads(row["marked_syllables"]) for row in rows] == [[0], [0]]


def test_a_stress_mark_after_decomposed_yi_is_read_as_a_vowel_stress(export_of):
    export = export_of(["моі\u0308\u0301"])
    claim = export.execute(
        "SELECT form, written, marked_syllables FROM claim WHERE form = ?",
        ("мої",),
    ).fetchone()
    assert claim is not None
    assert claim["written"] == "моі\u0308"
    assert json.loads(claim["marked_syllables"]) == [1]


def test_the_documented_new_suffix_is_rejected_with_its_reason(export_of):
    lines = ["мо\u0301ва"] * 1000 + ["Ахта\u0301шnew"]
    export = export_of(lines)
    claims = export.execute(
        "SELECT form FROM claim WHERE form = ?", ("ахташnew",)
    ).fetchall()
    rejected = export.execute("SELECT outcome, reason FROM rejected").fetchall()
    assert claims == []
    assert [(row["outcome"], row["reason"]) for row in rejected] == [
        ("rejected", "latin-new-suffix")
    ]


def test_derived_stress_options_record_their_derivation_rule(export_of):
    export = export_of(["А\u0301бфальте\u0301ребах"])
    claim = export.execute(
        "SELECT derivation_rule FROM claim WHERE form = ?",
        ("абфальтеребах",),
    ).fetchone()
    assert claim["derivation_rule"] == "hyphen-part-alternatives"


def test_a_later_source_failure_leaves_no_earlier_parquet_behind(tmp_path: Path):
    raw_text = "мо\u0301ва\n".encode("utf-8")
    sources, data = declared_sources(tmp_path, SOURCE_ID, raw_text)
    export_path = tmp_path / "export.sqlite"

    with pytest.raises(RawFileError):
        build(sources, data, [SOURCE_ID, "missing-source"], export_path)

    assert not export_path.exists()
    assert not list(data.rglob("*.parquet"))


def test_a_character_outside_the_ukrainian_alphabet_rejects_the_line(export_of):
    # Found in the real file: a Latin "c", a digit and a bracket inside words.
    lines = ["мо\u0301ва"] * 4000 + ["ба\u0301нcурі", "П6тік", "ВКП(б", "ти\u0301мчасом, як"]
    export = export_of(lines)

    rejected = export.execute("SELECT reason FROM rejected").fetchall()
    assert [row["reason"] for row in rejected] == ["unexpected-character"] * 3
    phrase = export.execute("SELECT form FROM claim WHERE claim_kind = 'phrase'").fetchone()
    assert phrase["form"] == "тимчасом, як"
