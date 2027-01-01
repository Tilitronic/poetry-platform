## Purpose

Get every source file in a way that can be repeated and audited: which file, from where, when, under which
licence, and proof that it has not changed since.

## ADDED Requirements

### Requirement: Every source is declared before it is downloaded

Each source SHALL have a declaration with its name, version or release date, download address, format,
licence identifier, the licence's own words, required credit, and its family (the original work it copies).

#### Scenario: Licence is not stated

- **WHEN** a source publishes no licence for its data
- **THEN** its declaration says so, and every export that contains its values is marked as not for release

#### Scenario: Two sources copy one work

- **WHEN** two sources are built from the same original dictionary
- **THEN** they share a family and count as one piece of evidence

### Requirement: Raw files are recorded and never changed

A downloaded file SHALL be recorded with address, date, size and SHA-256, and SHALL be read-only. A later
download of a changed file SHALL become a new version next to the old one.

#### Scenario: A raw file differs from its record

- **WHEN** a raw file is missing, changed or not recorded
- **THEN** every later step stops and names the file

#### Scenario: A download stops halfway

- **WHEN** the connection breaks or the size differs from the announced size
- **THEN** no raw file and no record are left behind

### Requirement: The data folder is set from outside

Raw and built data SHALL live in the folder named by `LEXICON_DATA_DIR`. No file in the repository SHALL
contain the path of a personal machine.

#### Scenario: A large download

- **WHEN** a download would be over 2 GB or would not fit on the drive
- **THEN** it does not start without an explicit permission
