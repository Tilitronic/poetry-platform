"""Measure the uk-vesum raw file and print DATA.md.

Usage: python study.py <raw file>

The raw file is a bz2-compressed text stream; it is read line by line and never
held in memory or changed. Every number in the printed description comes from
the files read by this run. Records are split on LF only, as sources/<id>/count.py does.
"""

from __future__ import annotations

import bz2
import hashlib
import re
import runpy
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
# The observed fixed layout of a record: form, one space, tags, optional
# four spaces and a # comment that starts with one space (source.yaml format).
FORM_TAGS_SEPARATOR = " "
TAGS_COMMENT_SEPARATOR = "    "
# Forms use the Cyrillic letters (the U+0400 block) plus apostrophe, hyphen and full stop.
LATIN_LETTER = re.compile(r"[A-Za-z]")
DIGIT = re.compile(r"\d")
OTHER_FORM_CHARACTER = re.compile(r"[^\u0400-\u04FF'.\-]")

# Order of the odd-case table. A line can belong to more than one kind.
# Kinds with a zero count are left out of the table.
ODD_KINDS = [
    ("line_ending_cr", "Line ending with CR (U+000D) instead of LF"),
    ("line_ending_crlf", "Line ending with CRLF"),
    ("line_without_lf", "Line without a final LF"),
    ("carriage_return", "Carriage return character (U+000D) inside a line"),
    ("empty_line", "Empty line"),
    ("whitespace_only_line", "Whitespace-only line"),
    ("leading_spaces", "Leading spaces other than none or two"),
    ("line_changed_by_nfc", "Line changed by NFC"),
    ("separator_form_tags", "Separator between form and tags not one space"),
    ("separator_tags_comment", "Separator between tags and `#` not four spaces"),
    ("comment_without_space", "Comment not starting with one space after `#`"),
    ("trailing_characters", "Characters after the tags without a comment"),
    ("form_curly_quotation", "Form containing U+2019 RIGHT SINGLE QUOTATION MARK"),
    ("form_full_stop", "Form containing a full stop (`.`)"),
    ("form_yery", "Form containing Cyrillic `ы` or `Ы`"),
    ("form_latin", "Form containing a Latin letter"),
    ("form_digit", "Form containing a digit"),
    ("form_other_character", "Form containing a character outside Cyrillic letters, apostrophe, hyphen and full stop"),
    ("comment_second_hash", "Comment containing a second `#`"),
    ("comment_stress_mark", "Comment holding U+0301"),
    ("comment_no_break_space", "Comment containing NO-BREAK SPACE (U+00A0)"),
    ("comment_curly_quotation", "Comment containing U+2019 RIGHT SINGLE QUOTATION MARK"),
    ("comment_dash", "Comment containing an en dash (U+2013) or em dash (U+2014)"),
    ("comment_guillemet", "Comment containing `«` or `»`"),
    ("comment_pipe", "Comment containing `|`"),
    ("comment_greater_than", "Comment containing `>`"),
    ("comment_semicolon", "Comment containing `;`"),
]
ODD_KIND_NAMES = frozenset(name for name, _ in ODD_KINDS)


@dataclass(frozen=True)
class Example:
    line_number: int
    text: str


@dataclass
class Measurement:
    records: int = 0
    empty_lines: int = 0
    whitespace_only_lines: int = 0
    lines_ending_with_lf: int = 0
    lines_ending_with_crlf: int = 0
    lines_ending_with_cr: int = 0
    lines_without_line_ending: int = 0
    carriage_returns: int = 0
    lone_cr_characters: int = 0
    longest_line_length: int = 0
    longest_line: Example | None = None
    total_characters: int = 0
    characters: Counter[str] = field(default_factory=Counter)
    fields_per_line: Counter[int] = field(default_factory=Counter)
    tags: Counter[str] = field(default_factory=Counter)
    lemma_lines: int = 0
    form_lines: int = 0
    forms_per_lemma: Counter[int] = field(default_factory=Counter)
    largest_form_group: int = 0
    largest_form_group_line: Example | None = None
    form_apostrophe_lines: int = 0
    form_hyphen_lines: int = 0
    form_full_stop_lines: int = 0
    form_uppercase_start_lines: int = 0
    form_all_uppercase_lines: int = 0
    form_lowercase_lines: int = 0
    comment_lines: int = 0
    comment_on_lemma_lines: int = 0
    comment_on_form_lines: int = 0
    comment_multiple_hash_lines: int = 0
    comment_colon_lines: int = 0
    comment_semicolon_lines: int = 0
    comment_stress_lines: int = 0
    lines_with_stress_mark: int = 0
    marks_total: int = 0
    marks_in_fields: int = 0
    marks_in_comments: int = 0
    marks_after_vowel: int = 0
    non_vowel_predecessors: Counter[str | None] = field(default_factory=Counter)
    non_vowel_predecessor_examples: dict[str | None, Example] = field(default_factory=dict)
    marks_per_line: Counter[int] = field(default_factory=Counter)
    mark_examples: dict[int, Example] = field(default_factory=dict)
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
    tag_counts = check_against_count(raw_file, measurement)
    check_totals(measurement)
    output = render(measurement, tag_counts, manifest, declaration)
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


