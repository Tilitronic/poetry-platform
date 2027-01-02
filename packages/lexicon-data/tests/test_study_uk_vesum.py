"""Known-answer checks for the measured study of uk-vesum."""

import bz2
import hashlib
import shutil
import subprocess
import sys
from pathlib import Path

import yaml

PACKAGE = Path(__file__).parent.parent
SOURCE = PACKAGE / "sources" / "uk-vesum"


def run_study(folder: Path, lines: list[str], count_source: str | None = None):
    folder.mkdir(parents=True)
    shutil.copy2(SOURCE / "study.py", folder / "study.py")
    shutil.copy2(SOURCE / "source.yaml", folder / "source.yaml")
    if count_source is None:
        shutil.copy2(SOURCE / "count.py", folder / "count.py")
    else:
        (folder / "count.py").write_text(count_source, encoding="utf-8")
    raw = "".join(line + "\n" for line in lines).encode("utf-8")
    path = folder / "raw.txt.bz2"
    path.write_bytes(bz2.compress(raw))
    version = str(
        yaml.safe_load((SOURCE / "source.yaml").read_text(encoding="utf-8"))["version"]
    )
    row = [
        path.name,
        version,
        "https://example.invalid/raw.txt.bz2",
        "2027-01-02",
        str(path.stat().st_size),
        hashlib.sha256(path.read_bytes()).hexdigest(),
    ]
    (folder / "manifest.tsv").write_text(
        "file\tversion\turl\tdate\tbytes\tsha256\n" + "\t".join(row) + "\n",
        encoding="utf-8",
    )
    return subprocess.run(
        [sys.executable, str(folder / "study.py"), str(path)],
        capture_output=True,
        text=True,
        check=False,
        encoding="utf-8",
    )


def known_lines() -> list[str]:
    return [
        "а conj:coord",
        "  а noun:inanim:x",
        "б noun:inanim    # б_gloss",
        "  бі\u0301й verb:imperf    # бі\u0301й; бе\u0301й",
        "в noun:inanim    # a#b",
        "г noun:inanim    # ж\u0301",
        "абз. noun:abbr    # абзац",
    ]


def test_study_matches_independently_counted_fixture_with_odd_cases(tmp_path):
    result = run_study(tmp_path / "source", known_lines())
    assert result.returncode == 0, result.stderr
    printed = result.stdout
    for expected in [
        "- Records (lines split on LF): 7",
        "- Lemma lines (no leading spaces): 5",
        "- Form lines (indented under the lemma before them): 2",
        "- Lemmas with no form lines: 3",
        "- Largest number of form lines under one lemma: 1 (line 1: `а conj:coord`)",
        "- Lines with a `#` comment: 5",
        "- Comments on lemma lines: 4",
        "- Comments on indented form lines: 1",
        "- Lines with more than one `#`: 1",
        "- Comments holding U+0301: 2",
        "- Total whitespace-separated fields before the comment: 14",
        "| form | first field before `#`: the word form as written | 7 | 100.00% |",
        "| tags | second field before `#`: colon-separated grammatical tags | 7 | 100.00% |",
        "| `#` comment | free text after `#`: glosses, stress variants and references | 5 | 71.43% |",
        "| leading two spaces | marks a form line; its lemma is the unindented line above | 2 | 28.57% |",
        "| no leading spaces | marks a lemma (headword) line that form lines may follow | 5 | 71.43% |",
        "Tags (one part between colons, 15 occurrences in 8 distinct tags",
        "| `noun` | 5 |",
        "| `inanim` | 4 |",
        "| `x` | 1 |",
        "| `conj` | 1 |",
        "| `coord` | 1 |",
        "| `verb` | 1 |",
        "| `imperf` | 1 |",
        "| `abbr` | 1 |",
        "- Combining marks in the file (Unicode category M*): U+0301 COMBINING ACUTE ACCENT (4)",
        "- Distinct combining-mark characters other than U+0301: 0",
        "- Lines holding U+0301: 2",
        "- U+0301 stress marks: 4",
        "- Marks in the form and tags fields: 1",
        "- Marks in comments: 3",
        "- Marks after a vowel letter (аеєиіїоуюя, upper or lower case): 3",
        "- Marks not after a vowel letter: 1",
        "| 0 | 5 | line 1: `а conj:coord` |",
        "| 1 | 1 | line 6: `г noun:inanim    # ж\u0301` |",
        "| 3 | 1 | line 4: `  бі\u0301й verb:imperf    # бі\u0301й; бе\u0301й` |",
        "| `ж` | U+0436 CYRILLIC SMALL LETTER ZHE | 1 | line 6:",
        "| Form containing a full stop (`.`) | 1 | line 7: `абз. noun:abbr    # абзац` |",
        "| Comment containing a second `#` | 1 | line 5: `в noun:inanim    # a#b` |",
        "| Comment holding U+0301 | 2 | line 4: `  бі\u0301й verb:imperf    # бі\u0301й; бе\u0301й` |",
        "| Comment containing `;` | 1 | line 4: `  бі\u0301й verb:imperf    # бі\u0301й; бе\u0301й` |",
        (
            "Parser-slice requirements (parser, accounting, provenance, round-trip and "
            "sampling) are not addressed or verified by this study check; they belong to "
            "the parser slice."
        ),
    ]:
        assert expected in printed


def test_study_reports_zero_stress_lines_even_if_none_exist(tmp_path):
    result = run_study(tmp_path / "source", ["а conj:coord"])
    assert result.returncode == 0, result.stderr
    printed = result.stdout
    assert "- Lines holding U+0301: 0" in printed
    assert "- U+0301 stress marks: 0" in printed
    assert "- Combining marks in the file (Unicode category M*): none" in printed
    assert "- Marks not after a vowel letter: 0" in printed
    assert "| 0 | 1 | line 1: `а conj:coord` |" in printed


def test_study_stops_when_count_py_record_total_differs(tmp_path):
    fake_count = (
        "def count(raw_file):\n"
        "    return 2, 2\n"
        "\n"
        "def tags(raw_file):\n"
        "    return {}\n"
    )
    result = run_study(tmp_path / "source", ["а conj:coord"], count_source=fake_count)
    assert result.returncode != 0
    assert "study.py counted 1 records; count.py counted 2" in result.stderr
