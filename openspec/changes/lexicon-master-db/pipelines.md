# Pipelines: vertical tasks and how they are checked

44 code tasks and 33 study tasks in 8 pipelines. A code task is vertical: it takes a little data all the way
through, from the input to something that can be looked up or measured. A study task prepares what the code
tasks are judged by: the description of a source, its tag table, sample lines and failing tests. OpenCode
models do both, through the series runner (`series.py`). Claude designs the pipelines, writes the record shapes,
the source declarations and the check scripts, reviews every study and reads the result. The code tasks were
reviewed with Claude Opus; the study tasks were not. The series files are in `series/`.

## The whole work

```mermaid
%%| fig-cap: All pipelines and the two places where you decide about the whole database
%%| fig-read: Read from top to bottom. A solid arrow means 'must be finished first'. A dotted arrow means 'runs beside, and joins later if it passes'. Orange is Claude's work, blue a pipeline, green your decision.
%%{init: {"flowchart": {"wrappingWidth": 420}}}%%
flowchart TB
  v1["V1 Stress list, raw file to export<br/>3 study + 9 code. Proves the whole path"]:::worker
  v2["V2 VESUM grammar<br/>4 study + 3 code. Fixes the record shapes"]:::worker
  v3["V3 Other Ukrainian sources<br/>11 study + 7 code"]:::worker
  v4["V4 Trial join on about 500 hard words<br/>1 study + 3 code, one at a time"]:::worker
  v5["V5 Polish and English<br/>11 study + 6 code"]:::worker
  g1{{"Gate 1: you approve the sources"}}:::you
  v6["V6 Master database<br/>1 study + 7 code, one at a time"]:::worker
  g2{{"Gate 2: you approve the database"}}:::you
  b["B Stress from a scanned dictionary<br/>7 code, in a sandbox, one at a time"]:::worker
  p["P New words and heteronyms<br/>2 study + 2 code now"]:::worker
  tests(["Claude: unseen test sentences<br/>and Polish exception words"]):::claude
  v1 --> v2 --> v3 --> v4 --> v5 --> g1 --> v6 --> g2
  v1 -. record shapes .-> b
  v1 -. record shapes .-> p
  b -. "only with no wrong stress" .-> v6
  p -. "only after its gate" .-> v6
  tests -. "run once" .-> g2
  classDef claude fill:#fde9d9,stroke:#b45309,color:#111
  classDef worker fill:#e0edff,stroke:#1d4ed8,color:#111
  classDef you fill:#dcfce7,stroke:#15803d,color:#111
```

## How a study task is checked

```mermaid
%%| fig-cap: From a downloaded file to locked tests
%%| fig-read: Read from top to bottom. Orange is Claude's work, blue a model's. Nothing reaches the code tasks before the last orange box.
%%{init: {"flowchart": {"wrappingWidth": 420}}}%%
flowchart TB
  f(["Claude: download, source declaration,<br/>check scripts"]):::claude
  m["Measure: count everything,<br/>describe the file"]:::worker
  t["Tag table: map each tag<br/>(sources with grammar tags)"]:::worker
  s["Sample lines and<br/>failing tests"]:::worker
  c{"Does my check script pass?"}
  r{"Does a second model accept?"}
  k{"Claude reviews: tests, odd cases,<br/>frequent tags, disagreements"}
  lock(["Accepted files are locked.<br/>Code tasks start"]):::claude
  x["A fresh try, or<br/>Claude does it"]:::claude
  f --> m --> t --> s --> c
  m --> s
  c -- yes --> r
  c -- "no, after one repair" --> x
  r -- yes --> k
  r -- "findings: fix" --> s
  k -- yes --> lock
  k -- no --> x
  classDef claude fill:#fde9d9,stroke:#b45309,color:#111
  classDef worker fill:#e0edff,stroke:#1d4ed8,color:#111
```

## How each code task is checked

