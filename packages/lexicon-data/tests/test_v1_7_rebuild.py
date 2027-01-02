"""V1.7: every accepted line rebuilds exactly, and 149 claims are drawn for reading."""

import json
from collections import Counter
from pathlib import Path

from lexicon_data.checks import rebuild_line, sample_claims

SAMPLES = Path(__file__).parent / "samples" / "uk-stress-txt"
SOURCE_ID = "uk-stress-txt"


def sample_lines(name: str) -> list[str]:
    return [line for line in (SAMPLES / name).read_text(encoding="utf-8").split("\n") if line]


def export_path_of(export) -> Path:
    return Path(export.execute("PRAGMA database_list").fetchone()["file"])


def claim_order(claim: tuple[str, str, str]) -> tuple[str, int, str]:
    source_id, record_ref, item_ref = claim
    return source_id, int(record_ref.split(":")[1]), item_ref


def is_contiguous_window(sample: list[tuple[str, str, str]], ordered: list[tuple[str, str, str]]) -> bool:
    positions = sorted(ordered.index(claim) for claim in sample)
    gaps = sorted(
        (positions[(index + 1) % len(positions)] - positions[index]) % len(ordered)
        for index in range(len(positions))
    )
    return gaps[:-1] == [1] * (len(positions) - 1) and gaps[-1] == len(ordered) - len(positions) + 1


def test_rebuild_line_puts_each_mark_back_after_its_vowel():
    assert rebuild_line("мова", (0,)) == "мо\u0301ва"
    assert rebuild_line("Абфальтеребах", (0, 2)) == "А\u0301бфальте\u0301ребах"
    assert rebuild_line("австро-італо-французька", (0, 3, 6)) == (
        "а\u0301встро-іта\u0301ло-францу\u0301зька"
    )
    assert rebuild_line("автаркіє", (1, 2)) == "авта\u0301ркі\u0301є"
    assert rebuild_line("а", ()) == "а"


def test_every_accepted_line_rebuilds_byte_for_byte(export_of):
    lines = sample_lines("accepted_words.txt")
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
        assert len(claims) == 1
        claim = claims[0]
        rebuilt = rebuild_line(claim["written"], json.loads(claim["marked_syllables"]))
        assert rebuilt == record["raw_text"]


def test_the_same_seed_draws_the_same_sample(export_of):
    # 60 claims make the chance of two seeds drawing the same 5 below one in five million.
    export = export_of(sample_lines("accepted_words.txt") * 5)
    export_path = export_path_of(export)

    accepted = sorted(
        {
            (row["source_id"], row["record_ref"], row["item_ref"])
            for row in export.execute("SELECT source_id, record_ref, item_ref FROM claim")
        },
        key=claim_order,
    )
    assert len(accepted) == 60

    first = sample_claims(export_path, 5, seed=2027)
    second = sample_claims(export_path, 5, seed=2027)
    other_seed = sample_claims(export_path, 5, seed=2028)

    assert first == second
    assert first != other_seed
    for seed in (0, 1, 2, 2027, 2028):
        sample = sample_claims(export_path, 5, seed=seed)
        assert len(sample) == 5
        assert len(set(sample)) == 5
        assert set(sample) <= set(accepted)
        assert not is_contiguous_window(sample, accepted)

    frequencies = Counter()
    # A uniform draw takes each claim in 5 of 60 draws: about 100 times in 1200, spread about 10.
    # A uniform sampler leaves these bounds about 4 times in 10,000; a claim drawn half again as often does.
    for seed in range(1200):
        sample = sample_claims(export_path, 5, seed=seed)
        assert len(set(sample)) == 5
        frequencies.update(sample)
    assert set(frequencies) == set(accepted)
    assert 60 <= min(frequencies.values())
    assert max(frequencies.values()) <= 145


def test_fewer_claims_than_the_sample_size_gives_all_of_them(export_of):
    export = export_of(sample_lines("accepted_words.txt"))
    export_path = export_path_of(export)
    accepted = {
        (row["source_id"], row["record_ref"], row["item_ref"])
        for row in export.execute("SELECT source_id, record_ref, item_ref FROM claim")
    }

    sample = sample_claims(export_path, len(accepted) + 100, seed=7)

    assert len(sample) == len(accepted)
    assert set(sample) == accepted
