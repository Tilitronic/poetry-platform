"""Print the numbers of REVIEW.md from a built export: accounting, round trip, a sample and the treebank.

Run from packages/lexicon-data: pixi run --frozen python sources/uk-vesum/review.py
"""

import random
import sqlite3
from collections import Counter
from contextlib import closing
from pathlib import Path

from lexicon_data import evaluate
from lexicon_data.paths import data_dir

SOURCE_ID = "uk-vesum"
SAMPLE_SIZE = 149  # no fault in 149 draws puts the share of faults below 2% at 95% confidence
SAMPLE_SEED = 2027  # arbitrary; recorded so the same claims come back


def main() -> None:
    export = data_dir() / "export" / "master.sqlite"
    with closing(sqlite3.connect(f"file:{export}?mode=ro", uri=True)) as database:
        print_accounting(database)
        print_round_trip_and_sample(database)
    # The test part of the treebank is held out and is not read here.
    for part in ("train", "dev"):
        print_agreement(export, data_dir() / "downloads" / "ud-uk-iu" / "r2.19" / f"uk_iu-ud-{part}.conllu")


def print_accounting(database: sqlite3.Connection) -> None:
    print("build commit", database.execute('SELECT value FROM "build" WHERE key = \'commit\'').fetchone())
    for row in database.execute("SELECT * FROM account WHERE source_id = ? ORDER BY unit", (SOURCE_ID,)):
        print("account (source, unit, read, accepted, rejected, skipped)", row)
    unmapped = database.execute(
        "SELECT tag, claims FROM unmapped_tag WHERE source_id = ? ORDER BY claims DESC", (SOURCE_ID,)
    ).fetchall()
    print(len(unmapped), "unmapped tags", unmapped)


def print_round_trip_and_sample(database: sqlite3.Connection) -> None:
    """Every claim must give back its raw line up to the comment and name the lemma line above it."""
    claims = database.execute(
        "SELECT record_ref, claim_kind, written, source_tags, lemma, source_lexeme_ref, upos, features, syllable_count "
        "FROM claim WHERE source_id = ? ORDER BY rowid",
        (SOURCE_ID,),
    )
    records = database.execute("SELECT record_ref, raw_text FROM record WHERE source_id = ? ORDER BY rowid", (SOURCE_ID,))
    total = database.execute("SELECT count(*) FROM claim WHERE source_id = ?", (SOURCE_ID,)).fetchone()[0]
    sampled = set(random.Random(SAMPLE_SEED).sample(range(total), SAMPLE_SIZE))
    faults, headword = Counter(), None
    for number, (claim, (record_ref, raw_text)) in enumerate(zip(claims, records, strict=True)):
        ref, kind, written, tags, lemma, lemma_ref, upos, features, syllables = claim
        line = raw_text.split("#", 1)[0].rstrip()
        if kind == "headword":
            headword = (written, ref)
        faults["claim and record out of step"] += ref != record_ref
        faults["line not rebuilt"] += line != f"{'' if kind == 'headword' else '  '}{written} {tags}"
        faults["wrong lemma"] += (lemma, lemma_ref) != headword
        if number in sampled:
            print("sample", line, "|", lemma, "|", upos, features, "|", syllables)
    print("round trip over", total, "claims; faults", dict(faults))


def print_agreement(export: Path, treebank_file: Path) -> None:
    """Coverage of the treebank, and what the closest matching reading states that the token does not."""
    agreement = evaluate.compare_with_treebank(export, [treebank_file])
    print(
        f"{treebank_file.name}: {agreement.found} of {agreement.forms} analyses found "
        f"({agreement.found / agreement.forms:.1%}); {agreement.unknown_forms} forms unknown; "
        f"{agreement.readings_per_form:.2f} readings per form"
    )
    # ponytail: borrows the two readers of evaluate.py; make them public when a second review needs them
    analyses = evaluate._treebank_analyses([treebank_file])
    exported = evaluate._export_analyses(export, {form for form, _, _ in analyses})
    surplus = Counter()
    for form, upos, features in analyses:
        stated = {feature.partition("=")[0] for feature in features.split("|") if feature}
        added = [
            {feature.partition("=")[0] for feature in reading[1].split("|") if feature} - stated
            for reading in exported.get(form, ())
            if evaluate._analysis_matches(reading, (upos, features))
        ]
        if added:
            surplus.update((upos, name) for name in min(added, key=len))
    print("  added by the closest reading:", surplus.most_common(6))


if __name__ == "__main__":
    main()
