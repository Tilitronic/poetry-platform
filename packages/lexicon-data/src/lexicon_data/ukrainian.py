"""Shared Ukrainian text rules used by source parsers and checks."""

import unicodedata

STRESS_MARK = "\u0301"
VOWELS = frozenset("аеєиіїоуюя")
APOSTROPHES = {
    "'": "'",
    "\u2019": "'",
    "\u02bc": "'",
    "\u2018": "'",
}
HYPHENS = {
    "-": "-",
    "\u2010": "-",
    "\u2011": "-",
    "\u2013": "-",
    "\u2014": "-",
}


def normalise_form(written: str) -> str:
    """Return a lower-case NFC form with stress and spelling variants removed."""
    normalised = unicodedata.normalize("NFC", written)
    normalised = unicodedata.normalize(
        "NFC", normalised.replace(STRESS_MARK, "")
    )
    for variant, standard in APOSTROPHES.items():
        normalised = normalised.replace(variant, standard)
    for variant, standard in HYPHENS.items():
        normalised = normalised.replace(variant, standard)
    return normalised.lower()


def syllable_count(form: str) -> int:
    """Count Ukrainian syllables as vowel letters after NFC normalisation."""
    normalised = unicodedata.normalize("NFC", form)
    return sum(character.lower() in VOWELS for character in normalised)