```mermaid
%%| fig-cap: The five checking loops
%%| fig-read: Loops 1 to 3 happen inside a pipeline run, without me. Loop 4 is mine, loop 5 is yours. A fault found late goes back to the top as a new sample line and a new test.
%%{init: {"flowchart": {"wrappingWidth": 420}}}%%
flowchart TB
  t(["Reviewed and locked: record shapes, sample lines<br/>and one failing test for the task"]):::claude
  w["A model writes the code"]:::worker
  l1{"Loop 1<br/>Does the task's test pass?"}
  l2{"Loop 2<br/>Does a second model accept the change?"}
  l3{"Loop 3<br/>Merged: do all finished tests still pass?"}
  l4{"Loop 4, end of pipeline<br/>Claude reads the diff, runs 10 to 25 hidden checks,<br/>runs the real data and reads samples of the records"}
  l5{{"Loop 5: your gate"}}:::you
  stop["The task stops. Tasks that need it wait.<br/>Claude finds out why"]:::claude
  t --> w --> l1
  l1 -- "no: one repair round" --> w
  l1 -- "still no" --> stop
  l1 -- yes --> l2
  l2 -- "findings: fix" --> w
  l2 -- yes --> l3
  l3 -- no --> stop
  l3 -- yes --> l4
  l4 -- "each fault: new sample and task" --> t
  l4 -- clean --> l5
  classDef claude fill:#fde9d9,stroke:#b45309,color:#111
  classDef worker fill:#e0edff,stroke:#1d4ed8,color:#111
  classDef you fill:#dcfce7,stroke:#15803d,color:#111
```

- The test comes before the code, and the code writer cannot change it. This needs the source to be studied first:
  test-first work "doesn't work so well if you're ... researching data that you don't yet understand well"
  (Gorelick and Ozsvald, _High Performance Python_). So the study tasks of a pipeline run, and are reviewed,
  before its code tasks start.
- Claude writes, and protects, each source declaration with its rejection limits, the second line counter and
  the script that checks a study. Tests and linguistic rule tables are drafted in study tasks and locked after
  Claude's review. Every source test has the same count checks.
- In a tag table Claude decides the value of each frequent tag before reading the draft, then reads every
  disagreement of the second reader.
- The sandboxed book pipeline has no study tasks: Claude writes its tests.
- At the end of a pipeline Claude reads three samples: 149 random records, up to five of each kind of record,
  and rejected records of each reason. If all 149 are right, fewer than 2% are wrong (95% confidence).
- V4, V6 and B run one task at a time: Claude reads each change before the next task starts.

## V1 Stress list, from raw file to export

Detail now: ready. Study tasks: 3.

```mermaid
%%| fig-cap: V1 Stress list, from raw file to export
%%| fig-read: Read from top to bottom. An arrow means 'must be finished first'. Orange is Claude's work, blue a task for a model (double side edges: a study task), a thick red edge a high-risk code task, green your decision.
%%{init: {"flowchart": {"wrappingWidth": 420}}}%%
flowchart TB
  before(["Claude first:<br/>Download; source<br/>declaration; record shapes;<br/>check scripts"]):::claude
  study0[["Study uk-stress-txt:<br/>measure → tests"]]:::worker
  before --> study0
  study0 --> review
  study1[["Tests of the tasks that read<br/>no source"]]:::worker
  before --> study1
  study1 --> review
  review(["Claude reviews:<br/>DATA.md and every test"]):::claude
  v1_1_skeleton["V1.1 Three plain words travel<br/>from the raw file to the<br/>export with their line"]:::worker
  v1_2_spelling["V1.2 Apostrophes, capitals, й and<br/>ї never join two different<br/>words in the export"]:::worker
  v1_3_two_stresses["V1.3 A word with two accepted<br/>stresses keeps both to the<br/>export"]:::worker
  v1_4_phrases["V1.4 A line with a phrase gives<br/>no stress to its single<br/>words"]:::worker
  v1_5_accounting["V1.5 A bad line is rejected with<br/>its reason and every line is<br/>accounted for"]:::worker
  v1_6_repeatable["V1.6 A broken or changed download<br/>stops the run; the same<br/>input gives the same data"]:::worker
  v1_7_rebuild["V1.7 Every accepted line rebuilds<br/>exactly, and 149 claims are<br/>drawn for reading"]:::worker
  v1_8_score["V1.8 Test data cannot enter a<br/>build, and a toy benchmark<br/>gets its known score"]:::worker
  v1_9_provenance["V1.9 A build records what made<br/>it, and stops before it<br/>takes too much memory or<br/>disk"]:::worker
  review --> v1_1_skeleton
  v1_1_skeleton --> v1_2_spelling
  v1_2_spelling --> v1_3_two_stresses
  v1_3_two_stresses --> v1_4_phrases
  v1_4_phrases --> v1_5_accounting
  v1_1_skeleton --> v1_6_repeatable
  v1_5_accounting --> v1_7_rebuild
  v1_6_repeatable --> v1_8_score
  v1_8_score --> v1_9_provenance
  after(["Claude after:<br/>Full run; memory and time<br/>measured; rejected lines and<br/>149 claims read by hand"]):::claude
  v1_7_rebuild --> after
  v1_9_provenance --> after
  classDef claude fill:#fde9d9,stroke:#b45309,color:#111
  classDef worker fill:#e0edff,stroke:#1d4ed8,color:#111
  classDef risky fill:#e0edff,stroke:#b91c1c,stroke-width:4px,color:#111
  classDef you fill:#dcfce7,stroke:#15803d,color:#111
```

