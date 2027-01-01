---
id: TASK-3
title: Run the checks in CI, independent of the local container
status: To Do
assignee: []
created_date: '2026-12-23T11:41:40Z'
labels: []
dependencies: []
priority: high
ordinal: 3000
workflow_history:
  - at: '2026-12-23T11:41:40Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
.github/workflows is absent. scripts/verify-pre-push.sh:79-81 exits 0 when the dev container is unavailable. Impact: a contributor can push without any tests by stopping the container; remote branches have no independent verification.

Reaudit (DIA-260827-wfcx, 2026-08-31) confirms: .github/workflows/ is absent and scripts/verify-pre-push.sh:79-81 returns success when the dev container is down. Impact: stopping Docker lets a push pass with no workspace, OMO, plugin, or Python gate; there is no remote replacement. Correct fix: add a required CI covering workspace TS, OMO, plugins, shell/config, and Python; keep local fail-open only as a UX compromise.

Proposed fix: ### Re-audit at 995cbbb3 (DIA-261104-rhez)

- Verified OPEN. The fail-open half is FIXED:
  `scripts/verify-pre-push.sh:146-148` now exits 1 with
  `!! pre-push blocked: dev container not running`, pinned by
  `scripts/__tests__/verify-pre-push.bats:137` (`assert_status 1`), landed in
  `248c0876`.
- The CI half is NOT met: `.github/` does not exist.

From the old ledger: DIA-260827-gt8l (2026-08; line numbers may have moved, check the evidence first).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 CI added for root JS, embedded OMO, plugin, shell/config, and Python suites; local fail-open retained only as developer convenience, never the sole merge gate.
<!-- AC:END -->
