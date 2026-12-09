# DIA-261119-yuv6 - S7 (group 10): permission conversion - V2 baseline, four critical agents, overnight profile

---

id: DIA-261119-yuv6
title: "S7 (group 10): permission conversion - V2 baseline, four critical agents, overnight profile"
area: opencode-config
severity: Major
status: OPEN
blocked_by: [DIA-261119-tnx5, DIA-261119-xy1n] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-19
source: inventory
date: 2026-11-19
created: 2026-11-19
updated: 2026-11-19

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

## UPDATE (2026-12-09)

The residual config items left outside the S7 permission conversion are assigned
to **Wave 3, the V2-schema conversion**. They are listed here so S7 can close its
permission scope without silently absorbing schema work:

- `ai-specialist.temperature: 0.3` - agent-level schema field
- the flat `mcp` map -> `mcp.servers`
- `color: "info"` - must become a hex-only color
- `apply_patch` - V2 tool-inventory item
- the 23 `envsitter_*` permission keys - V2 tool-name conversion
- `scout` - the built-in scout guard is disabled under V2

No config file is edited by this section; it records the assignment and the wave
that owns it.
