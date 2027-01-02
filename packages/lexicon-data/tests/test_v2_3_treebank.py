"""V2.3: a planted wrong tag is caught against the UD treebank."""

from pathlib import Path

from lexicon_data.evaluate import Agreement, compare_with_treebank

SOURCE_ID = "uk-vesum"

# The noun мова and two of its forms; мови is both genitive singular and nominative plural.
RAW_LINES = [
    "мова noun:inanim:femn:sing:v_naz",
    "  мови noun:inanim:femn:sing:v_rod",
    "  мови noun:inanim:femn:plur:v_naz",
]

# (form, upos, features) as the treebank states them.
CORRECT_ANALYSIS = ("мови", "NOUN", "Case=Gen|Number=Sing")
PLANTED_WRONG_ANALYSIS = ("мови", "VERB", "Case=Gen|Number=Sing")


def write_treebank(path: Path, analyses: list[tuple[str, str, str]]) -> Path:
    """A made-up CoNLL-U file with one single-word sentence for each analysis."""
    sentences = []
    for form, upos, features in analyses:
        columns = ["1", form, form, upos, "_", features or "_", "0", "root", "_", "_"]
        sentences.append("\t".join(columns) + "\n")
    path.write_text("\n".join(sentences), encoding="utf-8")
    return path


def test_the_planted_wrong_tag_is_found(export_of, tmp_path):
    export_of(RAW_LINES, SOURCE_ID)
    treebank = write_treebank(
        tmp_path / "treebank.conllu", [CORRECT_ANALYSIS, PLANTED_WRONG_ANALYSIS]
    )

    agreement = compare_with_treebank(tmp_path / "export.sqlite", [treebank])

    assert isinstance(agreement, Agreement)
    assert agreement.forms == 2
    assert agreement.found == 1
    assert agreement.missing == (PLANTED_WRONG_ANALYSIS,)


def test_extra_analyses_per_form_are_reported(export_of, tmp_path):
    export_of(RAW_LINES, SOURCE_ID)
    treebank = write_treebank(tmp_path / "treebank.conllu", [CORRECT_ANALYSIS])

    agreement = compare_with_treebank(tmp_path / "export.sqlite", [treebank])

    assert agreement.forms == 1
    assert agreement.found == 1
    assert agreement.missing == ()
    assert agreement.readings_per_form == 2.0
