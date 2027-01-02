## Purpose

Describe each source exactly and turn it into claim records. A claim is one statement of one source about
one written word form, for example its stress, grammar or pronunciation.

## ADDED Requirements

### Requirement: Each source has a measured data description

The description SHALL cover the record layout, every field with its meaning and share of records that have
it, every tag value with its count, the meaning of each stress mark, known faults, and licence and credit.
Every number in it SHALL come from a script that can be run again.

#### Scenario: A field is present that the description does not name

- **WHEN** the parser meets an unknown field or tag value
- **THEN** the run stops and names it

### Requirement: Nothing disappears

For each source, input records and input items (each form, sound and headword) SHALL each equal accepted plus
rejected plus skipped. Every rejected or skipped one SHALL keep its place in the file, its raw text and a
reason.

#### Scenario: Counts do not add up

- **WHEN** the three groups do not add up to the input, as counted by a counter that is not the parser
- **THEN** the run fails and writes no output

#### Scenario: Too much is rejected

- **WHEN** the rejections for one reason pass the limit set in the source's description
- **THEN** the run fails although the counts add up

### Requirement: A claim keeps what the source said

A claim SHALL keep the place in the raw file, the raw text, the kind of claim, the form as written, whether it
is capitalised, the normalised form, and, where the source states them, lemma, the source's own word and
homonym number, meaning, part of speech, grammatical features, original tags, marked syllables, the accepted
ways to stress the word, usage labels and pronunciation. It SHALL also keep how it was read (digital or
image), who confirmed it, and the rule by which any value was derived. A value the source does not state
SHALL stay empty.

#### Scenario: Rebuilding the source line

- **WHEN** the stress marks are put back into a claim's form from a line-based text source
- **THEN** the result equals the source line for every accepted record

#### Scenario: A source puts one variant first

- **WHEN** a source gives two accepted stresses and marks one as main, by a label or by a stated rule of order
- **THEN** that option is ranked recommended and the other permitted, and without such a statement neither is ranked

#### Scenario: Several stress marks

- **WHEN** a word has two stress marks and the source does not say what they mean
- **THEN** the claim keeps both marked syllables and states no way to stress the word

#### Scenario: Stress printed only on an ending

- **WHEN** an entry marks stress on an ending and not on a full word
- **THEN** the ending is kept as printed, and it is attached to a full form only when exactly one form of that
  word fits it

#### Scenario: A phrase

- **WHEN** a source line holds several words
- **THEN** it stays one phrase claim and gives no stress to the single words

### Requirement: One normalisation for all sources

All sources SHALL use the same rules for Unicode form, apostrophes, hyphens, capital letters and stress
marks. The written form SHALL be kept beside the normalised one.

#### Scenario: Letters that contain a mark

- **WHEN** a word contains `й` or `ї` written as a letter plus a combining mark
- **THEN** it normalises to the single letter, and the mark is not read as stress

### Requirement: Every linguistic feature is standardised

Every linguistic feature of every source SHALL be given in one standard, next to the source's own value: part
of speech, grammatical features and lemma in Universal Dependencies (UD), pronunciation in IPA, usage labels
in LexInfo terms or in a defined list of our own. Each mapping from a source value SHALL be listed in a table
with its reason.

#### Scenario: A value UD does not allow

- **WHEN** a mapping yields a feature or value that UD does not list for the language
- **THEN** the run stops and names it

#### Scenario: A tag has no UD counterpart

- **WHEN** a source tag cannot be expressed in UD
- **THEN** it is kept as an original tag and listed as unmapped with its count

### Requirement: Parsers are checked against the raw data

Before a parser is accepted, a random sample of 149 accepted claims SHALL be compared with the raw data by a
reviewer that did not write the parser, and rejected records SHALL be sampled apart, by reason. With no error
found in the 149, the error rate is below 2% at 95% confidence. Every attempt SHALL be recorded. Besides it, up to five records of every claim kind and number of stress marks SHALL be read,
so that rare layouts are seen.

#### Scenario: One error in the sample

- **WHEN** the reviewer finds a wrong claim
- **THEN** the parser is fixed and a new sample is drawn

### Requirement: Processing fits in memory

A source SHALL be processed record by record. A run SHALL stay under 2 GB of memory.

#### Scenario: A run passes the limit

- **WHEN** a run uses more than 2 GB
- **THEN** it is stopped and counts as failed

### Requirement: Stress read from a page image is measured before use

A reader of stress marks from page images SHALL be measured on pages drawn once and not used to develop it. Its
claims SHALL join a build only when no accepted stress on those pages is wrong and at least 150 accepted words
have a stressed `і`. The reader SHALL run on the local computer and give the same answer for the same page image.

A word from a page image SHALL be accepted only when two readers of different kinds give the same vowel.

#### Scenario: The two readers disagree

- **WHEN** the readers give different vowels, or only one of them answers
- **THEN** the word is listed for review and gets no stress claim

#### Scenario: A word with no clear mark

- **WHEN** the reader finds no mark or more than one in a word of two or more syllables
- **THEN** the word is rejected with that reason and no stress is guessed

#### Scenario: A digital source disagrees

- **WHEN** the book's stress differs from a digital source
- **THEN** the book's claim keeps what the page shows
