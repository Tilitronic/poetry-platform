---
title: Lessons of the legacy stress work
---

# Lessons of the legacy stress work

Two OpenCode models read the code and commit history of `ua-stress-engine` (commit `1ed518c`),
`VerseSense` (`01561a6`) and `pl-stress-engine` (`0efb993`) on 2027-01-02. No legacy code was run, so an
effect is what the code would do, not a count of damaged rows. Claude re-read the code behind the lines
marked ✓. The other quotes are not independently verified.

Paths below are inside `ua-stress-engine/src/` unless they name another repository.

## What went wrong in the dictionary data

| ✓   | Failure                                                                                    | Evidence                                                                 | Case to test                                                           | Task       |
| --- | ------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------ | ---------------------------------------------------------------------- | ---------- |
| ✓   | A word with two stresses got a third: positions in the marked string reused after cleaning | `data_management/sources/txt_ua_stresses/txt_stress_parser.py:126-155`   | `авта́ркі́є` gives exactly two stresses, on its first two vowels         | V1.3, V1.7 |
| ✓   | Two forms were one, if guessed lemma and stress agreed                                     | same file, `:232-236`                                                    | `кла́ксо́н` and `кла́ксо́на` both survive                                  | V1.1, V1.5 |
| ✓   | Only the last form's grammar was kept for a dictionary entry                               | `data_management/transform/merger.py:480-500`                            | Two forms of one word with different features keep their own           | V2.1, V6.7 |
| ✓   | Removing every combining mark turned `й` into `и` and `ї` into `і`                         | `data_management/export/web_stress_db/loader.py:41-49`                   | Both letters survive; a capitalised name stays apart                   | V1.2       |
|     | A later input batch overwrote the same word from an earlier one                            | `data_management/transform/merger.py:711-718`                            | Two `замок` entries on both sides of a batch boundary both survive     | V3.3       |
|     | Merging free variants joined different cases and kept one case's grammar                   | `data_management/sources/kaikki/kaikki_parser.py:243-275`                | One spelling in two cases with two stresses stays two analyses         | V3.3, V4.1 |
|     | Numbered homonyms with equal stress and part of speech became one                          | `data_management/sources/sum11/sum11_parser.py:400-434`                  | Two numbered headwords, different meanings, both kept                  | V3.5       |
|     | Readings of one trie key were dropped, and unknown tags vanished                           | `data_management/sources/trie_ua_stresses/trie_stress_parser.py:154-221` | Two tagged readings give two claims; an unknown tag is counted         | V3.1       |
|     | Unmarked forms lost their grammar; the headword's pronunciation was copied to every form   | `data_management/sources/kaikki/kaikki_parser.py:523-588`                | `бліх` stays a grammar claim; IPA stays on the headword                | V3.3, V3.4 |
|     | Phrases and hyphenated words were split, so a phrase's stress moved to a single word       | `txt_stress_parser.py:190-217`                                           | Already in the design                                                  | V1.4       |
|     | A cache was named after one file and built from another; a partial cache was accepted      | `txt_stress_parser.py:258-275`                                           | Two input files give two results; an interrupted output is not used    | V1.6       |
|     | "Streaming" parsers read whole files into memory                                           | `txt_stress_parser.py:180-189`, `sum11_parser.py:472-500`                | Peak memory is measured on the real file                               | V1.9, V3.3 |
|     | Licence claims in the project's own documents disagreed                                    | `data_management/README.md:69-76`                                        | Already in the design                                                  | V6.6       |
|     | Checks passed when a wrong extra stress or missing words were present                      | `ua-stress-engine/build_master_db.py:133-151`                            | Compare the exact set of stresses, never "the expected one is present" | all        |

Worth keeping: reading duplicate JSON keys in СУМ-11 (`object_pairs_hook`), keeping several readings
openly, small real fixtures and file hashes.

## Polish sources (V5)

| ✓   | Failure                                                                        | Evidence (`pl-stress-engine/`)                                            | Rule for V5                                                                 |
| --- | ------------------------------------------------------------------------------ | ------------------------------------------------------------------------- | --------------------------------------------------------------------------- |
|     | A stress copied from the lemma to its forms was exported as an exact exception | `pl_stress/ingest/polimorf.py:110-129`, `crates/core/src/dict.rs:113-127` | A derived value names its rule to the end; a direct value for the form wins |
|     | The first row for a spelling won; attempts were counted as additions           | `pl_stress/db.py:30`, `pl_stress/ingest/polimorf.py:95-102`               | Keep both claims; count proposed, stored and conflicting separately         |
| ✓   | A syllable number past the end of the word was moved onto the last syllable    | `crates/core/src/dict.rs:115-122`                                         | Reject it with its reason, never clip it                                    |
|     | Exception rules were written twice, in Python and Rust, and differed           | `pl_stress/rules.py:54`, `crates/core/src/rules.rs:19`                    | One rule list, each rule with its source                                    |

The PoliMorf terms must be confirmed for the exact version used before any export from it (task 1.10).

## For the engine and model work, outside this change

- The Ukrainian model's 99.44% was measured on words drawn from the training database before the split by
  lemma, so it does not show accuracy on unseen words (✓,
  `stress_prediction/lightGbm/luscinia-lgbm-str-ua-univ-v1.py:1370-1398`). Store which lemmas are in which
  split.
- The words used to choose the winning model were also reported as its result (`192/197`).
- In hybrid mode a model answer with a score of 0.70 or more was returned before the dictionary was asked
  (✓, `stress_resolver/pipeline.py:321-325`). Look up first; keep predictions apart from attested readings.
- A published package held a Git LFS pointer where the model file should be (✓,
  `ua-stress-engine/packages/ua-stress-ml/data/`; what reached a registry is not verified). Test the
  installed package, not the source tree.
- A compressed download size says nothing about load time or peak memory. Measure them.
- A training cache keyed without the number of rounds meant larger trials never ran.

## How the lessons are applied

Before Claude locks the tests of a pipeline, it adds the cases this file names for that pipeline's tasks.
A case that needs a real line takes it from the pinned download, not from the legacy repositories, whose
hand-made data is not a source.
