# Legacy modules against the new architecture

Status: analysis, 2026-12-23. Not a decision record: proposals here need approval before they change
[`architecture.md`](../architecture.md).

Compared: `poetry-platform` at `1f883ef` and six public predecessors, read at these commits.

| Repository                                                                         | Commit    | What it is                                                                      |
| ---------------------------------------------------------------------------------- | --------- | ------------------------------------------------------------------------------- |
| [VerseSense](https://github.com/Tilitronic/VerseSense)                             | `01561a6` | First Python stress and NLP code. All 38 commits are also in `ua-stress-engine` |
| [ua-stress-engine](https://github.com/Tilitronic/ua-stress-engine)                 | `1ed518c` | Ukrainian dictionary, IPA (Rust), ML model, npm and PyPI packages               |
| [pl-stress-engine](https://github.com/Tilitronic/pl-stress-engine)                 | `0efb993` | Polish stress rules, exceptions, IPA (Rust/WASM)                                |
| [ipa-poetry-engine](https://github.com/Tilitronic/ipa-poetry-engine)               | `7bc6179` | Rhyme, rhythm, pause and echo analysis (Rust/WASM), corpus baselines            |
| [VerseSenseFrontendWebApp](https://github.com/Tilitronic/VerseSenseFrontendWebApp) | `6fed7a4` | The working application (Vue, Quasar, CodeMirror 6)                             |
| [songDataAnalyzer](https://github.com/Tilitronic/songDataAnalyzer)                 | `669abc2` | Small lyrics word-count experiment                                              |

`song-data-processor` holds only a README and a licence, so it is not a module.

## Summary

1. **The new design targets the right problems, but almost none of it exists yet.** The Phonetic Atlas works. The
   tokenizer, state and command bus are first versions. Stress, IPA, pattern analysis, storage, API and analytics are
   absent or contain only a docstring.
2. **The legacy linguistic engines cover what W1 and W2 describe, but are not accurate enough to adopt.** Keep their
   interfaces, test cases and lessons; redesign the word database, transcription, stress prediction and rhyme (§3).
3. **Two guarantees of the Orchestrator do not hold in the current code:** a late result can overwrite newer text's
   stress, and an automatic result can overwrite the author's choice.
4. **Four problems are not covered by the plan:** the source and memory cost of the stress dictionary, output size of
   the analysis, rhyme quality, and worker failure.
5. **One statement in the plan cannot work as written:** the stress index cannot be "compiled from the Phonetic
   Atlas". The atlas holds sound features, not words.

## 1. Module mapping

Paths starting with `src/` or named without a repository belong to VerseSenseFrontendWebApp, except the dictionary,
training and `packages/` rows, which belong to `ua-stress-engine`.

Verdicts: **adopt** (reuse the code), **replace** (same job, new design), **drop**, **gap** (no place in the plan).

| Legacy module                                                                  | Place in the new architecture        | State there now                                     | Verdict                                                                                           |
| ------------------------------------------------------------------------------ | ------------------------------------ | --------------------------------------------------- | ------------------------------------------------------------------------------------------------- |
| Ukrainian lookup, `ua-stress-engine/crates/core/src/dict.rs`                   | W1, Rust FST index                   | Absent; `stress-lang-core` was removed in `f4362d9` | **Replace** data and memory layout (E1, P4); keep the lookup interface as input                   |
| Ukrainian IPA, `crates/core/src/pipeline.rs`                                   | W2, IPA engine                       | Absent                                              | **Redesign** the rules (E2); keep the pass structure and test cases                               |
| Polish stress and IPA, `pl-stress-engine/crates/core`                          | W1 and W2; Polish is not named there | Absent                                              | **Redesign** voicing and stress of inflected forms (E2, E3); name Polish in the plan              |
| English stress, `src/services/stress/enStressService.ts` (CMU, then a web API) | None                                 | Absent                                              | **Gap**                                                                                           |
| ML model, `packages/ua-stress-ml`                                              | W1, LightGBM ONNX                    | Absent                                              | **Replace** (E4)                                                                                  |
| Dictionary build, `src/data_management` (Python)                               | None                                 | Absent                                              | **Replace** (E1); the plan has no owner for lexicon data                                          |
| Model training, `src/stress_prediction`                                        | None                                 | Absent                                              | Keep in its own repository, consume a versioned artifact                                          |
| First transcriber and pipeline, `VerseSense/src/nlp`                           | None                                 | Absent                                              | **Drop**: marked as a draft, superseded by the Rust crate                                         |
| Language detection, `src/services/languageDetection`                           | W1, `eld` or `tinyld`                | Absent                                              | **Replace** the detector, **adopt** the script and line rules (P5)                                |
| Rhyme, rhythm, echo, pause, `ipa-poetry-engine/engine/crates/core`             | W2, patterns analyzer                | Absent                                              | **Replace** rhyme pairing and output (P6, P7); review rhythm, pause and echo against marked poems |
| Second rhyme analyzer, `src/services/phonetic/rhyme` (TypeScript)              | W2, patterns analyzer                | Absent                                              | **Drop** after moving useful test cases                                                           |
| Sound features: `phonemes.json`, `ua_phonemes.json`, `PhonemeRegistry.ts`      | Phonetic Atlas (§5)                  | **Works**, TS and Python loaders with parity tests  | **Replace** by the atlas (P8)                                                                     |
| Document and token model, `src/model`                                          | Lezer, line atoms                    | Regex tokenizer, `LineAtom` with string fields      | **Replace**                                                                                       |
| State, `src/stores/poetry.ts` (1,743 lines)                                    | Orchestrator and Signia              | First version                                       | **Replace**                                                                                       |
| Editor, `poetryEditorExtension.ts`                                             | `@poetry/editor-engine`              | View and formatting filter with tests               | **Replace**, reuse behaviour rules                                                                |
| Worker wrapper, `phoneticEngineBackend.ts`                                     | W1, W2                               | No workers                                          | **Gap**: failure handling is not described (P9)                                                   |
| Storage in `localStorage`                                                      | IndexedDB delta sync                 | Absent                                              | **Replace** (P2)                                                                                  |
| Phonetic panel, legend, SVG export                                             | `visualizer-2d`                      | Draws a fixed placeholder figure                    | **Replace**; SVG export is a **gap**                                                              |
| Interface translations, spelling check (LanguageTool)                          | None                                 | Absent                                              | **Gap**: decide whether they stay in scope                                                        |
| Corpus baselines, `ipa-poetry-engine/corpus-baselines`                         | §6 describes per-poem metrics only   | Docstrings only                                     | **Gap**: metrics need reference values                                                            |
| `songDataAnalyzer`                                                             | Analytics, loosely                   | Absent                                              | **Drop**; word counts are easy to redo                                                            |

The API, accounts, publishing platform and 3D view have no working legacy counterpart. They are new scope, not a
migration.

## 2. Old problems and whether the plan solves them

Verdicts describe the _plan_; the last column describes the _code today_.

| #   | Old problem                                    | Plan                                            | Code today            |
| --- | ---------------------------------------------- | ----------------------------------------------- | --------------------- |
| P1  | Late results overwrite newer state             | Solves, if every write raises the revision      | **Fails**             |
| P2  | Manual stress is lost or moves to another word | Partly: stable IDs required, source not defined | Not built             |
| P3  | Author's choice against automation             | Solves by priority                              | **Fails**             |
| P4  | Stress dictionary is heavy and slow to start   | **Does not solve**                              | Not built             |
| P5  | Wrong language for single words                | **May get worse**                               | Not built             |
| P6  | Analysis freezes the application               | Partly: moves the cost off the main thread      | Not built             |
| P7  | Rhyme groups are not useful                    | **Not addressed**                               | Not built             |
| P8  | Several phoneme tables disagree                | Solves, after a notation rule                   | Atlas works           |
| P9  | Workers hang, crash and retry                  | **Not addressed**                               | Not built             |
| P10 | Ambiguous words need context                   | Partly: shows the ambiguity                     | Not built             |
| P11 | Contract drift between modules                 | Partly                                          | Contract is too loose |

### P1. Late results overwrite newer state

_Evidence._ The old store needed three separate protections: `_asyncStressPassSeq`, `analysisRunSeq` and a comparison
of the word text. They were added in fixes such as `dab9c7e` and `0f1a7e8`.

_Plan._ One write point with a revision check is the right answer.

_Test._ `Orchestrator.insertLine` on an existing line changes the text but does not raise `revisionId`. A result
computed for the old text at the same revision was then accepted for the new text.

_Needed._ Raise the revision inside the state on every text change, and make direct atom writes impossible outside the
Orchestrator. Use a revision per line, so typing in one line does not discard results for the others.

### P2. Manual stress is lost or moves to another word

_Evidence._ Annotations were matched by line and word position, then by word text (`rebuildDocument`, `poetry.ts:644`).

_Test._ The original function was run on two lines that both contain «замок», with stress set by hand to 0 and 1.
After an empty line was added on top, the first word had stress 1 and the second had none. Nothing warned the author.

_Plan._ Stable token IDs would fix this, but §1 says Lezer produces them. Lezer produces a syntax tree; `ChangeSet`
belongs to CodeMirror, and neither assigns lasting token IDs or a `revision_id`.

_Needed._ Keep IDs in a CodeMirror state field and move them through each `ChangeSet`. Define what happens when a word
is split, joined, pasted, undone or loaded again. Save the text and annotations in one transaction. The old version
silently deleted annotations on a format change, so the open question on `schemaVersion` must be closed first.

### P3. Author's choice against automation

_Plan._ The order "user, then MarkPoetry, then automatic" is correct.

_Test._ `CommandBus` sorts only commands waiting in the queue. After a user command had finished, an automatic result
with the same revision replaced the user's stress.

_Needed._ Store the source with each value (`stressSource`) and compare it on write. `LineAtomValue.stress` is
one string per line, so today it cannot hold a source per word.

### P4. Stress dictionary is heavy and slow to start

_Evidence._ The published `ua-word-stress-wasm` 0.5.2 holds about 3.0 million forms in a 16.0 MB file. In Node 24 its
start took 3.5 s and WASM memory grew from 17 MB to **924 MB**. Lookups are then fast: 2,000 took 160 ms.

_Plan._ A finite-state index is a good direction, but two things are missing:

- §2 says the index is compiled from the Phonetic Atlas. It needs a word list with stresses, senses and grammar. That
  source exists in `ua-stress-engine` and is not mentioned.
- There is no limit for download size, start time or memory.

_Needed._ Name the lexicon as a separate versioned asset with its licences: one main source is CC BY-SA 4.0, and one
text dictionary is listed only as "see upstream". Build a prototype index from the old data and measure it before
choosing the format. Keep definitions and grammar in a second file, loaded on demand.

### P5. Wrong language for single words

_Evidence._ The old code added script rules and whole-line detection because short words such as "co" and "to" were
assigned wrongly (`2272b5e`).

_Plan._ `eld` or `tinyld` identifies the language **per token**, which returns to the problem.

_Test._ Three public-domain poem fragments; correct answers:

| Detector            | Ukrainian words / lines | Polish words / lines | English words / lines |
| ------------------- | ----------------------- | -------------------- | --------------------- |
| `eld` 2.1.1 (large) | 19 of 57 / 13 of 16     | 44 of 59 / 8 of 8    | 48 of 72 / 12 of 12   |
| `tinyld` 1.3.4      | 23 of 57 / 15 of 16     | 39 of 59 / 8 of 8    | 37 of 72 / 11 of 12   |
| `franc` (old)       | 10 of 57 / 7 of 16      | 16 of 59 / 7 of 8    | 13 of 72 / 5 of 12    |

The detectors were not limited to the three supported languages, which would improve them. The sample is small.

_Needed._ Detect by script first, then by line, then by document. Use a single word only when its letters decide.

### P6. Analysis freezes the application

_Evidence._ Before `7bc6179`, the engine compared all pairs of sound sequences. Commits `ca5b6bd` and `0f1a7e8` in the
application worked around the resulting freezes.

_Test._ Native release build, Ukrainian text. Lines above 16 repeat the same 16, which raises the number of matches.

| Lines | Before the fix     | After the fix | Memory after | JSON after |
| ----- | ------------------ | ------------- | ------------ | ---------- |
| 8     | 9.3 s, 1.1 GB      | not measured  |              |            |
| 16    | over 40 s, stopped | 0.02 s        | 10 MB        | 1.0 MB     |
| 100   | over 40 s, stopped | 0.61 s        | 140 MB       | 18 MB      |
| 200   | not run            | 2.4 s         | 535 MB       | 64 MB      |
| 400   | not run            | 13.4 s        | 2.1 GB       | 237 MB     |

_Plan._ A worker keeps typing smooth, and transferable arrays avoid the large JSON. A 500 ms debounce only delays the
work: it does not limit it. A ring buffer does not help either, because the cost is in the number of pairs.

_Needed._ Set limits for a normal and a long poem. Compare line endings and nearby lines first, keep only the best
matches per word, and make a running analysis cancellable.

### P7. Rhyme groups are not useful

_Test._ For a 16-line fragment of Shevchenko's «Заповіт» the current engine found 1,352 pairs and put **all 55 words
into one group**. Weak pairs link everything together.

_Plan._ It describes windows and matrices, but not what counts as a rhyme or how quality is checked.

_Published work._ [RhymeTagger](https://arxiv.org/html/2604.08156v1) learns rhymes from a corpus without marked data and
links line ends only. Its agreement with people (F1) is 0.91 for Czech, 0.81 for Russian and 0.76 for Slovene, while two
people agree with each other at 0.90, 0.96 and 0.88. So the target is agreement between people, not 100%. No confirmed
measurement for Ukrainian or Polish was found, and internal rhyme has no published score.

_Needed._ A small set of poems with rhymes marked by a person, agreed measures, and a comparison of the old engine
with any new algorithm. Do this before writing the new analyzer.

### P8. Several phoneme tables disagree

_Evidence._ The old projects hold at least three feature tables, and the application had two Ukrainian phonetic engines.

_Plan._ One atlas for all languages solves this.

_Test._ Across 10,001 Ukrainian words the old engine produced 74 different symbols. Ten were missing from the atlas,
2.5% of all sounds. All ten are affricates written without a tie bar: `tʃ` is missing, `t͡ʃ` is present. The Polish
engine writes `t͡ʂ`, while the atlas has `ʈ͡ʂ`.

_Needed._ One notation rule and a converter at the engine boundary, with a test that every symbol an engine can
produce exists in the atlas. An unknown symbol must be an error, not a silent zero.

### P9. Workers hang, crash and retry

_Evidence._ `phoneticEngineBackend.ts` has start and analysis timeouts, one retry and a permanent stop after three
crashes. Commits `9946376` and `e4ea24f` explain silent hangs caused by already-decompressed files and a missing WASM
file answered with an HTML page.

_Plan._ It does not mention worker failure. The direct W1 to W2 channel makes this harder: if W1 stops, W2 waits and
the main thread sees nothing.

_Needed._ States for each worker (starting, ready, failed), timeouts, one restart, and a visible reduced mode. Check
file type and hash when loading. Editing and saving must work with both workers down.

### P10. Ambiguous words need context

_Evidence._ In the same fragment, 12 of 45 different words have more than one possible stress, so this is common.

_Plan._ Yellow marks and `stressVariants` show the choice, as the old application did. Nothing chooses by context, and
the ML model does not help because it works on unknown words.

_Needed._ Keep the choice with the author. Later, rank variants by grammar and by the metre of the poem, and measure
how many clicks this saves.

### P11. Contract drift between modules

_Evidence._ The old Rust engines generated types from JSON Schema and checked them in CI. That worked and is worth
keeping.

_Plan._ It specifies Protobuf and Buf; the repository uses JSON Schema. In
`packages/data-contracts/schemas/contract.json`, `linesMap` and `metrics` are plain objects without fields, so any
content passes.

_Needed._ Choose one. JSON Schema is the simpler choice: it is already in both code bases and the plan sends JSON anyway.
Then describe the line, token, stress source and language fields.

### Found on the way

The tokenizer splits a word that already carries a stress mark: «за́мок» becomes `за`, `́`, `мок`. Ukrainian texts are
often pasted this way. Allow combining marks (`\p{M}`) inside words, and decide whether such a mark sets the stress.

## 3. Accuracy of the legacy engines

Added after measuring the engines instead of relying on their documentation.

### E1. The word database is unreliable

The original pipeline was run unchanged on 1/40 of the word families from all four sources.

- **Grammar is attached to the wrong words.** 37,485 forms had features before export; afterwards 113 words held all of
  them. In the published package 52 of 39,999 sampled words have features, and 45 of those contradict themselves.
- **88.9% of sampled words have no known part of speech.**
- **Two sources are one.** The text dictionary and the trie share the same 2,780,821 words and 99.97% of stresses, so
  their agreement proves nothing.
- **No provenance.** A row does not say which source it came from, so conflicts cannot be reviewed.
- **Silent loss.** A missing source does not stop the build. The text parser drops 84.9% of its form and stress pairs,
  hidden only because the trie carries the same data.
- **Ambiguity is assigned per lemma:** 24.0% of rows are flagged, while 4.0% have a form that is really ambiguous.
- **The web export turns `й` into `и` and `ї` into `і`,** which merges words such as «іду́ть» and «ї́дуть».
- **Licences are unresolved.** The main stress dictionary repository states no licence for its data.

_Needed._ One row per source claim with source, version and raw text; one tested normalisation; conflicts in their own
table; input equals accepted plus rejected for every source; all products built only from this database.

### E2. Transcription has systematic errors

Compared with WikiPron after merging notation differences. Part of the remaining gap is convention, not error.

| Engine    | Words  | Phoneme error | Ignoring one convention           |
| --------- | ------ | ------------- | --------------------------------- |
| Ukrainian | 17,023 | 16.2%         | 6.8% without the `e`/`ɪ` contrast |
| Polish    | 16,555 | 8.5%          | 3.9% without palatal marks        |

- **Ukrainian:** consonants are not marked soft before `і`: «ніс», «тіло», «дід». A code comment states the wrong rule.
- **Polish:** `w` is treated as voicing the consonant before it, so `kwiat` becomes `ɡvʲjat` and `twój` becomes `dvuj`.
  The norm is `kfjat` and `tfuj`. HTML markup also leaks into some transcriptions.

_Published work._ Models trained on the Montreal Forced Aligner dictionaries report word error of
[0.77% for Polish](https://mfa-models.readthedocs.io/en/latest/g2p/Polish/Polish%20MFA%20G2P%20model%20v2_0_0a.html) and
[5.94% for Ukrainian](https://mfa-models.readthedocs.io/en/latest/g2p/Ukrainian/Ukrainian%20MFA%20G2P%20model%20v2_0_0a.html)
on held-out words of the same dictionaries. They use other phone sets than the table above, so the numbers are not
comparable. Nothing was run here. They are useful as a second opinion that points to words worth checking.

_Needed._ Explicit rules with a source for each, a marked test set per language, and a stated transcription level.

### E3. Polish stress is copied wrongly to inflected forms

The distance from the end is kept when an ending adds a syllable: `uniwerSYtetu` instead of `uniwersyTEtu`,
`ryZYkami` instead of `ryzyKAmi`, both reported as `exact`. Of 11,889 forms with case endings, 400 are stressed on the
third syllable from the end or earlier; all 25 inspected look wrong, but no native speaker checked them.

### E4. The LightGBM stress model

- **The published 99.44% was measured on training data,** after the final refit on all rows. The project's own
  validation split by lemma gave about 89.5%.
- **It is heavy.** In Chromium: 17 s to start, 2.3 GB of page memory, 3 ms per word.
- **Its labels come from E1,** and words with two marks are trained on the first mark only.
- **Small character networks were trained as a comparison,** on words split by family (shared first six letters):

| Model                      | Size    | Unseen families | Hand-checked words | Start | Page memory | Per word |
| -------------------------- | ------- | --------------- | ------------------ | ----- | ----------- | -------- |
| Two-layer GRU, 64 units    | 0.11 MB | 88.1%           | 155 of 195         | 9 ms  | 75 MB       | 3.6 ms   |
| Two-layer GRU, 160 units   | 0.67 MB | 90.1%           | 158 of 195         | 22 ms | 90 MB       | 21 ms    |
| Three-layer GRU, 288 units | 3.6 MB  | 88.7%           | 152 of 195         | –     | –           | –        |

The legacy LightGBM setup (its 132 features and parameters) was retrained on the same split for up to 900 rounds. It
reached **85.5%** on unseen families and 154 of 195 hand-checked words, with a 247 MB model file. The networks are better
by 2.6 points (95% interval 2.1 to 3.2) and 4.6 points (4.1 to 5.1). On the hand-checked words all are about equal.
LightGBM was still improving slowly when it stopped, so more rounds could narrow the gap a little.

An empty page used 57 MB. Timings were taken while other jobs ran, so they are pessimistic. The network ran as plain
JavaScript without a runtime; training without padding should roughly halve its time per word.

### E5. A compact dictionary works

A finite-state index (`fst`) of 2,758,403 forms takes 2.7 MB, 1.7 MB compressed. In Chromium it started in 37 ms with
89 MB of page memory, against 4.4 s and 910 MB for the old WASM dictionary. All 20,000 sampled lookups were correct.
It holds stress positions only; grammar and senses need a second file. A search for other index formats found no
published browser measurement at this size, so these figures come only from our own test.

### E6. In running text, ambiguity matters more than unknown words

The main text dictionary was checked on the 1,026 stressed sentences of the
[lang-uk benchmark](https://github.com/lang-uk/ukrainian-tts-preprocessing) (9,425 words of two or more syllables).

| Result                                     | Share |
| ------------------------------------------ | ----- |
| One stress in the dictionary, correct      | 78.7% |
| Several possible stresses, context decides | 14.7% |
| Not in the dictionary                      | 5.9%  |
| One stress in the dictionary, wrong        | 0.7%  |

- Always taking each ambiguous word's most frequent stress would fix at most 1,101 of 1,391 cases, because that figure
  was computed on the same sentences. The rest need grammar, context or metre.
- The dictionary lacks basic pronouns (`її`, `йому`, `ними`, `нами`, `ньому`) and lists `його` with one stress, which is
  wrong in 36 places. A short reviewed list fixes this at once.

_Needed._ Work on context before improving the model for unknown words, and use this benchmark as a gate.

## 4. Proposed order of work

This is input for planning, not a plan. The measurements above are introductory. The word database and every other
legacy engine will be reworked inside `poetry-platform` after a systematic design of its own.

1. Correct the plan: dictionary source, token IDs, language detection, contract format, worker failure.
2. Fix P1, P3 and the tokenizer, each starting from a failing test. These are small.
3. Define the token contract, including language, stress and stress source.
4. Build the new word database (E1), then its index with limits for size, start time and memory (E5).
5. Rework the Ukrainian and Polish rules (E2, E3) against marked words and connect them through one worker and one
   notation. This gives a first complete path from text to stress and IPA. Retrain the stress model after step 4.
6. Mark a rhyme test set, then decide what to keep from `ipa-poetry-engine`.
7. Leave the API, publishing and 3D view until step 5 works for a real poem.

One worker is enough for step 5. Split it into W1 and W2 when measurements show a need.

## 5. Limits of this analysis

- Section 2 used Node and native builds. Only the dictionary and stress models in section 3 were timed in Chromium.
- P2 ran the original function outside the application, with the surrounding state replaced by plain objects.
- The author application is locked to `ipa-poetry-engine` 0.2.2. The timings compare the source before and after
  `7bc6179` (0.2.3), not the published 0.2.2 package.
- Stress accuracy was measured against dictionaries. How often the dictionaries themselves are wrong is unknown.
- The full word database was not rebuilt; loss figures come from the 1/40 sample.
- None of the repositories had open issues, so problems come from code, commit history and the tests above.
