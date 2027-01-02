"""What judges a study task. A task cannot judge itself, so this file is protected.

  study <source>  DATA.md is exactly what study.py prints from the raw file, and it has its sections
  write <source>  write DATA.md from study.py, so that a task needs no path and no shell redirect
  red <target>    the drafted tests run, all of them fail, and every sample line is in the raw file
  table <source>  tag_map.tsv has one row for each tag of the raw file, with values Universal Dependencies knows
  done            the checks of every study finished so far (the series check)
"""

import bz2
import csv
import hashlib
import json
import runpy
import subprocess
import sys
import tempfile
from pathlib import Path
from xml.etree import ElementTree

import marisa_trie
import yaml

from lexicon_data.paths import data_dir

PACKAGE = Path(__file__).parent.parent
SECTIONS = ["## Records", "## Characters and fields", "## Stress marks", "## Odd cases", "## Licence"]
PYTEST = [sys.executable, "-m", "pytest", "-q", "-p", "no:cacheprovider"]
# The 17 part-of-speech tags, https://universaldependencies.org/u/pos/
UPOS = frozenset({
    "ADJ", "ADP", "ADV", "AUX", "CCONJ", "DET", "INTJ", "NOUN", "NUM",
    "PART", "PRON", "PROPN", "PUNCT", "SCONJ", "SYM", "VERB", "X",
})
GUIDELINES = "https://universaldependencies.org/"
# The test files each drafting task writes. ponytail: V1 to V3; each later pipeline adds its targets.
TESTS = {
    "uk-stress-txt": ["v1_1_skeleton", "v1_2_spelling", "v1_3_two_stresses", "v1_4_phrases", "v1_5_accounting",
                      "v1_7_rebuild"],
    "lex-stress-list": ["v1_6_repeatable", "v1_8_score", "v1_9_provenance"],
    "uk-vesum": ["v2_1_one_word", "v2_2_all_tags"],
    "lex-vesum": ["v2_3_treebank"],
    "uk-stress-trie": ["v3_1_trie"],
    "uk-heteronyms": ["v3_2_heteronyms"],
    "uk-enwiktionary": ["v3_3_wiktionary_forms", "v3_4_wiktionary_sound", "v3_7_labels"],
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


def study_output(source_id: str, raw: Path) -> str:
    """What sources/<id>/study.py prints about the raw file."""
    script = PACKAGE / "sources" / source_id / "study.py"
    printed = subprocess.run([sys.executable, str(script), str(raw)], capture_output=True, text=True, check=False,
                             encoding="utf-8")
    if printed.returncode:
        fail(f"study.py failed:\n{printed.stderr[-2000:]}")
    return printed.stdout


def write_data(source_id: str):
    output = study_output(source_id, raw_file(source_id)[0])
    (PACKAGE / "sources" / source_id / "DATA.md").write_text(output, encoding="utf-8")


def check_study(source_id: str):
    folder = PACKAGE / "sources" / source_id
    raw, sha256 = raw_file(source_id)
    printed = study_output(source_id, raw)
    written = (folder / "DATA.md").read_text(encoding="utf-8")
    if written != printed:
        fail(f"DATA.md is not what study.py prints; write it with the task write-data {source_id}")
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
    for line in raw_lines(raw_file(source_id)[0]):
        wanted.discard(line)
    if wanted:
        fail(f"{len(wanted)} sample lines are not in the raw file, for example {sorted(wanted)[:3]}")


def raw_lines(path: Path):
    """The lines of a raw file. A trie has none, so each entry is one line: the key, a tab, the value in hex."""
    if path.suffix == ".trie":
        trie = marisa_trie.BytesTrie().load(str(path))
        yield from (f"{key}\t{value.hex()}" for key, value in trie.iteritems())
        return
    opener = bz2.open if path.suffix == ".bz2" else open
    with opener(path, "rt", encoding="utf-8", newline="\n") as raw:
        yield from (line.rstrip("\n") for line in raw)


def known_features(language: str) -> set[str]:
    """Every "Feature=Value" that Universal Dependencies permits for the language, from the recorded feats.json."""
    with open(PACKAGE / "sources" / "references.tsv", encoding="utf-8") as file:
        record = next(row for row in csv.DictReader(file, delimiter="\t") if row["id"] == "ud-tools")
    path = data_dir() / "downloads" / record["id"] / record["version"] / record["file"]
    content = path.read_bytes()
    if hashlib.sha256(content).hexdigest() != record["sha256"]:
        fail(f"{path.name} differs from sources/references.tsv")
    features = json.loads(content)["features"][language]
    return {f"{name}={value}" for name, entry in features.items() for value in entry["uvalues"] + entry["lvalues"]}


def row_fault(row: dict, known: set[str]) -> str:
    """Why a row of tag_map.tsv is wrong, or "" when it is right."""
    upos, features = row["upos"], row["features"]
    if row["guideline"] == "unmapped":
        return "an unmapped tag states a value" if upos or features else ""
    if not row["guideline"].startswith(GUIDELINES):
        return f"the guideline is neither a page under {GUIDELINES} nor the word unmapped"
    if not (upos or features):
        return "a mapped tag states no value"
    if upos and upos not in UPOS:
        return f"{upos} is not a Universal Dependencies part of speech"
    unknown = [feature for feature in features.split("|") if feature and feature not in known]
    return f"unknown features {unknown}" if unknown else ""


def check_table(source_id: str):
    folder = PACKAGE / "sources" / source_id
    inventory = runpy.run_path(str(folder / "count.py"))["tags"](raw_file(source_id)[0])
    with open(folder / "tag_map.tsv", encoding="utf-8") as file:
        reader = csv.DictReader(file, delimiter="\t")
        if reader.fieldnames != ["tag", "upos", "features", "guideline"]:
            fail(f"the header of tag_map.tsv is {reader.fieldnames}, not tag, upos, features, guideline")
        rows = list(reader)
    listed = [row["tag"] for row in rows]
    if len(listed) != len(set(listed)) or set(listed) != set(inventory):
        fail(f"tags without a row: {sorted(set(inventory) - set(listed))}; rows for no tag: "
             f"{sorted(set(listed) - set(inventory))}; rows given twice: {len(listed) - len(set(listed))}")
    language = yaml.safe_load((folder / "source.yaml").read_text(encoding="utf-8"))["language"]
    known = known_features(language)
    faults = [f"{row['tag']}: {fault}" for row in rows if (fault := row_fault(row, known))]
    if faults:
        fail("\n".join(faults))


def check_finished_studies():
    subprocess.run([*PYTEST, "tests/test_contract.py"], cwd=PACKAGE, check=True)
    for data in sorted(PACKAGE.glob("sources/*/DATA.md")):
        check_study(data.parent.name)


def main(command: str, target: str = ""):
    if command == "write":
        write_data(target)
    elif command == "study":
        check_study(target)
    elif command == "red":
        check_tests_fail(target)
        if (PACKAGE / "sources" / target).is_dir():
            check_samples(target)
    elif command == "table":
        check_table(target)
    elif command == "done":
        check_finished_studies()
    else:
        fail(f"unknown command {command!r}")
    print("check_study: passed")


if __name__ == "__main__":
    main(*sys.argv[1:])
