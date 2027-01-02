# lexicon-data

Builds the word database from declared sources. Design: `openspec/changes/lexicon-master-db/`.

```text
sources/<id>/      source.yaml (declaration), manifest.tsv (checksum of the download), count.py (second counter),
                   study.py and DATA.md (measured description), parse.py
src/lexicon_data/  contract.py (record shapes), build.py, fetch.py, checks.py, evaluate.py, paths.py
tests/             conftest.py has `export_of(lines)`: sample lines in, the open SQLite export out
```

Raw files are in `$LEXICON_DATA_DIR/downloads/<id>/<version>/`, read-only; `paths.data_dir()` finds the folder.
Run from this folder: `pixi run --frozen test`.

## Interface the code and the tests share

- `sources/<id>/parse.py` gives `parse(raw_file) -> Iterator[ParsedRecord]` (`contract.Parser`). It reads record by
  record and never holds the file in memory.
- `build()` in `build.py` is the only way from raw files to the export. Its signature and errors are fixed there.
- Normalisation (design.md, decision 4): NFC; apostrophe variants to U+0027; hyphen variants to U+002D; `form` is
  lower case, `written` keeps the case; U+0301 is removed after its position is recorded, never `й` or `ї`.
  A letter that NFC joined with U+0301 (such as `Ќ`) still carries a stress mark.
- A Ukrainian syllable is one vowel letter: `аеєиіїоуюя`.

## Tables of the export

| Table           | Columns                                                                                |
| --------------- | -------------------------------------------------------------------------------------- |
| `source`        | every field of `source.yaml`, and `sha256`                                             |
| `record`        | `source_id`, `record_ref`, `raw_text`                                                  |
| `claim`         | `source_id`, then every field of `contract.Claim` except `stress_options`              |
| `stress_option` | `source_id`, `record_ref`, `item_ref`, `option_number`, `rank`, `primary`, `secondary` |
| `rejected`      | `source_id`, every field of `contract.Rejected`                                        |
| `account`       | `source_id`, `unit` (`record` or `item`), `read`, `accepted`, `rejected`, `skipped`    |
| `build`         | `key`, `value`: `commit`, and one row for the version of Python and of each library    |

Lists of syllables are stored as JSON text, such as `[0, 2]`. `capitalised` and `release_allowed` are 0 or 1.
A record is accepted when it has a claim, rejected when it has none and an item was rejected, else skipped.
