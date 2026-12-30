# DIA-261230-jk6q - Add standalone harness telemetry CLI and make telemetry target

---

id: DIA-261230-jk6q
title: "Add standalone harness telemetry CLI and make telemetry target"
area: scripts
severity: Medium
status: OPEN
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
evidence: []

---

## Description

Add a standalone, project-agnostic harness telemetry CLI at `scripts/harness-telemetry.mjs` plus a `make telemetry` target. The CLI reports token usage, cache behavior, tool usage, subagent activity, and quota consumption from harness session data.

Scope summary:

- Standalone `scripts/harness-telemetry.mjs` (no project-specific coupling).
- `make telemetry` target wrapping the CLI.
- Reporting: tokens, cache, tools, subagents, quota.

OpenSpec waiver: the developer pre-approved an OpenSpec waiver for this self-contained developer observability utility; recorded here.

## Verification

- [ ] `scripts/harness-telemetry.mjs` exists and runs standalone.
- [ ] `make telemetry` target invokes the CLI.
- [ ] Output reports tokens, cache, tools, subagents, and quota.
- [ ] No project-specific coupling in the CLI.

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.
