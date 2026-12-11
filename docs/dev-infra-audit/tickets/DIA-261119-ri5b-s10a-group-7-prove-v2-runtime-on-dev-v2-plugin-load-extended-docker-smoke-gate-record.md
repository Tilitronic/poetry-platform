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
updated: 2026-12-07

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

## UPDATE 2026-12-07 (DIA-261203-uwmi): 40978 is commit-scoped - re-measure, do not carry forward

The `orchestrator 40978` figure in Evidence and Re-verify above is the
RESOLVED runtime prompt surface, measured live on the 2.3.2 service at commit
e8169c36. It is therefore COMMIT-SCOPED, not a property of the source tree.

- Composed static source at the time of recording: orchestrator.md 6136 +
  separator + orchestrator_append.md 33755 = 39893.
- The 1085-byte delta is OMO assembly glue (the replacement .md applies first,
  the append file is appended after, plus roster/displayName rewrites) plus any
  drift since e8169c36.
- The resolved number must be RE-MEASURED at this cycle's merge point instead
  of carried forward.
- The marker/structure gate deliberately does not byte-pin the prompt surface.
  It must stay that way.

Pointer recorded in DIA-261203-uwmi.

## UPDATE 2026-12-07 (DIA-261112-exon Phase 5): re-measured at 3b8387c6 - 40978 stays retired

The re-measurement owed above is done. Commit-scoped figures at HEAD
3b8387c6 on branch migration/DIA-261112-exon, OpenCode 2.3.2:

- Composed static source pair at
  `.opencode/oh-my-opencode-slim/`: `orchestrator.md` = 6136,
  `orchestrator_append.md` = 34283 => 40419 (+2 separator = 40421).
- Resolved orchestrator `.system` = 41506 bytes.
- 41506 - 40421 = 1085, the invariant OMO assembly-glue delta: the replacement
  `.md` applies first, the append file is appended after, plus roster and
  displayName rewrites.

The 40978 figure measured at e8169c36 is retired and must NOT be carried
forward into any later cycle: it described a different static pair and a
different commit, not the source tree. Re-measure at each merge point.

The source pair is controlled by a MARKER GATE, not by a byte pin. The
marker/structure gate deliberately does not byte-pin the prompt surface, and it
must stay that way - the only invariant that survives across prompt edits is
the 1085-byte assembly delta, and even that is a property of the OMO version,
not of this repo.

This is a measurement UPDATE only. The ticket stays CLOSED.
