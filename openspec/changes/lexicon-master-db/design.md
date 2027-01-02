## Context

- `architecture.md` describes a stress index for the editor (W1) and says it is compiled from the Phonetic Atlas.
  The atlas holds sound features, not words, so the index has to come from a word database. This change adds
  that database. `architecture.md` needs a section for it.
- `packages/stress-lang-core` was removed as an empty stub. The engine is a later change.
- The old pipeline (`ua-stress-engine`) is a source of ideas and one baseline, not of code
  (`docs/legacy-modules-analysis.md`). Its Git LFS files are built outputs (compiled dictionary, models,
  LMDB index), not source data.
- Word lists, test words and rules made by hand for the old project have many mistakes (owner). None is a source
  or a test set here. Lists such as the words with two equally correct stresses are collected again.
- The build machine has 19 GiB of memory. The data drive has 28 GB free. The Linux disk is a file on the
  system drive, so its real room is what that drive has free (33 GB on 2027-01-02), not the size it reports.

## Goals / Non-Goals

**Goals:** traceable data for Ukrainian, then Polish, then English; a described format for every source; a
master database of forms, grammar, stress and pronunciation; a measured comparison with what exists today.

**Non-Goals:** the stress and syllable engine, a new stress model, the browser export format, text-level
disambiguation of heteronyms.

## Sources

Checked on 2027-01-01 (addresses, sizes and licence notes; contents not yet studied).

| Id                | Source                                            | Gives                            | Licence of the data       | Family       | Download    |
| ----------------- | ------------------------------------------------- | -------------------------------- | ------------------------- | ------------ | ----------- |
| `uk-stress-txt`   | lang-uk/ukrainian-word-stress-dictionary          | stress, 2.93 M forms and phrases | none stated               | ULIF         | 72 MB       |
| `uk-stress-trie`  | lang-uk/ukrainian-word-stress                     | stress, heteronym tags           | code MIT, data not stated | ULIF         | 13 MB       |
| `uk-heteronyms`   | lang-uk/ukrainian-heteronyms-dictionary           | heteronyms                       | none stated               | ULIF         | 2 MB        |
| `uk-vesum`        | brown-uk/dict_uk, release 6.8.6                   | lemma and grammar of every form  | CC BY-NC-SA 4.0           | VESUM        | 18 MB       |
| `uk-enwiktionary` | kaikki.org, Ukrainian words of English Wiktionary | stress, IPA, grammar, senses     | CC BY-SA (to confirm)     | enwiktionary | 323 MB      |
| `uk-sum11`        | digitised 11-volume dictionary (СУМ-11)           | headword stress, meanings        | unclear                   | SUM-11       | 31 MB       |
| `pl-plwiktionary` | kaikki.org, Polish Wiktionary                     | IPA, hyphenation, grammar        | CC BY-SA (to confirm)     | plwiktionary | 138 MB      |
| `pl-enwiktionary` | kaikki.org, Polish words of English Wiktionary    | IPA, grammar                     | CC BY-SA (to confirm)     | enwiktionary | 131 MB      |
| `pl-sgjp`         | SGJP / PoliMorf tab files                         | lemma and grammar of every form  | BSD 2-clause              | SGJP         | under 50 MB |
| `en-cmudict`      | cmusphinx/cmudict                                 | pronunciation with stress        | free for any use          | CMU          | 4 MB        |
| `uk-pogribnyi`    | Погрібний, _Словник наголосів_ (scanned book)     | headword stress, some endings    | protected until 2064      | Погрібний    | local copy  |
| `uk-hrinchenko`   | Грінченко, _Словарь_ (1907–1909), Wikisource text | headwords, stress (to check)     | public domain             | Грінченко    | to measure  |

Measuring and checking only, never merged:

