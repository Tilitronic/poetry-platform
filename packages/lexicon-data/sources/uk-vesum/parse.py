"""Parse VESUM lemma lines and their indented forms into claims."""

import bz2
from collections.abc import Iterator
from dataclasses import dataclass
from pathlib import Path

from lexicon_data.contract import Claim, ParsedRecord, RawFileError, Record, Rejected
from lexicon_data.ud import TagMapping, grammar, read_pinned_features, read_tag_map
from lexicon_data.ukrainian import STRESS_MARK, normalise_form, syllable_count


@dataclass(frozen=True)
class Lemma:
    """The written identity shared by a lemma and its following forms."""

    written: str
    record_ref: str


def parse(raw_file: Path) -> Iterator[ParsedRecord]:
    """Yield one parsed record for each VESUM line, preserving file order."""
    source_root = Path(__file__).resolve().parents[1]
    known_features = read_pinned_features(source_root, raw_file)
    mappings = read_tag_map(Path(__file__).with_name("tag_map.tsv"), known_features)
    lemma: Lemma | None = None
    with bz2.open(raw_file, "rt", encoding="utf-8", newline="") as file:
        for line_number, raw_line in enumerate(file, start=1):
            if not raw_line.endswith("\n") or "\r" in raw_line:
                raise RawFileError(f"line:{line_number} does not end with LF")
            parsed, lemma = parse_line(
                line_number, raw_line[:-1], lemma, mappings
            )
            yield parsed


def parse_line(
    line_number: int,
    raw_text: str,
    lemma: Lemma | None,
    mappings: dict[str, TagMapping],
) -> tuple[ParsedRecord, Lemma | None]:
    """Parse one lemma or form line and return the lemma for the next line."""
    record = Record(record_ref=f"line:{line_number}", raw_text=raw_text)
    indentation = len(raw_text) - len(raw_text.lstrip())
    if indentation not in (0, 2) or raw_text[:indentation] != " " * indentation:
        raise RawFileError(f"{record.record_ref} has undescribed indentation")

    fields = raw_text[indentation:].split("#", 1)[0].split()
    if len(fields) != 2:
        raise RawFileError(
            f"{record.record_ref} has {len(fields)} fields before the comment; expected 2"
        )
    written, source_tags = fields
    if STRESS_MARK in written:
        raise RawFileError(f"{record.record_ref} has a stress mark in the word")
    if STRESS_MARK in source_tags:
        raise RawFileError(f"{record.record_ref} has a stress mark in the tags")

    try:
        upos, features = grammar(source_tags, mappings)
    except RawFileError as error:
        raise RawFileError(f"{record.record_ref}: {error}") from error

    current_lemma = lemma
    if indentation == 0:
        current_lemma = Lemma(written=written, record_ref=record.record_ref)
    elif current_lemma is None:
        return rejected_record(record, "1", "orphan-form"), None

    assert current_lemma is not None
    form = normalise_form(written)
    claim_kind = "headword" if indentation == 0 else "inflected_form"
    claim = Claim(
        record_ref=record.record_ref,
        item_ref="1",
        claim_kind=claim_kind,
        fragment=written,
        written=written,
        form=form,
        capitalised=written[:1].isupper(),
        lemma=current_lemma.written,
        source_lexeme_ref=current_lemma.record_ref,
        upos=upos,
        features=features,
        source_tags=source_tags,
        syllable_count=syllable_count(form),
        marked_syllables=(),
    )
    return ParsedRecord(record=record, claims=(claim,)), current_lemma


def rejected_record(
    record: Record, item_ref: str, reason: str
) -> ParsedRecord:
    """Keep an unreadable line in the export with its reason."""
    rejected = Rejected(
        record_ref=record.record_ref,
        item_ref=item_ref,
        outcome="rejected",
        reason=reason,
    )
    return ParsedRecord(record=record, rejected=(rejected,))
