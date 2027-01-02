---
id: TASK-15
title: 'Lexicon data: pilot source, the lang-uk stress list'
status: Done
assignee: []
created_date: '2027-01-01T22:33:29Z'
updated_date: '2027-01-02T09:17:51Z'
field_updated_at:
  content: '2027-01-02T09:17:51.612Z'
  status: '2027-01-02T09:17:51.612Z'
labels: []
dependencies:
  - TASK-14
priority: high
ordinal: 15000
workflow_history:
  - at: '2027-01-01T22:33:29Z'
    status: To Do
  - at: '2027-01-02T09:17:51Z'
    from: To Do
    status: Done
    checked: {ac: [1, 2, 3]}
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
openspec openspec/changes/lexicon-master-db task 1.1. Level L1. Question: do the claim record and the runner hold for the largest source within 2 GB of memory? Wrong if lines cannot be rebuilt or memory passes the limit. Baseline: the raw file itself.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Every accepted record rebuilds its source line
- [x] #2 Sample of 149 records has no wrong claim
- [x] #3 Data drive speed, helper access and peak memory are recorded
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2027-01-02 plan of a small trial (owner asked why not work on T:): write 3 million made-up rows to Parquet, join them with DuckDB (memory limit 1GB) and export to SQLite with an index, once on the Linux disk and once on T:. Compare seconds and check that the SQLite file passes integrity_check. One run each; made-up data.

Result: Parquet write 2.5 s Linux / 3.0 s T:; DuckDB join into SQLite 2.8 / 17.5 s; index and integrity check 2.1 / 53.3 s; 20,000 lookups 0.2 / 27.6 s; 278 MB file, integrity ok on both. One run each; Linux lookups likely helped by cache. Decision: downloads and Parquet stay on T:, SQLite is built on the Linux disk and copied to T:.

2027-01-02 pilot measured at 0ab6ce4 (openspec/changes/lexicon-master-db/pilot-measurements.json): peak memory 0.91 GB, build 11 minutes, SQLite 3.48 GB, two builds same checksum. Data drive speed: see the trial above; copying the export to it takes 42 s. Worker access: dispatched workers can read the data drive (a worker test read it); tests must use made-up folders instead. Largest join not measured: no merge step yet.
<!-- SECTION:NOTES:END -->
