"""V1.2: apostrophes, capitals, й and ї never join two different words in the export."""

import json
from pathlib import Path

SAMPLES = Path(__file__).parent / "samples" / "uk-stress-txt"
SOURCE_ID = "uk-stress-txt"


def sample_lines(name: str) -> list[str]:
    return [line for line in (SAMPLES / name).read_text(encoding="utf-8").split("\n") if line]


def stress_primaries(export, claim) -> list[list[int]]:
    rows = export.execute(
        "SELECT primary_syllables FROM stress_option "
        "WHERE source_id = ? AND record_ref = ? AND item_ref = ? ORDER BY option_number",
        (SOURCE_ID, claim["record_ref"], claim["item_ref"]),
    ).fetchall()
    return [json.loads(row["primary_syllables"]) for row in rows]


def test_y_and_yi_are_never_read_as_stress_marks(export_of):
    export = export_of(sample_lines("letters_yi.txt"))

    expected = {
        "аахенський": [1],
        "абазії": [1],
        "автоводії": [4],
    }
    for form, syllables in expected.items():
        claim = export.execute(
            "SELECT record_ref, item_ref, form, marked_syllables FROM claim WHERE form = ?",
            (form,),
        ).fetchone()
        assert claim is not None
        assert "й" in form or "ї" in form
        assert json.loads(claim["marked_syllables"]) == syllables
        assert stress_primaries(export, claim) == [syllables]


def test_y_and_yi_written_as_a_letter_plus_mark_normalise_to_the_letter(export_of):
    export = export_of(sample_lines("made_up_yi.txt"))

    for form, syllables in (("мой", [0]), ("мої", [0])):
        claim = export.execute(
            "SELECT record_ref, item_ref, form, marked_syllables FROM claim WHERE form = ?",
            (form,),
        ).fetchone()
        assert claim is not None
        assert json.loads(claim["marked_syllables"]) == syllables
        assert stress_primaries(export, claim) == [syllables]


def test_a_capitalised_name_is_kept_apart(export_of):
    export = export_of(sample_lines("capitalised_pair.txt"))

    rows = export.execute(
        "SELECT record_ref, item_ref, written, capitalised, marked_syllables "
        "FROM claim WHERE form = ? ORDER BY record_ref",
        ("аби",),
    ).fetchall()
    assert len(rows) == 2
    by_written = {row["written"]: row for row in rows}
    assert set(by_written) == {"аби", "Аби"}

    common = by_written["аби"]
    name = by_written["Аби"]
    assert common["capitalised"] == 0
    assert name["capitalised"] == 1
    assert json.loads(common["marked_syllables"]) == [1]
    assert json.loads(name["marked_syllables"]) == [0]
    assert stress_primaries(export, common) == [[1]]
    assert stress_primaries(export, name) == [[0]]


def test_apostrophe_variants_normalise_to_u_0027(export_of):
    real_line = sample_lines("apostrophe_word.txt")[0]
    invented_line = sample_lines("made_up_apostrophe.txt")[0]
    export = export_of([real_line, invented_line])

    rows = export.execute(
        "SELECT written, marked_syllables FROM claim WHERE form = ? ORDER BY record_ref",
        ("аб'юрації",),
    ).fetchall()
    assert len(rows) == 2
    assert {row["written"] for row in rows} == {"аб'юрації", "аб\u2019юрації"}
    for row in rows:
        assert json.loads(row["marked_syllables"]) == [2]

    records = {
        row["raw_text"]
        for row in export.execute(
            "SELECT raw_text FROM record WHERE source_id = ?", (SOURCE_ID,)
        )
    }
    assert records == {real_line, invented_line}
