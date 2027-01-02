"""The VESUM tag table is checked at the same boundary as check-table."""

import csv
import runpy
from pathlib import Path


def test_uk_vesum_tag_table_covers_the_inventory_with_ud_guidelines():
    package = Path(__file__).parent.parent
    table = package / "sources" / "uk-vesum" / "tag_map.tsv"
    assert table.is_file(), (
        "The VESUM inventory needs tag_map.tsv with a row and guideline for every tag"
    )

    check_table = runpy.run_path(str(package / "scripts" / "check_study.py"))[
        "check_table"
    ]
    check_table("uk-vesum")


# UD IU train and dev tag all 1120 participles ADJ. `adjp` only follows `adj`, so it adds no part of speech.
def test_participle_tag_states_participle_form_and_keeps_the_adjective():
    package = Path(__file__).parent.parent
    table = package / "sources" / "uk-vesum" / "tag_map.tsv"
    with table.open(encoding="utf-8") as file:
        rows = {row["tag"]: row for row in csv.DictReader(file, delimiter="\t")}

    assert rows["adj"]["upos"] == "ADJ"
    assert rows["adjp"]["upos"] == ""
    assert rows["adjp"]["features"] == "VerbForm=Part"
