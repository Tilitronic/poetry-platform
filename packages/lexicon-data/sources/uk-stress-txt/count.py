"""The second counter: it knows nothing of the parser. One line is one record holding one item."""

from pathlib import Path


def count(raw_file: Path) -> tuple[int, int]:
    """(records, items)"""
    lines, last_byte = 0, b"\n"
    with open(raw_file, "rb") as file:
        while block := file.read(1 << 20):
            lines += block.count(b"\n")
            last_byte = block[-1:]
    lines += last_byte != b"\n"  # a last line without a line ending is a line too
    return lines, lines