| Task                                                                                     | Done when                                                                                                                  | Level  |
| ---------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- | ------ |
| **V1.1** Three plain words travel from the raw file to the export with their line        | A word looked up in the export gives its stressed syllable and source line; Records enter through the contract models only | normal |
| **V1.2** Apostrophes, capitals, й and ї never join two different words in the export     | й and ї are never read as a stress mark; A capitalised name is kept apart                                                  | normal |
| **V1.3** A word with two accepted stresses keeps both to the export                      | Both options are stored and neither is dropped; One mark gives one option                                                  | normal |
| **V1.4** A line with a phrase gives no stress to its single words                        | No word inside a phrase gets stress from it                                                                                | cheap  |
| **V1.5** A bad line is rejected with its reason and every line is accounted for          | Read = accepted + rejected + skipped, as the second counter says; Too many rejections of one reason stop the run           | normal |
| **V1.6** A broken or changed download stops the run; the same input gives the same data  | A cut download leaves no file; A changed raw file stops the run; Two builds give the same content checksum                 | strong |
| **V1.7** Every accepted line rebuilds exactly, and 149 claims are drawn for reading      | Every accepted line rebuilds byte for byte; The same seed draws the same sample                                            | normal |
| **V1.8** Test data cannot enter a build, and a toy benchmark gets its known score        | A build naming test data stops; The toy set gives the known score and interval                                             | normal |
| **V1.9** A build records what made it, and stops before it takes too much memory or disk | The export names its sources, commit and tool versions; Both limits stop the run with a message                            | normal |

## V2 VESUM: grammar of every form

Detail now: firm after V1. Study tasks: 4.

```mermaid
%%| fig-cap: V2 VESUM: grammar of every form
%%| fig-read: Read from top to bottom. An arrow means 'must be finished first'. Orange is Claude's work, blue a task for a model (double side edges: a study task), a thick red edge a high-risk code task, green your decision.
%%{init: {"flowchart": {"wrappingWidth": 420}}}%%
flowchart TB
  before(["Claude first:<br/>Download; source<br/>declaration; check scripts"]):::claude
  study0[["Study uk-vesum:<br/>measure → table → tests"]]:::worker
  before --> study0
  study0 --> review
  study1[["Tests of the tasks that read<br/>no source"]]:::worker
  before --> study1
  study1 --> review
  review(["Claude reviews:<br/>disagreements and frequent<br/>tags in the table, every<br/>test"]):::claude
  v2_1_one_word["V2.1 All forms of one word reach<br/>the export with Universal<br/>Dependencies grammar"]:::worker
  v2_2_all_tags["V2.2 Every VESUM tag goes through<br/>the table; nothing is<br/>guessed or lost"]:::worker
  v2_3_treebank["V2.3 A planted wrong tag is<br/>caught against the UD<br/>treebank"]:::worker
  review --> v2_1_one_word
  v2_1_one_word --> v2_2_all_tags
  v2_2_all_tags --> v2_3_treebank
  after(["Claude after:<br/>Full run, 149 claims and<br/>each rejection reason read,<br/>record shapes frozen as<br/>version 1"]):::claude
  v2_3_treebank --> after
  classDef claude fill:#fde9d9,stroke:#b45309,color:#111
  classDef worker fill:#e0edff,stroke:#1d4ed8,color:#111
  classDef risky fill:#e0edff,stroke:#b91c1c,stroke-width:4px,color:#111
  classDef you fill:#dcfce7,stroke:#15803d,color:#111
```

