"""Parse VESUM lemma lines and their indented forms into claims."""

import bz2
import re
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
    gender: str | None


# These rules follow the UD Ukrainian guidelines and the counts in the training part of
# UD Ukrainian IU r2.19; the test part of the treebank was not read.
COMBINED_VALUES = {
    frozenset({"int", "rel"}): "Int,Rel",  # both tags express one interrogative-relative type
    frozenset({"dem", "ind"}): "Dem,Ind",  # both tags express one demonstrative-indefinite type
    frozenset({"m", "f"}): "Fem,Masc",  # masculine and feminine tags retain both genders
    frozenset({"m", "p"}): "Plur",  # a plural tag resolves the singular gender tag
    frozenset({"f", "p"}): "Plur",  # a plural tag resolves the singular gender tag
    frozenset({"m", "f", "p"}): "Plur",  # a plural tag resolves both singular gender tags
    frozenset({"p", "ns"}): "Ptan",  # ns says the noun has no singular
    frozenset({"m", "ns"}): "Ptan",  # ns says the noun has no singular
    frozenset({"f", "ns"}): "Ptan",  # ns says the noun has no singular
    frozenset({"n", "ns"}): "Ptan",  # ns says the noun has no singular
}

PART_OF_SPEECH_RULES = {
    ("noun", "pron"): "PRON",  # a noun marked pron is a pronoun
    ("adj", "pron"): "DET",  # an adjective marked pron is a determiner
    ("numr", "pron"): "DET",  # a pronominal numeral is a determiner
    ("conj", "coord"): "CCONJ",  # a coordinating conjunction is a CCONJ
    ("conj", "subord"): "SCONJ",  # a subordinating conjunction is a SCONJ
}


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
            parsed, lemma = parse_line(line_number, raw_line[:-1], lemma, mappings)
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

    before_comment, _, comment = raw_text[indentation:].partition("#")
    fields = before_comment.split()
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
        upos, features = grammar(source_tags, mappings, COMBINED_VALUES)
        current_lemma = lemma
        if indentation == 0:
            current_lemma = Lemma(written, record.record_ref, lemma_gender(source_tags))
        elif current_lemma is None:
            return skipped_orphan(record), None

        form = normalise_form(written)
        upos, features = apply_tag_rules(
            source_tags, upos, features, form, comment, current_lemma.gender, mappings
        )
    except RawFileError as error:
        raise RawFileError(f"{record.record_ref}: {error}") from error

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
    return (
        ParsedRecord(
            record=record,
            claims=(claim,),
            unmapped_tags=unmapped_tags(source_tags, mappings),
        ),
        current_lemma,
    )


def apply_tag_rules(
    source_tags: str, upos: str | None, features: str | None,
    form: str, comment: str, lemma_gender: str | None,
    mappings: dict[str, TagMapping],
) -> tuple[str | None, str | None]:
    """Apply VESUM rules whose tags refine the first tag's interpretation."""
    tags = source_tags.split(":")
    first_tag = tags[0]
    for tag in tags[1:]:
        rule = PART_OF_SPEECH_RULES.get((first_tag, tag))
        if rule is not None:
            upos = rule
    if "prop" in tags:
        upos = "PROPN"
    for name, value in implied_features(tags, form, comment, lemma_gender, mappings):
        features = add_feature(features, name, value)
    return upos, features


def implied_features(
    tags: list[str], form: str, comment: str, lemma_gender: str | None,
    mappings: dict[str, TagMapping],
) -> Iterator[tuple[str, str]]:
    """Yield the features implied by the first source tag."""
    first_tag = tags[0]
    if first_tag == "adj" and "numr" in tags[1:]:
        yield "NumType", "Ord"
    elif first_tag == "numr":
        yield "NumType", "Card"
    elif first_tag == "verb":
        yield from verb_features(tags)
    elif first_tag == "advp":
        tense = converb_tense(form)
        if tense:
            yield "Tense", tense
    elif first_tag == "noun":
        if "p" in tags and "ns" not in tags and "pron" not in tags and lemma_gender:
            yield "Gender", lemma_gender
    elif first_tag == "prep":
        cases = preposition_cases(comment, mappings)
        if cases:
            yield "Case", cases


def verb_features(tags: list[str]) -> Iterator[tuple[str, str]]:
    """Yield mood and form implied by verb tags."""
    if {"pres", "past", "futr", "impers"} & set(tags):
        yield "Mood", "Ind"
        yield "VerbForm", "Fin"
    if "impr" in tags:
        yield "VerbForm", "Fin"


def converb_tense(form: str) -> str | None:
    """Return the tense implied by a converb ending."""
    if form.endswith(("чи", "чись", "чися")):
        return "Pres"
    if form.endswith(("ши", "шись", "шися")):
        return "Past"
    return None


def preposition_cases(comment: str, mappings: dict[str, TagMapping]) -> str:
    """Return the sorted cases required by a preposition comment."""
    cases = set()
    for code in re.findall(r"rv_([a-z]+)", comment):
        if code == "inf":
            continue
        mapping = mappings.get(f"v_{code}")
        if mapping is None:
            raise RawFileError(f"has unknown preposition case rv_{code}")
        for feature in mapping.features:
            if feature.startswith("Case="):
                cases.add(feature.partition("=")[2])
    return ",".join(sorted(cases))


def add_feature(features: str | None, name: str, value: str) -> str:
    """Add one feature without replacing a value supplied by a source tag."""
    values = set(features.split("|")) if features else set()
    if not any(feature.startswith(f"{name}=") for feature in values):
        values.add(f"{name}={value}")
    return "|".join(sorted(values, key=lambda feature: feature.partition("=")[0]))


def lemma_gender(source_tags: str) -> str | None:
    """Return a singular lemma's one source-stated gender."""
    tags = source_tags.split(":")
    if "p" in tags:
        return None
    genders = {"m": "Masc", "f": "Fem", "n": "Neut"}
    found = [gender for tag, gender in genders.items() if tag in tags]
    return found[0] if len(found) == 1 else None


def unmapped_tags(
    source_tags: str, mappings: dict[str, TagMapping]
) -> tuple[str, ...]:
    """Return unmapped source tags that no VESUM rule uses in this claim."""
    tags = source_tags.split(":")
    used = {
        tag
        for first_tag, later_tag in PART_OF_SPEECH_RULES
        if first_tag == tags[0] and later_tag in tags[1:]
        for tag in (first_tag, later_tag)
    }
    return tuple(
        sorted(
            {
                tag
                for tag in tags
                if not mappings[tag].upos
                and not mappings[tag].features
                and tag not in used
            }
        )
    )


def skipped_orphan(record: Record) -> ParsedRecord:
    """Keep a form that comes before the first lemma line, with its place and reason.

    It is skipped, outside the rejection limit: only a file that starts inside an entry can hold one."""
    orphan = Rejected(record_ref=record.record_ref, item_ref="1", outcome="skipped", reason="orphan-form")
    return ParsedRecord(record=record, rejected=(orphan,))
