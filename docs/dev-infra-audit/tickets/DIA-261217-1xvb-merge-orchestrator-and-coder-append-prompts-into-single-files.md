# DIA-261217-1xvb - Merge orchestrator and coder append prompts into single files

---

id: DIA-261217-1xvb
title: "Merge orchestrator and coder append prompts into single files"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-17
source: inventory
date: 2026-12-17
created: 2026-12-17
updated: 2026-12-17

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

- commit:eed3f719
- commit:e2f5fd5e
- gates:all-exit-0

---

## Description

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

Closure record (2026-12-17, DIA-261217-1xvb):

Commits:

- eed3f719fcbf9f4eb5854019594d6d81c6d5f811 - merge orchestrator/coder append prompts into single files, delete append files, sync validators/tests/docs
- e2f5fd5e21ea0a0bc4a70d94ab4f1e7632542e32 - fix-loop restoring accepted reviewer findings #1-#9, #13-#16 and the .sdd/opencode-config/architecture.md doc references

Summary of changes:

- Merged `.opencode/oh-my-opencode-slim/orchestrator.md` + `orchestrator_append.md` into one 204-line orchestrator.md; merged `coder.md` + `coder_append.md` into one coder.md; deleted both append files.
- Synced validators: `scripts/check-omo-version-sync.sh` (5 required overrides), `scripts/check-orchestrator-prompt-drift.sh` (single-file A4 contract), `scripts/test-interview-enforcement.sh` (merged prompt path).
- Synced tests and docs: batch-d-infra, check-omo-version-sync.bats, check-orchestrator-prompt-drift.bats, routing-order-gate.test.mjs, AGENTS.md, REFERENCE-ONLY.md, .sdd/opencode-config/architecture.md.
- Restored accepted operative invariants in the condensed prompt: single-ROLE reviewer routing (separate ROLE: review and ROLE: audit dispatches), coder-only ticket-gate scope with lane exemptions/unknown fail-closed/carve-out, review-disposition gate, PURE-DISPATCH sole-tool-call rule, A2 error-path recovery, DIA-099 recovery detail, DIA-212 research pre-gate, EBDV/quota-guard, coder template single explicit ROLE, fast-path protocol boundary/logging, merge-report STACK_READY commitment, changelog exact-match + prefix forms.

Review:

- Cycle 1 (base bc624305): FAIL; developer disposition accepted #1-#9, #13-#16 and rejected #10-#12 (no new prose-substring regex assertions in drift tests).
- Fix-loop commit e2f5fd5e; re-review cycle 1/2 PASS: 13/13 prior findings verified-closed, 0 still-open, 0 partial, no new observations.

Gates (green):

- make test-config: exit 0; batch-d-infra 79 pass / 0 fail; orchestrator drift 7 markers, 0 defects; plugin structure gates PASS.
- make test-shell: exit 0; 804 ok, 0 failures.
- plugin bun test: exit 0; 275 pass, 0 fail, 18 files.
- node scripts/**tests**/batch-d-infra.test.mjs: exit 0; 79 pass / 0 fail.
- scripts/validate-memory-shelf.sh: exit 0; 1 passed, 0 failed.
- Container gate poetry-dev; husky pre-commit without --no-verify.

Residual (out of scope, deliberate):

- Stale append-filename comments remain in gated config/plugin files; no gated config/plugin edits were made.
- Manual OpenCode restart + functional dispatch smoke remains for the developer.

## Re-verify

- Manual restart-verify remains pending on the developer: restart OpenCode and confirm the merged orchestrator.md/coder.md prompts load and a single-ROLE reviewer dispatch smoke passes.
- Automated final gates are green (see Fix); ticket closed on that evidence.
- Stale append-filename comments in gated config/plugin files remain as a deliberate out-of-scope residual.
