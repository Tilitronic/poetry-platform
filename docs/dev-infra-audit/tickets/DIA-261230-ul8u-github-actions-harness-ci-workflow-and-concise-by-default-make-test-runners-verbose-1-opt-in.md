# DIA-261230-ul8u - GitHub Actions harness CI workflow and concise-by-default Make test runners (VERBOSE=1 opt-in)

---

id: DIA-261230-ul8u
title: "GitHub Actions harness CI workflow and concise-by-default Make test runners (VERBOSE=1 opt-in)"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-30
source: inventory
date: 2026-12-30
created: 2026-12-30
updated: 2026-12-30

# --- Session Attribution (v2 schema, optional) ---

session_id: ""
lane_id: ""
agent: ""
model: ""
parent_session_id: ""
attempts: 0
lease_expires_at: "" # ISO-8601; set on DISPATCHED, cleared on COMPLETE
files_touched: []
artifacts: []
evidence:

- commit:77913b9
- commit:1095f331
- commit:1ac88791
- commit:f95c29f44
- make:verify-fast-exit-0
- make:test-config-exit-0-20-passed
- make:test-shell-exit-0-59-files-893-tests
- yaml:harness-ci-valid
- review:4-of-4-verified-closed

---

## Description

Add a path-filtered GitHub Actions harness CI workflow at `.github/workflows/harness-ci.yml` that runs directly on `ubuntu-latest` with pinned Node 24.18.0, pnpm 10.33.0, Bun 1.4.5, OpenCode CLI 2.6.1, OpenSpec CLI 1.7.0, and bats-core v1.14.0, then runs `make test-config`, `make test-shell`, and `bun test` in `.opencode/plugins/__tests__`.

Make `make test-config` validators and the bats wrapper concise by default, printing one passing line per validator or a bats summary line, with `VERBOSE=1` opt-in for raw output. Add `VERBOSE ?= 0` to the Makefile and thread it through both targets.

OpenSpec waiver: no OpenSpec change artifacts were authored; the developer granted a waiver for this CI workflow and test-runner output ergonomics work, recorded here in the ticket.

## Verification

- [x] `.github/workflows/harness-ci.yml` exists with pull_request/push main paths filters, workflow_dispatch, contents: read permissions, cancel-in-progress concurrency, timeout-minutes, and pinned action refs.
- [x] Workflow pins Node 24.18.0, pnpm 10.33.0, Bun 1.4.5, OpenCode CLI 2.6.1, OpenSpec CLI 1.7.0, and bats-core v1.14.0; installs jq, GNU parallel, PyYAML, and ripgrep; uses no container commands.
- [x] Workflow runs `make test-config`, `make test-shell`, and `bun test` in `.opencode/plugins/__tests__`.
- [x] `scripts/run-parallel-validators.sh` prints concise `[PASS]`/`[FAIL]` output by default with warnings suppressed counts, totals, VERBOSE=1 hint, and raw output under VERBOSE=1 or `--verbose`.
- [x] `scripts/__tests__/bats-wrapper.sh` prints a concise summary by default, dumps failing TAP/diagnostics on failure with a VERBOSE=1 re-run hint, and streams raw TAP under VERBOSE=1, `--tap`, or `--formatter`.
- [x] Makefile defines `VERBOSE ?= 0`, threads it into `test-config` and `test-shell`, and documents `VERBOSE=1` in help comments.
- [x] Targeted bats suites pass: harness-ci-workflow 11/11, runner-concise-output 13/13, run-parallel-validators 9/9, bats-wrapper 13/13, check-bats-vendor-drift 10/10.
- [x] `make verify-fast` exit 0; default `make test-config` exit 0 (20 passed); `VERBOSE=1 make test-config` exit 0; `make test-shell` exit 0 (59 files, 893 tests); workflow YAML valid.
- [x] Review findings 4/4 accepted fixes verified-closed; 2 non-defect findings rejected by developer.

## Fix

Implemented the harness CI workflow and concise-by-default test-runner output.

Implementation:

- .github/workflows/harness-ci.yml: path-filtered pull_request/push (main) and workflow_dispatch workflow on ubuntu-latest with pinned Node 24.18.0, pnpm 10.33.0, Bun 1.4.5, OpenCode CLI 2.6.1, OpenSpec CLI 1.7.0, and bats-core v1.14.0; installs jq, GNU parallel, PyYAML, and ripgrep; runs make test-config, make test-shell, and bun test in .opencode/plugins/**tests** directly on the runner with no container commands.
- scripts/run-parallel-validators.sh and scripts/**tests**/bats-wrapper.sh: concise-by-default output with VERBOSE=1 (and --verbose/--tap/--formatter) opt-in for raw output; Makefile adds VERBOSE ?= 0 and threads it into test-config and test-shell.

OpenSpec waiver:

- No OpenSpec change artifacts were authored. The developer granted a waiver for this CI workflow and test-runner output ergonomics work; the waiver is recorded here.

Verification:

- Commits: 77913b9 (ticket), 1095f331 (implementation), 1ac88791 (tests), f95c29f44 (review fixes).
- make verify-fast exit 0.
- make test-config exit 0 (20 validators passed).
- VERBOSE=1 make test-config exit 0.
- make test-shell exit 0 (59 files, 893 tests).
- Workflow YAML valid; harness-ci-workflow tests pass.
- Review findings 4/4 verified-closed.

Review disposition:

- 4 accepted fixes closed in f95c29f44 (pinned OpenCode/OpenSpec/bats-core installs, added paths filters plus test assertions, signal-safe temp cleanup in bats-wrapper).
- 2 non-defect findings rejected: handoff evidence was already provided, and the branch name was developer-directed.

## Re-verify

Final verification evidence (2026-12-30):

- Findings resolution: 4/4 accepted findings verified-closed; 2 non-defect findings rejected by developer.
- make verify-fast exit 0; make test-config exit 0 (20 passed); VERBOSE=1 make test-config exit 0; make test-shell exit 0 (59 files, 893 tests).
- scripts/**tests**/harness-ci-workflow.bats 11/11; runner-concise-output 13/13; run-parallel-validators 9/9; bats-wrapper 13/13; check-bats-vendor-drift 10/10.
- .github/workflows/harness-ci.yml parses as valid YAML.
- scripts/validate-changelog.sh exit 0; scripts/changelog-render exit 0; scripts/tickets rollup --check exit 0.

Closure status: CLOSED.
