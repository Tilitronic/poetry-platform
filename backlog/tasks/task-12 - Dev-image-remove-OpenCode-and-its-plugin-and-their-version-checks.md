---
id: TASK-12
title: 'Dev image: remove OpenCode and its plugin, and their version checks'
status: To Do
assignee: []
created_date: '2026-12-23T11:42:35Z'
labels: []
dependencies: []
priority: medium
ordinal: 12000
workflow_history:
  - at: '2026-12-23T11:42:35Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The agents now run on the host with the shared setup. Dockerfile.dev, docker-compose.yml, dev-entrypoint.sh, check-pin-sync.sh, check-tools.sh and test-docker-smoke.sh still install and check OpenCode 2.6.1 and oh-my-opencode-slim. Because of that 'make test-shell' (and so the pre-push hook) fails on a host with another OpenCode version. Rename the volumes only after checking what they hold; pgdata must stay.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The image builds without OpenCode and make test-infra passes
- [ ] #2 make test-shell passes on a host with any OpenCode version
- [ ] #3 The database volume is untouched
<!-- AC:END -->
