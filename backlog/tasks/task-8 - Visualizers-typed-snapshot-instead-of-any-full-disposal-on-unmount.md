---
id: TASK-8
title: 'Visualizers: typed snapshot instead of any, full disposal on unmount'
status: To Do
assignee: []
created_date: '2026-12-23T11:41:41Z'
labels: []
dependencies: []
priority: medium
ordinal: 8000
workflow_history:
  - at: '2026-12-23T11:41:41Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Reaudit (DIA-260827-wfcx, 2026-08-31; C-M4) evidence: the 2D visualizer takes an unused any Orchestrator and has an empty update() (visualizer-2d/src/interactive/index.ts:8,47-54); VisualizerContainer.vue:31-50 never calls destroy; the 3D visualizer takes an unused any and on unmount disposes the renderer but not geometry/material (visualizer-3d/src/index.ts:7,32-40,56-59). Impact: the Interface leaks the whole Orchestrator without leverage; remount can leave GPU resources; SSR/interactive render placeholders, not contract data. Correct fix: keep the visualizer Seam but deepen it around a typed contract snapshot plus scene model plus complete lifecycle ownership.

Proposed fix: Deepen the visualizer seam around a typed contract snapshot, a scene model, and full lifecycle ownership (dispose geometry/material, call destroy); remove the unused any Orchestrator.

From the old ledger: DIA-260831-x3y4 (2026-08; line numbers may have moved, check the evidence first).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Add a test that remounts the visualizer and asserts GPU resources are disposed; assert the interface takes a typed contract snapshot, not any.
<!-- AC:END -->
