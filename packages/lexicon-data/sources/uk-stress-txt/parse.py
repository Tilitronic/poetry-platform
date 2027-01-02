"""Parse uk-stress-txt: one word form or phrase per line, with U+0301 after each stressed vowel."""

import itertools
import unicodedata
from collections.abc import Iterator
from pathlib import Path

from lexicon_data.contract import Claim, ParsedRecord, Record, Rejected, StressOption

VOWELS = frozenset("аеєиіїоуюя")
STRESS_MARK = "\u0301"
APOSTROPHES = {"\u2019": "'", "\u02bc": "'", "\u2018": "'"}
HYPHENS = {"\u2010": "-", "\u2011": "-", "\u2013": "-", "\u2014": "-"}
# What a normalised form may hold: the Ukrainian alphabet, apostrophe and hyphen. A phrase also has spaces and commas.
WORD_CHARACTERS = frozenset("абвгґдеєжзиіїйклмнопрстуфхцчшщьюя'-")
PHRASE_CHARACTERS = WORD_CHARACTERS | frozenset(" ,")
INVALID_CHARACTERS = (
    ("*", "asterisk"),
    ("^", "caret"),
    ("#", "number-sign"),
)


def parse(raw_file: Path) -> Iterator[ParsedRecord]:
    """Yield one ParsedRecord for each line of the raw file, in file order."""
    with raw_file.open(encoding="utf-8", newline="") as file:
        for line_number, raw_line in enumerate(file, start=1):
            yield parse_line(line_number, without_line_ending(raw_line))


def without_line_ending(line: str) -> str:
    if line.endswith("\r\n"):
        return line[:-2]
    if line.endswith(("\n", "\r")):
        return line[:-1]
    return line


def parse_line(line_number: int, raw_text: str) -> ParsedRecord:
    record = Record(record_ref=f"line:{line_number}", raw_text=raw_text)
    item_ref = "1"
    fields = raw_text.split()
    if not fields:
        return rejected_record(record, item_ref, "empty")
    for character, reason in INVALID_CHARACTERS:
        if character in raw_text:
            return rejected_record(record, item_ref, reason)
    if raw_text.endswith("new"):
        return rejected_record(record, item_ref, "latin-new-suffix")
    claim_kind = "inflected_form" if len(fields) == 1 else "phrase"
    fragment = fields[0] if len(fields) == 1 else raw_text
    return parse_claim(record, item_ref, fragment, claim_kind)


def rejected_record(record: Record, item_ref: str, reason: str) -> ParsedRecord:
    rejected = Rejected(
        record_ref=record.record_ref,
        item_ref=item_ref,
        outcome="rejected",
        reason=reason,
    )
    return ParsedRecord(record=record, rejected=(rejected,))


def parse_claim(
    record: Record,
    item_ref: str,
    fragment: str,
    claim_kind: str,
) -> ParsedRecord:
    """Read one field or phrase into one claim, recording each marked syllable."""
    clusters: list[list[object]] = []  # [text, hyphen part, marked]
    part_index = 0
    previous_character: str | None = None
    for character in fragment:
        if character == STRESS_MARK:
            if not clusters:
                return rejected_record(record, item_ref, "stress-at-start")
            previous_grapheme = unicodedata.normalize("NFC", str(clusters[-1][0]))
            if (
                previous_character == STRESS_MARK
                or not previous_grapheme
                or previous_grapheme[-1].lower() not in VOWELS
            ):
                return rejected_record(record, item_ref, "stress-after-non-vowel")
            clusters[-1][2] = True
            previous_character = character
            continue
        if unicodedata.combining(character) and clusters:
            # A claim has no place to keep the order of marks on one vowel, so reject this line:
            # rebuild_line always puts U+0301 after the other combining marks of the cluster.
            if previous_character == STRESS_MARK:
                return rejected_record(record, item_ref, "stress-before-combining-mark")
            clusters[-1][0] = f"{clusters[-1][0]}{character}"
        else:
            clusters.append([character, part_index, False])
            if character == "-" or character in HYPHENS:
                part_index += 1
        previous_character = character

    written_parts: list[str] = []
    marked_syllables: list[int] = []
    marks_by_part: dict[int, list[int]] = {}
    syllable_count = 0
    for text, part, marked in clusters:
        written_parts.append(str(text))
        normalised = unicodedata.normalize("NFC", str(text))
        vowel_count = sum(1 for char in normalised if char.lower() in VOWELS)
        if marked:
            if vowel_count == 0:
                return rejected_record(record, item_ref, "stress-after-non-vowel")
            marked_syllables.append(syllable_count)
            marks_by_part.setdefault(int(part), []).append(syllable_count)
        syllable_count += vowel_count

    written = "".join(written_parts)
    form = normalise_form(written)
    allowed = WORD_CHARACTERS if claim_kind == "inflected_form" else PHRASE_CHARACTERS
    if not set(form) <= allowed:
        return rejected_record(record, item_ref, "unexpected-character")
    stress_options = (
        stress_options_from_parts(marks_by_part)
        if claim_kind == "inflected_form"
        else ()
    )
    claim = Claim(
        record_ref=record.record_ref,
        item_ref=item_ref,
        claim_kind=claim_kind,
        fragment=fragment,
        written=written,
        form=form,
        capitalised=written[:1].isupper(),
        syllable_count=syllable_count,
        marked_syllables=tuple(marked_syllables),
        stress_options=stress_options,
        derivation_rule="hyphen-part-alternatives" if stress_options else None,
    )
    return ParsedRecord(record=record, claims=(claim,))


def stress_options_from_parts(
    marks_by_part: dict[int, list[int]],
) -> tuple[StressOption, ...]:
    """Marks inside one hyphen part are alternatives; marks of different parts combine."""
    parts = [list(dict.fromkeys(marks_by_part[part])) for part in sorted(marks_by_part)]
    if not parts:
        return ()
    return tuple(
        StressOption(option_number=number, primary_syllables=tuple(combination))
        for number, combination in enumerate(itertools.product(*parts), start=1)
    )


def normalise_form(written: str) -> str:
    """Lower case with apostrophes and hyphens in their one normalised form (README.md)."""
    normalised = unicodedata.normalize("NFC", written)
    for variant, standard in (APOSTROPHES | HYPHENS).items():
        normalised = normalised.replace(variant, standard)
    return normalised.lower()
