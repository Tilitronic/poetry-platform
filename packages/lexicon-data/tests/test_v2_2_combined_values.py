"""V2.2: real VESUM tag pairs keep both permitted UD values."""

SOURCE_ID = "uk-vesum"


def claims_by_written(export):
    return {
        row["written"]: (row["upos"], row["features"])
        for row in export.execute(
            "SELECT written, upos, features FROM claim WHERE source_id = ?",
            (SOURCE_ID,),
        )
    }


def test_real_vesum_tag_combinations_keep_all_values(export_of):
    lines = [
        "аби-хто noun:anim:m:v_naz:pron:int:rel:bad",
        "їден adj:m:v_naz:pron:dem:ind:arch",
        "ВНТ noun:inanim:m:v_naz:nv:p:abbr",
        "сволочуга noun:anim:f:v_naz:m",
        "  сволочуги noun:anim:p:v_naz:m",
    ]
    expected = {
        "аби-хто": (
            "PRON",
            "Animacy=Anim|Case=Nom|Gender=Masc|Number=Sing|PronType=Int,Rel",
        ),
        "їден": (
            "DET",
            "Case=Nom|Gender=Masc|Number=Sing|PronType=Dem,Ind",
        ),
        "ВНТ": (
            "NOUN",
            "Abbr=Yes|Animacy=Inan|Case=Nom|Gender=Masc|Number=Plur|Uninflect=Yes",
        ),
        "сволочуга": (
            "NOUN",
            "Animacy=Anim|Case=Nom|Gender=Fem,Masc|Number=Sing",
        ),
        "сволочуги": (
            "NOUN",
            "Animacy=Anim|Case=Nom|Gender=Masc|Number=Plur",
        ),
    }

    assert claims_by_written(export_of(lines, SOURCE_ID)) == expected


def test_number_combinations_are_order_independent_and_deduplicate_repetitions(export_of):
    export = export_of(
        [
            "перший noun:anim:p:m:f:v_naz",
            "другий noun:anim:f:p:m:v_naz",
            "третій noun:anim:m:p:m:v_naz",
        ],
        SOURCE_ID,
    )

    assert claims_by_written(export) == {
        "перший": (
            "NOUN",
            "Animacy=Anim|Case=Nom|Gender=Fem,Masc|Number=Plur",
        ),
        "другий": (
            "NOUN",
            "Animacy=Anim|Case=Nom|Gender=Fem,Masc|Number=Plur",
        ),
        "третій": (
            "NOUN",
            "Animacy=Anim|Case=Nom|Gender=Masc|Number=Plur",
        ),
    }


def test_rule_tags_are_counted_only_when_the_rule_does_not_use_them(export_of):
    export = export_of(
        [
            "прон pron",
            "іменник noun:anim:m:v_naz:pron",
            "сполуч conj",
            "коорд conj:coord",
            "підряд conj:subord",
        ],
        SOURCE_ID,
    )

    rows = export.execute(
        "SELECT tag, claims FROM unmapped_tag WHERE source_id = ?",
        (SOURCE_ID,),
    )
    assert {row["tag"]: row["claims"] for row in rows} == {
        "pron": 1,
        "conj": 1,
    }
