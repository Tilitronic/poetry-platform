# DIA-261230-ql2f - Fix harness telemetry portability on Node 22 and Bun 1.3

---

id: DIA-261230-ql2f
title: "Fix harness telemetry portability on Node 22 and Bun 1.3"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "developer-approved OpenSpec waiver (self-contained portability fix); DIA-175 waiver for single-pass code and test update"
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

- tests:harness-telemetry-41-41
- make:verify-fast-exit-0
- make:test-config-exit-0
- runtime:bun-1.4.5
- runtime:node-24.18.0

---

## Description

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

Replaced the top-level static `node:sqlite` import in `scripts/harness-telemetry.mjs` with an async `loadSqliteDriver()` loader awaited by `loadSqliteSource` / `buildReport` before any DB access:

- Bun (`process.versions.bun` defined): dynamically imports `bun:sqlite`, opens with `{ readonly: true }` for read-only access (`{ create: true }` when creation is requested), and normalizes `.query()` behind the wrapper's `.prepare()` / `.close()` interface.
- Node: dynamically imports `node:sqlite` while temporarily wrapping `process.emitWarning` to drop only `ExperimentalWarning` messages mentioning SQLite, restoring the original in `finally`.
- Driver load/open errors still return `{ error }` and follow the existing fallback/reporting path.

Tests: added a Node clean-stdout/empty-stderr JSON test and updated the Bun smoke test to assert empty stderr plus the `bun:sqlite` import. No inline `node -e` fixture helpers import `node:sqlite`, so no `--no-warnings` / `NODE_NO_WARNINGS=1` changes were needed.

Waivers:

- OpenSpec waiver: developer-granted for this self-contained portability fix.
- DIA-175 waiver: developer-granted for a single-pass code and test update (no separate RED dispatch).

## Re-verify

Verification evidence (2026-12-30):

- Node available: v24.18.0 (no Node 22 binary in mise/nvm; Node 22 import-warning suppression path verified statically). Bun available and exercised: 1.4.5.
- `scripts/__tests__/harness-telemetry.bats`: 41/41 ok (added Node clean stdout/empty stderr test; Bun test asserts empty stderr and bun:sqlite path).
- `make verify-fast`: exit 0 (Prettier clean; turbo typecheck 6/6 successful).
- `make test-config`: exit 0 (validate-plugin-structure.sh all structural gates PASS).
- `scripts/tickets rollup --check`: exit 0.

Closure status: CLOSED.
