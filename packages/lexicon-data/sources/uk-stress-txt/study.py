"""Measure the uk-stress-txt raw file and print DATA.md.

Usage: python study.py <raw file>

The raw file is read line by line and never changed. Every number in the
printed description comes from the files read by this run.
"""

from __future__ import annotations

import hashlib
import sys
import unicodedata
from collections import Counter
from dataclasses import dataclass, field
from pathlib import Path

import yaml

FOLDER = Path(__file__).resolve().parent
STRESS_MARK = "\u0301"
# README.md: a Ukrainian syllable is one vowel letter.
VOWEL_LETTERS = frozenset("аеєиіїоуюяАЕЄИІЇОУЮЯ")

# Order of the odd-case table. A line can belong to more than one kind.
ODD_KINDS = [
    ("no_stress_mark", "No stress mark"),
    ("no_stress_mark_several_fields", "No stress mark and several fields"),
    ("several_fields", "Several whitespace-separated fields"),
    ("stress_mark_after_non_vowel_letter", "Stress mark after a non-vowel letter"),
    ("stress_mark_at_start", "Stress mark at start of line"),
    ("consecutive_stress_marks", "Two consecutive stress marks"),
    ("stress_mark_after_other", "Stress mark after another character"),
    ("line_changed_by_nfc", "Line changed by NFC"),
    ("asterisk", "Asterisk (`*`)"),
    ("caret", "Caret (`^`)"),
    ("number_sign", "Number sign (`#`)"),
    ("latin_new_suffix", "Latin suffix `new`"),
    ("latin_c", "Latin letter `c`"),
    ("latin_other", "Other Latin letters"),
    ("digit_6", "Digit `6`"),
    ("parenthesis", "Parenthesis"),
    ("comma", "Comma"),
]


@dataclass(frozen=True)
class Example:
    line_number: int
    text: str


@dataclass
class Measurement:
    records: int = 0
    unique_lines: int = 0
    duplicate_lines: int = 0
    empty_lines: int = 0
    whitespace_only_lines: int = 0
    edge_whitespace_lines: int = 0
    lines_ending_with_lf: int = 0
    lines_ending_with_crlf: int = 0
    lines_ending_with_cr: int = 0
    lines_without_line_ending: int = 0
    carriage_returns: int = 0
    lone_cr_characters: int = 0
    uppercase_start_lines: int = 0
    all_uppercase_lines: int = 0
    lowercase_lines: int = 0
    longest_line_length: int = 0
    longest_line: Example | None = None
    total_characters: int = 0
    characters: Counter[str] = field(default_factory=Counter)
    fields_per_line: Counter[int] = field(default_factory=Counter)
    field_mark_counts: Counter[str] = field(default_factory=Counter)
    field_mark_examples: dict[str, Example] = field(default_factory=dict)
    hyphen_part_mark_counts: Counter[str] = field(default_factory=Counter)
    hyphen_part_mark_examples: dict[str, Example] = field(default_factory=dict)
    vowel_mark_counts: Counter[tuple[str, str]] = field(default_factory=Counter)
    vowel_mark_examples: dict[tuple[str, str], Example] = field(default_factory=dict)
    apostrophe_lines: int = 0
    hyphen_lines: int = 0
    marks_per_line: Counter[int] = field(default_factory=Counter)
    mark_examples: dict[int, Example] = field(default_factory=dict)
    marks_after_vowel: int = 0
    non_vowel_predecessors: Counter[str | None] = field(default_factory=Counter)
    odd_counts: Counter[str] = field(default_factory=Counter)
    odd_examples: dict[str, Example] = field(default_factory=dict)


def main(argv: list[str]) -> int:
    """Read the raw file and print its measured description as Markdown."""
    if len(argv) != 2:
        sys.stderr.write("usage: study.py <raw file>\n")
        return 2
    raw_file = Path(argv[1])
    manifest, declaration = read_metadata(FOLDER)
    verify_raw_file(raw_file, manifest)
    measurement = measure(raw_file)
    check_totals(measurement, count_lf_bytes(raw_file))
    output = render(measurement, manifest, declaration)
    sys.stdout.reconfigure(encoding="utf-8", newline="\n")
    sys.stdout.write(output)
    return 0


