"""Checks over parsed claims and over an export."""

from collections.abc import Sequence
from pathlib import Path


def rebuild_line(written: str, marked_syllables: Sequence[int]) -> str:
    """The source line again: U+0301 after the vowel of each marked syllable of `written`."""
    raise NotImplementedError


def sample_claims(export_path: Path, size: int, seed: int) -> list[tuple[str, str, str]]:
    """(source_id, record_ref, item_ref) of `size` accepted claims drawn without replacement.

    The same export and seed give the same sample. Fewer claims than `size` gives all of them.
    """
    raise NotImplementedError