def check_against_count(raw_file: Path, measurement: Measurement) -> Counter[str]:
    """Stop unless the record and tag totals match sources/<id>/count.py."""
    counter = runpy.run_path(str(FOLDER / "count.py"))
    record_count, _ = counter["count"](raw_file)
    if measurement.records != record_count:
        raise ValueError(
            f"study.py counted {measurement.records} records; count.py counted {record_count}"
        )
    tag_counts = counter["tags"](raw_file)
    if tag_counts != measurement.tags:
        raise ValueError("the tag counts of study.py differ from count.py tags()")
    return tag_counts


def measure(raw_file: Path) -> Measurement:
    """Count records, fields, characters, tags, structure and odd lines in one pass."""
    result = Measurement()
    have_lemma = False
    forms_under_lemma = 0
    current_lemma: Example | None = None

    def record_odd(kind: str, line_number: int, text: str) -> None:
        if kind not in ODD_KIND_NAMES:
            raise ValueError(f"unknown odd kind {kind!r}")
        result.odd_counts[kind] += 1
        result.odd_examples.setdefault(kind, Example(line_number, text))

    with bz2.open(raw_file, "rt", encoding="utf-8", newline="\n") as file:
        for line_number, raw in enumerate(file, 1):
            result.records += 1
            result.carriage_returns += raw.count("\r")
            line = split_line_ending(raw, result, line_number, record_odd)
            result.lone_cr_characters += line.count("\r")
            if "\r" in line:
                record_odd("carriage_return", line_number, line)

            result.total_characters += len(line)
            result.characters.update(line)
            if len(line) > result.longest_line_length:
                result.longest_line_length = len(line)
                result.longest_line = Example(line_number, line)

            measure_stress_marks(line, line_number, result)

            if not line:
                result.empty_lines += 1
                result.fields_per_line[0] += 1
                record_odd("empty_line", line_number, line)
                continue
            if line.isspace():
                result.whitespace_only_lines += 1
                result.fields_per_line[0] += 1
                record_odd("whitespace_only_line", line_number, line)
                continue

            leading_spaces = len(line) - len(line.lstrip(" "))
            body = line[leading_spaces:]
            if body[:1].isspace() or leading_spaces not in (0, 2):
                record_odd("leading_spaces", line_number, line)

            if leading_spaces == 0:
                if have_lemma and current_lemma is not None:
                    close_form_group(result, forms_under_lemma, current_lemma)
                have_lemma = True
                current_lemma = Example(line_number, line)
                forms_under_lemma = 0
                result.lemma_lines += 1
            else:
                if not have_lemma:
                    raise ValueError(
                        f"line {line_number} is indented before any lemma: {line!r}"
                    )
                forms_under_lemma += 1
                result.form_lines += 1

            measure_record(line, body, leading_spaces, line_number, result, record_odd)

            if unicodedata.normalize("NFC", line) != line:
                record_odd("line_changed_by_nfc", line_number, line)

    if have_lemma and current_lemma is not None:
        close_form_group(result, forms_under_lemma, current_lemma)
    return result


def split_line_ending(raw: str, result: Measurement, line_number: int, record_odd) -> str:
    """Return the line without its ending and count which ending it had."""
    if raw.endswith("\r\n"):
        result.lines_ending_with_crlf += 1
        record_odd("line_ending_crlf", line_number, raw[:-2])
        return raw[:-2]
    if raw.endswith("\n"):
        result.lines_ending_with_lf += 1
        return raw[:-1]
    if raw.endswith("\r"):
        result.lines_ending_with_cr += 1
        record_odd("line_ending_cr", line_number, raw[:-1])
        return raw[:-1]
    result.lines_without_line_ending += 1
    record_odd("line_without_lf", line_number, raw)
    return raw


