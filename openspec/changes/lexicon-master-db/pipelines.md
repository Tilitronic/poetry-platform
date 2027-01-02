# Pipelines, every step

Claude designs each pipeline, writes the shared record shapes and the tests that judge a step, and reads the
result. OpenCode models implement. The tool is the series runner (`series.py`): one copy of the code for each
step, a test after it, one round of repair, and one branch that collects what passed. A second model reviews
each step. Designed with Claude Opus.

Who: **C** is Claude. Levels of OpenCode model: **cheap**, **normal**, **strong**. "Passes when" is the test
written before the step starts. Steps with the same "needs" run side by side.

## Start

| #   | Step                                                                           | Who | Needs    | Passes when                            |
| --- | ------------------------------------------------------------------------------ | --- | -------- | -------------------------------------- |
| 1   | Commit and push the merge, the image change and this plan                      | C   | approval | hooks pass                             |
| 2   | Package skeleton, fixed tool versions, record models (version 0), table layout | C   | 1        | models and layout agree                |
| 3   | Tests and short sample lines for P0                                            | C   | 2        | each test fails before the code exists |

## P0 Foundation

| #   | Step                                     | Who    | Needs   | Passes when                                                               |
| --- | ---------------------------------------- | ------ | ------- | ------------------------------------------------------------------------- |
| 4   | Text clean-up (normalise)                | normal | 3       | й and ї never read as stress; apostrophes unified; capitals kept          |
| 5   | Download and raw-file check              | normal | 3       | a broken download leaves nothing; a changed file stops the run            |
| 6   | Writer and record counts                 | normal | 3       | a crash leaves no output; counts add up; too many rejections stop the run |
| 7   | Grammar-tag check (UD, LexInfo)          | cheap  | 3       | an unknown value stops the run and is named                               |
| 8   | Checks over a whole data set             | normal | 6       | each damaged sample fails its own check                                   |
| 9   | One command that builds everything       | strong | 5, 6, 8 | two toy sources build; a second run does nothing                          |
| 10  | Read the result; build twice and compare | C      | 4 to 9  | same content both times                                                   |

## P1 Pilot: the lang-uk stress list

| #   | Step                                                 | Who    | Needs    | Passes when                                         |
| --- | ---------------------------------------------------- | ------ | -------- | --------------------------------------------------- |
| 11  | Download and describe the file                       | C      | 10       | every number in the description comes from a script |
| 12  | Separate line counter                                | cheap  | 11       | known counts on the sample                          |
| 13  | Parser                                               | normal | 11       | phrases, two marks, stray endings and `*^#` handled |
| 14  | Rebuild lines from records; draw the check sample    | normal | 13       | every accepted line rebuilds exactly                |
| 15  | Benchmark script                                     | cheap  | 13       | known score on a toy set                            |
| 16  | Full run, read 149 records, measure speed and memory | C      | 12 to 15 | no wrong record in 149                              |

## P2 Ukrainian sources

| #   | Step                                                               | Who    | Needs     | Passes when                                             |
| --- | ------------------------------------------------------------------ | ------ | --------- | ------------------------------------------------------- |
| 17  | VESUM parser                                                       | normal | 16        | every form of a sample word is read                     |
| 18  | VESUM tag table to UD                                              | strong | 16        | matches Claude's written UD rules                       |
| 19  | Compare with the UD treebank                                       | normal | 17, 18    | finds a planted wrong tag; counts extra readings        |
| 20  | Full run; freeze record version 1                                  | C      | 19        | 149 records clean                                       |
| 21  | Stress trie parser                                                 | cheap  | 20        | known words give known stress                           |
| 22  | Heteronym dictionary parser                                        | cheap  | 20        | both stresses of `за́мок/замо́к` kept                     |
| 23  | English Wiktionary parser (Ukrainian)                              | strong | 20        | forms, IPA and senses read; large file in little memory |
| 24  | Its tag table                                                      | normal | 23        | only allowed UD values                                  |
| 25  | СУМ-11 parser                                                      | normal | 20        | headword stress read                                    |
| 25a | Грінченко from Wikisource: check the text keeps stress, then parse | normal | 20        | stress found, or the source is set aside                |
| 26  | Full runs, a description and a sample check for each               | C      | 21 to 25a | each passes the 149 rule                                |
| 27  | Join: attach records to words (four outcomes)                      | strong | 26        | `за́мок` and `замо́к` never merged                        |
| 28  | Classes of disagreement                                            | normal | 27        | one source family counts once                           |
| 29  | Report of the trial join                                           | cheap  | 28        | counts add up                                           |
| 30  | Run on 500 hard words; correct the master design                   | C      | 29        | every outcome explained                                 |

## P-held Test sets

| #   | Step                                                    | Who    | Needs | Passes when                 |
| --- | ------------------------------------------------------- | ------ | ----- | --------------------------- |
| 31  | Guard: test data never enters a build                   | cheap  | 10    | a build that names it stops |
| 32  | Scorer with confidence ranges                           | normal | 10    | known answers reproduced    |
| 33  | New unseen sentence set for the stress test             | C      | 10    | texts used nowhere else     |
| 34  | First Polish stress test set from the exception classes | C      | 10    | each class has a source     |

