"""Checks for the measured study of uk-stress-txt."""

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
SOURCE = PACKAGE / "sources" / "uk-stress-txt"


def study_module():
    spec = importlib.util.spec_from_file_location(
        "study_uk_stress_txt", SOURCE / "study.py"
    )
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


def run_study(folder: Path, raw: bytes) -> subprocess.CompletedProcess[str]:
    folder.mkdir(parents=True)
    shutil.copy2(SOURCE / "study.py", folder / "study.py")
    shutil.copy2(SOURCE / "source.yaml", folder / "source.yaml")
    version = str(
        yaml.safe_load((SOURCE / "source.yaml").read_text(encoding="utf-8"))["version"]
    )
    (folder / "stress.txt").write_bytes(raw)
    row = [
        "stress.txt",
        version,
        "https://example.invalid/stress.txt",
        "2027-01-02",
        str(len(raw)),
        hashlib.sha256(raw).hexdigest(),
    ]
    (folder / "manifest.tsv").write_text(
        "file\tversion\turl\tdate\tbytes\tsha256\n" + "\t".join(row) + "\n",
        encoding="utf-8",
    )
    return subprocess.run(
        [sys.executable, str(folder / "study.py"), str(folder / "stress.txt")],
        capture_output=True,
        text=True,
        check=False,
        encoding="utf-8",
    )


def marked_lines() -> bytes:
    return "".join(
        line + "\n"
        for line in [
            "аб",
            "а\u0301б",
            "а\u0301бі\u0301",
            "а\u0301-бі\u0301",
            "а\u0301 б",
            "бв-гд",
            "ае",
        ]
    ).encode("utf-8")


def test_study_reports_marks_per_field_and_hyphen_part_with_source_rule(tmp_path):
    result = run_study(tmp_path / "source", marked_lines())
    assert result.returncode == 0, result.stderr
    printed = result.stdout
    assert "source.yaml line 7" in printed
    assert "one line is one word form or phrase" in printed
    assert "U+0301 follows the stressed vowel" in printed
    assert "Within one hyphen part, multiple marks are alternatives" in printed
    assert "marks in different hyphen parts combine into one option" in printed
    assert "whitespace-separated fields of a phrase are separate words" in printed
    assert (
        "| Whitespace-separated fields | 4 (line 1: `аб`) | 2 (line 2: `а\u0301б`) | 2 (line 3: `а\u0301бі\u0301`) |"
        in printed
    )
    assert (
        "| Hyphen parts | 5 (line 1: `аб`) | 4 (line 2: `а\u0301б`) | 1 (line 3: `а\u0301бі\u0301`) |"
        in printed
    )


def test_study_cross_tabulates_vowels_by_stress_marks_with_zero_mark_examples(tmp_path):
    result = run_study(tmp_path / "source", marked_lines())
    assert result.returncode == 0, result.stderr
    printed = result.stdout
    assert "each vowel letter is one syllable" in printed
    assert "| 0 | 1 (line 6: `бв-гд`) | 0 | 0 |" in printed
    assert "| 1 | 1 (line 1: `аб`) | 2 | 0 |" in printed
    assert "| 2+ | 1 (line 7: `ае`) | 0 | 2 |" in printed


def test_study_strips_crlf_and_reports_disjoint_line_endings(tmp_path):
    result = run_study(tmp_path / "source", "а\r\nб\r\n".encode())
    assert result.returncode == 0, result.stderr
    printed = result.stdout
    assert "- Lines ending with LF: 0" in printed
    assert "- Lines ending with CRLF: 2" in printed
    assert "- Lines ending with CR: 0" in printed
    assert "- Lines without a line ending: 0" in printed
    assert "- Carriage return characters (U+000D): 2" in printed
    assert "- Lone CR characters inside a line: 0" in printed


def test_study_rejects_cr_only_endings_instead_of_splitting(tmp_path):
    raw = "а\rб\rв\r".encode()
    result = run_study(tmp_path / "source", raw)
    assert result.returncode != 0
    assert "CR" in result.stderr
    path = tmp_path / "cr_only.txt"
    path.write_bytes(raw)
    measurement = study_module().measure(path)
    assert measurement.records == 1
    assert measurement.lines_ending_with_cr == 1
    assert measurement.lone_cr_characters == 2


def test_study_checks_its_totals_independently(tmp_path):
    study = study_module()
    path = tmp_path / "stress.txt"
    path.write_bytes("а\u0301\n".encode("utf-8"))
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

    with pytest.raises(ValueError):
        study.check_totals(measurement, lf_bytes + 1)