def close_form_group(result: Measurement, forms: int, lemma: Example) -> None:
    """Count one lemma and the form lines that followed it."""
    result.forms_per_lemma[forms] += 1
    if forms > result.largest_form_group:
        result.largest_form_group = forms
        result.largest_form_group_line = lemma


def measure_stress_marks(line: str, line_number: int, result: Measurement) -> None:
    """Count U+0301 stress marks, their positions and the character before each."""
    positions: list[int] = []
    search_from = 0
    while True:
        position = line.find(STRESS_MARK, search_from)
        if position == -1:
            break
        positions.append(position)
        search_from = position + 1

    mark_count = len(positions)
    result.marks_total += mark_count
    result.marks_per_line[mark_count] += 1
    result.mark_examples.setdefault(mark_count, Example(line_number, line))
    if mark_count:
        result.lines_with_stress_mark += 1

    for position in positions:
        previous = line[position - 1] if position else None
        if previous in VOWEL_LETTERS:
            result.marks_after_vowel += 1
            continue
        result.non_vowel_predecessors[previous] += 1
        result.non_vowel_predecessor_examples.setdefault(
            previous, Example(line_number, line)
        )


def measure_record(
    line: str,
    body: str,
    leading_spaces: int,
    line_number: int,
    result: Measurement,
    record_odd,
) -> None:
    """Measure one non-empty record's fields, tags, form, group and comment."""
    before_comment, hash_mark, after_hash = line.partition("#")
    has_comment = bool(hash_mark)
    fields = before_comment.split()
    result.fields_per_line[len(fields)] += 1
    if len(fields) != 2:
        raise ValueError(f"line {line_number} is not a form and its tags: {line!r}")
    form, tags = fields

    measure_separators(
        body, form, tags, has_comment, line_number, line, record_odd
    )
    result.tags.update(tags.split(":"))
    result.marks_in_fields += before_comment.count(STRESS_MARK)
    result.marks_in_comments += after_hash.count(STRESS_MARK)

    measure_form(form, line_number, line, result, record_odd)
    if has_comment:
        measure_comment(
            after_hash, leading_spaces, line_number, line, result, record_odd
        )


def measure_separators(
    body: str,
    form: str,
    tags: str,
    has_comment: bool,
    line_number: int,
    line: str,
    record_odd,
) -> None:
    """Check the fixed space separators around the form, tags and comment."""
    after_form = body[len(form) :]
    form_tags_gap = after_form[: len(after_form) - len(after_form.lstrip(" "))]
    if form_tags_gap != FORM_TAGS_SEPARATOR:
        record_odd("separator_form_tags", line_number, line)

    after_first_gap = after_form.lstrip(" ")
    rest = after_first_gap[len(tags) :]
    if not has_comment:
        if rest:
            record_odd("trailing_characters", line_number, line)
        return
    tags_comment_gap = rest[: len(rest) - len(rest.lstrip(" "))]
    if tags_comment_gap != TAGS_COMMENT_SEPARATOR:
        record_odd("separator_tags_comment", line_number, line)


def measure_form(form: str, line_number: int, line: str, result: Measurement, record_odd) -> None:
    """Count the characters and case of one form."""
    if "'" in form:
        result.form_apostrophe_lines += 1
    if "-" in form:
        result.form_hyphen_lines += 1
    if "." in form:
        result.form_full_stop_lines += 1
        record_odd("form_full_stop", line_number, line)
    if "\u2019" in form:
        record_odd("form_curly_quotation", line_number, line)
    if "ы" in form or "Ы" in form:
        record_odd("form_yery", line_number, line)
    if LATIN_LETTER.search(form):
        record_odd("form_latin", line_number, line)
    if DIGIT.search(form):
        record_odd("form_digit", line_number, line)
    if OTHER_FORM_CHARACTER.search(form):
        record_odd("form_other_character", line_number, line)
    if form[:1].isupper():
        result.form_uppercase_start_lines += 1
    if form.isupper():
        result.form_all_uppercase_lines += 1
    if form.upper() != form:
        result.form_lowercase_lines += 1


