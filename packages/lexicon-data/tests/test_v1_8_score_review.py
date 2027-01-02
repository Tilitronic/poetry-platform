"""Review case: score accounting keeps every test-word outcome visible."""

from lexicon_data.evaluate import score


def test_score_reports_words_without_a_single_known_answer(export_of, tmp_path):
    export_of(["мо́ва", "сло́во", "слово́", "слова", "ді́м"])
    test_set = tmp_path / "test_set.txt"
    test_set.write_text(
        "мо́ва невідо́мий слова́ ді́м слово́\n",
        encoding="utf-8",
    )

    result = score(tmp_path / "export.sqlite", test_set, resamples=100, seed=7)

    assert result.words == 2
    assert result.share_right == 1.0
    assert result.not_found_words == 1
    assert result.no_stress_words == 1
    assert result.one_syllable_words == 1
    assert result.ambiguous_words == 1
    assert result.sentences_contributed == 1
    assert result.not_found_share == 0.25
    assert result.ambiguous_share == 0.25


def test_ambiguous_word_is_counted_and_scored_against_all_options(export_of, tmp_path):
    export_of(["сло́во", "слово́"])
    test_set = tmp_path / "test_set.txt"
    test_set.write_text("слово́\n", encoding="utf-8")

    result = score(tmp_path / "export.sqlite", test_set, resamples=100, seed=7)

    assert result.words == 1
    assert result.share_right == 1.0
    assert result.ambiguous_words == 1


def test_quotes_are_trimmed_and_internal_apostrophes_and_hyphens_are_kept(
    export_of, tmp_path
):
    export_of(["п'є́са", "австро́-італо́"])
    test_set = tmp_path / "test_set.txt"
    test_set.write_text(
        "'п'є́са', \"австро́-італо́\"\n",
        encoding="utf-8",
    )

    result = score(tmp_path / "export.sqlite", test_set, resamples=100, seed=7)

    assert result.words == 2
    assert result.share_right == 1.0


def test_a_word_the_test_set_leaves_unmarked_is_not_scored(export_of, tmp_path):
    export_of(["мо́ва", "або́"])
    test_set = tmp_path / "test_set.txt"
    test_set.write_text("мо́ва або\n", encoding="utf-8")

    result = score(tmp_path / "export.sqlite", test_set, resamples=100, seed=7)

    assert result.words == 1
    assert result.share_right == 1.0
    assert result.unmarked_words == 1
