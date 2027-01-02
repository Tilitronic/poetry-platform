"""What judges a study task. A task cannot judge itself, so this file is protected.

  study <source>  DATA.md is exactly what study.py prints from the raw file, and it has its sections
  red <target>    the drafted tests run, all of them fail, and every sample line is in the raw file
  done            the checks of every study finished so far (the series check)
"""

import hashlib
import subprocess
import sys
import tempfile
from pathlib import Path
from xml.etree import ElementTree

from lexicon_data.paths import data_dir

PACKAGE = Path(__file__).parent.parent
SECTIONS = ["## Records", "## Characters and fields", "## Stress marks", "## Odd cases", "## Licence"]
PYTEST = [sys.executable, "-m", "pytest", "-q", "-p", "no:cacheprovider"]
# The test files each drafting task writes. ponytail: V1 only; each later pipeline adds its targets.
TESTS = {
    "uk-stress-txt": ["v1_1_skeleton", "v1_2_spelling", "v1_3_two_stresses", "v1_4_phrases", "v1_5_accounting",
                      "v1_7_rebuild"],
    "lex-stress-list": ["v1_6_repeatable", "v1_8_score", "v1_9_provenance"],
}


def fail(message: str):
    sys.exit(f"check_study: {message}")


def raw_file(source_id: str) -> tuple[Path, str]:
    """The recorded raw file and its checksum, after the checksum is confirmed."""
    manifest = (PACKAGE / "sources" / source_id / "manifest.tsv").read_text(encoding="utf-8").splitlines()
    record = dict(zip(manifest[0].split("\t"), manifest[-1].split("\t")))
    path = data_dir() / "downloads" / source_id / record["version"] / record["file"]
    with open(path, "rb") as file:
        digest = hashlib.file_digest(file, "sha256").hexdigest()
    if digest != record["sha256"]:
        fail(f"{path.name} differs from its manifest")
    return path, digest


def check_study(source_id: str):
    folder = PACKAGE / "sources" / source_id
    raw, sha256 = raw_file(source_id)
    printed = subprocess.run([sys.executable, str(folder / "study.py"), str(raw)], capture_output=True, text=True, check=False,
                             encoding="utf-8")
    if printed.returncode:
        fail(f"study.py failed:\n{printed.stderr[-2000:]}")
    written = (folder / "DATA.md").read_text(encoding="utf-8")
    if written != printed.stdout:
        fail("DATA.md is not what study.py prints; write it with: python study.py <raw file> > DATA.md")
    missing = [section for section in SECTIONS if f"\n{section}\n" not in written]
    if missing or sha256 not in written:
        fail(f"DATA.md lacks {missing or 'the checksum of the raw file'}")


def check_tests_fail(target: str):
    for name in TESTS[target]:
        test_file = PACKAGE / "tests" / f"test_{name}.py"
        if not test_file.is_file():
            fail(f"{test_file.name} is missing")
        with tempfile.TemporaryDirectory() as folder:
            report = Path(folder) / "report.xml"
            subprocess.run([*PYTEST, str(test_file), f"--junitxml={report}"], capture_output=True, cwd=PACKAGE, check=False)
            suite = ElementTree.parse(report).getroot().find("testsuite")
        counts = {key: int(suite.get(key)) for key in ("tests", "failures", "errors", "skipped")}
        if not counts["tests"] or counts["failures"] != counts["tests"] or counts["errors"] or counts["skipped"]:
            fail(f"{test_file.name}: every test must run and fail now, got {counts}")


def check_samples(source_id: str):
    """Lines in tests/samples/<source>/ are real ones, except in files named made_up_*."""
    folder = PACKAGE / "tests" / "samples" / source_id
    files = [file for file in folder.glob("*") if not file.name.startswith("made_up_")]
    wanted = {line for file in files for line in file.read_text(encoding="utf-8").split("\n") if line}
    if not wanted:
        fail(f"tests/samples/{source_id}/ holds no real sample lines")
    with open(raw_file(source_id)[0], encoding="utf-8", newline="\n") as raw:
        for line in raw:
            wanted.discard(line.rstrip("\n"))
    if wanted:
        fail(f"{len(wanted)} sample lines are not in the raw file, for example {sorted(wanted)[:3]}")


def check_finished_studies():
    subprocess.run([*PYTEST, "tests/test_contract.py"], cwd=PACKAGE, check=True)
    for data in sorted(PACKAGE.glob("sources/*/DATA.md")):
        check_study(data.parent.name)


def main(command: str, target: str = ""):
    if command == "study":
        check_study(target)
    elif command == "red":
        check_tests_fail(target)
        if (PACKAGE / "sources" / target).is_dir():
            check_samples(target)
    elif command == "done":
        check_finished_studies()
    else:
        fail(f"unknown command {command!r}")
    print("check_study: passed")


if __name__ == "__main__":
    main(*sys.argv[1:])