| Task                                                                                | Done when                                                                                                                  | Level  |
| ----------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- | ------ |
| **V2.1** All forms of one word reach the export with Universal Dependencies grammar | Each form has lemma, part of speech and features; An unknown value stops the run and is named                              | normal |
| **V2.2** Every VESUM tag goes through the table; nothing is guessed or lost         | A tag with no UD value is kept as the original and listed with its count; Every form is accepted or rejected with a reason | normal |
| **V2.3** A planted wrong tag is caught against the UD treebank                      | The planted wrong tag is found; Extra analyses per form are reported                                                       | normal |

## V3 Other Ukrainian sources, one vertical each

Detail now: draft until V2. Study tasks: 11.

```mermaid
%%| fig-cap: V3 Other Ukrainian sources, one vertical each
%%| fig-read: Read from top to bottom. An arrow means 'must be finished first'. Orange is Claude's work, blue a task for a model (double side edges: a study task), a thick red edge a high-risk code task, green your decision.
%%{init: {"flowchart": {"wrappingWidth": 420}}}%%
flowchart TB
  before(["Claude first:<br/>Download; source<br/>declarations; strip СУМ-11<br/>definitions; check scripts"]):::claude
  study0[["Study uk-stress-trie:<br/>measure → tests"]]:::worker
  before --> study0
  study0 --> review
  study1[["Study uk-heteronyms:<br/>measure → tests"]]:::worker
  before --> study1
  study1 --> review
  study2[["Study uk-enwiktionary:<br/>measure → table → tests"]]:::worker
  before --> study2
  study2 --> review
  study3[["Study uk-sum11:<br/>measure → tests"]]:::worker
  before --> study3
  study3 --> review
  study4[["Study uk-hrinchenko:<br/>measure → tests"]]:::worker
  before --> study4
  study4 --> review
  review(["Claude reviews:<br/>each DATA.md, the tables,<br/>every test"]):::claude
  v3_1_trie["V3.1 Stress from the trie reaches<br/>the export"]:::worker
  v3_2_heteronyms["V3.2 Both readings of за́мок and<br/>замо́к reach the export"]:::worker
  v3_3_wiktionary_forms["V3.3 English Wiktionary gives<br/>forms and stress for<br/>Ukrainian words"]:::worker
  v3_4_wiktionary_sound["V3.4 Its pronunciation, meanings<br/>and grammar tags reach the<br/>export"]:::worker
  v3_5_sum11["V3.5 Headword stress from the<br/>11-volume dictionary reaches<br/>the export"]:::worker
  v3_6_hrinchenko["V3.6 Грінченко's public-domain<br/>headwords reach the export"]:::worker
  v3_7_labels["V3.7 Usage labels and the ranks<br/>recommended and permitted<br/>reach the export"]:::worker
  review --> v3_1_trie
  review --> v3_2_heteronyms
  review --> v3_3_wiktionary_forms
  v3_3_wiktionary_forms --> v3_4_wiktionary_sound
  review --> v3_5_sum11
  review --> v3_6_hrinchenko
  v3_4_wiktionary_sound --> v3_7_labels
  after(["Claude after:<br/>Full run, description and<br/>149 claims for each source"]):::claude
  v3_1_trie --> after
  v3_2_heteronyms --> after
  v3_5_sum11 --> after
  v3_6_hrinchenko --> after
  v3_7_labels --> after
  classDef claude fill:#fde9d9,stroke:#b45309,color:#111
  classDef worker fill:#e0edff,stroke:#1d4ed8,color:#111
  classDef risky fill:#e0edff,stroke:#b91c1c,stroke-width:4px,color:#111
  classDef you fill:#dcfce7,stroke:#15803d,color:#111
```

