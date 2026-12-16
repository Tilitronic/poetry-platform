# DIA-261216-lird - Agent-Consolidation Wave B fold ai-auditor into reviewer

---

id: DIA-261216-lird
title: "Agent-Consolidation Wave B fold ai-auditor into reviewer"
area: scripts
severity: Medium
status: OPEN
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-16
source: inventory
date: 2026-12-16
created: 2026-12-16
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

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.

## UPDATE (2026-12-16, GREEN implementation)

- Chosen EBDV Variant A reviewer seat: primary `opencode-go/step-5`, fallback
  `opencode-go/minimax-m3.1-flash`, no variant key (step-5 declares no
  variants). Independence preserved from coder (DeepSeek) and from
  ai-specialist (GLM, unchanged separate Phase 1-5 gate).
- RED tests from 7feb8324 green; `make test-config` exit 0; plugin bun suite
  green; changelog entry added via `scripts/changelog-add`.
- DIA-260929-yanz resolved (explicit websearch deny, ai-auditor lane deleted,
  reviewer mcps empty, validator invariant added) and closed.
- Campaign ticket remains OPEN pending independent review.
