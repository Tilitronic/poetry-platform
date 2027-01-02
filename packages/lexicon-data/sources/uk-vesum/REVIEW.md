# uk-vesum: parser review

The review that `specs/source-claims/spec.md` asks for before a parser is accepted.

Input: `dict_corp_vis.txt.bz2` version 6.8.6, SHA-256
`e33803783ac138e6f3af2cf0e9428ba146c0ecfda7f5c41fe83ae00c7af24be9`, licence CC BY-NC-SA 4.0.
Build: commit `59db528`, 2027-01-02. Numbers: `review.py` in this folder.

Reviewer: Claude. OpenCode models wrote the parser. Claude specified the tag table and the rules, and made
small corrections to the code, so this review is not independent of the rules.

## Accounting

| Lines     | Accepted  | Rejected | Skipped |
| --------- | --------- | -------- | ------- |
| 6,970,759 | 6,970,759 | 0        | 0       |

## Whole-file checks

- Every claim gives back its raw line up to the `#` comment, with no other difference.
- Claims and records are in the same order, and every claim names the lemma line above it.

## Reading of samples

149 claims, Python `random` over rows, seed 2027: no claim disagrees with its line in part of speech,
features, lemma or syllable count. With no fault in 149 claims, the share of wrong claims is below 2% at 95%
confidence (the spec's bound).

## Agreement with UD Ukrainian IU r2.19

An analysis is a distinct form, part of speech and features in the treebank. It is found when some reading of
the form has that part of speech and every feature the token states.

| Part  | Analyses of known forms |  Found | Share | Unknown forms | Readings per form |
| ----- | ----------------------: | -----: | ----: | ------------: | ----------------: |
| train |                  27,031 | 25,797 | 95.4% |         1,548 |              2.44 |
| dev   |                   5,340 |  5,083 | 95.2% |           314 |              2.72 |

Before the rules of V2.4 (verb mood and form, converb tense, noun gender, names, indeclinable and plural-only
words, preposition cases), train and dev together gave 59.3%.

Of the 1,324 analyses still missing (train and dev together):

- 576 have no reading with that part of speech. The largest groups are noun against adjective (75) and proper
  noun against noun (71).
- 748 differ in a feature. The largest group is `Person` on possessive determiners such as `ваш` (154), which
  VESUM does not tag.

The closest reading often states more than the token: `Degree` on adjectives, and `NameType`. The treebank
never uses `NameType=Geo`.

## Tags with no UD value

23 tags, listed by `review.py` with their counts. The largest are `rev` (579,901 claims), `bad` (279,483) and
`arch` (122,645). The treebank marks no `Reflex` on verbs. `def` stays unmapped because the treebank gives its
words different pronoun types. Every claim keeps its source tags, so nothing is lost.

## Limits

- The rules were written after reading what the first build missed, and that count included dev. Dev is
  therefore not an independent test. The treebank's test part was not read.
- The share measures coverage, not the choice of one reading in context.
- Extra features do not count against a reading, so the share does not measure over-statement.
- The treebank's authors tag words with VESUM's tag set and convert those tags to UD (their converter,
  `mova-institute/lib`, names VESUM values). Agreement therefore does not check the dictionary against an
  independent source. It mostly checks that our conversion agrees with theirs. The converter has no licence:
  it was read for the facts of the mapping, and no code was copied.