| Task                                                                           | Done when                                                                                  | Level  |
| ------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------ | ------ |
| **V3.1** Stress from the trie reaches the export                               | Known words give known stress                                                              | cheap  |
| **V3.2** Both readings of за́мок and замо́к reach the export                     | Both stresses are kept, each with its own record                                           | cheap  |
| **V3.3** English Wiktionary gives forms and stress for Ukrainian words         | Memory does not grow with the file; Every form of a sample entry is read                   | strong |
| **V3.4** Its pronunciation, meanings and grammar tags reach the export         | Only allowed UD values appear                                                              | normal |
| **V3.5** Headword stress from the 11-volume dictionary reaches the export      | Headword stress is read from the samples                                                   | normal |
| **V3.6** Грінченко's public-domain headwords reach the export                  | Stress is read where the text marks it; nothing is guessed elsewhere                       | normal |
| **V3.7** Usage labels and the ranks recommended and permitted reach the export | An unknown label is kept and listed; Without a statement in the source no option is ranked | normal |

## V4 Trial join on hard words

Detail now: draft until V3. Study tasks: 1. Tasks run one at a time, and Claude reads each change.

```mermaid
%%| fig-cap: V4 Trial join on hard words
%%| fig-read: Read from top to bottom. An arrow means 'must be finished first'. Orange is Claude's work, blue a task for a model (double side edges: a study task), a thick red edge a high-risk code task, green your decision.
%%{init: {"flowchart": {"wrappingWidth": 420}}}%%
flowchart TB
  before(["Claude first:<br/>Nothing new: the claims<br/>exist"]):::claude
  study0[["Join rules and worked cases"]]:::worker
  before --> study0
  study0 --> review
  review(["Claude reviews:<br/>every rule and worked case"]):::claude
  v4_1_attach["V4.1 за́мок and замо́к from two<br/>sources stay two words, each<br/>with its evidence"]:::risky
  v4_2_disagree["V4.2 Disagreements get a class,<br/>and copies of one source<br/>count once"]:::risky
  v4_3_report["V4.3 A trial report whose counts<br/>add up"]:::worker
  review --> v4_1_attach
  v4_1_attach --> v4_2_disagree
  v4_2_disagree --> v4_3_report
  after(["Claude after:<br/>500 hard words run;<br/>attachment checked against<br/>Wiktionary and about 200<br/>heteronyms"]):::claude
  v4_3_report --> after
  classDef claude fill:#fde9d9,stroke:#b45309,color:#111
  classDef worker fill:#e0edff,stroke:#1d4ed8,color:#111
  classDef risky fill:#e0edff,stroke:#b91c1c,stroke-width:4px,color:#111
  classDef you fill:#dcfce7,stroke:#15803d,color:#111
```

| Task                                                                             | Done when                                                                                                                  | Level             |
| -------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- | ----------------- |
| **V4.1** за́мок and замо́к from two sources stay two words, each with its evidence | Two words are never merged by spelling; A name's claim does not pass to a common word; Each attached value names its claim | strong, high risk |
| **V4.2** Disagreements get a class, and copies of one source count once          | One source family counts once                                                                                              | normal, high risk |
| **V4.3** A trial report whose counts add up                                      | The counts add up to the claims read                                                                                       | cheap             |

## V5 Polish and English sources

Detail now: draft until V4. Study tasks: 11.

