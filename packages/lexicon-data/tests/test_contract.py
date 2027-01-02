import pytest
from pydantic import ValidationError

from lexicon_data.contract import Claim, Rejected, StressOption


def test_an_unknown_field_is_refused():
    with pytest.raises(ValidationError):
        Rejected(record_ref="line:1", item_ref="1", outcome="rejected", reason="empty", note="x")


def test_a_number_is_not_read_from_text():
    with pytest.raises(ValidationError):
        StressOption(option_number="1", primary_syllables=(0,))


def test_a_value_the_source_does_not_state_stays_empty():
    claim = Claim(record_ref="line:1", item_ref="1", claim_kind="inflected_form", fragment="а", written="а",
                  form="а", capitalised=False)
    assert claim.stress_options == () and claim.upos is None and claim.ipa is None
