## Purpose

Build Ukrainian data on heteronyms, words with two equally correct stresses and neologisms, which barely
exists as data. Find dictionaries and publications, read them (with OCR for scans) and turn what they state
into claims that can be checked against the page.

## ADDED Requirements

### Requirement: Publications are registered

Every publication considered SHALL be recorded with its identifier or address, bibliographic data, licence
or access terms, SHA-256 of the file, and whether it was used, with the reason if not.

#### Scenario: A publication under copyright

- **WHEN** a text is not openly licensed
- **THEN** the file and its text stay on this computer, and only short facts with their citation are exported

#### Scenario: A collection forbids bulk download

- **WHEN** a library or journal forbids automated download or text mining
- **THEN** nothing is collected from it by program

### Requirement: OCR is measured before it is trusted

Before scanned pages are read in bulk, each OCR tool SHALL be measured on sample pages typed by hand: character
errors, and the share of stress marks kept on the right letter.

#### Scenario: A tool drops stress marks

- **WHEN** a tool loses or moves stress marks beyond the limit set before the test
- **THEN** it is not used for stress data

### Requirement: Every extracted fact has its quote

A fact read from a text SHALL carry the publication, page and exact quote, and the reader that extracted it.
Code SHALL check that the quote stands in the text of that page.

#### Scenario: A quote is not in the text

- **WHEN** the quote cannot be found on the page
- **THEN** the fact is rejected and counted

#### Scenario: A stress read from a scan

- **WHEN** a stress position comes from OCR
- **THEN** it is marked as such until it is confirmed on the page image or by another source

### Requirement: Readers are measured on sets drawn once

Extraction SHALL be developed on a practice set and measured once on a test set drawn with a recorded seed
and never seen before. The pass mark SHALL be set before the test. Each later batch SHALL be checked by
sample, and a bad sample SHALL stop the reading.

#### Scenario: A word nobody wrote about

- **WHEN** a reader reports a heteronym that the page does not state
- **THEN** it counts as an invented fact, and trap pages with no such statement measure how often this happens

### Requirement: Heteronyms, free variants and neologisms state their grounds

A heteronym SHALL list each reading with its stress and its meaning or grammatical form. A free variant SHALL
name the authority that accepts both stresses and the year it says so. A neologism SHALL
name who called it new or when it was first seen in a dated corpus.

#### Scenario: A word only one author calls new

- **WHEN** one publication calls a word a neologism and no dated evidence supports it
- **THEN** it is kept as that author's claim, not as an established neologism
