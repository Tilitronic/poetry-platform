# DIA-261204-b5we - V2 pending-marker detectors are dead: conspect-pending and analysis-pending never arm on 2.3.2

---

id: DIA-261204-b5we
title: "V2 pending-marker detectors are dead: conspect-pending and analysis-pending never arm on 2.3.2"
area: plugins
severity: Major
status: OPEN
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-04
source: inventory
date: 2026-12-04
created: 2026-12-04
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
evidence: []

---

## Description

On OpenCode 2.3.2 the delegation-observer plugin's PERSISTENCE_RECOMMENDED
detector and its ANALYSIS GATE detector both test the child result text for a
completed-state marker (`state="completed"`, `<task_result>` and the task-id
forms). Measured fact: a completed subagent dispatch carries NO such marker -
success is only the event status - so both regexes are always false and neither
the conspect-pending flag file nor the analysis-pending flag file is ever
written by the plugin.

Consequence: the Research Conspect Gate and the ANALYSIS GATE do not arm from
real dispatches, so any "gate passed" history derived from those markers is
unreliable. The plugin file's own V2 comment already states that the marker
never appears, which makes this a contradiction in the code, not a hypothesis.

Also measured: on 2.3.2 a subagent dispatch result is always the
running-notice object, and there is no foreground dispatch mode; the child's
final text instead arrives later as a SYNTHETIC child-completion message
carrying metadata (source=subagent, childID, state=completed) that the plugin
does not subscribe to.

Task shape: design ticket, not a patch. Options to evaluate:

- (a) gate both detectors on the already-computed succeeded value;
- (b) subscribe to the synthetic child-completion message as the text source;
- (c) declare both gates pure orchestrator discipline and delete the dead
  branches, updating the orchestrator append doc accordingly.

Do NOT invent a bus event name - use the observed synthetic message metadata
only.

## Verification

- [ ] A real dispatch that returns a persistence recommendation causes the
      conspect-pending flag file to appear, OR both dead branches are deleted
      and the orchestrator append doc states that the mechanical trigger is
      retired.
- [ ] The chosen option is recorded on this ticket with its supporting
      evidence.
- [ ] `make test-config` exits 0 and the delegation-observer plugin suite is
      green.

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.