| Id                     | Source                                                           | Use                                                           | Licence               |
| ---------------------- | ---------------------------------------------------------------- | ------------------------------------------------------------- | --------------------- |
| `bench-uk-stress`      | lang-uk lexical stress benchmark, 1,026 sentences marked by hand | held-out stress test                                          | Apache-2.0 repository |
| `bench-uk-stressbench` | UK-StressBench v1, 2,921 sentences, heteronym sets               | held-out heteronym test, unseen here                          | CC BY 4.0             |
| `ud-uk-iu`             | UD Ukrainian IU                                                  | check the VESUM tag mapping (train, dev); grammar test (test) | CC BY-NC-SA 4.0       |
| `ud-pl-pdb`            | UD Polish PDB                                                    | the same for SGJP                                             | CC BY-NC-SA 4.0       |
| `ud-en-ewt`            | UD English EWT                                                   | reference                                                     | CC BY-SA 4.0          |

The three ULIF sources are built from one state dictionary ("Словники України"), so they are one witness.
Total download is under 1 GB.

Found on 2027-01-01 and still to be studied before any of them joins (1L.1 reports are in `artifacts/research/`):

- Free variants and heteronyms: Головащук, _Словник наголосів_ (2003, print); СУМ-20 online (no reuse licence
  found; same institute as the ULIF sources); articles on codified double stress.
- Speech with marked stress: `opentts-uk` (no licence stated), the `naholos` tagger (Apache-2.0), a stronger
  baseline for the later engine.
- Neologisms: dated corpora GRAC and UberText; the sites Мислово and Словотвір (reuse terms not established);
  printed dictionaries of new words.
- Polish: a CLARIN-PL speech corpus, WikiPron, eSpeak rules. No hand-checked Polish stress test set was found.
- Publications: OpenAlex and CORE to discover, OAI-PMH of Ukrainian journals to harvest; the national library
  and Diasporiana only after permission for automated collection.

## Decisions

### 1. A data package apart from the engine

`packages/lexicon-data` is Python, offline and heavy. The engine will be small and run in the browser. They
share only an export format. Rejected: putting the data work inside `stress-lang-core`, which would couple
the engine to parsers and licences.

```
packages/lexicon-data/
  pixi.toml  pixi.lock  workflow/Snakefile  config/config.yaml
  sources/<id>/   source.yaml (address, version, licence, credit, family)
                  manifest.tsv (date, size, SHA-256)  DATA.md (the measured description)
                  parse.py  tag_map.tsv  tests/
  src/lexicon_data/  contract.py  fetch.py  check_raw.py  write.py  normalise.py  ud.py  checks.py  build.py
                     evaluate.py
  rules/resolution.yaml
  THIRD_PARTY_DATA.md
$LEXICON_DATA_DIR/  downloads/<id>/<version>/  work/<id>/*.parquet  export/master.sqlite
```

One folder per source, including its own manifest, so pipelines for different sources never edit the same file.
The workflow finds sources by folder, and all dependencies (among them `ijson` and `marisa-trie`) are fixed
before the parsers start, so parallel work does not collide on shared files.

The layout follows a research template: Pixi for the environment, Snakemake for every derived file, fetch with
a checksum record, read-only raw files, and one config file with the unit and source of each threshold. The
other Python packages use `uv`; a second tool is the price of one command that rebuilds everything.

### 2. Claims first, then merge

Each parser writes one folder of Parquet tables for its source:

| File            | Columns                                                                                                                                                                                                                                      |
| --------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `record`        | `record_ref`, `raw_text`: each source line or entry, stored once                                                                                                                                                                             |
| `claim`         | `record_ref`, `item_ref`, `claim_kind`, `fragment`, `written`, `form`, `capitalised`, `lemma`, `source_lexeme_ref`, `source_homonym`, `gloss`, `upos`, `features`, `source_tags`, `syllable_count`, `marked_syllables`, `usage_label`, `ipa` |
| `stress_option` | claim, option number, `rank`, `primary_syllables`, `secondary_syllables`                                                                                                                                                                     |
| `rejected`      | `record_ref`, `item_ref`, `reason`                                                                                                                                                                                                           |
| `account`       | records and items read, accepted, rejected, skipped                                                                                                                                                                                          |

