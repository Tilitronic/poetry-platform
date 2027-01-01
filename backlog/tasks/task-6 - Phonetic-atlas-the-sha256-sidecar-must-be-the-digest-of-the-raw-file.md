---
id: TASK-6
title: 'Phonetic atlas: the sha256 sidecar must be the digest of the raw file'
status: Done
assignee: []
created_date: '2026-12-23T11:41:41Z'
updated_date: '2026-12-23T12:22:41Z'
field_updated_at:
  content: '2026-12-23T12:22:41.214Z'
  status: '2026-12-23T12:22:41.214Z'
labels: []
dependencies: []
priority: medium
ordinal: 6000
workflow_history:
  - at: '2026-12-23T11:41:41Z'
    status: To Do
  - at: '2026-12-23T12:22:14Z'
    checked: {ac: [1]}
  - at: '2026-12-23T12:22:41Z'
    from: To Do
    status: Done
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Reaudit (DIA-260827-wfcx, 2026-08-31; C-M2) evidence: generate_phonetic_atlas.py:110-135,442-445 writes a semantic content hash; load-atlas.test.ts:266-282 compares the sidecar only against metadata inside the binary. The actual binary SHA starts 7e59bf37 while the sidecar is e8e96f21. Impact: tampering with arbitrary feature bytes may not change either the metadata or the sidecar comparison; the name and comments promise a guarantee that does not exist. Correct fix: make the sidecar the digest of the raw bytes; keep the semantic provenance hash as a separate clearly named field.

Proposed fix: Store the raw-binary SHA-256 in the sidecar; move the semantic provenance hash to a separate, clearly named field; update tests to compare the sidecar against the real binary digest.

Caution from a later audit:
Verdict: UNSAFE_AS_SPECIFIED - the repo over-engineering audit's P2 proposal (delete the whole phonetic-atlas loader chain) self-breaks; blocking prerequisites before any deletion:

- packages/phonetics-core/package.json:6-27 makes src/atlas/load-atlas.ts the package main/types/exports and packages/editor-engine/package.json:20 + tsconfig.json:6 depend on it; scripts/gen-jsconfig.sh:119 hard-errors inside make test-infra on a missing declared entry.
- scripts/generate_phonetic_atlas.py:138-139,323-330,485-494 imports the generated Python bindings the proposal deletes (plus flatbuffers/pandas/panphon); test_parity.py/test_load_atlas.py are the only FlatBuffers schema-drift guard.
- The two .bin copies are not redundant (package.json:23-24 vs load_atlas.py:331 vs turbo.json:10 vs .gitignore:13).
  Honest cost: ~3,095 lines, but every part is load-bearing today (package main, test-infra gate, schema-drift guard); net zero until the prerequisites land.

From the old ledger: DIA-260831-t9u0 (2026-08; line numbers may have moved, check the evidence first).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Mutate a feature byte, recompute, and assert the sidecar digest changes; confirm the sidecar equals the raw-binary SHA-256.
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Fixed on branch editor-and-atlas-fixes; both packages' tests, typecheck and lint pass; reviewed by a model of another vendor, its findings fixed or recorded in TASK-13.
<!-- SECTION:FINAL_SUMMARY:END -->
