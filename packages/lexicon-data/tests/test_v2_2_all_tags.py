"""V2.2: every VESUM tag goes through the table; nothing is guessed or lost.

Accept lines of the code task (series/lex-vesum.json):
- A tag with no UD value is kept as the original and listed with its count.
- Every form is accepted or rejected with a reason.
"""

from pathlib import Path

SAMPLES = Path(__file__).parent / "samples" / "uk-vesum"
SOURCE_ID = "uk-vesum"


def sample_lines(name: str) -> list[str]:
    return [line for line in (SAMPLES / name).read_text(encoding="utf-8").split("\n") if line]


def feature_set(features: str) -> set[str]:
    """The UD features of one claim as a set, so their order in the string does not matter."""
    return set(features.split("|"))


def test_a_tag_with_no_ud_value_is_kept_as_the_original_and_listed_with_its_count(export_of):
    # xp1 and bad have no UD value in tag_map.tsv: nothing is guessed for them, and the
    # original tags of the claim keep them, so the export lists them with their count.
    xp1_line = sample_lines("stress_mark_in_comment.txt")[0]  # ...:v_naz:xp1
    bad_line = sample_lines("cyrillic_y_in_form.txt")[0]  # ...:v_naz:bad
    export = export_of([xp1_line, xp1_line, bad_line], SOURCE_ID)

    painter = export.execute(
        "SELECT source_tags, upos, features FROM claim WHERE source_id = ? AND written = ?",
        (SOURCE_ID, "автомаляр"),
    ).fetchone()
    assert painter["source_tags"] == "noun:anim:m:v_naz:xp1"
    assert painter["upos"] == "NOUN"
    assert feature_set(painter["features"]) == {
        "Animacy=Anim", "Case=Nom", "Gender=Masc", "Number=Sing",
    }

    russian = export.execute(
        "SELECT source_tags, upos, features FROM claim WHERE source_id = ? AND written = ?",
        (SOURCE_ID, "вышестоящий"),
    ).fetchone()
    assert russian["source_tags"] == "adj:m:v_naz:bad"
    assert russian["upos"] == "ADJ"
    assert feature_set(russian["features"]) == {
        "Case=Nom", "Gender=Masc", "Number=Sing",
    }

    counted = export.execute(
        "SELECT COUNT(*) FROM claim WHERE source_id = ? AND instr(source_tags, 'xp1')",
        (SOURCE_ID,),
    ).fetchone()[0]
    assert counted == 2

    listed = export.execute("SELECT tag, claims FROM unmapped_tag WHERE source_id = ?", (SOURCE_ID,))
    assert {row["tag"]: row["claims"] for row in listed} == {"xp1": 2, "bad": 1}


def test_an_orphan_form_is_accepted_or_rejected_with_a_reason(export_of):
    # The form line інвентаря states no lemma of its own: its lemma is the unindented
    # line above it (DATA.md), which this input does not hold. A form without its
    # lemma cannot reach the export as a form, so it is rejected or skipped, with its
    # place and its reason; nothing disappears silently.
    lone_form_line = sample_lines("no_break_space_in_comment.txt")[0]
    lines = [lone_form_line]
    export = export_of(lines, SOURCE_ID)

    for unit in ("record", "item"):
        account = export.execute(
            "SELECT read, accepted, rejected, skipped FROM account "
            "WHERE source_id = ? AND unit = ?",
            (SOURCE_ID, unit),
        ).fetchone()
        assert account["read"] == len(lines)
        assert account["accepted"] + account["rejected"] + account["skipped"] == account["read"]
        assert account["accepted"] == 0
        assert account["rejected"] + account["skipped"] == 1

    rejected = export.execute(
        "SELECT rej.outcome, rej.reason, rec.raw_text FROM rejected rej "
        "JOIN record rec ON rec.source_id = rej.source_id AND rec.record_ref = rej.record_ref "
        "WHERE rej.source_id = ?",
        (SOURCE_ID,),
    ).fetchall()
    assert len(rejected) == 1
    assert rejected[0]["raw_text"] == lone_form_line
    assert rejected[0]["outcome"] in ("rejected", "skipped")
    assert rejected[0]["reason"]

    claims = export.execute(
        "SELECT COUNT(*) FROM claim WHERE source_id = ?", (SOURCE_ID,)
    ).fetchone()[0]
    assert claims == 0


# The first tag of a form gives its part of speech; some later tags change it or add to it, as the UD Ukrainian
# pages and the UD IU treebank tag these words.
EXPECTED_OF_COMBINED_TAGS = {
    "той": ("DET", "Case=Nom|Gender=Masc|Number=Sing|PronType=Dem"),
    "мій": ("DET", "Case=Nom|Gender=Masc|Number=Sing|Poss=Yes|PronType=Prs"),
    "перший": ("ADJ", "Case=Nom|Gender=Masc|NumType=Ord|Number=Sing"),
    "зроблений": ("ADJ", "Aspect=Perf|Case=Nom|Gender=Masc|Number=Sing|VerbForm=Part|Voice=Pass"),
    "двоє": ("NUM", "Case=Nom|NumType=Card|Number=Plur"),
    "я": ("PRON", "Animacy=Anim|Case=Nom|Number=Sing|Person=1|PronType=Prs"),
    "щоб": ("SCONJ", ""),
}


def test_later_tags_change_the_part_of_speech_of_the_first_one(export_of):
    export = export_of(sample_lines("tags_that_combine.txt"), SOURCE_ID)

    claims = export.execute("SELECT written, upos, features FROM claim WHERE source_id = ?", (SOURCE_ID,))
    found = {row["written"]: (row["upos"], feature_set(row["features"] or "")) for row in claims}
    assert found == {
        written: (upos, feature_set(features)) for written, (upos, features) in EXPECTED_OF_COMBINED_TAGS.items()
    }
