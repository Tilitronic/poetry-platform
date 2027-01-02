# uk-stress-txt: parser review

The review that `specs/source-claims/spec.md` asks for before a parser is accepted. No data line is copied here:
the source states no licence.

Input: `stress.txt` version 9254422, SHA-256 `593cd3f9867b9403ad734d9b353ae2dea8a0cab02cfb84a06fbce0e0e48dba48`.
Reviewer: Claude, 2027-01-02. The parser was written by an OpenCode model; Claude added one rule of it
(rejecting characters outside the Ukrainian alphabet), so this review is not independent for that rule.

## Accounting

| Lines     | Accepted  | Rejected |
| --------- | --------- | -------- |
| 2,931,548 | 2,931,156 | 392      |

| Rejection reason       | Lines |
| ---------------------- | ----: |
| stress-after-non-vowel |   155 |
| stress-at-start        |    91 |
| asterisk               |    80 |
| latin-new-suffix       |    34 |
| caret                  |    18 |
| number-sign            |    10 |
| unexpected-character   |     4 |

The first six counts equal the odd cases that `DATA.md` counted without the parser.

## Whole-file checks

- `checks.rebuild_line` gives back the raw line of all 2,931,156 claims, byte for byte.
- A separate count of vowels before each U+0301, which uses no parser code, agrees with the marked syllables
  and the spelling of every claim.

## Reading of samples

| Attempt | Sample                                                                  | Result                       |
| ------- | ----------------------------------------------------------------------- | ---------------------------- |
| 1       | 149 claims, Python `random` over rows, seed 2027                        | no wrong claim in the sample |
| 2       | 149 claims, `checks.sample_claims(export, 149, seed=2027)`, final build | no wrong claim in the sample |

Between the attempts, a count of the characters of all forms found four wrong claims outside the sample (a
Latin letter, a digit or a bracket inside a word). The parser was changed to reject such lines.

With no error in 149 claims, the share of wrong claims is below 2% at 95% confidence (the spec's bound).

Also read: up to five rejected lines of every reason, and up to five records of every claim kind and number of
stress marks.

## Limits

- The reading compares a claim with its raw line. Whether the source stresses a word correctly is not checked.
- 19 words carry three or four options. Some are long foreign names, where the marks may not be alternatives.
  The publisher's rule is kept until sources are compared.
