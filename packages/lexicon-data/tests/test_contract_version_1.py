"""Contract version 1 is frozen: a field is added or removed only with a default value (design.md, decision 9)."""

import pytest

from lexicon_data import contract

REQUIRED_IN_VERSION_1 = {
    contract.Record: "record_ref raw_text",
    contract.StressOption: "option_number primary_syllables",
    contract.Claim: "record_ref item_ref claim_kind fragment written form capitalised",
    contract.Rejected: "record_ref item_ref outcome reason",
    contract.ParsedRecord: "record",
    contract.SourceDeclaration: (
        "id name language version url file format licence licence_words credit family "
        "release_allowed rejection_limit"
    ),
}


@pytest.mark.parametrize("model", REQUIRED_IN_VERSION_1)
def test_the_required_fields_are_those_of_version_1(model):
    required = {name for name, field in model.model_fields.items() if field.is_required()}
    assert required == set(REQUIRED_IN_VERSION_1[model].split())
