"""V1.3: a word with two accepted stresses keeps both to the export."""

import json
from pathlib import Path

SAMPLES = Path(__file__).parent / "samples" / "uk-stress-txt"
SOURCE_ID = "uk-stress-txt"


def sample_lines(name: str) -> list[str]:
    return [line for line in (SAMPLES / name).read_text(encoding="utf-8").split("\n") if line]


def stress_options(export, form: str) -> list[dict[str, object]]:
    claims = export.execute(
        "SELECT record_ref, item_ref FROM claim WHERE form = ?", (form,)
    ).fetchall()
    assert len(claims) == 1
    claim = claims[0]
    rows = export.execute(
        "SELECT option_number, rank, primary_syllables, secondary_syllables FROM stress_option "
        "WHERE source_id = ? AND record_ref = ? AND item_ref = ? ORDER BY option_number",
        (SOURCE_ID, claim["record_ref"], claim["item_ref"]),
    ).fetchall()
    return [
        {
            "option_number": row["option_number"],
            "rank": row["rank"],
            "primary_syllables": json.loads(row["primary_syllables"]),
            "secondary_syllables": json.loads(row["secondary_syllables"]),
        }
        for row in rows
    ]


def test_one_mark_gives_one_option(export_of):
    export = export_of(sample_lines("plain_words.txt"))

    options = stress_options(export, "мова")

    assert len(options) == 1
    assert options[0] == {
        "option_number": 1,
        "rank": None,
        "primary_syllables": [0],
        "secondary_syllables": [],
    }


def test_two_marks_in_one_word_give_two_options_and_neither_is_dropped(export_of):
    export = export_of(sample_lines("two_stresses.txt"))

    claim = export.execute(
        "SELECT marked_syllables FROM claim WHERE form = ?", ("абфальтеребах",)
    ).fetchone()
    assert json.loads(claim["marked_syllables"]) == [0, 2]
    options = stress_options(export, "абфальтеребах")
    assert len(options) == 2
    assert sorted(option["primary_syllables"] for option in options) == [[0], [2]]
    assert all(option["rank"] is None for option in options)


def test_marks_in_different_hyphen_parts_form_one_option(export_of):
    export = export_of(sample_lines("two_stresses.txt"))

    options = stress_options(export, "австро-італо-французька")

    assert len(options) == 1
    assert options[0]["primary_syllables"] == [0, 3, 6]


def test_alternatives_in_two_hyphen_parts_give_every_combination(export_of):
    export = export_of(sample_lines("two_stresses.txt"))

    options = stress_options(export, "видимо-невидимо")

    assert len(options) == 4
    assert sorted(option["primary_syllables"] for option in options) == [
        [0, 4],
        [0, 5],
        [1, 4],
        [1, 5],
    ]


def test_adjacent_marked_vowels_give_exactly_two_options(export_of):
    # The legacy parser invented a third stress for this word (legacy-lessons.md).
    export = export_of(sample_lines("adjacent_stresses.txt"))

    claim = export.execute("SELECT marked_syllables FROM claim WHERE form = ?", ("автаркіє",)).fetchone()
    options = stress_options(export, "автаркіє")

    assert json.loads(claim["marked_syllables"]) == [1, 2]
    assert sorted(option["primary_syllables"] for option in options) == [[1], [2]]


def test_two_forms_with_the_same_stresses_both_reach_the_export(export_of):
    # The legacy parser kept only one of these two forms (legacy-lessons.md).
    export = export_of(sample_lines("same_stresses_two_forms.txt"))

    forms = sorted(row["form"] for row in export.execute("SELECT form FROM claim"))

    assert forms == ["клаксон", "клаксона"]
