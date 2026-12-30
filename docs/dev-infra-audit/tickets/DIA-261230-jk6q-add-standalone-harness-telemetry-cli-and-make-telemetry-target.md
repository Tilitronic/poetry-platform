# DIA-261230-jk6q - Add standalone harness telemetry CLI and make telemetry target

---

id: DIA-261230-jk6q
title: "Add standalone harness telemetry CLI and make telemetry target"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "developer-approved OpenSpec waiver (self-contained observability utility); DIA-175 waiver for fix cycle 1 test updates"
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

- commit:2ea11473
- commit:aa371a5
- tests:harness-telemetry-40-40
- live-smoke:2026-12-30

---

## Description

Add a standalone, project-agnostic harness telemetry CLI at `scripts/harness-telemetry.mjs` plus a `make telemetry` target. The CLI reports token usage, cache behavior, tool usage, subagent activity, and quota consumption from harness session data.

Scope summary:

- Standalone `scripts/harness-telemetry.mjs` (no project-specific coupling).
- `make telemetry` target wrapping the CLI.
- Reporting: tokens, cache, tools, subagents, quota.

OpenSpec waiver: the developer pre-approved an OpenSpec waiver for this self-contained developer observability utility; recorded here.

Waivers recorded:

- OpenSpec waiver: developer-approved for this self-contained observability utility; no retro OpenSpec artifacts required.
- DIA-175 waiver: developer granted a waiver for fix cycle 1 so code and test updates could be applied in one pass; the original RED tests were authored by a separate coder instance.

## Verification

- [x] `scripts/harness-telemetry.mjs` exists and runs standalone.
- [x] `make telemetry` target invokes the CLI.
- [x] Output reports tokens, cache, tools, subagents, and quota.
- [x] No project-specific coupling in the CLI.

## Fix

Implemented in commit 2ea11473 (scripts/harness-telemetry.mjs, make telemetry and make telemetry-sync targets, 30-test bats suite) and fix cycle 1 commit aa371a5 (11 accepted review findings fixed).

CLI behavior:

- Per-agent/per-model token aggregation (uncached input, cache write, cache read, output, reasoning separate), cache_hit_rate, and LOW_CACHE <0.80 for groups with total input > 4096.
- Per-session subagent dispatch, tool-call, and tool-error counts.
- Per-model Go quota burn = model USD cost / model monthly plan cap \* 100; plan_value_x separate; --caps-json and HARNESS_TELEMETRY_CAPS overrides retained; plan banner prices never parsed as caps.
- Flags: --data-dir, --limit, --session, --since, --json, --sync, --cache-file, --plan go|go-plus|go-teams.
- Offline-first sync with atomic validated cache replacement; fetch/parse failures retain previous cache or fall back explicitly; cache write failures exit nonzero.
- SQLite bounded selection first, then messages/parts/jobs only for selected sessions; storage/ JSON fallback for storage-only dirs.
- Explicit --allowance opt-in only; normal reports make no network calls and never print or store OPENCODE_API_KEY.

Waivers:

- OpenSpec waiver: developer-approved for this self-contained developer observability utility; no retro OpenSpec artifacts required.
- DIA-175 waiver: developer granted for fix cycle 1 so code and test updates could be applied in one pass; the original RED test suite was authored by a separate coder instance.

Review outcome:

- Cycle 1 full review: 11 accepted findings fixed in commit aa371a5.
- Targeted re-review cycle 1/2: all 11 findings verified-closed; 0 open.

## Re-verify

Final verification evidence (2026-12-30):

- `scripts/__tests__/harness-telemetry.bats`: 40/40 ok (1..40, 0 failures).
- make verify-fast: exit 0 (Prettier check clean; turbo typecheck 6/6 successful).
- make test-config: exit 0 (validate-plugin-structure.sh all structural gates PASS).
- make test-shell: exit 0 (1..868, all ok).
- scripts/tickets rollup --check: exit 0.
- make telemetry-sync: exit 0 ("Synced pricing cache to /home/dev/.cache/opencode/go-pricing-cache.json").
- Live smoke make telemetry: exit 0; 114 sessions; cache hit rates: deepseek-v4.1-flash 96.12%, step-5 92.79%, hy4-flash 92.49%, glm-5.3 89.01%, glm-5.3-flash 90.58%; researcher 73.87% flagged LOW_CACHE <0.80.
- Live smoke quota: USD spend $20.7259; per-model Go quota burn max 73.91% (step-5 $11.0863/$15); deepseek-v4.1-flash 3.10%, glm-5.3 2.72%, glm-5.3-flash 1.42%, hy4-flash 0.25%; plan_value_x 2.07x labeled separately from burn_percent.

Review outcome:

- Cycle 1 full review: 11 accepted findings fixed in commit aa371a5.
- Targeted re-review cycle 1/2: all 11 findings verified-closed; 0 open.

Closure status: CLOSED.
