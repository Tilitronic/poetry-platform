"""The second counter: it knows nothing of the parser. One line is one record holding one item."""

import bz2
from collections import Counter
from pathlib import Path


def count(raw_file: Path) -> tuple[int, int]:
    """(records, items)"""
    with bz2.open(raw_file, "rb") as file:
        lines = sum(1 for _ in file)
    return lines, lines


def tags(raw_file: Path) -> Counter[str]:
    """How many lines carry each tag. A tag is one part between colons, such as `noun` or `v_naz`."""
    counted: Counter[str] = Counter()
    with bz2.open(raw_file, "rt", encoding="utf-8") as file:
        for number, line in enumerate(file, 1):
            fields = line.split("#", 1)[0].split()
            if len(fields) != 2:
                raise ValueError(f"line {number} is not a form and its tags: {line!r}")
            counted.update(fields[1].split(":"))
    return counted
