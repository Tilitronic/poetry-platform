"""Score the stress of an export against a hand-marked test set, which is never a build input."""

from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Score:
    words: int  # words of two or more syllables that were scored
    share_right: float  # the marked syllable is among the export's options for that form
    low: float  # 95% bootstrap interval over sentences
    high: float


def score(export_path: Path, test_set: Path, resamples: int = 10_000, seed: int = 0) -> Score:
    """`test_set` is UTF-8 text, one sentence per line, with U+0301 after each stressed vowel."""
    raise NotImplementedError
