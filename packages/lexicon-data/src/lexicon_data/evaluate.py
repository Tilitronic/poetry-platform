"""Score an export against hand-made test data, which is never a build input."""

import json
import random
import sqlite3
import statistics
import unicodedata
from collections.abc import Sequence
from contextlib import closing
from dataclasses import dataclass
from pathlib import Path

from lexicon_data.ukrainian import (
    APOSTROPHES,
    HYPHENS,
    STRESS_MARK,
    VOWELS,
    normalise_form,
    syllable_count,
)


@dataclass(frozen=True)
class Score:
    words: int  # words of two or more syllables that were scored
    share_right: float  # the marked syllable is among the export's options for that form
    low: float  # 95% bootstrap interval over sentences
    high: float
    not_found_words: int = 0  # multi-syllable test forms absent from the export
    no_stress_words: int = 0  # forms present in the export without an accepted stress
    one_syllable_words: int = 0  # test words excluded by the two-syllable threshold
    ambiguous_words: int = 0  # forms with more than one accepted stress pattern
    sentences_contributed: int = 0  # sentences containing at least one scored word
    not_found_share: float = 0.0  # share of multi-syllable test words absent from the export
    ambiguous_share: float = 0.0  # share of multi-syllable test words with several patterns
    unmarked_words: int = 0  # multi-syllable test words the test set gives no stress for


@dataclass(frozen=True)
class SentenceScore:
    """Counts for one sentence, including words that cannot contribute to accuracy."""

    words: int
    right: int
    not_found_words: int
    no_stress_words: int
    one_syllable_words: int
    ambiguous_words: int
    unmarked_words: int


@dataclass(frozen=True)
class Agreement:
    """How the analyses of an export compare with a hand-made treebank."""

    forms: int  # distinct (form, part of speech, features) of the treebank whose form the export knows
    found: int  # of those, the ones among the export's analyses of the form
    readings_per_form: float  # average analyses the export gives such a form: many readings would pass alone
    missing: tuple[tuple[str, str, str], ...]  # (form, upos, features) the export does not give, sorted
    unknown_forms: int = 0  # distinct treebank forms absent from the export


def compare_with_treebank(
    export_path: Path, conllu_files: Sequence[Path]
) -> Agreement:
    """Find treebank analyses when an export matches every feature the treebank states."""
    treebank = _treebank_analyses(conllu_files)
    by_form: dict[str, set[tuple[str, str]]] = {}
    for form, upos, features in treebank:
        by_form.setdefault(form, set()).add((upos, features))

    exported = _export_analyses(export_path, set(by_form))
    known_forms = sorted(form for form in by_form if form in exported)
    missing: list[tuple[str, str, str]] = []
    found = 0
    for form in known_forms:
        for upos, features in by_form[form]:
            if any(
                _analysis_matches(analysis, (upos, features))
                for analysis in exported[form]
            ):
                found += 1
            else:
                missing.append((form, upos, features))

    forms = sum(len(by_form[form]) for form in known_forms)
    readings_per_form = (
        statistics.fmean(len(exported[form]) for form in known_forms)
        if known_forms
        else 0.0
    )
    return Agreement(
        forms=forms,
        found=found,
        readings_per_form=readings_per_form,
        missing=tuple(sorted(missing)),
        unknown_forms=len(by_form) - len(known_forms),
    )


def _treebank_analyses(
    conllu_files: Sequence[Path],
) -> set[tuple[str, str, str]]:
    """Read the distinct ordinary-token analyses from CoNLL-U files."""
    analyses: set[tuple[str, str, str]] = set()
    for conllu_file in conllu_files:
        with conllu_file.open(encoding="utf-8") as file:
            for line_number, line in enumerate(file, start=1):
                line = line.rstrip("\r\n")
                if not line.strip() or line.startswith("#"):
                    continue
                columns = line.split("\t")
                if len(columns) != 10:
                    raise ValueError(
                        f"{conllu_file}:{line_number} has {len(columns)} columns; "
                        "expected exactly 10"
                    )
                token_id = columns[0]
                if "-" in token_id or "." in token_id:
                    continue
                features = "" if columns[5] == "_" else columns[5]
                analyses.add((normalise_form(columns[1]), columns[3], features))
    return analyses


