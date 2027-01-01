---
id: TASK-9
title: 'Author Studio: remove the unreachable demo page and unused i18n'
status: To Do
assignee: []
created_date: '2026-12-23T11:41:41Z'
labels: []
dependencies: []
priority: medium
ordinal: 9000
workflow_history:
  - at: '2026-12-23T11:41:41Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Reaudit (DIA-260827-wfcx, 2026-08-31; C-M5) evidence: routes.ts:3-8 declares IndexPage but MainLayout.vue:1-27 has no router-view; IndexPage.vue/ExampleComponent.vue contain demo/todo; i18n is set up with no $t() usage. Impact: contradictory app structure, extra dependencies/assets, and a false entry surface. Correct fix: safely remove the unreachable demo page/component/assets and unused i18n wiring. Empty workers/API/analytics target seams are design-gated, not automatic deletion.

Proposed fix: Remove the unreachable demo page/component/assets and unused i18n wiring from author-studio. Do not delete the empty workers/API/analytics target seams without a design disposition.

From the old ledger: DIA-260831-z5a6 (2026-08; line numbers may have moved, check the evidence first).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Confirm no route references the removed demo page; build succeeds without the removed assets; empty target seams remain as documented futures.
<!-- AC:END -->