- One record often holds many items (each inflected form, sound and headword), so both are counted. Counting
  records alone would not see a parser that drops most forms of an entry.
- `claim_kind` is headword, inflected form, form-of, phrase or variant list.
- Raw text is stored once per record. Repeating a dictionary entry on each of its claims would need about
  8 GB for one source (estimate from the Kaikki file), more than the drive can spare.
- A claim also says how it was read (`reading_method`: digital or image), who confirmed it (`confirmed_by`),
  where on a page (`page`, `box`) and by which rule a value was derived (`derivation_rule`). `form` may be
  empty when a book prints only an ending.
- The input is counted by a second, simpler counter, not by the parser: a parser that counts its own input
  always adds up. `source.yaml` sets a limit of rejections for each reason, and passing it stops the run, so
  that rejecting 40% of a source cannot pass.

A run writes a folder, renames it and writes its `complete` manifest last, so a run can be repeated after any
failure. Checksums are taken over sorted rows, not over file bytes, which differ between identical builds.
Rejected: parsers writing straight into the master tables (a parser fault would then be hard to remove).

The raw files and claim rows are the system of record; the master database is derived data and is rebuilt,
never patched by hand (Kleppmann, _Designing Data-Intensive Applications_, on derived data).

### 3. Stress: what is marked, and what it means

Syllables are counted from 0 from the start of the word, and `syllable_count` makes the number checkable.
`marked_syllables` is what the source shows. `stress_option` rows say what it means: each row is one accepted
way to say the word, with its primary and, where known, secondary stresses. One word can need both at once,
for example a compound with a stress in each part and a free choice in one part. When the source does not
explain its marks, there is no option row. A label such as "rarer, poetic" goes to `usage_label`: it is not
free variation. Each option has a rank, recommended or permitted, because dictionaries put the main one first
(Радченко, _Основи наукового вивчення наголосу_, 2020). A free variant changes neither meaning nor grammar; a
heteronym is lexical (а́тлас, атла́с) or grammatical (рі́ки, ріки́) (Бойко and Хомич, _Хрестоматія з фонетики_,
2020). Ukrainian: one vowel letter is one syllable. Polish and English: taken from the
pronunciation, because a written vowel is not always a syllable.

VESUM's `#` comments carry stress too: 1,093 lines hold a mark, and some name the meaning of each stress
(`за́ставка (загородка)`). The export keeps the whole line as the record; whether V4 reads these comments as a
second source of stress and heteronym claims is decided there.

### 4. Normalisation and awkward lines

NFC; apostrophe variants to one character; hyphens to one character; lower case for `form`, with `written` and
`capitalised` kept; the stress mark U+0301 is removed from `form` after its position is recorded, and never
from `й`, `ї` or Polish letters. The stress list has over six thousand spellings that are a name when
capitalised and a common word otherwise, with different stress, so a capitalised claim is never passed to a
common word, nor the reverse.

Phrases stay phrase claims and never give stress to their words. The contract tests hold real awkward lines:
several words on one line, a mark that follows no vowel, stray suffixes, `*`, `^`, `#`, and template text
inside a form list. Every rule has a test with a real failing word from the old pipeline's faults.

### 5. Every linguistic feature in one standard

| Feature                                                                         | Standard                                                    |
| ------------------------------------------------------------------------------- | ----------------------------------------------------------- |
| Part of speech, grammatical features, lemma                                     | Universal Dependencies (UD)                                 |
| Pronunciation                                                                   | IPA                                                         |
| Usage labels (rare, archaic, obsolete, slang, colloquial, dialect and the like) | LexInfo 3.0 terms                                           |
| Labels LexInfo lacks, among them "poetic" and "neologism"                       | our own short list, each with its definition                |
| Stress and syllables                                                            | our model: syllable numbers, options and ranks (decision 3) |

