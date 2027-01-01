---
id: TASK-10
title: 'Editor: remove the no-op command producer'
status: To Do
assignee: []
created_date: '2026-12-23T11:41:41Z'
labels: []
dependencies: []
priority: low
ordinal: 10000
workflow_history:
  - at: '2026-12-23T11:41:41Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Reaudit (DIA-260827-wfcx, 2026-08-31; C-L1) evidence: opusDecorator.ts:33-40 is the only production producer and its execute is () => {}; command-bus.ts:16-40 still sorts the queue and runs flush. Impact: document/viewport updates do extra work and mask the real formatting flow. Correct fix: safe deletion of the no-op enqueue. The public CommandBus Seam itself should be removed only after a design decision.

Proposed fix: Delete the no-op producer enqueue path. Remove the public CommandBus Seam only after a design decision.

From the old ledger: DIA-260831-d9e0 (2026-08; line numbers may have moved, check the evidence first).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Confirm removing the no-op enqueue does not change observable formatting; CommandBus remains as a documented seam.
<!-- AC:END -->
