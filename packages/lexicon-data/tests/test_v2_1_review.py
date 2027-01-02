"""V2.1 parser review cases for raw VESUM lines and lemma identity."""

import pytest

from lexicon_data.contract import RawFileError
from lexicon_data.ud import read_tag_map
from lexicon_data.ukrainian import normalise_form

SOURCE_ID = "uk-vesum"


def test_stressed_precomposed_and_decomposed_letters_normalise_equally():
    assert normalise_form("К\u0301") == normalise_form("Ќ") == "ќ"


def test_an_invalid_upos_stops_tag_map_reading_and_names_the_source_tag(tmp_path):
    tag_map = tmp_path / "tag_map.tsv"
    tag_map.write_text(
        "tag\tupos\tfeatures\tguideline\n"
        "made_up\tNOT_A_UD_POS\t\tunmapped\n",
        encoding="utf-8",
    )

    with pytest.raises(RawFileError) as error:
        read_tag_map(tag_map, set())

    message = str(error.value)
    assert "NOT_A_UD_POS" in message
    assert "made_up" in message


@pytest.mark.parametrize(
    "line",
    [
        " мова noun",
        "мова noun extra",
        "мо́ва noun",
    ],
)
def test_malformed_vesum_line_stops_the_run_and_names_the_line(export_of, line):
    with pytest.raises(RawFileError) as error:
        export_of([line], SOURCE_ID)

    assert "line:1" in str(error.value)


def test_an_unknown_tag_on_an_orphan_form_stops_the_run_and_names_the_tag(export_of):
    with pytest.raises(RawFileError) as error:
        export_of(["  мова v_unknown"], SOURCE_ID)

    assert "v_unknown" in str(error.value)


def test_conflicting_case_tags_stop_the_run_and_name_both_tags(export_of):
    with pytest.raises(RawFileError) as error:
        export_of(["мова noun:v_naz:v_rod"], SOURCE_ID)

    message = str(error.value)
    assert "v_naz" in message
    assert "v_rod" in message


def test_same_spelling_under_two_lemmas_keeps_each_written_lemma_and_identity(export_of):
    export = export_of(
        [
            "Мова noun:inanim:f:v_naz",
            "  мови noun:inanim:f:v_rod",
            "мова noun:inanim:f:v_naz",
            "  мови noun:inanim:f:v_rod",
        ],
        SOURCE_ID,
    )

    rows = export.execute(
        "SELECT record_ref, written, form, lemma, source_lexeme_ref FROM claim "
        "WHERE source_id = ? ORDER BY record_ref",
        (SOURCE_ID,),
    ).fetchall()

    assert [
        (
            row["record_ref"],
            row["written"],
            row["form"],
            row["lemma"],
            row["source_lexeme_ref"],
        )
        for row in rows
    ] == [
        ("line:1", "Мова", "мова", "Мова", "line:1"),
        ("line:2", "мови", "мови", "Мова", "line:1"),
        ("line:3", "мова", "мова", "мова", "line:3"),
        ("line:4", "мови", "мови", "мова", "line:3"),
    ]
