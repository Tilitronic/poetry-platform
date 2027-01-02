"""Measure the uk-heteronyms raw file and print DATA.md.

Usage: python study.py <raw file>

The raw file is streamed line by line and never changed. Every number in the
printed description comes from the file read by this run.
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
READINGS_SEPARATOR = ","
# README.md of the source: a Ukrainian syllable is one vowel letter.
VOWEL_LETTERS = frozenset("аеєиіїоуюяАЕЄИІЇОУЮЯ")

# Order of the odd-case table, with what one unit of the count is.
# A line may belong to more than one kind; kinds with no matching line are omitted.
ODD_KINDS = [
    ("reading_without_mark", "A reading without a stress mark", "readings"),
    ("reading_several_marks", "A reading with more than one stress mark", "readings"),
    ("reading_letters_differ", "A reading whose letters differ from the headword", "readings"),
    ("record_many_readings", "A record with more than two readings", "records"),
    ("record_single_mark", "A record with one stress mark in all its readings", "records"),
    ("repeated_reading", "A record with a repeated reading", "records"),
    ("wrong_column_count", "A line without exactly one tab", "lines"),
    ("mark_after_non_vowel_letter", "A stress mark after a non-vowel letter", "marks"),
    ("mark_after_comma", "A stress mark after the comma that separates readings", "marks"),
    ("consecutive_marks", "A stress mark after another stress mark", "marks"),
    ("mark_at_start", "A stress mark at the start of a line", "marks"),
    ("mark_after_other", "A stress mark after a character that is none of the above", "marks"),
    ("nfc_changed", "A line changed by NFC", "lines"),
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
    one_tab_lines: int = 0
    other_tab_lines: int = 0
    uppercase_start_lines: int = 0
    all_uppercase_lines: int = 0
    lowercase_lines: int = 0
    longest_line_length: int = 0
    longest_line: Example | None = None
    total_characters: int = 0
    characters: Counter[str] = field(default_factory=Counter)
    total_readings: int = 0
    readings_per_record: Counter[int] = field(default_factory=Counter)
    readings_examples: dict[int, Example] = field(default_factory=dict)
    marks_per_reading: Counter[int] = field(default_factory=Counter)
    reading_mark_examples: dict[int, Example] = field(default_factory=dict)
    marks_per_record: Counter[int] = field(default_factory=Counter)
    record_mark_examples: dict[int, Example] = field(default_factory=dict)
    marks_after_vowel: int = 0
    non_vowel_predecessors: Counter[str | None] = field(default_factory=Counter)
    predecessor_examples: dict[str | None, Example] = field(default_factory=dict)
    phrase_headword_lines: int = 0
    hyphen_headword_lines: int = 0
    apostrophe_lines: int = 0
    total_whitespace_fields: int = 0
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
    """LF bytes counted independently of the line reader."""
    total = 0
    with path.open("rb") as file:
        while block := file.read(1 << 20):
            total += block.count(b"\n")
    return total


def letters(text: str) -> str:
    """The text without stress marks. NFD first: a letter that NFC joined with
    U+0301, such as `Ќ`, still carries its mark (README.md of this package)."""
    without_marks = "".join(
        character for character in unicodedata.normalize("NFD", text)
        if character != STRESS_MARK
    )
    return unicodedata.normalize("NFC", without_marks)


def measure(raw_file: Path) -> Measurement:
    """Count records, readings, characters, stress marks and odd lines in one pass."""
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
            if line[:1].isupper():
                result.uppercase_start_lines += 1
            if line.isupper():
                result.all_uppercase_lines += 1
            if line.upper() != line:
                result.lowercase_lines += 1
            result.total_whitespace_fields += len(line.split())

            tab_count = line.count("\t")
            if tab_count == 1:
                result.one_tab_lines += 1
            else:
                result.other_tab_lines += 1
                record_odd("wrong_column_count", line_number, line)

            headword, _, readings_text = line.partition("\t")
            readings = readings_text.split(READINGS_SEPARATOR)
            result.total_readings += len(readings)
            result.readings_per_record[len(readings)] += 1
            result.readings_examples.setdefault(len(readings), Example(line_number, line))
            if len(readings) > 2:
                record_odd("record_many_readings", line_number, line)
            if len(set(readings)) != len(readings):
                record_odd("repeated_reading", line_number, line)
            if " " in headword:
                result.phrase_headword_lines += 1
            if "-" in headword:
                result.hyphen_headword_lines += 1
            if "'" in line:
                result.apostrophe_lines += 1

            headword_letters = letters(headword)
            for reading in readings:
                mark_count = reading.count(STRESS_MARK)
                result.marks_per_reading[mark_count] += 1
                result.reading_mark_examples.setdefault(
                    mark_count, Example(line_number, line)
                )
                if mark_count == 0:
                    record_odd("reading_without_mark", line_number, line)
                if mark_count > 1:
                    record_odd("reading_several_marks", line_number, line)
                if letters(reading) != headword_letters:
                    record_odd("reading_letters_differ", line_number, line)

            mark_positions: list[int] = []
            search_from = 0
            while True:
                position = line.find(STRESS_MARK, search_from)
                if position == -1:
                    break
                mark_positions.append(position)
                search_from = position + 1
            record_mark_count = len(mark_positions)
            result.marks_per_record[record_mark_count] += 1
            result.record_mark_examples.setdefault(
                record_mark_count, Example(line_number, line)
            )
            if record_mark_count == 1:
                record_odd("record_single_mark", line_number, line)

            for position in mark_positions:
                if position == 0:
                    result.non_vowel_predecessors[None] += 1
                    result.predecessor_examples.setdefault(
                        None, Example(line_number, line)
                    )
                    record_odd("mark_at_start", line_number, line)
                    continue
                previous = line[position - 1]
                if previous in VOWEL_LETTERS:
                    result.marks_after_vowel += 1
                    continue
                result.non_vowel_predecessors[previous] += 1
                result.predecessor_examples.setdefault(
                    previous, Example(line_number, line)
                )
                if previous == STRESS_MARK:
                    record_odd("consecutive_marks", line_number, line)
                elif previous.isalpha():
                    record_odd("mark_after_non_vowel_letter", line_number, line)
                elif previous == READINGS_SEPARATOR:
                    record_odd("mark_after_comma", line_number, line)
                else:
                    record_odd("mark_after_other", line_number, line)

            if unicodedata.normalize("NFC", line) != line:
                record_odd("nfc_changed", line_number, line)

    result.unique_lines = len(seen_lines)
    return result


def check_totals(measurement: Measurement, lf_bytes: int) -> None:
    """Stop if the counters do not add up or an odd case has no example."""
    m = measurement
    if m.total_characters != sum(m.characters.values()):
        raise ValueError("character total does not match the character counts")
    if m.records != sum(m.readings_per_record.values()):
        raise ValueError("record total does not match the readings-per-record counts")
    if m.records != sum(m.marks_per_record.values()):
        raise ValueError("record total does not match the marks-per-record counts")
    readings_counted = sum(readings * count for readings, count in m.readings_per_record.items())
    if m.total_readings != readings_counted:
        raise ValueError("reading total does not match the readings-per-record counts")
    marks_from_readings = sum(marks * count for marks, count in m.marks_per_reading.items())
    marks_from_records = sum(marks * count for marks, count in m.marks_per_record.items())
    marks_from_positions = m.marks_after_vowel + sum(m.non_vowel_predecessors.values())
    if not (marks_from_readings == marks_from_records == marks_from_positions):
        raise ValueError("stress-mark totals do not match each other")
    if m.characters.get(STRESS_MARK, 0) != marks_from_readings:
        raise ValueError("U+0301 character count does not match the stress-mark total")
    if m.unique_lines + m.duplicate_lines != m.records:
        raise ValueError("unique and duplicate lines do not add up to the records")
    line_endings = (
        m.lines_ending_with_lf
        + m.lines_ending_with_crlf
        + m.lines_ending_with_cr
        + m.lines_without_line_ending
    )
    if line_endings != m.records:
        raise ValueError("line-ending categories do not add up to the records")
    if m.lines_ending_with_cr or m.lone_cr_characters:
        raise ValueError("CR-only line endings or lone CR characters are not supported")
    lf_terminated = m.lines_ending_with_lf + m.lines_ending_with_crlf
    if lf_bytes != lf_terminated:
        raise ValueError("LF byte count does not match the LF-terminated lines")
    if lf_bytes + m.lines_without_line_ending != m.records:
        raise ValueError("LF byte count does not match the records")
    if m.one_tab_lines + m.other_tab_lines != m.records:
        raise ValueError("tab counts do not add up to the records")
    for kind, count in m.odd_counts.items():
        if count and kind not in m.odd_examples:
            raise ValueError(f"odd case {kind!r} has no example")
    for bucket_name, buckets, examples in (
        ("readings per record", m.readings_per_record, m.readings_examples),
        ("marks per reading", m.marks_per_reading, m.reading_mark_examples),
        ("marks per record", m.marks_per_record, m.record_mark_examples),
    ):
        for bucket, count in buckets.items():
            if count and bucket not in examples:
                raise ValueError(f"bucket {bucket} of {bucket_name} has no example")


def render(
    measurement: Measurement, manifest: dict[str, str], declaration: dict[str, object]
) -> str:
    """The DATA.md text for one measurement and its source metadata."""
    lines = [
        "# uk-heteronyms",
        "",
        f"Source: {declaration['name']}",
        f"Version: {manifest['version']}",
        f"File: {manifest['file']}",
        f"Bytes: {manifest['bytes']}",
        f"SHA-256: {manifest['sha256']}",
        f"Tools: Python {sys.version.split()[0]}, PyYAML {yaml.__version__}; no random choices",
        (
            "Scope: the measured description of the raw file (record layout, readings, "
            "characters, stress marks, odd cases, licence and credit). Parser-slice "
            "requirements (parsing, accounting, tag mapping) are not addressed here; they "
            "belong to the parser slice."
        ),
        "Method: the file is streamed line by line and no lines are kept; totals are checked against the LF byte count.",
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
    lines = [
        "## Records",
        "",
        (
            "Record layout: one line is one headword, a tab, then its stressed readings "
            "separated by commas; U+0301 follows the stressed vowel of each reading "
            "(source.yaml line 7)."
        ),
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
        f"- Lines with one tab (two columns): {m.one_tab_lines}",
        f"- Lines with another number of tabs: {m.other_tab_lines}",
        f"- Lines starting with an uppercase letter: {m.uppercase_start_lines}",
        f"- All-uppercase lines: {m.all_uppercase_lines}",
        f"- Lines with at least one lowercase letter: {m.lowercase_lines}",
        f"- Longest line (code points): {m.longest_line_length} ({longest})",
        "- Records excluded: 0; every line is kept as one record",
        "",
        "| Readings per record | Records | Example |",
        "| ---: | ---: | --- |",
    ]
    for readings, count in sorted(m.readings_per_record.items()):
        lines.append(
            f"| {readings} | {count} | {format_example(m.readings_examples.get(readings))} |"
        )
    lines.append("")
    return lines


def render_characters_and_fields(measurement: Measurement) -> list[str]:
    m = measurement
    lines = [
        "## Characters and fields",
        "",
        f"- Total code points (excluding line endings): {m.total_characters}",
        f"- Distinct characters: {len(m.characters)}",
        f"- Whitespace-separated fields (a phrase headword or reading has several): {m.total_whitespace_fields}",
        f"- Lines whose headword has a space (a phrase): {m.phrase_headword_lines}",
        f"- Lines whose headword has a hyphen: {m.hyphen_headword_lines}",
        f"- Lines containing an apostrophe (U+0027): {m.apostrophe_lines}",
        "- Grammatical tags: none; the format is a headword and its readings (source.yaml line 7)",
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
    at_start = m.non_vowel_predecessors.get(None, 0)
    after_mark = m.non_vowel_predecessors.get(STRESS_MARK, 0)
    after_letter = sum(
        count
        for character, count in m.non_vowel_predecessors.items()
        if character is not None and character != STRESS_MARK and character.isalpha()
    )
    after_comma = m.non_vowel_predecessors.get(READINGS_SEPARATOR, 0)
    after_other = sum(m.non_vowel_predecessors.values()) - at_start - after_mark - after_letter - after_comma
    lines = [
        "## Stress marks",
        "",
        (
            "Meaning: U+0301 follows the stressed vowel of each reading. A record with "
            "several readings lists the accepted stress alternatives of one written word; "
            "a reading of several words (a phrase) or of hyphen parts can carry a mark in "
            "each part."
        ),
        "",
        f"- U+0301 stress marks: {marks_total}",
        f"- Readings (comma-separated after the tab): {m.total_readings}",
        f"- Marks after a vowel letter (аеєиіїоуюя, upper or lower case): {m.marks_after_vowel}",
        f"- Marks not after a vowel letter: {at_start + after_mark + after_letter + after_comma + after_other}",
        f"- Marks after a non-vowel letter: {after_letter}",
        f"- Marks after the comma that separates readings: {after_comma}",
        f"- Marks at the start of a line: {at_start}",
        f"- Marks after another stress mark: {after_mark}",
        f"- Marks after a character that is none of the above: {after_other}",
        "",
        "| Stress marks on a reading | Readings | Example |",
        "| ---: | ---: | --- |",
    ]
    for marks, count in sorted(m.marks_per_reading.items()):
        lines.append(
            f"| {marks} | {count} | {format_example(m.reading_mark_examples.get(marks))} |"
        )
    lines += [
        "",
        "| Stress marks on a record | Records | Example |",
        "| ---: | ---: | --- |",
    ]
    for marks, count in sorted(m.marks_per_record.items()):
        lines.append(
            f"| {marks} | {count} | {format_example(m.record_mark_examples.get(marks))} |"
        )
    lines += [
        "",
        (
            "Preceding character of every mark not after a vowel (the known faults of the "
            "raw file):"
        ),
        "",
        "| Preceding character | Code point | Marks |",
        "| --- | --- | ---: |",
    ]
    predecessors = sorted(
        m.non_vowel_predecessors.items(),
        key=lambda item: (-item[1], item[0] is None, ord(item[0]) if item[0] is not None else 0),
    )
    for character, count in predecessors:
        if character is None:
            label, code_point = "start of line", "—"
        elif character == STRESS_MARK:
            label = "another stress mark"
        elif character == READINGS_SEPARATOR:
            label = "comma"
        else:
            label = f"`{character}`"
        code_point = (
            "—" if character is None
            else f"U+{ord(character):04X} {unicodedata.name(character, 'UNNAMED')}"
        )
        lines.append(f"| {label} | {code_point} | {count} |")
    lines.append("")
    return lines


def render_odd_cases(measurement: Measurement) -> list[str]:
    lines = [
        "## Odd cases",
        "",
        (
            "Known faults and unusual layouts of the raw file. A line may belong to more "
            "than one kind. Examples are the first matching line in file order; kinds with "
            "no matching line are omitted."
        ),
        "",
        "| Kind | Counted | Example |",
        "| --- | --- | --- |",
    ]
    for kind, label, unit in ODD_KINDS:
        count = measurement.odd_counts.get(kind, 0)
        if count:
            lines.append(
                f"| {label} | {format_counted(count, unit)} | "
                f"{format_example(measurement.odd_examples.get(kind))} |"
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


def format_counted(count: int, unit: str) -> str:
    if count == 1 and unit.endswith("s"):
        unit = unit[:-1]
    return f"{count} {unit}"


def format_example(example: Example | None) -> str:
    if example is None:
        return "—"
    return f"line {example.line_number}: `{example.text}`"


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