def measure_comment(
    after_hash: str,
    leading_spaces: int,
    line_number: int,
    line: str,
    result: Measurement,
    record_odd,
) -> None:
    """Count what a # comment holds and flag its unusual characters."""
    result.comment_lines += 1
    if leading_spaces == 0:
        result.comment_on_lemma_lines += 1
    else:
        result.comment_on_form_lines += 1

    if after_hash.startswith(" "):
        comment_text = after_hash[1:]
    else:
        comment_text = after_hash
        record_odd("comment_without_space", line_number, line)

    if "#" in comment_text:
        result.comment_multiple_hash_lines += 1
        record_odd("comment_second_hash", line_number, line)
    if STRESS_MARK in comment_text:
        result.comment_stress_lines += 1
        record_odd("comment_stress_mark", line_number, line)
    if ":" in comment_text:
        result.comment_colon_lines += 1
    if ";" in comment_text:
        result.comment_semicolon_lines += 1
        record_odd("comment_semicolon", line_number, line)
    if "\u00a0" in comment_text:
        record_odd("comment_no_break_space", line_number, line)
    if "\u2019" in comment_text:
        record_odd("comment_curly_quotation", line_number, line)
    if "\u2013" in comment_text or "\u2014" in comment_text:
        record_odd("comment_dash", line_number, line)
    if "«" in comment_text or "»" in comment_text:
        record_odd("comment_guillemet", line_number, line)
    if "|" in comment_text:
        record_odd("comment_pipe", line_number, line)
    if ">" in comment_text:
        record_odd("comment_greater_than", line_number, line)


def check_totals(measurement: Measurement) -> None:
    """Stop if the counters do not add up or an odd case has no example."""
    m = measurement
    if m.total_characters != sum(m.characters.values()):
        raise ValueError("character total does not match the character counts")
    if m.records != sum(m.fields_per_line.values()):
        raise ValueError("record total does not match the field counts")
    if m.records != sum(m.marks_per_line.values()):
        raise ValueError("record total does not match the stress-mark counts")
    marks_from_lines = sum(marks * count for marks, count in m.marks_per_line.items())
    if marks_from_lines != m.marks_total:
        raise ValueError("stress-mark total does not match the marks per line")
    if m.characters.get(STRESS_MARK, 0) != m.marks_total:
        raise ValueError("U+0301 character count does not match the stress-mark total")
    marks_from_positions = m.marks_after_vowel + sum(m.non_vowel_predecessors.values())
    if marks_from_positions != m.marks_total:
        raise ValueError("stress-mark total does not match the mark positions")
    if m.marks_in_fields + m.marks_in_comments != m.marks_total:
        raise ValueError("stress-mark total does not match the field and comment marks")
    lines_with_marks = sum(
        count for marks, count in m.marks_per_line.items() if marks > 0
    )
    if m.lines_with_stress_mark != lines_with_marks:
        raise ValueError("lines holding U+0301 do not match the marks per line")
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
    if m.lemma_lines + m.form_lines + m.empty_lines + m.whitespace_only_lines != m.records:
        raise ValueError("lemma, form, empty and whitespace-only lines do not add up")
    if m.lemma_lines != sum(m.forms_per_lemma.values()):
        raise ValueError("form-group counts do not match the lemma lines")
    grouped_forms = sum(forms * lemmas for forms, lemmas in m.forms_per_lemma.items())
    if m.form_lines != grouped_forms:
        raise ValueError("form-group sizes do not match the form lines")
    if m.comment_on_lemma_lines + m.comment_on_form_lines != m.comment_lines:
        raise ValueError("comment lines on lemmas and forms do not add up")
    for kind, count in m.odd_counts.items():
        if count and kind not in m.odd_examples:
            raise ValueError(f"odd case {kind!r} has no example")


def render(
    measurement: Measurement,
    tag_counts: Counter[str],
    manifest: dict[str, str],
    declaration: dict[str, object],
) -> str:
    """The DATA.md text for one measurement and its source metadata."""
    lines = [
        "# uk-vesum",
        "",
        f"Source: {declaration['name']}",
        f"Version: {manifest['version']}",
        f"File: {manifest['file']}",
        f"Bytes: {manifest['bytes']}",
        f"SHA-256: {manifest['sha256']}",
        f"Tools: Python {sys.version.split()[0]}, PyYAML {yaml.__version__}; no random choices",
        (
            "Scope: the measured data description of the raw file (record layout, fields with meaning "
            "and share, tags with count, stress marks, known faults, licence and credit). Parser-slice "
            "requirements (parser, accounting, provenance, round-trip and sampling) are not addressed "
            "or verified by this study check; they belong to the parser slice."
        ),
        "Method: the bz2 file is streamed record by record and no lines are kept; totals are checked against count.py.",
        "",
    ]
    lines += render_records(measurement)
    lines += render_characters_and_fields(measurement, tag_counts)
    lines += render_stress_marks(measurement)
    lines += render_odd_cases(measurement)
    lines += render_licence(declaration)
    return "\n".join(lines) + "\n"


