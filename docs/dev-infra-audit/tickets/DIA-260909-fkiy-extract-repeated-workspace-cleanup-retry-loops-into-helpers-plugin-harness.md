# DIA-260909-fkiy - extract repeated workspace-cleanup retry loops into helpers plugin-harness

---

id: DIA-260909-fkiy
title: "extract repeated workspace-cleanup retry loops into helpers plugin-harness"
area: opencode-config
severity: Medium
status: DEFERRED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: "DIA-260903-o7n0"
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-09-09
source: inventory
date: 2026-09-09
created: 2026-09-09
updated: 2026-12-16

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
evidence: []

---

## Description

Post-audit cleanup item 3 from ponytail audit /tmp/architecture-review-20260909-170245.html (ephemeral; substance carried here). Parent context: DIA-260903-o7n0 de-bloat + observer-lib extraction work. Item 1 ALREADY FIXED at 420ce4f.

Extract repeated workspace-cleanup retry loops from the live 18 Bun suites into helpers/plugin-harness.mjs. Today those suites duplicate the same tmpdir cleanup with retry/backoff (fs.rm with retries, EAGAIN/EBUSY handling, setTimeout loops). Centralize into a shared helper: `cleanupWorkspace` or `createTempWorkspace`/`cleanupTempWorkspace` pair in `.opencode/plugins/__tests__/helpers/plugin-harness.mjs`.

Estimated savings: -120..-200 LOC deduplicated. The helper already hosts mockOpencodePlugin / harness scaffolds per DIA-260903-o7n0 disposition D - extend it, do not create a new helper file.

Guard (MANDATORY): do NOT delete the 7 extracted production modules. This ticket is test-helper extraction only - no production module deletions.

Constraints from DIA-260903-o7n0 disposition:

- .mjs rationale is repo-wide node-runnable convention (Bun transpiles TS natively), not strip-types
- Helper imports ONLY `mock` from `bun:test`, never `test`/`expect` (harness scenarios run under bun run)
- Idempotent mocks, explicit cleanup handles, exit handler is fail-safe only

Source: ponytail audit item 3, DIA-260903-o7n0 follow-up. Campaign ticket DIA-260901-91qy.

## Verification

- [ ] The 18 Bun suites no longer contain inline cleanup retry loops (grep for retry/fs.rm loops confined to helper)
- [ ] helpers/plugin-harness.mjs exports cleanup helper(s) and all 18 suites import it
- [ ] Helper handles EAGAIN/EBUSY with bounded retries, removes path from exit-handler registry on success
- [ ] The 7 extracted production modules untouched
- [ ] LOC delta -120..-200 verified via git diff --stat
- [ ] All 18 Bun suites pass with helper in place

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.

## UPDATE (2026-12-09 V2 retarget)

Removed from the premise: the capability-loader guards and the independent
checksum logic named in the mandatory guard. Both were deleted with the V1
plugin surface (ADR 16 - capability minting and the SHA256 handoff checksum are
cancelled), so there is nothing left to protect.

Live remainder: the extraction itself, now against the live 18 Bun suites (the
premise's "16 suites" was the V1 count) and the still-present
`helpers/plugin-harness.mjs`; the 7 extracted production modules remain the
do-not-delete set.

## UPDATE (2026-12-16 triage)

Status set to DEFERRED: helpers/plugin-harness.mjs already exports
createTempWorkspace, but grep shows inline cleanup retry loops still in
bash-write-tripwire.test.mjs and dia217-ticket-gate.test.mjs among the 18 live
suites. Remaining work is test-helper extraction (refactor cleanup); non-urgent
future backlog.