`upos` uses the 17 UD tags and `features` the UD string form (`Case=Gen|Number=Sing`). The allowed features and
values of each language are read from `data/feats.json` of the UniversalDependencies/tools repository, at a
fixed commit (GPL-2.0, downloaded as a source, not copied into this repository). A value that is not there
stops the run. The UD pages of each language say what each value means and how lemmas are chosen. UD is the
standard of the textbook (Jurafsky and Martin, _Speech and Language Processing_, ch. 18).

Sources disagree on details (one tags gender on plurals, another does not), and a plain match then fails for
about a third of noun claims (simulated on a stand-in dictionary). So each language has one written UD
profile that every `tag_map.tsv` follows: gender in the plural, aspect, common gender, proper nouns, animacy.
The profile is frozen after `uk-vesum`, before other Ukrainian parsers run.

Each mapping is checked against the treebank: for a form the treebank knows, the converted analyses should
include the treebank's one. The number of extra analyses per form is reported too, because producing many
would pass the first check. No maintained converter was found for VESUM, SGJP or Wiktionary tags.

### 6. Master database

Built from the claim files and exported to SQLite, which is an export format only.

| Table                                                            | Holds                                                                                  | Key                                            |
| ---------------------------------------------------------------- | -------------------------------------------------------------------------------------- | ---------------------------------------------- |
| `source`                                                         | id, family, version, address, SHA-256, licence, credit, release allowed                | `id`                                           |
| `record`, `claim`, `stress_option`                               | every source claim, copied unchanged                                                   | unique (`source_id`, `record_ref`, `item_ref`) |
| `form`                                                           | one normalised written form                                                            | unique (`language`, `form`)                    |
| `lexeme`                                                         | a dictionary word as one source splits it: lemma, part of speech, homonym, gloss       | unique (`source_id`, `source_lexeme_ref`)      |
| `lexeme_link`                                                    | how two lexemes relate (same, broader, related), with rule, evidence and status        | unique pair                                    |
| `analysis`                                                       | a form read as a lexeme with features                                                  | unique (`form_id`, `lexeme_id`, `features`)    |
| `stress`                                                         | a stress option of a form, or of one analysis                                          | unique (`form_id`, `analysis_id`, pattern)     |
| `pronunciation`                                                  | IPA for a form or an analysis                                                          |                                                |
| `analysis_evidence`, `stress_evidence`, `pronunciation_evidence` | which claims support a value                                                           | (value, claim)                                 |
| `attachment`                                                     | how each claim attached: one match, several, none                                      | claim                                          |
| `conflict`                                                       | a form or analysis with several patterns, and its class                                |                                                |
| `decision`                                                       | preferred pattern, rule id and version, checksum of its inputs, rule or person, reason |                                                |
| `build`                                                          | code commit, config checksum, tool versions                                            |                                                |

Homonym numbers are local to each source, so lexemes are not merged by lemma and part of speech. Leaving two
unlinked is a valid result. This is the entry, form and evidence split of OntoLex-Lemon, with provenance
added for this project. Links are records of their own, as in SSSOM mapping sets, and a decision never changes
the evidence it was made from, as in a Gene Ontology annotation file and in the music tagging system of the
owner. Junction tables carry the many-to-many links, so a wrong source can be removed with
one query and a rebuild. Foreign keys and unique keys are declared and switched on, because SQLite does not
check foreign keys by default. The draft is fixed after Step 1, when the sources are measured.

### 7. Attaching and resolving, fixed before any test data is read

A claim attaches with one of four outcomes, and each is counted: one analysis matches; none does; several do;
or the one analysis receives different patterns. The last case may hide two words (`за́мок` castle, `замо́к`
lock), so it is `unresolved_homonym` with no preference unless a source states free variation or the lexemes
are split.

1. Heteronym check first: different analyses with different patterns are decided each alone.
2. A source says the variants are free: prefer all of them.
3. All families give one pattern: prefer it.
4. Families disagree: prefer the pattern with more families; with a tie prefer none.
5. A line in `rules/resolution.yaml` written by a person, with a reason and a reference, overrides 1 to 4.

