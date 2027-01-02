"""Read the raw file on its own, apart from the parser, to check what the study and the parser report."""

import json
from pathlib import Path


def tags(raw_file: Path) -> set[str]:
    """Every grammar and usage tag: the parts of speech as pos:<name>, and the tags of forms and senses."""
    found: set[str] = set()
    with open(raw_file, encoding="utf-8") as file:
        for line in file:
            entry = json.loads(line)
            found.add(f"pos:{entry['pos']}")
            for part in entry.get("forms", []) + entry.get("senses", []):
                found.update(part.get("tags", []))
    return found
