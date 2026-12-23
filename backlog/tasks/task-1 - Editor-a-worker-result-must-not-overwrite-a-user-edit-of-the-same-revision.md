---
id: TASK-1
title: 'Editor: a worker result must not overwrite a user edit of the same revision'
status: Done
assignee: []
created_date: '2026-12-23T11:41:40Z'
updated_date: '2026-12-23T12:22:40Z'
field_updated_at:
  content: '2026-12-23T12:22:40.977Z'
  status: '2026-12-23T12:22:40.977Z'
labels: []
dependencies: []
priority: high
ordinal: 1000
workflow_history:
  - at: '2026-12-23T11:41:40Z'
    status: To Do
  - at: '2026-12-23T12:22:13Z'
    checked: {ac: [1]}
  - at: '2026-12-23T12:22:40Z'
    from: To Do
    status: Done
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Reaudit (DIA-260827-wfcx, 2026-08-31; C-H2) evidence: packages/editor-engine/src/orchestrator/Orchestrator.ts:24-33 rejects only a lower revision and stores no provenance/priority; Orchestrator.test.ts:46-59 pins the equal-overwrite behavior. Impact: a user or MarkPoetry write at revision N can be overwritten by a worker result at the same revision. Correct fix: deepen the Orchestrator Module so its interface takes revision + source/priority and compares (revision, priority); add an equal-revision user-vs-worker test.

Proposed fix: Extend the Orchestrator interface to accept revision plus source/priority and compare (revision, priority); add an equal-revision user-vs-worker test that asserts user priority.

From the old ledger: DIA-260831-k1l2 (2026-08; line numbers may have moved, check the evidence first).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Add a test where a user write and a worker result share a revision; assert the higher-priority (user) write wins.
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Fixed on branch editor-and-atlas-fixes; both packages' tests, typecheck and lint pass; reviewed by a model of another vendor, its findings fixed or recorded in TASK-13.
<!-- SECTION:FINAL_SUMMARY:END -->