def read_metadata(folder: Path) -> tuple[dict[str, str], dict[str, object]]:
    """The manifest row and the source declaration kept next to study.py."""
    manifest_lines = (folder / "manifest.tsv").read_text(encoding="utf-8").splitlines()
    if len(manifest_lines) < 2:
        raise ValueError("manifest.tsv has no data row")
    manifest = dict(zip(manifest_lines[0].split("\t"), manifest_lines[-1].split("\t")))
    declaration = yaml.safe_load((folder / "source.yaml").read_text(encoding="utf-8"))
    if not isinstance(declaration, dict):
        raise TypeError("source.yaml did not hold a mapping")
    if str(declaration.get("version")) != manifest.get("version"):
        raise ValueError("source.yaml and manifest.tsv disagree on the version")
    return manifest, declaration


def verify_raw_file(raw_file: Path, manifest: dict[str, str]) -> None:
    """Stop if the raw file differs from the manifest row."""
    size = raw_file.stat().st_size
    if size != int(manifest["bytes"]):
        raise ValueError(
            f"{raw_file.name} has {size} bytes; manifest.tsv has {manifest['bytes']}"
        )
    digest = sha256_file(raw_file)
    if digest != manifest["sha256"]:
        raise ValueError(
            f"{raw_file.name} has SHA-256 {digest}; manifest.tsv has {manifest['sha256']}"
        )


def sha256_file(path: Path) -> str:
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


def count_lf_bytes(path: Path) -> int:
    """LF bytes counted independently, as sources/<id>/count.py counts records."""
    total = 0
    with path.open("rb") as file:
        while block := file.read(1 << 20):
            total += block.count(b"\n")
    return total


def count_bucket(count: int) -> str:
    """The 0, 1 or 2+ bucket used by the structure tables."""
    if count == 0:
        return "0"
    if count == 1:
        return "1"
    return "2+"


def measure(raw_file: Path) -> Measurement:
    """Count records, fields, characters, stress marks and odd lines in one pass."""
    result = Measurement()
    seen_lines: set[str] = set()
    odd_counts = result.odd_counts
    odd_examples = result.odd_examples

    def record_odd(kind: str, line_number: int, text: str) -> None:
        odd_counts[kind] += 1
        if kind not in odd_examples:
            odd_examples[kind] = Example(line_number, text)

    with raw_file.open("r", encoding="utf-8", newline="\n") as file:
        for line_number, raw in enumerate(file, 1):
            result.records += 1
            result.carriage_returns += raw.count("\r")
            if raw.endswith("\r\n"):
                line = raw[:-2]
                result.lines_ending_with_crlf += 1
            elif raw.endswith("\n"):
                line = raw[:-1]
                result.lines_ending_with_lf += 1
            elif raw.endswith("\r"):
                line = raw[:-1]
                result.lines_ending_with_cr += 1
            else:
                line = raw
                result.lines_without_line_ending += 1
            result.lone_cr_characters += line.count("\r")

            if line in seen_lines:
                result.duplicate_lines += 1
            else:
                seen_lines.add(line)

            result.total_characters += len(line)
            result.characters.update(line)
            if len(line) > result.longest_line_length:
                result.longest_line_length = len(line)
                result.longest_line = Example(line_number, line)

            stripped = line.strip()
            if not line:
                result.empty_lines += 1
            elif not stripped:
                result.whitespace_only_lines += 1
            if line != stripped:
                result.edge_whitespace_lines += 1

            fields = line.split()
            result.fields_per_line[len(fields)] += 1
            for word_field in fields:
                field_bucket = count_bucket(word_field.count(STRESS_MARK))
                result.field_mark_counts[field_bucket] += 1
                result.field_mark_examples.setdefault(
                    field_bucket, Example(line_number, word_field)
                )
                for part in word_field.split("-"):
                    part_bucket = count_bucket(part.count(STRESS_MARK))
                    result.hyphen_part_mark_counts[part_bucket] += 1
                    result.hyphen_part_mark_examples.setdefault(
                        part_bucket, Example(line_number, part)
                    )
            if "'" in line:
                result.apostrophe_lines += 1
            if "-" in line:
                result.hyphen_lines += 1
            if line[:1].isupper():
                result.uppercase_start_lines += 1
            if line.isupper():
                result.all_uppercase_lines += 1
            if line.upper() != line:
                result.lowercase_lines += 1

            mark_positions: list[int] = []
            search_from = 0
            while True:
                position = line.find(STRESS_MARK, search_from)
                if position == -1:
                    break
                mark_positions.append(position)
                search_from = position + 1

            mark_count = len(mark_positions)
            result.marks_per_line[mark_count] += 1
            result.mark_examples.setdefault(mark_count, Example(line_number, line))

            vowel_count = sum(1 for character in line if character in VOWEL_LETTERS)
            vowel_bucket = count_bucket(vowel_count)
            mark_bucket = count_bucket(mark_count)
            result.vowel_mark_counts[(vowel_bucket, mark_bucket)] += 1
            result.vowel_mark_examples.setdefault(
                (vowel_bucket, mark_bucket), Example(line_number, line)
            )

            if mark_count == 0:
                record_odd("no_stress_mark", line_number, line)
                if len(fields) > 1:
                    record_odd("no_stress_mark_several_fields", line_number, line)
            if len(fields) > 1:
                record_odd("several_fields", line_number, line)

            mark_at_start = False
            mark_after_non_vowel_letter = False
            consecutive_marks = False
            mark_after_other = False
            for position in mark_positions:
                if position == 0:
                    result.non_vowel_predecessors[None] += 1
                    mark_at_start = True
                    continue
                previous = line[position - 1]
                if previous in VOWEL_LETTERS:
                    result.marks_after_vowel += 1
                elif previous == STRESS_MARK:
                    result.non_vowel_predecessors[previous] += 1
                    consecutive_marks = True
                elif previous.isalpha():
                    result.non_vowel_predecessors[previous] += 1
                    mark_after_non_vowel_letter = True
                else:
                    result.non_vowel_predecessors[previous] += 1
                    mark_after_other = True

            if mark_at_start:
                record_odd("stress_mark_at_start", line_number, line)
            if mark_after_non_vowel_letter:
                record_odd("stress_mark_after_non_vowel_letter", line_number, line)
            if consecutive_marks:
                record_odd("consecutive_stress_marks", line_number, line)
            if mark_after_other:
                record_odd("stress_mark_after_other", line_number, line)

            if unicodedata.normalize("NFC", line) != line:
                record_odd("line_changed_by_nfc", line_number, line)

            if "*" in line:
                record_odd("asterisk", line_number, line)
            if "^" in line:
                record_odd("caret", line_number, line)
            if "#" in line:
                record_odd("number_sign", line_number, line)
            if "6" in line:
                record_odd("digit_6", line_number, line)
            if "(" in line or ")" in line:
                record_odd("parenthesis", line_number, line)
            if "," in line:
                record_odd("comma", line_number, line)
            if line.endswith("new"):
                record_odd("latin_new_suffix", line_number, line)
            elif "c" in line:
                record_odd("latin_c", line_number, line)
            elif any("a" <= char <= "z" or "A" <= char <= "Z" for char in line):
                record_odd("latin_other", line_number, line)

    result.unique_lines = len(seen_lines)
    return result


