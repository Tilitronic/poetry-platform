---
id: TASK-7
title: >-
  Phonetic atlas: code generation must fail when a language fails, with one
  output place
status: To Do
assignee: []
created_date: '2026-12-23T11:41:41Z'
labels: []
dependencies: []
priority: medium
ordinal: 7000
workflow_history:
  - at: '2026-12-23T11:41:41Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Reaudit (DIA-260827-wfcx, 2026-08-31; C-M3) evidence: packages/phonetics-core/scripts/codegen.js:69-87 catches each language failure yet still exits success; TS is generated into dist/ts while runtime imports src/atlas/generated; Python has a third copy in scripts/generated/python; the build does not depend on codegen (turbo.json:12-19). Impact: stale/partial adapters are cached as successful generation; schema, code, and binary lack locality. Correct fix: one fail-closed generation Module with atomic canonical outputs and verification. The C++ target should be removed only after a design disposition.

Proposed fix: Make codegen fail-closed (no per-language catch that masks failure), emit atomic canonical outputs to a single location, and make the build depend on codegen. Remove the C++ target only after a design decision.

Caution from a later audit:
Verdict: UNSAFE_AS_SPECIFIED - the repo over-engineering audit's P2 proposal (delete the whole phonetic-atlas loader chain) self-breaks; blocking prerequisites before any deletion:

- packages/phonetics-core/package.json:6-27 makes src/atlas/load-atlas.ts the package main/types/exports and packages/editor-engine/package.json:20 + tsconfig.json:6 depend on it; scripts/gen-jsconfig.sh:119 hard-errors inside make test-infra on a missing declared entry.
- scripts/generate_phonetic_atlas.py:138-139,323-330,485-494 imports the generated Python bindings the proposal deletes (plus flatbuffers/pandas/panphon); test_parity.py/test_load_atlas.py are the only FlatBuffers schema-drift guard.
- The two .bin copies are not redundant (package.json:23-24 vs load_atlas.py:331 vs turbo.json:10 vs .gitignore:13).
  Honest cost: ~3,095 lines, but every part is load-bearing today (package main, test-infra gate, schema-drift guard); net zero until the prerequisites land.

From the old ledger: DIA-260831-v1w2 (2026-08; line numbers may have moved, check the evidence first).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Force a language failure and assert codegen exits non-zero; confirm one canonical output location and that the build depends on codegen.
<!-- AC:END -->
