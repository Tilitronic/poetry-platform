Each task is done when its acceptance lines hold and `pixi run test` passes. `after:` names what blocks it.

## 0. Foundation

- [x] 0.1 Commit the open merge, the image cleanup and this change on `master-db-assembling`: pipeline
      worktrees start from a commit.
- [x] 0.2 `packages/lexicon-data` skeleton, written by Claude: environment with all dependencies, contract
      models (version 0) and Arrow schema, source declaration and check scripts of pipeline V1. Then the V1
      study series drafts `DATA.md`, samples and tests, and Claude reviews them (`pipelines.md`). after: 0.1
- [x] 0.3 Pipeline V1, tasks V1.1 to V1.9: the stress list travels from the raw file to the export, with
      normalisation, raw-file check, accounting, round trip, score script and build record. after: 0.2 - A changed
      or unrecorded raw file stops the build; counts that do not add up fail the run.
- [x] 0.4 Lessons of the legacy data work (owner, 2027-01-02): why it failed or struggled, from its code and
      history, each finding with its evidence and its place in this design (`legacy-lessons.md`). Before the V1
      code series. after: 0.1

## 1. Step 1: sources (level L1)

- [x] 1.1 Pilot `uk-stress-txt` end to end: download, `DATA.md`, parser, round-trip check, sample check.
      after: 0.3 - Also measured: the list in `design.md`, decision 9.
- [x] 1.2 `uk-vesum` with its UD tag table, checked against UD IU (train, dev). after: 1.1
- [x] 1.3 Freeze contract version 1 and the Ukrainian UD profile. after: 1.2
- [ ] 1.4 `uk-stress-trie` and `uk-heteronyms`. after: 1.3
- [ ] 1.5 `uk-enwiktionary` with its UD tag table. after: 1.3
- [ ] 1.6 `uk-sum11`. after: 1.3
- [ ] 1.7 Trial merge of about 500 difficult words (`замок`, `орган`, `насипати`, `голови`) to test the
      database design before Polish and English depend on it. after: 1.4, 1.5, 1.6
- [ ] 1.8 Held-out data: both stress benchmarks and UD test parts, with the guard that keeps them out of a build; the new
      unseen sentence set, and a first Polish stress test set from the exception
      classes. after: 0.2
- 1.9 removed: syllable division is not part of this change (owner, 2027-01-02).
- [ ] 1.10 `pl-sgjp` with the Polish UD profile, checked against UD PDB; first test how it splits
      `zrobiłbym` and `byliśmy`, which may need a table of word parts. after: 1.7
- [ ] 1.11 `pl-plwiktionary` and `pl-enwiktionary`. after: 1.10
- [ ] 1.12 `en-cmudict`. after: 1.7
- [ ] 1.13 Stress from Погрібний's dictionary: pipeline B (sandboxed, made-up pages), two local readers that must agree, test pages drawn once,
      one measured run on real pages. after: 1.3 - Passes the precision bar of `design.md`, decision 12, or its
      claims stay out.
- [ ] 1.14 `uk-hrinchenko`: public domain; check that the Wikisource text keeps stress, then parse. after: 1.3
- [ ] 1.G Gate 1: independent review of every `DATA.md`, parser and count; the Step 2 design is corrected to
      what the sources really contain, and the owner approves it. after: 1.7-1.12

## 1L. Publications: heteronyms, free variants and neologisms (level L2, beside Step 1)

- [ ] 1L.1 Source search: new stress, heteronym and neologism sources, and where publications can be collected
      from, starting with the new-word material in the local library. after: nothing
- [ ] 1L.2 Publication register and collection for the sources whose terms allow it. after: 0.2, 1L.1
- [ ] 1L.3 OCR trial on sample pages typed by hand, with a pass mark set before the run. after: 1L.1
- [ ] 1L.4 Guideline for reading a heteronym, a free variant and a neologism; practice set; the owner judges the border cases.
      after: 1L.2
- [ ] 1L.5 One test of the readers on unseen pages, with trap pages. after: 1L.3, 1L.4
- [ ] 1L.6 Reading in checked batches; claims go into the next database build. after: 1L.5
- [ ] 1L.G Gate: independent review of error rates and licences; the owner approves the export. after: 1L.6

## 2. Step 2: master database (level L2)

- [ ] 2.1 Load Ukrainian claims; build forms, lexemes and analyses. after: 1.G
- [ ] 2.2 Attach stress and pronunciation with their evidence. after: 2.1
- [ ] 2.3 Conflicts, their classes, and the resolution rules. after: 2.2
- [ ] 2.4 Exports with licence filtering and credits. after: 2.3
- [ ] 2.5 Evaluation, as fixed in `design.md`: attachment checks, benchmark, unseen set. after: 2.3
- [ ] 2.6 Polish, then English, into the same database. after: 2.5
- [ ] 2.G Gate 2: independent review of the database and the evaluation. after: 2.4, 2.6

The stress and syllable engine is the next change and starts after 2.G.
