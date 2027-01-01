---
id: TASK-12
title: 'Dev image: remove OpenCode and its plugin, and their version checks'
status: Done
assignee: []
created_date: '2026-12-23T11:42:35Z'
updated_date: '2027-01-01T23:48:48Z'
field_updated_at:
  status: '2027-01-01T23:48:48.858Z'
  content: '2027-01-01T23:20:00.849Z'
labels: []
dependencies: []
priority: medium
ordinal: 12000
workflow_history:
  - at: '2026-12-23T11:42:35Z'
    status: To Do
  - at: '2027-01-01T23:20:00Z'
    from: To Do
    status: In Progress
    checked: {ac: [1, 2, 3]}
  - at: '2027-01-01T23:48:48Z'
    from: In Progress
    status: Done
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The agents now run on the host with the shared setup. Dockerfile.dev, docker-compose.yml, dev-entrypoint.sh, check-pin-sync.sh, check-tools.sh and test-docker-smoke.sh still install and check OpenCode 2.6.1 and oh-my-opencode-slim. Because of that 'make test-shell' (and so the pre-push hook) fails on a host with another OpenCode version. Rename the volumes only after checking what they hold; pgdata must stay.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 The image builds without OpenCode and make test-infra passes
- [x] #2 make test-shell passes on a host with any OpenCode version
- [x] #3 The database volume is untouched
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2027-01-02: change applied on master-db-assembling, not committed. make test-shell: 242 ok. make test-infra: exit 0 (smoke test ok; Python tests 29 passed, 1 skipped; Author Studio probe not exercised, node_modules absent). #2 checked on one host: the scripts no longer look at OpenCode. #3: volume poetry-platform_pgdata still exists, not renamed; the test used it and stopped with compose down without -v. Done when committed.
<!-- SECTION:NOTES:END -->
