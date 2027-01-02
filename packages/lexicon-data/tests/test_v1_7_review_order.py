"""Review finding: a stress mark before another combining mark on the same vowel."""

import json

from lexicon_data.checks import rebuild_line

SOURCE_ID = "uk-stress-txt"


def test_a_stress_mark_before_a_diacritic_does_not_break_rebuild(export_of):
    # U+0301 before U+0308 on the same vowel: the claim cannot keep that order.
    lines = ["мо́ва"] * 1000 + ["моі́̈"]
    export = export_of(lines)

    records = export.execute(
        "SELECT record_ref, raw_text FROM record WHERE source_id = ?", (SOURCE_ID,)
    ).fetchall()
    assert len(records) == len(lines)
    for record in records:
        claims = export.execute(
            "SELECT written, marked_syllables FROM claim "
            "WHERE source_id = ? AND record_ref = ?",
            (SOURCE_ID, record["record_ref"]),
        ).fetchall()
        for claim in claims:
            rebuilt = rebuild_line(
                claim["written"], json.loads(claim["marked_syllables"])
            )
            assert rebuilt == record["raw_text"]