### 8. Syllables

Syllable division is not part of this change (owner, 2027-01-02): it needs IPA transcription and more research.
The database keeps syllable numbers only to place stress, and any division a source prints, as written.

### 9. Data contract, engine, memory and disk

- The contract is a set of Pydantic 2 models: strict, frozen, unknown fields forbidden. Every claim is
  validated once, when the parser creates it; the writer does not validate again.
- Rows are written to Parquet in batches of 50,000 (arbitrary) with an explicit Arrow schema. A test keeps
  the schema and the models equal, because a guessed schema gives an all-empty column no type.
- Checks of a whole data set (unique keys, syllable numbers inside the word, options that agree with marks,
  allowed UD values) and all joins run in DuckDB, which reads the Parquet files and spills to disk.
  Columnar files for bulk analysis follow Kleppmann, _Designing Data-Intensive Applications_ (storage).
- Every parser is a chain of generators (`ijson` for the one large JSON file), so memory does not grow with the
  file (Slatkin, _Effective Python_, item 44). A run is stopped above 2 GB (arbitrary), measured from outside
  the process, because DuckDB's own `memory_limit` does not cover all of it.
- Downloads, Parquet files and other working files live on the data drive. Only SQLite is built on the Linux
  disk and then copied there: on the data drive (a mounted Windows drive) 3 million made-up rows took 53 s to
  index against 2 s, and 20,000 lookups 28 s against 0.2 s, while writing Parquet took about the same
  (one run each, 2027-01-02).

A trial with 1 million made-up claims took 3.6 s to validate and 11 s to validate and write, with 0.36 GB
at the peak. At about 10 million claims that is a few minutes, so every row is validated. The made-up text was
short, so the pilot measures again on real data: rows per second in parsing, validating and writing; peak
memory; bytes per claim and per raw record; time and spill of the largest join; SQLite build time and size;
copy time; equal content checksums from two builds. The design changes only if validation takes more than
half of a run longer than 15 minutes, or memory passes 2 GB (both arbitrary).

Measured on the two Ukrainian sources at commit `0ab6ce4`, one run, full numbers in `pilot-measurements.json`
(`packages/lexicon-data/scripts/measure_build.py`):

| What                                  | Result                                                 |
| ------------------------------------- | ------------------------------------------------------ |
| Claims                                | 9,901,915 from 9,902,307 raw records                   |
| Parsing, without writing              | about 50,000 records per second                        |
| Validating a claim again              | 210,000 to 256,000 per second, 41 s for all claims     |
| Parsing, validating, writing Parquet  | 301 s                                                  |
| SQLite built on Linux disk and copied | 356 s; 3.48 GB; a copy alone takes 42 s                |
| Peak memory                           | 0.91 GB                                                |
| Size per claim; per raw record        | 234 bytes; 72 bytes (table only; the form index 32 B)  |
| Largest join                          | not measured: no merge step exists yet (measure at V4) |
| Two builds of the same inputs         | same content checksum                                  |

The build takes 11 minutes and validation is a small part of it, so neither limit is reached and the design stays.

After version 1 is frozen, a field is added or removed only with a default value, so older claim files stay
readable (Kleppmann, on schema evolution).

Rejected: SQLite for claims and merging (row storage, slow bulk joins), and a second engine beside DuckDB.

### 10. Heteronyms and neologisms are read from publications

Too little of this exists as data, so a second line of work collects it. It follows the sibling project
`literature-lab`: a register of every publication considered, texts kept on this computer, facts that carry a
quote checked by code, sample sets drawn once with a seed, two readers of different model families, a judge
for their differences, and a stop rule for bad batches. Local models are tried again here, but there they did
not reach the bar for reading facts. OCR comes first only as a measurement: stress is a small mark above a
letter, and no tool is trusted with it until it is measured on pages typed by hand. No published measurement
of keeping that mark was found; the trial compares Tesseract and PaddleOCR on this computer, a vision model
for hard layouts and Mistral OCR as a paid reference. Agreement between the two readers is reported with
Cohen's kappa (Frank and others, _Experimentology_, ch. 8).