```mermaid
%%| fig-cap: V5 Polish and English sources
%%| fig-read: Read from top to bottom. An arrow means 'must be finished first'. Orange is Claude's work, blue a task for a model (double side edges: a study task), a thick red edge a high-risk code task, green your decision.
%%{init: {"flowchart": {"wrappingWidth": 420}}}%%
flowchart TB
  before(["Claude first:<br/>Download; source<br/>declarations; test how SGJP<br/>splits byliśmy"]):::claude
  study0[["Study pl-sgjp:<br/>measure → table → tests"]]:::worker
  before --> study0
  study0 --> review
  study1[["Study pl-plwiktionary:<br/>measure → table → tests"]]:::worker
  before --> study1
  study1 --> review
  study2[["Study pl-enwiktionary:<br/>measure → tests"]]:::worker
  before --> study2
  study2 --> review
  study3[["Study en-cmudict:<br/>measure → tests"]]:::worker
  before --> study3
  study3 --> review
  study4[["Tests of the tasks that read<br/>no source"]]:::worker
  before --> study4
  study4 --> review
  review(["Claude reviews:<br/>each DATA.md, the tables,<br/>every test"]):::claude
  v5_1_sgjp_word["V5.1 All forms of one Polish word<br/>reach the export with UD<br/>grammar"]:::worker
  v5_2_sgjp_tags["V5.2 Every SGJP tag goes through<br/>the table; nothing is<br/>guessed or lost"]:::worker
  v5_3_pl_treebank["V5.3 A planted wrong Polish tag<br/>is caught against the<br/>treebank"]:::worker
  v5_4_plwiktionary["V5.4 Polish Wiktionary<br/>pronunciation reaches the<br/>export"]:::worker
  v5_5_enwiktionary_pl["V5.5 English Wiktionary's Polish<br/>words reach the export"]:::worker
  v5_6_cmudict["V5.6 English stress from CMUdict<br/>reaches the export"]:::worker
  review --> v5_1_sgjp_word
  v5_1_sgjp_word --> v5_2_sgjp_tags
  v5_2_sgjp_tags --> v5_3_pl_treebank
  review --> v5_4_plwiktionary
  review --> v5_5_enwiktionary_pl
  review --> v5_6_cmudict
  after(["Claude after:<br/>Full runs, 149 claims each"]):::claude
  v5_3_pl_treebank --> after
  v5_4_plwiktionary --> after
  v5_5_enwiktionary_pl --> after
  v5_6_cmudict --> after
  gate{{"Gate 1: Claude, Opus, then<br/>you approve all sources"}}:::you
  after --> gate
  classDef claude fill:#fde9d9,stroke:#b45309,color:#111
  classDef worker fill:#e0edff,stroke:#1d4ed8,color:#111
  classDef risky fill:#e0edff,stroke:#b91c1c,stroke-width:4px,color:#111
  classDef you fill:#dcfce7,stroke:#15803d,color:#111
```

| Task                                                                       | Done when                                                                                                                  | Level  |
| -------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------- | ------ |
| **V5.1** All forms of one Polish word reach the export with UD grammar     | Sample forms are read                                                                                                      | normal |
| **V5.2** Every SGJP tag goes through the table; nothing is guessed or lost | A tag with no UD value is kept as the original and listed with its count; Every form is accepted or rejected with a reason | normal |
| **V5.3** A planted wrong Polish tag is caught against the treebank         | The planted wrong tag is found                                                                                             | normal |
| **V5.4** Polish Wiktionary pronunciation reaches the export                | IPA of sample words is read                                                                                                | normal |
| **V5.5** English Wiktionary's Polish words reach the export                | Sample words are read                                                                                                      | cheap  |
| **V5.6** English stress from CMUdict reaches the export                    | Sample words give known stress                                                                                             | cheap  |

## V6 Master database

Detail now: draft until Gate 1. Study tasks: 1. Tasks run one at a time, and Claude reads each change.

```mermaid
%%| fig-cap: V6 Master database
%%| fig-read: Read from top to bottom. An arrow means 'must be finished first'. Orange is Claude's work, blue a task for a model (double side edges: a study task), a thick red edge a high-risk code task, green your decision.
%%{init: {"flowchart": {"wrappingWidth": 420}}}%%
flowchart TB
  before(["Claude first:<br/>Master tables and resolution<br/>rules: a design decision"]):::claude
  study0[["Tests of the tasks that read<br/>no source"]]:::worker
  before --> study0
  study0 --> review
  review(["Claude reviews:<br/>every test and worked case"]):::claude
  v6_1_one_claim["V6.1 One claim becomes one entry,<br/>and a lookup shows it with<br/>its source"]:::risky
  v6_2_two_witnesses["V6.2 A word known to two sources<br/>is one entry showing both<br/>witnesses"]:::risky
  v6_3_sound["V6.3 Pronunciation and its source<br/>join the entry"]:::risky
  v6_4_links["V6.4 Links between words are<br/>records; spelling alone<br/>merges nothing"]:::risky
  v6_5_decisions["V6.5 A disagreement gets a<br/>decision that states its<br/>rule, and repeats the same"]:::risky
  v6_6_release["V6.6 A release export holds only<br/>what its licences allow,<br/>with credits"]:::risky
  v6_7_damaged["V6.7 A damaged database fails its<br/>own checks"]:::worker
  review --> v6_1_one_claim
  v6_1_one_claim --> v6_2_two_witnesses
  v6_2_two_witnesses --> v6_3_sound
  v6_3_sound --> v6_4_links
  v6_4_links --> v6_5_decisions
  v6_5_decisions --> v6_6_release
  v6_5_decisions --> v6_7_damaged
  after(["Claude after:<br/>Full build; the held-out<br/>tests run once"]):::claude
  v6_6_release --> after
  v6_7_damaged --> after
  gate{{"Gate 2: you approve the<br/>database"}}:::you
  after --> gate
  classDef claude fill:#fde9d9,stroke:#b45309,color:#111
  classDef worker fill:#e0edff,stroke:#1d4ed8,color:#111
  classDef risky fill:#e0edff,stroke:#b91c1c,stroke-width:4px,color:#111
  classDef you fill:#dcfce7,stroke:#15803d,color:#111
```

