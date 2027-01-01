## Why

The stress and syllable engines need a word database that can be trusted. The old one cannot be traced:
grammar sits on the wrong words, records are lost without a trace and source licences are unsettled
(`docs/legacy-modules-analysis.md`). The database is rebuilt from pinned sources, and every value in it
leads back to one of them.

## What Changes

- New package `packages/lexicon-data` (Python): download, describe, parse, merge and export lexical data.
- One folder and one pipeline per source: licence, download record, data description, parser and tests.
- A common "claim" record that every parser writes: one statement of one source about one word form.
- A SQLite master database built only from claims, with conflicts kept and every choice recorded.
- Heteronym, free stress variant and neologism data read from dictionaries and publications, with OCR for scans.
- Ukrainian first, then Polish, then English.

The stress and syllable engine itself is a later change. It reads an export of the master database.

## Capabilities

### New Capabilities

- `source-acquisition`: getting source files, pinning them by version and checksum, recording licence and credit.
- `source-claims`: describing each source and turning it into claim records with nothing lost.
- `master-lexicon`: merging claims into one database with provenance, conflicts and derived exports.
- `literature-evidence`: finding publications, reading them and turning their statements into checked claims.

### Modified Capabilities

None.

## Impact

- New package; no existing module changes behaviour.
- Source data and built databases live outside the repository, in the folder named by `LEXICON_DATA_DIR`.
- Adds Pixi and Snakemake for this package only. The other Python packages keep `uv`.
- `architecture.md` needs one new section for the offline data pipeline, and today says nothing about it.

## Alternatives considered

- Repair the old `ua-stress-engine` master database: rejected. Its records do not keep the source line, so
  wrong merges cannot be found or undone (`docs/legacy-modules-analysis.md`).
- Use an existing package as the only source (`ukrainian-word-stress`, MIT code): rejected. It has one
  stress source with no stated data licence, no syllables and no Polish.
- Status quo, no database: rejected. Without measured data the engines cannot be evaluated.
- Chosen option: rebuild from pinned sources - because every later question (accuracy, licence, removal of a
  source) can then be answered from the data.
