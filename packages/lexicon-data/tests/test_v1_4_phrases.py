"""V1.4: a line with a phrase gives no stress to its single words."""

from pathlib import Path

SAMPLES = Path(__file__).parent / "samples" / "uk-stress-txt"
SOURCE_ID = "uk-stress-txt"


def sample_lines(name: str) -> list[str]:
    return [line for line in (SAMPLES / name).read_text(encoding="utf-8").split("\n") if line]


def test_a_phrase_gives_no_stress_to_its_single_words(export_of):
    lines = sample_lines("phrases.txt")
    export = export_of(lines)

    claims = export.execute(
        "SELECT record_ref, item_ref, claim_kind, written, form FROM claim"
    ).fetchall()
    claims_by_record_ref: dict[str, list] = {}
    for claim in claims:
        claims_by_record_ref.setdefault(claim["record_ref"], []).append(claim)

    expected_record_refs = {f"line:{index}" for index in range(1, len(lines) + 1)}
    assert set(claims_by_record_ref) == expected_record_refs

    for index, line in enumerate(lines, 1):
        record_ref = f"line:{index}"
        line_claims = claims_by_record_ref[record_ref]
        assert len(line_claims) == 1
        claim = line_claims[0]
        assert claim["claim_kind"] == "phrase"
        record = export.execute(
            "SELECT raw_text FROM record WHERE source_id = ? AND record_ref = ?",
            (SOURCE_ID, record_ref),
        ).fetchone()
        assert record is not None
        assert record["raw_text"] == line
        written = line.replace("\u0301", "")
        assert claim["written"] == written
        assert claim["form"] == written.lower()

    single_words = {
        field.replace("\u0301", "").lower()
        for line in lines
        for field in line.split()
    }
    assert {claim["form"] for claim in claims}.isdisjoint(single_words)

    stressed_forms = {
        row["form"]
        for row in export.execute(
            "SELECT c.form FROM stress_option s JOIN claim c "
            "ON c.source_id = s.source_id AND c.record_ref = s.record_ref "
            "AND c.item_ref = s.item_ref"
        )
    }
    assert stressed_forms.isdisjoint(single_words)

    unmarked_record = export.execute(
        "SELECT record_ref FROM record WHERE source_id = ? AND raw_text = ?",
        (SOURCE_ID, "бо ж"),
    ).fetchone()
    assert unmarked_record is not None
    unmarked_claims = claims_by_record_ref[unmarked_record["record_ref"]]
    assert len(unmarked_claims) == 1
    unmarked_claim = unmarked_claims[0]
    assert unmarked_claim["claim_kind"] == "phrase"
    unmarked_options = export.execute(
        "SELECT option_number FROM stress_option "
        "WHERE source_id = ? AND record_ref = ? AND item_ref = ?",
        (SOURCE_ID, unmarked_claim["record_ref"], unmarked_claim["item_ref"]),
    ).fetchall()
    assert unmarked_options == []
