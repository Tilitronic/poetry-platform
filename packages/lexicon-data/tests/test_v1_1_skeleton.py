"""V1.1: three plain words travel from the raw file to the export with their line."""

import json
from pathlib import Path

from lexicon_data.contract import Claim, Record, Rejected, StressOption

SAMPLES = Path(__file__).parent / "samples" / "uk-stress-txt"
SOURCE_ID = "uk-stress-txt"


def sample_lines(name: str) -> list[str]:
    return [line for line in (SAMPLES / name).read_text(encoding="utf-8").split("\n") if line]


def claim_from_export(export, row) -> Claim:
    """Build the contract model of one claim row and its stress options."""
    stress_rows = export.execute(
        "SELECT option_number, rank, primary_syllables, secondary_syllables FROM stress_option "
        "WHERE source_id = ? AND record_ref = ? AND item_ref = ? ORDER BY option_number",
        (row["source_id"], row["record_ref"], row["item_ref"]),
    ).fetchall()
    stress_options = tuple(
        StressOption(
            option_number=stress["option_number"],
            rank=stress["rank"],
            primary_syllables=tuple(json.loads(stress["primary_syllables"])),
            secondary_syllables=tuple(json.loads(stress["secondary_syllables"])),
        )
        for stress in stress_rows
    )
    fields = {
        name: row[name]
        for name in Claim.model_fields
        if name not in {"marked_syllables", "capitalised", "stress_options"}
    }
    fields["marked_syllables"] = tuple(json.loads(row["marked_syllables"]))
    fields["capitalised"] = bool(row["capitalised"])
    fields["stress_options"] = stress_options
    return Claim(**fields)


def test_a_word_lookup_gives_its_stressed_syllable_and_source_line(export_of):
    export = export_of(sample_lines("plain_words.txt"))

    claims = export.execute(
        "SELECT record_ref, item_ref, written, marked_syllables FROM claim WHERE form = ?",
        ("мова",),
    ).fetchall()
    assert len(claims) == 1
    claim = claims[0]
    assert claim["record_ref"] == "line:1"
    assert claim["written"] == "мова"
    assert json.loads(claim["marked_syllables"]) == [0]

    record = export.execute(
        "SELECT raw_text FROM record WHERE source_id = ? AND record_ref = ?",
        (SOURCE_ID, claim["record_ref"]),
    ).fetchone()
    assert record["raw_text"] == "мо́ва"

    stress_rows = export.execute(
        "SELECT option_number, rank, primary_syllables, secondary_syllables FROM stress_option "
        "WHERE source_id = ? AND record_ref = ? AND item_ref = ?",
        (SOURCE_ID, claim["record_ref"], claim["item_ref"]),
    ).fetchall()
    assert len(stress_rows) == 1
    assert stress_rows[0]["option_number"] == 1
    assert stress_rows[0]["rank"] is None
    assert json.loads(stress_rows[0]["primary_syllables"]) == [0]
    assert json.loads(stress_rows[0]["secondary_syllables"]) == []


def test_records_enter_through_the_contract_models_only(export_of):
    export = export_of(sample_lines("plain_words.txt"))

    assert {row["name"] for row in export.execute("PRAGMA table_info(record)")} == {
        "source_id",
        *Record.model_fields,
    }
    assert {row["name"] for row in export.execute("PRAGMA table_info(claim)")} == {
        "source_id",
        *(set(Claim.model_fields) - {"stress_options"}),
    }
    assert {row["name"] for row in export.execute("PRAGMA table_info(rejected)")} == {
        "source_id",
        *Rejected.model_fields,
    }
    assert {row["name"] for row in export.execute("PRAGMA table_info(stress_option)")} == {
        "source_id",
        "record_ref",
        "item_ref",
        "option_number",
        "rank",
        "primary_syllables",
        "secondary_syllables",
    }

    for row in export.execute("SELECT * FROM record"):
        Record(record_ref=row["record_ref"], raw_text=row["raw_text"])
    for row in export.execute("SELECT * FROM claim"):
        claim_from_export(export, row)