def _export_analyses(
    export_path: Path, treebank_forms: set[str]
) -> dict[str, set[tuple[str, str]]]:
    """Read the export's distinct analyses for treebank forms in one query."""
    analyses: dict[str, set[tuple[str, str]]] = {}
    with closing(sqlite3.connect(export_path)) as connection:
        rows = connection.execute(
            "SELECT form, upos, features FROM claim WHERE upos IS NOT NULL"
        )
        for form, upos, features in rows:
            if form in treebank_forms:
                analyses.setdefault(form, set()).add((upos, features or ""))
    return analyses


def _analysis_matches(
    exported: tuple[str, str], expected: tuple[str, str]
) -> bool:
    """Check UPOS and whether the export contains every stated treebank value."""
    exported_upos, exported_features = exported
    expected_upos, expected_features = expected
    if exported_upos != expected_upos:
        return False
    export_values: dict[str, set[str]] = {}
    for feature in exported_features.split("|") if exported_features else ():
        name, _, values = feature.partition("=")
        export_values[name] = set(values.split(","))
    for feature in expected_features.split("|") if expected_features else ():
        name, _, values = feature.partition("=")
        if not set(values.split(",")).issubset(export_values.get(name, set())):
            return False
    return True


def score(export_path: Path, test_set: Path, resamples: int = 10_000, seed: int = 0) -> Score:
    """`test_set` is UTF-8 text, one sentence per line, with U+0301 after each stressed vowel."""
    if resamples < 2:
        raise ValueError("an interval needs at least two resamples")

    sentences = test_set.read_text(encoding="utf-8").splitlines()
    forms = {read_test_word(word)[0] for sentence in sentences for word in words_in_sentence(sentence)}
    options_by_form = stress_options_of(export_path, forms)
    all_sentence_scores = [score_sentence(sentence, options_by_form) for sentence in sentences]
    contributing_scores = [score for score in all_sentence_scores if score.words]
    if not contributing_scores:
        raise ValueError("test set has no words with two or more syllables known to the export")

    words = sum(sentence.words for sentence in all_sentence_scores)
    right = sum(sentence.right for sentence in all_sentence_scores)
    not_found_words = sum(sentence.not_found_words for sentence in all_sentence_scores)
    no_stress_words = sum(sentence.no_stress_words for sentence in all_sentence_scores)
    one_syllable_words = sum(sentence.one_syllable_words for sentence in all_sentence_scores)
    ambiguous_words = sum(sentence.ambiguous_words for sentence in all_sentence_scores)
    unmarked_words = sum(sentence.unmarked_words for sentence in all_sentence_scores)
    # Ambiguous words are among the scored ones, so they are not added a second time.
    multi_syllable_words = words + not_found_words + no_stress_words
    interval = bootstrap_interval(contributing_scores, resamples, seed)
    return Score(
        words=words,
        share_right=right / words,
        low=interval[0],
        high=interval[1],
        not_found_words=not_found_words,
        no_stress_words=no_stress_words,
        one_syllable_words=one_syllable_words,
        ambiguous_words=ambiguous_words,
        sentences_contributed=len(contributing_scores),
        not_found_share=not_found_words / multi_syllable_words,
        ambiguous_share=ambiguous_words / multi_syllable_words,
        unmarked_words=unmarked_words,
    )


def stress_options_of(export_path: Path, forms: set[str]) -> dict[str, set[tuple[int, ...]]]:
    """The stress patterns of each of `forms` that the export has; a form with no stress gets an empty set.

    Only the asked forms are kept: the whole export is millions of forms.
    """
    options: dict[str, set[tuple[int, ...]]] = {}
    with closing(sqlite3.connect(export_path)) as connection:
        rows = connection.execute(
            "SELECT claim.form, stress_option.primary_syllables FROM claim "
            "LEFT JOIN stress_option USING (source_id, record_ref, item_ref)"
        )
        for form, primary_syllables in rows:
            if form not in forms:
                continue
            patterns = options.setdefault(form, set())
            if primary_syllables is not None:
                patterns.add(tuple(json.loads(primary_syllables)))
    return options