## P3 Polish and English

| #   | Step                                         | Who            | Needs    | Passes when                  |
| --- | -------------------------------------------- | -------------- | -------- | ---------------------------- |
| 35  | Test how SGJP splits words such as `byliśmy` | C              | 30       | decision written             |
| 36  | SGJP parser                                  | normal         | 35       | sample forms read            |
| 37  | SGJP tag table                               | strong         | 36       | matches the Polish UD rules  |
| 38  | Compare with the Polish treebank             | normal         | 37       | finds a planted wrong tag    |
| 39  | Polish Wiktionary parser                     | normal         | 35       | IPA read                     |
| 40  | English Wiktionary parser (Polish words)     | cheap          | 35       | same code as step 23         |
| 41  | CMUdict parser                               | cheap          | 30       | stress read for sample words |
| 42  | Full runs and sample checks                  | C              | 36 to 41 | each passes the 149 rule     |
| 43  | **Gate 1:** review of all sources            | C, Opus, owner | 42       | you approve                  |

## P4 Master database

| #   | Step                                             | Who      | Needs  | Passes when                              |
| --- | ------------------------------------------------ | -------- | ------ | ---------------------------------------- |
| 44  | Load all records                                 | normal   | 43     | counts equal the sources                 |
| 45  | Words, readings and links between them           | strong   | 44     | nothing merged by spelling alone         |
| 46  | Attach stress and sound with their evidence      | strong   | 45     | no value without a record                |
| 47  | Disagreements and decision rules                 | strong   | 46     | same input, same decision                |
| 48  | Exports filtered by licence, with credits        | normal   | 47     | a release export holds nothing forbidden |
| 49  | Measurements                                     | normal   | 47     | damaged database fails them              |
| 50  | **Gate 2:** run the test sets once; final review | C, owner | 48, 49 | the bars of `design.md`                  |

## PB Stress from scanned books (sandboxed)

Built in a small separate repository with made-up pages only; the sandbox has no access to your drives.

| #   | Step                                                                        | Who      | Needs     | Passes when                               |
| --- | --------------------------------------------------------------------------- | -------- | --------- | ----------------------------------------- |
| 51  | Sandbox repository and its environment                                      | C        | 2         | a test step runs inside                   |
| 52  | Read words and boxes of a page                                              | cheap    | 51        | boxes of a made-up page found             |
| 53  | Draw made-up pages with known marks                                         | normal   | 51        | marks where asked                         |
| 54  | Find every letter (OCR letter positions)                                    | strong   | 52, 53    | each letter within its box                |
| 55  | Mark detector by shape (acute and grave)                                    | normal   | 54        | `й` is not a mark; two marks are rejected |
| 56  | Small model for each vowel, `і` apart                                       | normal   | 54        | finds the mark that replaces the dot      |
| 57  | Dictionary entries and endings                                              | normal   | 52        | `-ру́ю` kept as an ending                  |
| 58  | Scorer                                                                      | normal   | 51        | known answers reproduced                  |
| 58a | Try more local readers: RapidOCR, PaddleOCR, Surya, Kraken, tuned Tesseract | C        | 53, 58    | each scored on the same pages             |
| 59  | Combine two local readers of different kinds; agreement is accepted         | C        | 55 to 58a | disagreements are listed, not guessed     |
| 60  | Choose on development pages; one test run; you check 40 words               | C, owner | 59        | no wrong stress on the test pages         |

## PL Publications: heteronyms, free variants, new words

Runs beside the others. Steps 63 to 66 get their detailed pipeline after step 62 shows what can be collected.

| #   | Step                                                                    | Who           | Needs | Passes when                       |
| --- | ----------------------------------------------------------------------- | ------------- | ----- | --------------------------------- |
| 61  | Search for sources                                                      | C, OpenCode   |       | partly done                       |
| 61a | New words: read the material in the local library, then search for more | C, OpenCode   |       | each source listed with its terms |
| 62  | Register and collect publications                                       | normal        | 9     | only allowed sites                |
| 63  | Reading guide and practice set; you judge border cases                  | C, owner      | 62    |                                   |
| 64  | Measure the readers on unseen pages                                     | C             | 63    | error rate under the bar          |
| 65  | Read in checked batches                                                 | normal, cheap | 64    | a bad batch is rejected           |
| 66  | **Gate:** error rates and licences                                      | C, owner      | 65    | you approve the export            |

## Rules for every pipeline

- A step starts from committed code. Its tests are written before it and it may not change them.
- A step runs its own tests; the pipeline then runs all tests whose code exists; the end runs everything, with
  style, types and a scan for secrets.
- One repair round, two steps at a time, no network and no downloaded data inside a step.
- Token limit of a step (arbitrary, from past runs of 48k to 378k): cheap 120k, normal 200k, strong 350k.
- Sandboxed steps get no automatic review, so Claude reads every change.
- Sample lines in tests are few and short: the repository is public. No СУМ-11 definitions.
- Full runs on real data are Claude's. Each fault found becomes a sample and a new step.

## Why these limits

The saved series states on 2027-01-02 hold 54 steps: 27 merged, 7 failed, 7 were blocked, 3 broke the series
check and 10 ended otherwise or had not finished.
