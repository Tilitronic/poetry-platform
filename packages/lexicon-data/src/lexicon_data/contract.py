"""The shapes every record takes between a source file and the export (version 1).

A *record* is one line or entry of a raw file. An *item* is one thing in it that can become a claim: a form, a
sound or a headword. A *claim* is what one source says about one written form. Nothing is ever guessed: a value
the source does not state stays empty. See openspec/changes/lexicon-master-db/specs/source-claims/spec.md.
"""

from collections.abc import Iterator
from pathlib import Path
from typing import Literal, Protocol

from pydantic import BaseModel, ConfigDict, Field

CONTRACT_VERSION = "1"  # frozen: a field is added or removed only with a default value


class Contract(BaseModel):
    model_config = ConfigDict(strict=True, frozen=True, extra="forbid")


class Record(Contract):
    record_ref: str = Field(min_length=1)  # its place in the raw file, such as "line:17"
    raw_text: str  # without the line ending


class StressOption(Contract):
    """One accepted way to say the word. Syllables are counted from 0 from the start of the written form."""

    option_number: int = Field(ge=1)
    rank: Literal["recommended", "permitted"] | None = None  # only when the source says so
    primary_syllables: tuple[int, ...] = Field(min_length=1)
    secondary_syllables: tuple[int, ...] = ()


ClaimKind = Literal["headword", "inflected_form", "form_of", "phrase", "variant_list"]


class Claim(Contract):
    record_ref: str
    item_ref: str  # tells the items of one record apart
    claim_kind: ClaimKind
    fragment: str  # the part of the raw text this claim comes from
    written: str | None  # as the source writes it, without stress marks; empty for a printed ending only
    form: str | None  # normalised: see README.md
    capitalised: bool
    lemma: str | None = None
    source_lexeme_ref: str | None = None
    source_homonym: str | None = None
    gloss: str | None = None
    upos: str | None = None  # Universal Dependencies part of speech
    features: str | None = None  # Universal Dependencies string form, "Case=Gen|Number=Sing"
    source_tags: str | None = None  # the source's own tags, unchanged
    syllable_count: int | None = Field(default=None, ge=0)
    marked_syllables: tuple[int, ...] = ()  # what the source shows
    stress_options: tuple[StressOption, ...] = ()  # what it means; empty when the source does not say
    usage_label: str | None = None
    ipa: str | None = None
    reading_method: Literal["digital", "image"] = "digital"
    confirmed_by: str | None = None
    page: int | None = None
    box: str | None = None
    derivation_rule: str | None = None  # names the rule by which a value above was derived


class Rejected(Contract):
    """An item that became no claim. It keeps its place and the reason."""

    record_ref: str
    item_ref: str
    outcome: Literal["rejected", "skipped"]  # rejected: we cannot read it; skipped: we do not want it
    reason: str = Field(min_length=1)  # a short fixed name, such as "stress-after-consonant"


class ParsedRecord(Contract):
    record: Record
    claims: tuple[Claim, ...] = ()
    rejected: tuple[Rejected, ...] = ()
    unmapped_tags: tuple[str, ...] = ()


class Parser(Protocol):
    """What sources/<id>/parse.py gives: a function `parse` that reads one raw file record by record."""

    def __call__(self, raw_file: Path) -> Iterator[ParsedRecord]: ...


class SourceDeclaration(Contract):
    """sources/<id>/source.yaml, written before the source is downloaded."""

    id: str
    name: str
    language: Literal["uk", "pl", "en"]
    version: str
    url: str
    file: str
    format: str
    licence: str  # SPDX identifier, or "none-stated"
    licence_words: str
    credit: str
    family: str  # sources copied from one work share a family and count as one witness
    role: Literal["source", "test"] = "source"  # test data never enters a build
    release_allowed: bool
    rejection_limit: float = Field(ge=0, le=1)  # the largest share of all items one reason may reject


class RawFileError(Exception):
    """A raw file is missing, changed or not recorded in the manifest."""


class AccountingError(Exception):
    """Items were lost, counted twice, or rejected above the limit."""


class HeldOutDataError(Exception):
    """A build named a source that is kept for testing."""


class LimitError(Exception):
    """A run would pass its memory or disk limit."""
