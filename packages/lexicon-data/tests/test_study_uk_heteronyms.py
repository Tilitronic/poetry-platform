"""Known-answer checks for the measured study of uk-heteronyms.

The made-up sample lines are hand-counted: they are the control with a known
answer that goes through the same code as the real raw file.
"""

import copy
import hashlib
import importlib.util
import shutil
import subprocess
import sys
from pathlib import Path

import pytest
import yaml

PACKAGE = Path(__file__).parent.parent
SOURCE = PACKAGE / "sources" / "uk-heteronyms"
MARK = "\u0301"

# Seven records shaped after the real file: a plain heteronym, a phrase, an
# unstressed reading of a proper noun, three readings, a mark on a consonant
# that NFC joins into the letter, a mark after the reading separator and a
# reading with two adjacent marks. Hand-counted: 15 readings, 15 marks, 12
# after a vowel.
SAMPLE_LINES = [
    f"замок\tза{MARK}мок,замо{MARK}к",
    f"до ладу\tдо ладу{MARK},до ла{MARK}ду",
    f"Айгепар\tАйгепар,Айгепа{MARK}р",
    f"діброви\tдібро{MARK}ви,ді{MARK}брови,діброви{MARK}",
    f"Крко\tКрко{MARK},К{MARK}рко",
    f"будови\tбу{MARK}дови,{MARK}будови",
    f"валькові\tвалько{MARK}{MARK}ві,ва{MARK}лькові",
]


def sample() -> bytes:
    return ("\n".join(SAMPLE_LINES) + "\n").encode("utf-8")


def study_module():
    spec = importlib.util.spec_from_file_location(
        "study_uk_heteronyms", SOURCE / "study.py"
    )
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


def run_study(
    folder: Path, raw: bytes, sha256_hex: str | None = None
) -> subprocess.CompletedProcess[str]:
    folder.mkdir(parents=True)
    shutil.copy2(SOURCE / "study.py", folder / "study.py")
    shutil.copy2(SOURCE / "source.yaml", folder / "source.yaml")
    version = str(
        yaml.safe_load((SOURCE / "source.yaml").read_text(encoding="utf-8"))["version"]
    )
    (folder / "heteronyms.tsv").write_bytes(raw)
    row = [
        "heteronyms.tsv",
        version,
        "https://example.invalid/heteronyms.tsv",
        "2027-01-02",
        str(len(raw)),
        sha256_hex or hashlib.sha256(raw).hexdigest(),
    ]
    (folder / "manifest.tsv").write_text(
        "file\tversion\turl\tdate\tbytes\tsha256\n" + "\t".join(row) + "\n",
        encoding="utf-8",
    )
    return subprocess.run(
        [sys.executable, str(folder / "study.py"), str(folder / "heteronyms.tsv")],
        capture_output=True,
        text=True,
        check=False,
        encoding="utf-8",
    )


def test_study_states_the_layout_and_counts_readings_per_record(tmp_path):
    result = run_study(tmp_path / "source", sample())
    assert result.returncode == 0, result.stderr
    printed = result.stdout
    assert (
        "one line is one headword, a tab, then its stressed readings separated by "
        "commas; U+0301 follows the stressed vowel of each reading" in printed
    )
    assert "- Records (lines): 7" in printed
    assert "- Unique lines: 7" in printed
    assert "- Duplicate lines: 0" in printed
    assert "- Lines with one tab (two columns): 7" in printed
    assert "- Lines with another number of tabs: 0" in printed
    assert "- Lines whose headword has a space (a phrase): 1" in printed
    assert "- Lines whose headword has a hyphen: 0" in printed
    assert "- Grammatical tags: none" in printed
    assert f"| 2 | 6 | line 1: `{SAMPLE_LINES[0]}` |" in printed
    assert f"| 3 | 1 | line 4: `{SAMPLE_LINES[3]}` |" in printed


