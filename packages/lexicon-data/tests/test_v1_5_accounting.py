"""V1.5: a bad line is rejected with its reason and every line is accounted for."""

from pathlib import Path

import pytest

from lexicon_data.contract import AccountingError

SAMPLES = Path(__file__).parent / "samples" / "uk-stress-txt"
SOURCE_ID = "uk-stress-txt"
# source.yaml sets rejection_limit to 0.001, so one rejection needs at least 1000 lines;
# 6000 good lines keep even six rejections of one reason below the limit (6 / 6006 < 0.001).
GOOD_LINES = 6000


def sample_lines(name: str) -> list[str]:
    return [line for line in (SAMPLES / name).read_text(encoding="utf-8").split("\n") if line]


def bad_lines_by_reason() -> dict[str, list[str]]:
    return {
        "stress-after-non-vowel": [
            sample_lines("stress_mark_after_non_vowel_letter.txt")[0],
            sample_lines("line_changed_by_nfc.txt")[0],
        ],
        "stress-at-start": [sample_lines("stress_mark_at_start.txt")[0]],
        "asterisk": [sample_lines("asterisk.txt")[0]],
        "caret": [sample_lines("caret.txt")[0]],
        "number-sign": [sample_lines("number_sign.txt")[0]],
    }


def test_every_line_is_accounted_for_and_a_bad_line_is_rejected_with_its_reason(export_of):
    good = sample_lines("plain_words.txt")
    by_reason = bad_lines_by_reason()
    bad = [line for reason_lines in by_reason.values() for line in reason_lines]
    lines = [good[index % len(good)] for index in range(GOOD_LINES)] + bad
    export = export_of(lines)

    accounts = export.execute(
        "SELECT unit, read, accepted, rejected, skipped FROM account WHERE source_id = ?",
        (SOURCE_ID,),
    ).fetchall()
    assert {account["unit"] for account in accounts} == {"record", "item"}
    for account in accounts:
        assert account["read"] == len(lines)
        assert account["accepted"] + account["rejected"] + account["skipped"] == account["read"]
        assert account["accepted"] == GOOD_LINES
        assert account["rejected"] == len(bad)
        assert account["skipped"] == 0

    rejected = {
        row["raw_text"]: row
        for row in export.execute(
            "SELECT r.raw_text, rej.outcome, rej.reason FROM rejected rej "
            "JOIN record r ON r.source_id = rej.source_id AND r.record_ref = rej.record_ref"
        )
    }
    assert set(rejected) == set(bad)
    for reason, reason_lines in by_reason.items():
        for line in reason_lines:
            assert rejected[line]["outcome"] == "rejected"
            assert rejected[line]["reason"] == reason

    reason_counts = {
        row["reason"]: row["count"]
        for row in export.execute(
            "SELECT reason, COUNT(*) AS count FROM rejected WHERE source_id = ? GROUP BY reason",
            (SOURCE_ID,),
        )
    }
    assert reason_counts == {
        reason: len(reason_lines) for reason, reason_lines in by_reason.items()
    }


def test_too_many_rejections_of_one_reason_stop_the_run(export_of, tmp_path):
    asterisks = sample_lines("asterisk.txt")[:2]
    lines = ["мо́ва", "сло́во", *asterisks]

    with pytest.raises(AccountingError) as error:
        export_of(lines)

    assert str(error.value).strip()
    assert not (tmp_path / "export.sqlite").exists()