def score_sentence(sentence: str, options_by_form: dict[str, set[tuple[int, ...]]]) -> SentenceScore:
    """Count scored and dropped words for one sentence."""
    words = 0
    right = 0
    not_found_words = 0
    no_stress_words = 0
    one_syllable_words = 0
    ambiguous_words = 0
    unmarked_words = 0
    for word in words_in_sentence(sentence):
        form, syllable_count, marked_syllables = read_test_word(word)
        if syllable_count < 2:
            one_syllable_words += 1
            continue
        if not marked_syllables:
            unmarked_words += 1
            continue
        options = options_by_form.get(form)
        if options is None:
            not_found_words += 1
            continue
        if not options:
            no_stress_words += 1
            continue
        if len(options) > 1:
            ambiguous_words += 1
        words += 1
        right += int(marked_syllables in options)
    return SentenceScore(
        words=words,
        right=right,
        not_found_words=not_found_words,
        no_stress_words=no_stress_words,
        one_syllable_words=one_syllable_words,
        ambiguous_words=ambiguous_words,
        unmarked_words=unmarked_words,
    )


def words_in_sentence(sentence: str) -> list[str]:
    """Split a sentence while retaining stress marks and word-internal hyphens."""
    words: list[str] = []
    current: list[str] = []
    for index, character in enumerate(sentence):
        if character.isalpha() or unicodedata.combining(character):
            current.append(character)
            continue
        is_internal_separator = (
            current
            and (character in APOSTROPHES or character in HYPHENS)
            and index + 1 < len(sentence)
            and sentence[index + 1].isalpha()
        )
        if is_internal_separator:
            current.append(character)
            continue
        if current:
            if any(character.isalpha() for character in current):
                words.append("".join(current))
            current = []
    if current and any(character.isalpha() for character in current):
        words.append("".join(current))
    return words


def read_test_word(word: str) -> tuple[str, int, tuple[int, ...]]:
    """Return a test word's normalised form, syllable count and marked pattern."""
    syllable_index = 0
    marked_syllables: list[int] = []
    cluster = ""
    for character in unicodedata.normalize("NFC", word):
        if unicodedata.combining(character) and cluster:
            cluster += character
            continue
        if cluster:
            syllable_index, marked_syllables = read_cluster(
                cluster, syllable_index, marked_syllables
            )
        cluster = character
    if cluster:
        syllable_index, marked_syllables = read_cluster(
            cluster, syllable_index, marked_syllables
        )

    form = normalise_form(word)
    return form, syllable_count(form), tuple(marked_syllables)


def read_cluster(
    cluster: str, syllable_index: int, marked_syllables: list[int]
) -> tuple[int, list[int]]:
    """Count a letter cluster and record its stress mark, if it is a vowel."""
    without_stress = cluster.replace(STRESS_MARK, "")
    normalised = unicodedata.normalize("NFC", without_stress)
    is_vowel = bool(normalised) and normalised[0].lower() in VOWELS
    if STRESS_MARK in cluster and not is_vowel:
        raise ValueError(f"stress mark does not follow a vowel in {cluster!r}")
    if not is_vowel:
        return syllable_index, marked_syllables
    if STRESS_MARK in cluster:
        marked_syllables.append(syllable_index)
    return syllable_index + 1, marked_syllables


def bootstrap_interval(
    sentence_scores: Sequence[SentenceScore], resamples: int, seed: int
) -> tuple[float, float]:
    """Bootstrap the aggregate right share by resampling complete sentences."""
    rng = random.Random(seed)
    sample_size = len(sentence_scores)
    shares: list[float] = []
    for _ in range(resamples):
        sampled = [sentence_scores[rng.randrange(sample_size)] for _ in range(sample_size)]
        words = sum(sentence.words for sentence in sampled)
        right = sum(sentence.right for sentence in sampled)
        shares.append(right / words)
    # Fortieths: the first and last cut points are the 2.5th and 97.5th percentiles.
    cuts = statistics.quantiles(shares, n=40, method="inclusive")
    return cuts[0], cuts[-1]
