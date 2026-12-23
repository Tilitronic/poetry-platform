---
id: TASK-13
title: 'Editor: annotation priority is kept per line, not per field'
status: To Do
assignee: []
created_date: '2026-12-23T12:22:15Z'
labels: []
dependencies: []
priority: medium
ordinal: 13000
workflow_history:
  - at: '2026-12-23T12:22:15Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Found in the review of the fix for TASK-1. Orchestrator stores one annotationSource for the whole line. If a user sets stress at revision N, a worker result for the same revision that carries only ipa is rejected too, although the user never touched ipa. Decide whether marks, stress and ipa need their own source.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 A user edit of stress and a worker result for ipa at the same revision are both kept, or the current rule is documented as intended with the reason
<!-- AC:END -->
