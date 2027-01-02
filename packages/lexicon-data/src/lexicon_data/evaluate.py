"""Score an export against hand-made test data, which is never a build input."""

from collections.abc import Sequence
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Score:
    words: int  # words of two or more syllables that were scored
    share_right: float  # the marked syllable is among the export's options for that form
    low: float  # 95% bootstrap interval over sentences
    high: float


@dataclass(frozen=True)
class Agreement:
    """How the analyses of an export compare with a hand-made treebank."""

    forms: int  # distinct (form, part of speech, features) of the treebank whose form the export knows
    found: int  # of those, the ones among the export's analyses of the form
    readings_per_form: float  # average analyses the export gives such a form: many readings would pass alone
    missing: tuple[tuple[str, str, str], ...]  # (form, upos, features) the export does not give, sorted


def compare_with_treebank(export_path: Path, conllu_files: Sequence[Path]) -> Agreement:
    """An analysis is found when a claim of the form has its UPOS and every feature the treebank states that the
    language's profile uses. Forms are normalised as in the export (README.md)."""
    raise NotImplementedError


def score(export_path: Path, test_set: Path, resamples: int = 10_000, seed: int = 0) -> Score:
    """`test_set` is UTF-8 text, one sentence per line, with U+0301 after each stressed vowel."""
    raise NotImplementedError