def test_study_counts_marks_per_reading_and_names_each_predecessor(tmp_path):
    result = run_study(tmp_path / "source", sample())
    assert result.returncode == 0, result.stderr
    printed = result.stdout
    assert "- U+0301 stress marks: 15" in printed
    assert "- Readings (comma-separated after the tab): 15" in printed
    assert "- Marks after a vowel letter (аеєиіїоуюя, upper or lower case): 12" in printed
    assert "- Marks not after a vowel letter: 3" in printed
    assert "- Marks after a non-vowel letter: 1" in printed
    assert "- Marks after the comma that separates readings: 1" in printed
    assert "- Marks at the start of a line: 0" in printed
    assert "- Marks after another stress mark: 1" in printed
    assert f"| 0 | 1 | line 3: `{SAMPLE_LINES[2]}` |" in printed
    assert f"| 1 | 13 | line 1: `{SAMPLE_LINES[0]}` |" in printed
    assert f"| 2 | 1 | line 7: `{SAMPLE_LINES[6]}` |" in printed
    assert "| `К` | U+041A CYRILLIC CAPITAL LETTER KA | 1 |" in printed
    assert "| comma | U+002C COMMA | 1 |" in printed
    assert "| another stress mark | U+0301 COMBINING ACUTE ACCENT | 1 |" in printed


def test_study_lists_every_odd_case_with_a_count_and_an_example(tmp_path):
    result = run_study(tmp_path / "source", sample())
    assert result.returncode == 0, result.stderr
    printed = result.stdout
    assert (
        f"| A reading without a stress mark | 1 reading | line 3: `{SAMPLE_LINES[2]}` |"
        in printed
    )
    assert (
        f"| A reading with more than one stress mark | 1 reading | line 7: "
        f"`{SAMPLE_LINES[6]}` |" in printed
    )
    assert (
        f"| A record with more than two readings | 1 record | line 4: "
        f"`{SAMPLE_LINES[3]}` |" in printed
    )
    assert (
        f"| A record with one stress mark in all its readings | 1 record | "
        f"line 3: `{SAMPLE_LINES[2]}` |" in printed
    )
    assert (
        f"| A stress mark after a non-vowel letter | 1 mark | line 5: "
        f"`{SAMPLE_LINES[4]}` |" in printed
    )
    assert (
        f"| A stress mark after the comma that separates readings | 1 mark | "
        f"line 6: `{SAMPLE_LINES[5]}` |" in printed
    )
    assert (
        f"| A stress mark after another stress mark | 1 mark | line 7: "
        f"`{SAMPLE_LINES[6]}` |" in printed
    )
    assert (
        f"| A line changed by NFC | 1 line | line 5: `{SAMPLE_LINES[4]}` |"
        in printed
    )


def test_study_stops_when_the_raw_file_differs_from_its_manifest(tmp_path):
    changed = sample().replace("замок".encode(), "зимок".encode())
    assert len(changed) == len(sample())
    # The manifest still records the unchanged sample, so only the checksum can differ.
    recorded_sha = hashlib.sha256(sample()).hexdigest()
    result = run_study(tmp_path / "source", changed, sha256_hex=recorded_sha)
    assert result.returncode != 0
    assert "SHA-256" in result.stderr


def test_study_checks_its_totals_independently(tmp_path):
    study = study_module()
    path = tmp_path / "heteronyms.tsv"
    path.write_bytes(f"а\ta{MARK},a{MARK}\n".encode())
    measurement = study.measure(path)
    lf_bytes = study.count_lf_bytes(path)
    study.check_totals(measurement, lf_bytes)

    bad_characters = copy.deepcopy(measurement)
    bad_characters.characters[study.STRESS_MARK] += 1
    with pytest.raises(ValueError):
        study.check_totals(bad_characters, lf_bytes)

    bad_endings = copy.deepcopy(measurement)
    bad_endings.lines_ending_with_lf += 1
    with pytest.raises(ValueError):
        study.check_totals(bad_endings, lf_bytes)

    bad_readings = copy.deepcopy(measurement)
    bad_readings.readings_per_record[3] += 1
    with pytest.raises(ValueError):
        study.check_totals(bad_readings, lf_bytes)

    with pytest.raises(ValueError):
        study.check_totals(measurement, lf_bytes + 1)