def render_records(measurement: Measurement) -> list[str]:
    m = measurement
    longest = format_example(m.longest_line) if m.longest_line else "—"
    largest = m.largest_form_group
    if largest and m.largest_form_group_line:
        largest_text = f"{largest} ({format_example(m.largest_form_group_line)})"
    else:
        largest_text = str(largest)
    lines = [
        "## Records",
        "",
        (
            "Record layout: one record per line, split on LF only. An unindented line is a lemma "
            "(headword) line; lines with two leading spaces are forms of the nearest lemma line above "
            "them. Each non-empty line has two whitespace-separated fields before an optional `#` "
            "comment: the form, then colon-separated tags. On commented lines four spaces and `# ` "
            "precede free comment text."
        ),
        "",
        f"- Records (lines split on LF): {m.records}",
        f"- Lemma lines (no leading spaces): {m.lemma_lines}",
        f"- Form lines (indented under the lemma before them): {m.form_lines}",
        f"- Lemmas with no form lines: {m.forms_per_lemma.get(0, 0)}",
        f"- Largest number of form lines under one lemma: {largest_text}",
        f"- Empty lines: {m.empty_lines}",
        f"- Whitespace-only lines: {m.whitespace_only_lines}",
        f"- Lines ending with LF: {m.lines_ending_with_lf}",
        f"- Lines ending with CRLF: {m.lines_ending_with_crlf}",
        f"- Lines ending with CR: {m.lines_ending_with_cr}",
        f"- Lines without a line ending: {m.lines_without_line_ending}",
        f"- Carriage return characters (U+000D): {m.carriage_returns}",
        f"- Lone CR characters inside a line: {m.lone_cr_characters}",
        f"- Forms starting with an uppercase letter: {m.form_uppercase_start_lines}",
        f"- All-uppercase forms: {m.form_all_uppercase_lines}",
        f"- Forms with at least one lowercase letter: {m.form_lowercase_lines}",
        f"- Longest line (code points): {m.longest_line_length} ({longest})",
        "- Records excluded: 0; every line is kept as one record",
        "",
        "| Form lines under the lemma | Lemmas |",
        "| ---: | ---: |",
    ]
    for forms, lemmas in sorted(m.forms_per_lemma.items()):
        lines.append(f"| {forms} | {lemmas} |")
    lines.append("")
    return lines


