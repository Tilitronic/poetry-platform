---
id: TASK-11
title: 'Editor: remove the unused punctuation table and the debug global'
status: Done
assignee: []
created_date: '2026-12-23T11:41:41Z'
updated_date: '2026-12-23T12:22:41Z'
field_updated_at:
  content: '2026-12-23T12:22:41.447Z'
  status: '2026-12-23T12:22:41.447Z'
labels: []
dependencies: []
priority: low
ordinal: 11000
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
Reaudit (DIA-260827-wfcx, 2026-08-31; C-L2) evidence: tokenizer.ts:24-100 exports a punctuation catalog that tokenize() never reads; TokenType.typographical is never emitted; opusFormattingFilter.ts:205-224 duplicates a cursor loop; :235-286 has an unproven allocation micro-optimization; OpusEditorView.ts:85-103 logs every update and publishes a misspelled window.\_\_edotorView. Impact: extra branches and an undocumented global with no leverage. Correct fix: after semantic regression tests, remove the unused table/type member, the debug global/logging, and simplify the micro-optimization.

Proposed fix: After semantic regression tests, remove the unused punctuation catalog and TokenType.typographical, the duplicated cursor loop, the unproven micro-optimization, and the debug global/logging (window.\_\_edotorView).

From the old ledger: DIA-260831-f1g2 (2026-08; line numbers may have moved, check the evidence first).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Add semantic regression tests for tokenizer/formatting; confirm removal of the unused table, type member, and debug global does not change behavior.
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Fixed on branch editor-and-atlas-fixes; both packages' tests, typecheck and lint pass; reviewed by a model of another vendor, its findings fixed or recorded in TASK-13.
<!-- SECTION:FINAL_SUMMARY:END -->