| Task                                                                               | Done when                                                               | Level             |
| ---------------------------------------------------------------------------------- | ----------------------------------------------------------------------- | ----------------- |
| **V6.1** One claim becomes one entry, and a lookup shows it with its source        | No value without a claim                                                | strong, high risk |
| **V6.2** A word known to two sources is one entry showing both witnesses           | Both sources show in the lookup; Two words are never merged by spelling | strong, high risk |
| **V6.3** Pronunciation and its source join the entry                               | Each sound value names its claim                                        | normal, high risk |
| **V6.4** Links between words are records; spelling alone merges nothing            | Two homonyms stay apart; A link names its rule                          | strong, high risk |
| **V6.5** A disagreement gets a decision that states its rule, and repeats the same | Same input, same decision; Evidence is never changed                    | strong, high risk |
| **V6.6** A release export holds only what its licences allow, with credits         | Nothing marked not for release is in the export                         | normal, high risk |
| **V6.7** A damaged database fails its own checks                                   | Each planted damage fails its own check                                 | normal            |

## B Stress from a scanned dictionary

Detail now: B1, B2 ready; rest firm after trials. Tasks run one at a time, and Claude reads each change.

```mermaid
%%| fig-cap: B Stress from a scanned dictionary
%%| fig-read: Read from top to bottom. An arrow means 'must be finished first'. Orange is Claude's work, blue a task for a model (double side edges: a study task), a thick red edge a high-risk code task, green your decision.
%%{init: {"flowchart": {"wrappingWidth": 420}}}%%
flowchart TB
  before(["Claude first:<br/>Sandbox repository, made-up<br/>pages, tests; try local<br/>readers, pick one that sees<br/>a marked і"]):::claude
  b_1_one_word["B.1 A made-up page with one<br/>marked word gives one result"]:::worker
  b_2_scorer["B.2 A scorer reproduces a known<br/>score on made-up pages"]:::worker
  b_3_marks["B.3 Acute and grave are told<br/>apart; й and two marks give<br/>no stress"]:::worker
  b_4_letter_i["B.4 Both readers find the mark<br/>that replaces the dot of і"]:::worker
  b_5_entries["B.5 A dictionary entry with<br/>endings gives results only<br/>for printed forms"]:::worker
  b_6_two_readers["B.6 Two readers must agree; the<br/>rest is listed for review"]:::worker
  b_7_claims["B.7 The results become claims<br/>with page, box and reading<br/>method"]:::worker
  before --> b_1_one_word
  b_1_one_word --> b_2_scorer
  b_2_scorer --> b_3_marks
  b_3_marks --> b_4_letter_i
  b_3_marks --> b_5_entries
  b_4_letter_i --> b_6_two_readers
  b_5_entries --> b_6_two_readers
  b_6_two_readers --> b_7_claims
  after(["Claude after:<br/>Choose on development pages;<br/>one test run; you check 40<br/>words"]):::claude
  b_7_claims --> after
  gate{{"Gate: no wrong stress on the<br/>test pages, at least 150<br/>words with stressed і"}}:::you
  after --> gate
  classDef claude fill:#fde9d9,stroke:#b45309,color:#111
  classDef worker fill:#e0edff,stroke:#1d4ed8,color:#111
  classDef risky fill:#e0edff,stroke:#b91c1c,stroke-width:4px,color:#111
  classDef you fill:#dcfce7,stroke:#15803d,color:#111
```

