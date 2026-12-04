# DIA-261119-ri5b - S10a (group 7): prove V2 runtime on dev-v2 - plugin load, extended docker smoke, gate record

---

id: DIA-261119-ri5b
title: "S10a (group 7): prove V2 runtime on dev-v2 - plugin load, extended docker smoke, gate record"
area: docker
severity: Medium
status: CLOSED
blocked_by: [DIA-261119-ui01] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-19
source: inventory
date: 2026-11-19
created: 2026-11-19
updated: 2026-12-04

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

- live service instance pid 2155366 started 2026-12-04T20:39:32Z after newest commit e8169c36
- zero failed loads for delegation-observer and permission-ask-watchdog; only expected failure is needs-input, slated for deletion
- resolved prompt surface byte-exact: orchestrator 40978 architector 3055 openspec-plan 8555 reviewer 6556
- immutable git envelope injection dogfooded live across two reviewer dispatches, gates evaluating authored text only

---

## Description

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

> To be filled at fix time.

## Re-verify

Closed 2026-12-04: V2 runtime proven live (after DIA-261119-ui01 was closed).

- Live service instance pid 2155366 (`serve --service`) started
  2026-12-04T20:39:32Z, after the newest commit e8169c36
  (2026-12-04T19:28:42Z).
- Zero failed loads for the delegation-observer and permission-ask-watchdog
  plugins in the newest run; the only expected load failure is the needs-input
  plugin, which is slated for deletion (DIA-261119-ud0v).
- Resolved prompt surface byte-exact: orchestrator 40978, architector 3055,
  openspec-plan 8555, reviewer 6556.
- Immutable git envelope injection dogfooded live across this session's two
  reviewer dispatches, with the gates evaluating authored text only.
