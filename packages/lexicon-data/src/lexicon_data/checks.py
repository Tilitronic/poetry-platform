"""Checks over parsed claims and over an export."""

import random
import sqlite3
import unicodedata
from collections.abc import Iterator, Sequence
from contextlib import closing
from pathlib import Path

VOWELS = frozenset("аеєиіїоуюя")
STRESS_MARK = "\u0301"


def rebuild_line(written: str, marked_syllables: Sequence[int]) -> str:
    """The source line again: U+0301 after the vowel of each marked syllable of `written`.

    A Ukrainian syllable is one vowel letter (README.md) after NFC normalisation, so a decomposed `й`
    (`и` + breve) is not a syllable while a decomposed `ї` (`і` + diaeresis) is. Combining marks stay
    with their base letter, so a stress mark is placed after any other diacritic on that vowel.
    """
    marked = set(marked_syllables)
    rebuilt: list[str] = []
    syllable = 0
    for cluster in letter_clusters(written):
        rebuilt.append(cluster)
        if unicodedata.normalize("NFC", cluster)[0].lower() in VOWELS:
            if syllable in marked:
                rebuilt.append(STRESS_MARK)
            syllable += 1
    return "".join(rebuilt)


def letter_clusters(text: str) -> Iterator[str]:
    """Yield each base character together with the combining marks that follow it."""
    cluster = ""
    for character in text:
        if unicodedata.combining(character) and cluster:
            cluster += character
        else:
            if cluster:
                yield cluster
            cluster = character
    if cluster:
        yield cluster


def sample_claims(
    export_path: Path, size: int, seed: int
) -> list[tuple[str, str, str]]:
    """(source_id, record_ref, item_ref) of `size` accepted claims drawn without replacement.

    The same export and seed give the same sample. Fewer claims than `size` gives all of them.
    Reservoir sampling keeps only `size` keys in memory, so a multi-million-claim export fits.
    """
    rng = random.Random(seed)
    reservoir: list[tuple[str, str, str]] = []
    with closing(sqlite3.connect(export_path)) as connection:
        rows = connection.execute(
            "SELECT source_id, record_ref, item_ref FROM claim "
            "ORDER BY source_id, record_ref, item_ref"
        )
        for seen, row in enumerate(rows, start=1):
            key = (row[0], row[1], row[2])
            if seen <= size:
                reservoir.append(key)
            else:
                replacement = rng.randrange(seen)
                if replacement < size:
                    reservoir[replacement] = key
    return reservoir
