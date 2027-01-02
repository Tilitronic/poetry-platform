"""V2.4: features that VESUM leaves to another tag, the ending, the lemma line or a comment."""

import pytest

from lexicon_data.contract import RawFileError


@pytest.mark.parametrize(
    ("lines", "features"),
    [
        (["робила verb:imperf:past:f"], "Aspect=Imp|Gender=Fem|Mood=Ind|Number=Sing|Tense=Past|VerbForm=Fin"),
        (["роби verb:imperf:impr:s:2"], "Aspect=Imp|Mood=Imp|Number=Sing|Person=2|VerbForm=Fin"),
        (["роблячись advp:rev:imperf"], "Aspect=Imp|Tense=Pres|VerbForm=Conv"),
        (["зробивши advp:perf"], "Aspect=Perf|Tense=Past|VerbForm=Conv"),
        (["кіт noun:m:v_naz", "  коти noun:p:v_naz"], "Case=Nom|Gender=Masc|Number=Plur"),
        (["ножиці noun:p:v_naz:ns"], "Case=Nom|Number=Ptan"),
        (["хтось noun:m:v_naz:pron", "  хтосі noun:p:v_naz:pron"], "Case=Nom|Number=Plur"),
        (["за prep    # rv_zna:rv_oru"], "Case=Acc,Ins"),
        (["замість prep    # rv_rod:rv_inf"], "Case=Gen"),
        (["два numr:p:v_naz"], "Case=Nom|NumType=Card|Number=Plur"),
    ],
)
def test_the_last_line_states_its_implied_features(export_of, lines, features):
    rows = export_of(lines, "uk-vesum").execute("SELECT record_ref, features FROM claim")
    assert dict(map(tuple, rows))[f"line:{len(lines)}"] == features


def test_an_unknown_preposition_case_stops_the_build_and_names_its_line(export_of):
    with pytest.raises(RawFileError, match=r"line:1.*rv_unknown"):
        export_of(["за prep    # rv_unknown"], "uk-vesum")
