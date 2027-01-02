import pytest
from pydantic import ValidationError

from lexicon_data import write
from lexicon_data.contract import Claim, Record, Rejected, StressOption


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


def test_the_arrow_schemas_name_the_fields_of_the_models():
    assert write.RECORD_SCHEMA.names == list(Record.model_fields)
    assert write.CLAIM_SCHEMA.names == [name for name in Claim.model_fields if name != "stress_options"]
    assert write.STRESS_OPTION_SCHEMA.names == ["record_ref", "item_ref", *StressOption.model_fields]
    assert write.REJECTED_SCHEMA.names == list(Rejected.model_fields)


def test_a_lookup_by_form_uses_an_index(export_of):
    export = export_of(["мо\u0301ва"])

    plan = export.execute("EXPLAIN QUERY PLAN SELECT * FROM claim WHERE form = ?", ("мова",)).fetchone()

    assert "claim_form" in plan["detail"]
