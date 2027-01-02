"""Map a source's grammatical tags to Universal Dependencies values."""

import csv
import hashlib
import json
from collections.abc import Collection
from dataclasses import dataclass
from pathlib import Path

from lexicon_data.contract import RawFileError

UD_UPOS = frozenset(
    {
        "ADJ",
        "ADP",
        "ADV",
        "AUX",
        "CCONJ",
        "DET",
        "INTJ",
        "NOUN",
        "NUM",
        "PART",
        "PRON",
        "PROPN",
        "PUNCT",
        "SCONJ",
        "SYM",
        "VERB",
        "X",
    }
)
TAG_MAP_FIELDS = ["tag", "upos", "features", "guideline"]


@dataclass(frozen=True)
class TagMapping:
    """The UD values declared for one source tag."""

    upos: str | None
    features: tuple[str, ...]


def read_tag_map(
    path: Path, known_features: Collection[str]
) -> dict[str, TagMapping]:
    """Read and validate the source-owned tag map against known UD values."""
    with path.open(encoding="utf-8", newline="") as file:
        reader = csv.DictReader(file, delimiter="\t")
        if reader.fieldnames != TAG_MAP_FIELDS:
            raise RawFileError(
                f"tag map {path} has fields {reader.fieldnames!r}, "
                f"expected {TAG_MAP_FIELDS!r}"
            )

        mappings: dict[str, TagMapping] = {}
        for line_number, row in enumerate(reader, start=2):
            tag = row["tag"]
            if not tag:
                raise RawFileError(f"tag map {path} has an empty tag on line {line_number}")
            if tag in mappings:
                raise RawFileError(f"tag map {path} repeats tag {tag!r}")

            upos = row["upos"] or None
            if upos is not None and upos not in UD_UPOS:
                raise RawFileError(
                    f"unknown Universal Dependencies part of speech {upos!r} "
                    f"for tag {tag!r}"
                )
            features = tuple(value for value in (row["features"] or "").split("|") if value)
            for feature in features:
                if feature not in known_features:
                    raise RawFileError(
                        f"unknown Universal Dependencies value {feature!r} "
                        f"for tag {tag!r}"
                    )
            mappings[tag] = TagMapping(upos=upos, features=features)
    return mappings


def read_pinned_features(source_root: Path, raw_file: Path) -> frozenset[str]:
    """Read the checksummed Ukrainian feature values named by references.tsv."""
    references_path = source_root / "references.tsv"
    if not references_path.is_file():
        raise RawFileError(f"reference table {references_path} is missing")

    with references_path.open(encoding="utf-8", newline="") as file:
        reference = next(
            (row for row in csv.DictReader(file, delimiter="\t") if row["id"] == "ud-tools"),
            None,
        )
    if reference is None:
        raise RawFileError("reference table has no ud-tools entry")

    # The parser interface supplies only the raw path; its fixed layout puts the
    # data root three parents above downloads/<source>/<version>/file.
    data_root = raw_file.parents[3]
    path = data_root / "downloads" / reference["id"] / reference["version"] / reference["file"]
    if not path.is_file():
        raise RawFileError(f"pinned UD feature file {path} is missing")
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    if digest != reference["sha256"]:
        raise RawFileError(f"pinned UD feature file {path} differs from its checksum")
    return read_ud_features(path)


def read_ud_features(path: Path) -> frozenset[str]:
    """Return all Ukrainian Feature=Value strings listed by feats.json."""
    try:
        content = json.loads(path.read_text(encoding="utf-8"))
        language_features = content["features"]["uk"]
        return frozenset(
            f"{name}={value}"
            for name, definition in language_features.items()
            for value in (*definition["uvalues"], *definition["lvalues"])
        )
    except (KeyError, TypeError, json.JSONDecodeError) as error:
        raise RawFileError(f"pinned UD feature file {path} is not valid") from error


def grammar(
    source_tags: str, mappings: dict[str, TagMapping]
) -> tuple[str | None, str | None]:
    """Combine one line's tags into its UPOS and alphabetically ordered features."""
    upos: str | None = None
    seen: dict[str, tuple[str, str]] = {}
    for tag in source_tags.split(":"):
        mapping = mappings.get(tag)
        if mapping is None:
            raise RawFileError(f"unknown source tag {tag!r}")
        if mapping.upos is not None:
            upos = mapping.upos
        for feature in mapping.features:
            name = feature.partition("=")[0]
            previous = seen.get(name)
            if previous is not None:
                previous_feature, previous_tag = previous
                if previous_feature == feature:
                    continue
                raise RawFileError(
                    f"conflicting Universal Dependencies values "
                    f"{previous_feature!r} from tag {previous_tag!r} and "
                    f"{feature!r} from tag {tag!r}"
                )
            seen[name] = (feature, tag)
    return upos, "|".join(seen[name][0] for name in sorted(seen)) or None
