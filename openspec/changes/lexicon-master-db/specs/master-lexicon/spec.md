## Purpose

One database that answers "what do the sources say about this word form, and which value do we use", built
only from claims and rebuilt from scratch whenever a source or a rule changes.

## ADDED Requirements

### Requirement: Every value has evidence

Every lemma, analysis, stress pattern and pronunciation SHALL link to at least one claim. A value computed
by a rule SHALL name the rule and its version instead.

#### Scenario: A value without evidence

- **WHEN** a stored value links to no claim and names no rule
- **THEN** the build fails

### Requirement: Grammar and stress are attached only when they match

A stress claim with grammar SHALL attach to the one analysis of that form and lemma that has every feature the
claim states. A claim without grammar, or matching several analyses, SHALL attach to the written form. A claim
on a written form SHALL be passed on to an analysis only when the form has exactly one. A capitalised claim
SHALL NOT pass to a common word, nor the reverse. The outcome of every claim SHALL be recorded and counted.

#### Scenario: A form with two readings

- **WHEN** a source without grammar gives two stresses for a form that has two analyses
- **THEN** neither analysis receives a stress from that claim, and the form is listed as ambiguous

#### Scenario: One analysis receives two stresses

- **WHEN** one analysis receives different patterns and no source states free variation
- **THEN** it is marked as a possible hidden homonym and no pattern is preferred

### Requirement: Words of different sources are linked, not merged

Each source's own split into words SHALL be kept. Two such words SHALL be treated as one only through a
recorded link with its rule and evidence.

#### Scenario: Numbers that do not match

- **WHEN** two sources number the homonyms of a lemma differently
- **THEN** no link is made from the numbers alone

### Requirement: Disagreement is kept and classified

When claims give different stresses, the database SHALL keep all of them and classify the case as: different
words or forms (heteronym), accepted free variation, or a real disagreement between sources.

#### Scenario: Two copies of one dictionary agree

- **WHEN** two claims of one source family support a pattern and one independent claim differs
- **THEN** each side counts as one piece of evidence

### Requirement: The chosen value is a recorded decision

The preferred stress of a form or analysis SHALL come from a written, numbered rule. The rule SHALL be fixed
before the held-out benchmark is looked at. Decisions made by hand SHALL be kept in a file with reasons.

#### Scenario: No rule applies

- **WHEN** no rule decides between patterns
- **THEN** none is preferred, and all are exported as variants

### Requirement: Held-out data never builds the database

The stress benchmark, the unseen sentence set and the test parts of the treebanks SHALL be used only to
measure. The benchmark has been seen before, so it SHALL serve only as a regression check.

#### Scenario: A build input

- **WHEN** a build is asked to read a held-out file
- **THEN** it fails

### Requirement: The build can be repeated

The same raw files, code and config SHALL give the same database content. The database SHALL record the
source versions, code commit, config checksum and tool versions.

#### Scenario: Build twice

- **WHEN** the build runs twice on the same inputs
- **THEN** the exported content has the same checksum

### Requirement: Exports carry their licences

Each export SHALL contain only sources allowed for its purpose and SHALL list their credits.

#### Scenario: A release export

- **WHEN** an export for release is built and a needed source has no licence or forbids the use
- **THEN** that source is left out, and the export reports what was lost