def check_totals(measurement: Measurement, lf_bytes: int) -> None:
    """Stop if the counters do not add up or an odd case has no example."""
    if measurement.total_characters != sum(measurement.characters.values()):
        raise ValueError("character total does not match the character counts")
    if measurement.records != sum(measurement.fields_per_line.values()):
        raise ValueError("record total does not match the field counts")
    if measurement.records != sum(measurement.marks_per_line.values()):
        raise ValueError("record total does not match the stress-mark counts")
    marks_from_lines = sum(
        marks * count for marks, count in measurement.marks_per_line.items()
    )
    marks_from_positions = measurement.marks_after_vowel + sum(
        measurement.non_vowel_predecessors.values()
    )
    if marks_from_lines != marks_from_positions:
        raise ValueError("stress-mark total does not match the mark positions")
    if measurement.characters.get(STRESS_MARK, 0) != marks_from_lines:
        raise ValueError("U+0301 character count does not match the stress-mark total")
    if measurement.unique_lines + measurement.duplicate_lines != measurement.records:
        raise ValueError("unique and duplicate lines do not add up to the records")
    line_endings = (
        measurement.lines_ending_with_lf
        + measurement.lines_ending_with_crlf
        + measurement.lines_ending_with_cr
        + measurement.lines_without_line_ending
    )
    if line_endings != measurement.records:
        raise ValueError("line-ending categories do not add up to the records")
    if measurement.lines_ending_with_cr or measurement.lone_cr_characters:
        raise ValueError("CR-only line endings or lone CR characters are not supported")
    lf_terminated = (
        measurement.lines_ending_with_lf + measurement.lines_ending_with_crlf
    )
    if lf_bytes != lf_terminated:
        raise ValueError("LF byte count does not match the LF-terminated lines")
    if lf_bytes + measurement.lines_without_line_ending != measurement.records:
        raise ValueError("LF byte count does not match the records")
    for kind, count in measurement.odd_counts.items():
        if count and kind not in measurement.odd_examples:
            raise ValueError(f"odd case {kind!r} has no example")