| Task                                                                         | Done when                                                                                       | Level  |
| ---------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- | ------ |
| **B.1** A made-up page with one marked word gives one result                 | The marked vowel of the made-up word is reported                                                | normal |
| **B.2** A scorer reproduces a known score on made-up pages                   | Known answers give the known score                                                              | normal |
| **B.3** Acute and grave are told apart; й and two marks give no stress       | й is not a mark; Two marks are rejected with that reason                                        | normal |
| **B.4** Both readers find the mark that replaces the dot of і                | Each reader alone tells a marked і from a dotted one on unseen made-up pages                    | strong |
| **B.5** A dictionary entry with endings gives results only for printed forms | No form is made up from an ending                                                               | normal |
| **B.6** Two readers must agree; the rest is listed for review                | A disagreement gives no result and one review line; A shifted letter box gives no accepted word | normal |
| **B.7** The results become claims with page, box and reading method          | Each claim names its page, box and reading method; no entry text is kept                        | normal |

## P New words and heteronyms from publications

Detail now: first two slices only; the rest after sources are known. Study tasks: 2.

```mermaid
%%| fig-cap: P New words and heteronyms from publications
%%| fig-read: Read from top to bottom. An arrow means 'must be finished first'. Orange is Claude's work, blue a task for a model (double side edges: a study task), a thick red edge a high-risk code task, green your decision.
%%{init: {"flowchart": {"wrappingWidth": 420}}}%%
flowchart TB
  before(["Claude first:<br/>Read the new-word material<br/>in the library"]):::claude
  study0[["Find sources and their terms"]]:::worker
  before --> study0
  study0 --> review
  study1[["Tests of the tasks that read<br/>no source"]]:::worker
  before --> study1
  study1 --> review
  review(["Claude reviews:<br/>the sources and their terms"]):::claude
  p_1_one_claim["P.1 One publication goes from<br/>the register to one claim<br/>with its quote"]:::worker
  p_2_quote_check["P.2 A fact whose quote is not in<br/>the text is rejected"]:::worker
  review --> p_1_one_claim
  p_1_one_claim --> p_2_quote_check
  after(["Claude after:<br/>Reading guide, practice set,<br/>readers measured, checked<br/>batches"]):::claude
  p_2_quote_check --> after
  gate{{"Gate: error rates and<br/>licences; you approve the<br/>export"}}:::you
  after --> gate
  classDef claude fill:#fde9d9,stroke:#b45309,color:#111
  classDef worker fill:#e0edff,stroke:#1d4ed8,color:#111
  classDef risky fill:#e0edff,stroke:#b91c1c,stroke-width:4px,color:#111
  classDef you fill:#dcfce7,stroke:#15803d,color:#111
```

| Task                                                                       | Done when                                       | Level  |
| -------------------------------------------------------------------------- | ----------------------------------------------- | ------ |
| **P.1** One publication goes from the register to one claim with its quote | The claim names the publication, page and quote | normal |
| **P.2** A fact whose quote is not in the text is rejected                  | A changed quote is rejected                     | normal |

## Rules for every pipeline

- A task starts from committed code. Its test is written before it and it may not change it.
- A task runs its own test; the pipeline then runs the tests of all finished tasks; the end runs everything,
  with style and types.
- One repair round, two tasks at a time at most, no network. A code task reads only sample lines; a study task
  may read the downloaded files. Definitions are cut out of СУМ-11 before a model sees it.
- A study starts before its pipeline: run its series (`*-study.json`), review it, commit, then run the code series.
- A second model of another family reviews each task. A sandboxed task is reviewed inside a sandbox, gets no
  fix round from that review, and Claude reads it.
- Before a pipeline's tests are locked, Claude adds the cases `legacy-lessons.md` names for its tasks.
- Token limit of a task (arbitrary, from past runs of 48k to 378k): cheap 120k, normal 200k, strong 350k.
- Sample lines in tests are few and short: the repository is public. No СУМ-11 definitions.
- Full runs on real data are Claude's. Each fault found becomes a sample and a new task.
- Only V1 is firm. Later pipelines change with what the sources turn out to hold.

## Why these limits

The saved series states on 2027-01-02 held 54 steps: 27 merged, 7 failed, 7 were blocked, 3 broke the series
check and 10 ended otherwise or had not finished.
