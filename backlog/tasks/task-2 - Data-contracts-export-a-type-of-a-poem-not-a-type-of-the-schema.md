---
id: TASK-2
title: 'Data contracts: export a type of a poem, not a type of the schema'
status: To Do
assignee: []
created_date: '2026-12-23T11:41:40Z'
labels: []
dependencies: []
priority: high
ordinal: 2000
workflow_history:
  - at: '2026-12-23T11:41:40Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Reaudit (DIA-260827-wfcx, 2026-08-31; C-H3) evidence: packages/data-contracts/src/index.ts:9-13 uses typeof contract, so the resulting type has $schema, properties, required rather than instance fields; index.test.ts:8-59 only checks the schema object. Impact: the central cross-app seam gives no compile-time type for real poems; consumers fall back to any or duplication. Correct fix: separately export the schema document and a generated/inferred instance type plus validator/serializer. Design-gated: architecture.md:736-808 describes a Protobuf/Canonical-JSON target while the implementation is Draft-07 JSON Schema.

Proposed fix: Export both the schema document and a generated/inferred instance type with a validator/serializer. Note design gate: architecture.md targets Protobuf/Canonical JSON; reconcile the Draft-07 JSON Schema implementation before finalizing.

From the old ledger: DIA-260831-m3n4 (2026-08; line numbers may have moved, check the evidence first).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Add a test asserting a typed poem instance compiles and validates; confirm consumers get a real instance type.
<!-- AC:END -->