def render_characters_and_fields(
    measurement: Measurement, tag_counts: Counter[str]
) -> list[str]:
    m = measurement
    fields_total = sum(fields * count for fields, count in m.fields_per_line.items())
    comments_with_space = m.comment_lines - m.odd_counts.get("comment_without_space", 0)
    nonempty_lines = m.records - m.empty_lines - m.whitespace_only_lines
    field_rows = [
        ("form", "first field before `#`: the word form as written", nonempty_lines),
        ("tags", "second field before `#`: colon-separated grammatical tags", nonempty_lines),
        ("`#` comment", "free text after `#`: glosses, stress variants and references", m.comment_lines),
        ("leading two spaces", "marks a form line; its lemma is the unindented line above", m.form_lines),
        ("no leading spaces", "marks a lemma (headword) line that form lines may follow", m.lemma_lines),
    ]
    lines = [
        "## Characters and fields",
        "",
        "Record fields and the share of records that have them:",
        "",
        "| Field | Meaning | Records with it | Share of records |",
        "| --- | --- | ---: | ---: |",
    ]
    for field_name, meaning, count in field_rows:
        lines.append(
            f"| {field_name} | {meaning} | {count} | {format_share(count, m.records)} |"
        )
    lines += [
        "",
        f"- Total code points (excluding line endings): {m.total_characters}",
        f"- Distinct characters: {len(m.characters)}",
        f"- Total whitespace-separated fields before the comment: {fields_total}",
        f"- Lines with a `#` comment: {m.comment_lines}",
        f"- Comments on lemma lines: {m.comment_on_lemma_lines}",
        f"- Comments on indented form lines: {m.comment_on_form_lines}",
        f"- Comments starting with one space after `#`: {comments_with_space}",
        f"- Lines with more than one `#`: {m.comment_multiple_hash_lines}",
        f"- Comments holding U+0301: {m.comment_stress_lines}",
        f"- Comments holding `:`: {m.comment_colon_lines}",
        f"- Comments holding `;`: {m.comment_semicolon_lines}",
        f"- Lines whose form contains an apostrophe (U+0027): {m.form_apostrophe_lines}",
        f"- Lines whose form contains a hyphen (U+002D): {m.form_hyphen_lines}",
        f"- Lines whose form contains a full stop (`.`): {m.form_full_stop_lines}",
        "",
        (
            "Tags and comments follow the form on the same line: one space between form "
            "and tags, then the tags, then only on commented lines four spaces and `# `. "
            "The comment text is free text (glosses, stress variants, references)."
        ),
        "",
        "| Fields before the comment per line | Lines |",
        "| ---: | ---: |",
    ]
    for fields, count in sorted(m.fields_per_line.items()):
        lines.append(f"| {fields} | {count} |")
    lines += [
        "",
        (
            f"Tags (one part between colons, {sum(tag_counts.values())} occurrences in "
            f"{len(tag_counts)} distinct tags; the same inventory as count.py `tags()`):"
        ),
        "",
        "| Tag | Count |",
        "| --- | ---: |",
    ]
    for tag, count in sorted(tag_counts.items()):
        lines.append(f"| `{tag}` | {count} |")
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
    not_after_vowel = sum(m.non_vowel_predecessors.values())
    combining_marks = sorted(
        (character, count)
        for character, count in m.characters.items()
        if unicodedata.category(character).startswith("M")
    )
    other_combining_marks = sum(
        1 for character, _ in combining_marks if character != STRESS_MARK
    )
    combining_text = ", ".join(
        f"U+{ord(character):04X} {unicodedata.name(character, 'UNNAMED')} ({count})"
        for character, count in combining_marks
    ) or "none"
    lines = [
        "## Stress marks",
        "",
        (
            "Meaning: README.md names U+0301 COMBINING ACUTE ACCENT as the stress mark and says it is "
            "removed after its position is recorded, never `й` or `ї`. In this file U+0301 occurs only "
            "in `#` comments and never in a form or tag; the marks not after a vowel letter are known "
            "faults of the raw comments (table below)."
        ),
        "",
        f"- Combining marks in the file (Unicode category M*): {combining_text}",
        f"- Distinct combining-mark characters other than U+0301: {other_combining_marks}",
        f"- Lines holding U+0301: {m.lines_with_stress_mark}",
        f"- U+0301 stress marks: {m.marks_total}",
        f"- Marks in the form and tags fields: {m.marks_in_fields}",
        f"- Marks in comments: {m.marks_in_comments}",
        f"- Marks after a vowel letter (аеєиіїоуюя, upper or lower case): {m.marks_after_vowel}",
        f"- Marks not after a vowel letter: {not_after_vowel}",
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
        "| Preceding character of a mark not after a vowel | Code point | Marks | Example |",
        "| --- | --- | ---: | --- |",
    ]
    predecessors = [
        (character, count)
        for character, count in m.non_vowel_predecessors.items()
    ]
    predecessors.sort(
        key=lambda item: (
            -item[1],
            item[0] is None,
            ord(item[0]) if item[0] is not None else 0,
        )
    )
    for character, count in predecessors:
        if character is None:
            label, code_point = "start of line", "—"
        else:
            label = f"`{character}`"
            code_point = f"U+{ord(character):04X} {unicodedata.name(character, 'UNNAMED')}"
        example = format_example(m.non_vowel_predecessor_examples.get(character))
        lines.append(f"| {label} | {code_point} | {count} | {example} |")
    lines.append("")
    return lines


def render_odd_cases(measurement: Measurement) -> list[str]:
    lines = [
        "## Odd cases",
        "",
        (
            "Known faults and unusual layouts of the raw file. A line may belong to more than one "
            "kind. Examples are the first matching line in file order; kinds with no matching line "
            "are omitted."
        ),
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


def format_example(example: Example | None) -> str:
    if example is None:
        return "—"
    return f"line {example.line_number}: `{example.text}`"


def format_share(count: int, total: int) -> str:
    """Share of all records as a percentage, rounded only for display."""
    if total == 0:
        return "—"
    return f"{100 * count / total:.2f}%"


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
