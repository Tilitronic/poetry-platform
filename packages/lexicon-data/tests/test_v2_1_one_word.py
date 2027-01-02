"""V2.1: all forms of one word reach the export with Universal Dependencies grammar.

Accept lines of the code task (series/lex-vesum.json):
- Each form has lemma, part of speech and features.
- An unknown value stops the run and is named.
"""

from pathlib import Path

import pytest
from uk_vesum_test_support import install_uk_vesum_parser_stub

from lexicon_data.contract import RawFileError

SAMPLES = Path(__file__).parent / "samples" / "uk-vesum"
SOURCE_ID = "uk-vesum"


def sample_lines(name: str) -> list[str]:
    return [line for line in (SAMPLES / name).read_text(encoding="utf-8").split("\n") if line]


def feature_set(features: str) -> set[str]:
    """The UD features of one claim as a set, so their order in the string does not matter."""
    return set(features.split("|"))


@pytest.fixture(autouse=True)
def uk_vesum_parser_stub(monkeypatch):
    install_uk_vesum_parser_stub(monkeypatch)


def test_each_form_of_one_word_keeps_its_own_lemma_upos_and_features(export_of):
    # мови is both genitive singular and nominative plural of мова, so the two forms of
    # one word carry different features. The legacy merger kept only the last form's
    # grammar (legacy-lessons.md); each form here keeps its own.
    export = export_of(sample_lines("lemma_two_forms.txt"), SOURCE_ID)

    claims = {
        row["source_tags"]: row
        for row in export.execute(
            "SELECT record_ref, written, lemma, upos, features, source_tags "
            "FROM claim WHERE source_id = ? ORDER BY record_ref",
            (SOURCE_ID,),
        )
    }
    assert set(claims) == {"noun:inanim:f:v_naz", "noun:inanim:f:v_rod", "noun:inanim:p:v_naz"}

    headword = claims["noun:inanim:f:v_naz"]
    genitive = claims["noun:inanim:f:v_rod"]
    plural = claims["noun:inanim:p:v_naz"]
    for claim in (headword, genitive, plural):
        assert claim["lemma"] == "мова"
        assert claim["upos"] == "NOUN"
        assert claim["features"]

    assert headword["written"] == "мова"
    assert feature_set(headword["features"]) == {
        "Animacy=Inan", "Case=Nom", "Gender=Fem", "Number=Sing",
    }
    assert genitive["written"] == "мови"
    assert feature_set(genitive["features"]) == {
        "Animacy=Inan", "Case=Gen", "Gender=Fem", "Number=Sing",
    }
    assert plural["written"] == "мови"
    assert feature_set(plural["features"]) == {"Animacy=Inan", "Case=Nom", "Number=Plur"}


def test_an_unknown_tag_value_stops_the_run_and_is_named(export_of, tmp_path):
    lines = sample_lines("made_up_unknown_tag.txt")  # the tag v_unknown is in no tag table

    with pytest.raises(RawFileError) as error:
        export_of(lines, SOURCE_ID)

    assert "v_unknown" in str(error.value)
    assert not (tmp_path / "export.sqlite").exists()
