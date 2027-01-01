---
id: TASK-5
title: 'Phonetic atlas: the Python loader must import from a fresh checkout'
status: To Do
assignee: []
created_date: '2026-12-23T11:41:41Z'
labels: []
dependencies: []
priority: medium
ordinal: 5000
workflow_history:
  - at: '2026-12-23T11:41:41Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Reaudit (DIA-260827-wfcx, 2026-08-31; C-M1) evidence: load_atlas.py:50-76 looks for dist/python while committed bindings live in scripts/generated/python; analytics-pipeline/pyproject.toml:5-9 declares no flatbuffers, numpy, panphon, or adapter dependency; a direct import raised ImportError. Impact: the architecture-declared Python Adapter does not work from a fresh checkout; not a safe deletion because the cross-language seam is intended. Correct fix: one canonical generated path, an installable Python package, declared deps, and a clean-checkout import/load test.

Proposed fix: Adopt a single canonical generated path, ship the Python adapter as an installable package with declared deps (flatbuffers, numpy, panphon), and add a clean-checkout import/load test.

Caution from a later audit:
Verdict: UNSAFE_AS_SPECIFIED - the repo over-engineering audit's P2 proposal (delete the whole phonetic-atlas loader chain) self-breaks; blocking prerequisites before any deletion:

- packages/phonetics-core/package.json:6-27 makes src/atlas/load-atlas.ts the package main/types/exports and packages/editor-engine/package.json:20 + tsconfig.json:6 depend on it; scripts/gen-jsconfig.sh:119 hard-errors inside make test-infra on a missing declared entry.
- scripts/generate_phonetic_atlas.py:138-139,323-330,485-494 imports the generated Python bindings the proposal deletes (plus flatbuffers/pandas/panphon); test_parity.py/test_load_atlas.py are the only FlatBuffers schema-drift guard.
- The two .bin copies are not redundant (package.json:23-24 vs load_atlas.py:331 vs turbo.json:10 vs .gitignore:13).
  Honest cost: ~3,095 lines, but every part is load-bearing today (package main, test-infra gate, schema-drift guard); net zero until the prerequisites land.

From the old ledger: DIA-260831-r7s8 (2026-08; line numbers may have moved, check the evidence first).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 From a fresh checkout, pip install the adapter and import load_atlas; run an import/load test in CI.
<!-- AC:END -->