The facts become claims like any other, with page and quote as `record_ref` and `raw_text`. The master
database is rebuilt from claims, so this work does not hold up Step 1 or Step 2: its claims join when they pass.

A word that the reference lexicon lacks is not yet a neologism: the number of different words keeps growing
with the amount of text (Heaps' law, Jurafsky and Martin, ch. 2), so most absent words are only rare. A
neologism needs dated examples as well as absence.

### 11. Matching entries across sources and books

Candidates are found by the normalised form, then narrowed by part of speech and features. Near spellings are
reported and never merged (edit distance, Jurafsky and Martin, ch. 2; linking a mention to one of several
entries, ch. 24). The books gave no tested method for joining dictionaries, so the trial merge is the test.
Batches read from books or publications are accepted or rejected by a random sample (NIST/SEMATECH
_e-Handbook of Statistical Methods_, acceptance sampling).

### 12. Stress from a scanned stress dictionary

The first book, Погрібний, has a text layer with a box for every word but without stress marks; the page image
shows them. A first rule (a slanted stroke above the letters, given to the nearest vowel) found one mark for
80 of 105, 60 of 98 and 82 of 95 words of two or more syllables on three pages. Its errors are not random:
37 of the 68 missed words contain `і`, whose dot the mark replaces, and it sometimes reads the breve of `й`
as stress.

- Decide for each vowel, not for each word: find the letters from the shapes on the page, cut out each vowel
  with the space above it, and let a small classifier say marked or not, with `і` as its own class.
- Accept a word only with exactly one confident mark; otherwise reject it with a reason.
- Training labels need no hand work: words that VESUM spells so and whose stress is one and the same, with
  no heteronym, give the marked vowel; their other vowels are unmarked.
- The classifier sees the letter picture only. Digital stress never chooses or corrects an answer, or the book
  stops being a separate witness. Agreement with digital sources is an alarm, not a measure of accuracy.
- An ending with stress (`-ру́ю`) is kept as printed, with the stress counted from the end. It is attached to a
  full form only when exactly one VESUM form of the lemma fits. Stress is never spread to forms the entry does
  not print.

Measured on test pages drawn once with a seed, apart from the pages used for development: about 60 pages of
10 words, and more words until 150 have a stressed `і`, then weighted back. Precision is the right vowel among
all accepted words, recall the right vowel among all words printed with a mark; rejections are reported apart,
and the bootstrap is over pages. Pass: no wrong stress among the accepted words of the test pages, and at least 150
accepted words with a stressed `і`. With no error in n words the error rate is below 3/n with 95% confidence (the
rule of three), so 150 words show precision of at least 98%, and 300 show 99%. A bootstrap cannot give this bound
when there are no errors. Low recall is acceptable; wrong stress is not.

A trial on one development page (58 marked words, reference read by eye): no Tesseract model for Ukrainian or
Russian has the acute in its character set. With letter positions from Tesseract, the slant rule answered 36 words
with none wrong and missed all 15 stressed on `і`; a local vision model answered 14 right and 10 wrong; Mistral
OCR 4.1 answered 40 right and 9 wrong, 11 of the 15 on `і`, mostly erring where a compound also carries a grave
(secondary) mark. Where the rule and Mistral both answered and agreed (25 words), all were right. On a clean
made-up page Mistral reported all 20 marks moved to unusual vowels, so it reads the mark and does not recall the
usual stress. Owner's decision (2027-01-02): the reader is local and gives the same answer for the same page, and the aim is no
wrong stress and no need for Mistral. So two local readers of different kinds must agree: the shape rule, and the
small model for each vowel. Before the choice, other local readers are tried on made-up pages and the trial
page: RapidOCR, PaddleOCR, Surya, Kraken and a fine-tuned Tesseract. The shape rule as tried finds no mark on
`і`, so no `і` word could pass agreement and the 150 could not be reached: it must learn the shape of that dot,
or a reader from this trial that sees it takes its place. Mistral keeps only its role in the trial above.
Pages and page text stay on this computer.

Rights, from a web research on Law 2811-IX of 2022 (`res-2027-01-02-0031-dictionary-data-law`; not legal advice,
and no court has tested the point): a single word with its stress is a fact and is not protected; a dictionary's
text, selection and arrangement are. Грінченко is free. Голоскевич (1929) is unclear. Огієнко (until 2043),
Погрібний (until 2065), Головащук (until 2084) and СУМ-11 are protected. So a claim from a protected book keeps the
word and its stress, never the entry text, and stays marked "not for release" until the owner decides; taking
nearly every fact of one dictionary is the untested part.

## Evaluation (fixed before the build)

| Check                                                           | Pass                                                                                                                  |
| --------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| Accounting, each source                                         | a separate counter's records and items = accepted + rejected + skipped; each rejection reason under its limit         |
| Line-based sources                                              | 100% of accepted records rebuild their source line                                                                    |
| Random sample of 149 accepted claims per parser                 | no wrong claim; rejected records are sampled apart, by reason; every attempt is recorded                              |
| Stress read from a scanned book                                 | no wrong answer on the test pages; at least 150 accepted `і` words (decision 12)                                      |
| Values without claim or rule                                    | 0                                                                                                                     |
| Two builds of the same inputs                                   | same content checksum                                                                                                 |
| Deliberately damaged fixtures                                   | each check fails on its own damage                                                                                    |
| Attachment against `uk-enwiktionary`                            | build without it, compare stress per analysis with its inflection tables; wrong, missing and ambiguous reported apart |
| About 200 heteronym analyses checked against a cited dictionary | wrong 0 in the sample; missing and ambiguous reported                                                                 |
| Stress on the benchmark (regression)                            | lower 95% bootstrap bound of the difference to the best baseline above -0.5 points (arbitrary margin)                 |
| Stress on a new unseen sentence set                             | the same bound; this is the result that may be claimed                                                                |
| Grammar on the UD test part                                     | share of tokens whose form, part of speech and features are found (reported)                                          |

The benchmark alone cannot see the worst old fault, grammar or stress on the wrong word, because it scores
running words. The two attachment checks exist for that. It is also not unseen: the analysis of the old
project already reported results on it, and one baseline is a build input. So it only guards against getting
worse. The new set is marked by two readers of different model families from texts not used anywhere here;
their differences are settled against a dictionary, and the owner checks 40 words. Agreement between the
readers is reported with Cohen's kappa. The unseen sets are run once, after the rules are fixed, because
tuning on a test set inflates its result (Jurafsky and Martin, ch. 3).

Stress is reported for words of two or more syllables: found at all, right pattern among the variants, right
pattern preferred; ambiguous words (14.7% of the benchmark) are also reported apart. Baselines: the
`ukrainian-word-stress` trie and the old compiled dictionary. Methods are compared on the same sentences with
a paired bootstrap over sentences (Dror and Reichart 2018), because words of one sentence are not
independent. Before UD IU counts as an independent grammar check, its link to VESUM is looked up.

## Risks / Trade-offs

- [The main Ukrainian stress list has no licence] → use it inside the project, mark every value that depends
  only on it, and build a release export without it until the rights are settled.
- [VESUM and two treebanks forbid commercial use] → the platform is non-commercial (owner, 2027-01-02), so
  they may be used; attribution and share-alike still apply to anything released.
- [OpenCode models may train on what they read] → book steps run sandboxed on made-up pages only; no real page
  text goes into an order, a test or a failure message.
- [The system drive has 33 GB free] → check free space before each database export.
- [A tag mapping loses detail] → source tags stay beside the UD features.
- [Old mistakes repeat] → the faults found in the audit become test cases.
