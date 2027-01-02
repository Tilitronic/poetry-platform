"""V2.3 review cases for the compact treebank comparison."""

from pathlib import Path

import pytest

from lexicon_data.evaluate import compare_with_treebank

SOURCE_ID = "uk-vesum"


def conllu_line(
    token_id: str, form: str, upos: str, features: str = "_"
) -> str:
    return f"{token_id}\t{form}\t{form}\t{upos}\t_\t{features}\t0\troot\t_\t_"


def write_treebank(path: Path, lines: list[str]) -> Path:
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return path


def test_range_line_and_comment_are_skipped(export_of, tmp_path):
    export_of(["мова noun:inanim:f:v_naz"], SOURCE_ID)
    treebank = write_treebank(
        tmp_path / "treebank.conllu",
        [
            "# sent_id = 1",
            conllu_line("1-2", "мова", "NOUN"),
            conllu_line(
                "1", "мова", "NOUN", "Animacy=Inan|Case=Nom|Gender=Fem|Number=Sing"
            ),
        ],
    )

    agreement = compare_with_treebank(tmp_path / "export.sqlite", [treebank])

    assert agreement.forms == 1
    assert agreement.found == 1
    assert agreement.missing == ()


def test_conllu_line_with_six_columns_names_its_line(export_of, tmp_path):
    export_of(["мова noun:inanim:f:v_naz"], SOURCE_ID)
    treebank = write_treebank(tmp_path / "treebank.conllu", ["1\tмова\tмова\tNOUN\t_\t_"])

    with pytest.raises(ValueError, match=r"treebank\.conllu:1.*6 columns"):
        compare_with_treebank(tmp_path / "export.sqlite", [treebank])


def test_form_absent_from_export_is_unknown_not_missing(export_of, tmp_path):
    export_of(["мова noun:inanim:f:v_naz"], SOURCE_ID)
    treebank = write_treebank(
        tmp_path / "treebank.conllu",
        [conllu_line("1", "невідомо", "NOUN")],
    )

    agreement = compare_with_treebank(tmp_path / "export.sqlite", [treebank])

    assert agreement.unknown_forms == 1
    assert agreement.forms == 0
    assert agreement.found == 0
    assert agreement.missing == ()
    assert agreement.readings_per_form == 0.0


def test_treebank_feature_value_is_found_in_export_value_set(export_of, tmp_path):
    export_of(["аби-хто noun:anim:m:v_naz:int:rel"], SOURCE_ID)
    treebank = write_treebank(
        tmp_path / "treebank.conllu",
        [conllu_line("1", "аби-хто", "NOUN", "PronType=Int")],
    )

    agreement = compare_with_treebank(tmp_path / "export.sqlite", [treebank])

    assert agreement.forms == 1
    assert agreement.found == 1
    assert agreement.missing == ()


def test_an_indeclinable_onomatopoeia_is_an_interjection(export_of):
    export = export_of(["гав noninfl:onomat"], SOURCE_ID)

    claim = export.execute("SELECT upos FROM claim WHERE source_id = ?", (SOURCE_ID,)).fetchone()

    assert claim["upos"] == "INTJ"