def render(
    measurement: Measurement, manifest: dict[str, str], declaration: dict[str, object]
) -> str:
    """The DATA.md text for one measurement and its source metadata."""
    lines = [
        "# uk-stress-txt",
        "",
        f"Source: {declaration['name']}",
        f"Version: {manifest['version']}",
        f"File: {manifest['file']}",
        f"Bytes: {manifest['bytes']}",
        f"SHA-256: {manifest['sha256']}",
        f"Tools: Python {sys.version.split()[0]}, PyYAML {yaml.__version__}; no random choices",
        "",
    ]
    lines += render_records(measurement)
    lines += render_characters_and_fields(measurement)
    lines += render_stress_marks(measurement)
    lines += render_odd_cases(measurement)
    lines += render_licence(declaration)
    return "\n".join(lines) + "\n"


def render_records(measurement: Measurement) -> list[str]:
    m = measurement
    longest = format_example(m.longest_line) if m.longest_line else "—"
    return [
        "## Records",
        "",
        f"- Records (lines): {m.records}",
        f"- Unique lines: {m.unique_lines}",
        f"- Duplicate lines: {m.duplicate_lines}",
        f"- Empty lines: {m.empty_lines}",
        f"- Whitespace-only lines: {m.whitespace_only_lines}",
        f"- Lines with leading or trailing whitespace: {m.edge_whitespace_lines}",
        f"- Lines ending with LF: {m.lines_ending_with_lf}",
        f"- Lines ending with CRLF: {m.lines_ending_with_crlf}",
        f"- Lines ending with CR: {m.lines_ending_with_cr}",
        f"- Lines without a line ending: {m.lines_without_line_ending}",
        f"- Carriage return characters (U+000D): {m.carriage_returns}",
        f"- Lone CR characters inside a line: {m.lone_cr_characters}",
        f"- Lines starting with an uppercase letter: {m.uppercase_start_lines}",
        f"- All-uppercase lines: {m.all_uppercase_lines}",
        f"- Lines with at least one lowercase letter: {m.lowercase_lines}",
        f"- Longest line (code points): {m.longest_line_length} ({longest})",
        "- Records excluded: 0; every line is kept as one record",
        "",
    ]


def render_characters_and_fields(measurement: Measurement) -> list[str]:
    m = measurement
    fields_total = sum(fields * count for fields, count in m.fields_per_line.items())
    multi_field_lines = sum(
        count for fields, count in m.fields_per_line.items() if fields > 1
    )
    markup_characters = m.characters.get("<", 0) + m.characters.get(">", 0)
    lines = [
        "## Characters and fields",
        "",
        f"- Total code points (excluding line endings): {m.total_characters}",
        f"- Distinct characters: {len(m.characters)}",
        f"- Total whitespace-separated fields: {fields_total}",
        f"- Lines with more than one field: {multi_field_lines}",
        f"- Lines containing an apostrophe (U+0027): {m.apostrophe_lines}",
        f"- Lines containing a hyphen (U+002D): {m.hyphen_lines}",
        f"- Markup tag characters (`<` and `>`): {markup_characters}",
        "",
        "| Fields per line | Lines |",
        "| ---: | ---: |",
    ]
    for fields, count in sorted(m.fields_per_line.items()):
        lines.append(f"| {fields} | {count} |")
    lines += [
        "",
        "| Code point | Category | Name | Count |",
        "| --- | --- | --- | ---: |",
    ]
    for character, count in sorted(m.characters.items()):
        name = unicodedata.name(character, "UNNAMED")
        lines.append(
            f"| U+{ord(character):04X} | {unicodedata.category(character)} | {name} | {count} |"
        )
    lines.append("")
    return lines


