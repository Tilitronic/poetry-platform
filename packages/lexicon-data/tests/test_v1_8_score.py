"""V1.8: test data cannot enter a build, and a toy benchmark gets its known score."""

import pytest
import yaml
from conftest import declared_sources

from lexicon_data.build import build
from lexicon_data.contract import HeldOutDataError
from lexicon_data.evaluate import score

SOURCE_ID = "uk-stress-txt"

# The export stresses syllable 0 of both forms. Each sentence has one right and one wrong word,
# so every bootstrap resample of the two sentences has a share of 0.5. The one-syllable word
# ді́м is not scored.
TOY_LINES = ["мо\u0301ва", "сло\u0301во"]
TOY_TEST_SET = "мо\u0301ва слово\u0301 ді\u0301м\nмова\u0301 сло\u0301во\n"
TOY_WORDS = 4
TOY_SHARE = 0.5


def test_a_build_naming_test_data_stops(tmp_path):
    raw_text = "мо\u0301ва\n".encode("utf-8")
    sources, data = declared_sources(tmp_path, SOURCE_ID, raw_text)
    declaration_path = sources / SOURCE_ID / "source.yaml"
    declaration = yaml.safe_load(declaration_path.read_text(encoding="utf-8"))
    declaration["role"] = "test"
    declaration_path.write_text(yaml.safe_dump(declaration), encoding="utf-8")
    export_path = tmp_path / "export.sqlite"

    with pytest.raises(HeldOutDataError):
        build(sources, data, [SOURCE_ID], export_path)

    assert not export_path.exists()


def test_the_toy_set_gives_the_known_score_and_interval(tmp_path):
    raw_text = "".join(f"{line}\n" for line in TOY_LINES).encode("utf-8")
    sources, data = declared_sources(tmp_path, SOURCE_ID, raw_text)
    export_path = tmp_path / "export.sqlite"
    build(sources, data, [SOURCE_ID], export_path)
    test_set = tmp_path / "test_set.txt"
    test_set.write_text(TOY_TEST_SET, encoding="utf-8")

    result = score(export_path, test_set, resamples=100, seed=7)

    assert result.words == TOY_WORDS
    assert result.share_right == TOY_SHARE
    assert result.low == TOY_SHARE
    assert result.high == TOY_SHARE
