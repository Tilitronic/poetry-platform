# DIA-261217-j2xj - Container and toolchain upgrade phase 1

---

id: DIA-261217-j2xj
title: "Container and toolchain upgrade phase 1"
area: scripts
severity: Medium
status: OPEN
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
evidence: []

---

## Description

Phase 1 prepares lockstep version bumps for OpenCode, plugin SDK,
oh-my-opencode-slim, and Bun, plus GNU parallel in the dev image. This phase
pauses at the host rebuild boundary before any runtime verification.

## Verification

- [ ] Pre-rebuild checks pass
- [ ] Host rebuild commands are documented in the handoff

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.