def render_stress_marks(measurement: Measurement) -> list[str]:
    m = measurement
    marks_total = m.marks_after_vowel + sum(m.non_vowel_predecessors.values())
    not_after_vowel = sum(m.non_vowel_predecessors.values())
    at_start = m.non_vowel_predecessors.get(None, 0)
    after_letter = sum(
        count
        for character, count in m.non_vowel_predecessors.items()
        if character is not None and character != STRESS_MARK and character.isalpha()
    )
    after_mark = m.non_vowel_predecessors.get(STRESS_MARK, 0)
    lines = [
        "## Stress marks",
        "",
        (
            "Layout and rule (source.yaml line 7; several marks from source.yaml lines 16-19, "
            "quoting the publisher's README at this version): one line is one word form or "
            "phrase, and U+0301 follows the stressed vowel. Within one hyphen part, multiple "
            "marks are alternatives; marks in different hyphen parts combine into one option. "
            "The whitespace-separated fields of a phrase are separate words."
        ),
        "",
        f"- U+0301 stress marks: {marks_total}",
        f"- Marks after a vowel letter (аеєиіїоуюя, upper or lower case): {m.marks_after_vowel}",
        f"- Marks not after a vowel letter: {not_after_vowel}",
        f"- Marks at start of line: {at_start}",
        f"- Marks after a non-vowel letter: {after_letter}",
        f"- Marks after another stress mark: {after_mark}",
        "",
        "| Stress marks on a line | Lines | Example |",
        "| ---: | ---: | --- |",
    ]
    for marks, count in sorted(m.marks_per_line.items()):
        lines.append(
            f"| {marks} | {count} | {format_example(m.mark_examples.get(marks))} |"
        )
    lines += [
        "",
        "| Unit | 0 marks | 1 mark | 2+ marks |",
        "| --- | ---: | ---: | ---: |",
    ]
    for label, counts, examples in (
        (
            "Whitespace-separated fields",
            m.field_mark_counts,
            m.field_mark_examples,
        ),
        (
            "Hyphen parts",
            m.hyphen_part_mark_counts,
            m.hyphen_part_mark_examples,
        ),
    ):
        cells = [
            format_count_example(counts.get(bucket, 0), examples.get(bucket))
            for bucket in ("0", "1", "2+")
        ]
        lines.append(f"| {label} | " + " | ".join(cells) + " |")
    lines += [
        "",
        (
            "Vowel letters per line (README.md: each vowel letter is one syllable), "
            "cross-tabulated with stress marks per line:"
        ),
        "",
        "| Vowel letters | 0 marks | 1 mark | 2+ marks |",
        "| --- | ---: | ---: | ---: |",
    ]
    for vowel_bucket in ("0", "1", "2+"):
        cells = []
        for mark_bucket in ("0", "1", "2+"):
            count = m.vowel_mark_counts.get((vowel_bucket, mark_bucket), 0)
            if mark_bucket == "0" and count:
                example = m.vowel_mark_examples.get((vowel_bucket, mark_bucket))
                cells.append(f"{count} ({format_example(example)})")
            else:
                cells.append(str(count))
        lines.append(f"| {vowel_bucket} | " + " | ".join(cells) + " |")
    lines += [
        "",
        "| Preceding character of a mark not after a vowel | Code point | Marks |",
        "| --- | --- | ---: |",
    ]
    if at_start:
        lines.append(f"| start of line | — | {at_start} |")
    others = [
        (character, count)
        for character, count in m.non_vowel_predecessors.items()
        if character is not None
    ]
    others.sort(key=lambda item: (-item[1], ord(item[0])))
    for character, count in others:
        if character == STRESS_MARK:
            label = "another stress mark"
        else:
            label = f"`{character}`"
        lines.append(
            f"| {label} | U+{ord(character):04X} {unicodedata.name(character, 'UNNAMED')} | {count} |"
        )
    lines.append("")
    return lines


def render_odd_cases(measurement: Measurement) -> list[str]:
    lines = [
        "## Odd cases",
        "",
        "A line may belong to more than one kind. Examples are the first matching line in file order.",
        "",
        "| Kind | Lines | Example |",
        "| --- | ---: | --- |",
    ]
    for kind, label in ODD_KINDS:
        count = measurement.odd_counts.get(kind, 0)
        if count:
            lines.append(
                f"| {label} | {count} | {format_example(measurement.odd_examples.get(kind))} |"
            )
    lines.append("")
    return lines


def render_licence(declaration: dict[str, object]) -> list[str]:
    release_allowed = "yes" if declaration.get("release_allowed") else "no"
    return [
        "## Licence",
        "",
        f"- Licence: `{declaration['licence']}`",
        f"- Licence words: {declaration['licence_words']}",
        f"- Release allowed: {release_allowed}",
        f"- Credit: {declaration['credit']}",
        "",
    ]


def format_count_example(count: int, example: Example | None) -> str:
    if not count:
        return "0"
    return f"{count} ({format_example(example)})"


def format_example(example: Example | None) -> str:
    if example is None:
        return "—"
    return f"line {example.line_number}: `{example.text}`"


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
