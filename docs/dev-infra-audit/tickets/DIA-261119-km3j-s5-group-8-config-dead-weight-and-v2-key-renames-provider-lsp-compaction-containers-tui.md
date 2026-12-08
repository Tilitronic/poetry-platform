# DIA-261119-km3j - S5 (group 8): config dead weight and V2 key renames - provider, lsp, compaction, containers, tui

---

id: DIA-261119-km3j
title: "S5 (group 8): config dead weight and V2 key renames - provider, lsp, compaction, containers, tui"
area: opencode-config
severity: Medium
status: OPEN
blocked_by: [DIA-261119-ri5b, DIA-261119-xy1n] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-19
source: inventory
date: 2026-11-19
created: 2026-11-19
updated: 2026-12-08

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

## Updates

- 2026-12-08 (campaign DIA-261112-exon, Commit C 8c40ce39): the C5 plan text
  said the `git restore *` allow must be placed BEFORE the `git restore .` deny.
  As written that was literally impossible: those denies lived in the GLOBAL
  permission block while the allow is agent-level, so there was no deny below it
  in its own map to sit before, and an agent-level allow appended after the
  global rules would have WON under findLast. The implementer instead
  re-declared both denies (`git restore .` and `git restore --staged .`) at
  agent level AFTER the allow, which preserves the intended precedence.
  Resolved order at adfecf64 (opencode debug agents, coder shell rules): the
  `git restore *` allow sits at agent index 135 and the two re-declared denies at
  136 and 137, so `git restore <file>` allows while `git restore .` and
  `git restore --staged .` deny. Recorded as a NECESSARY ADAPTATION of an
  unexecutable instruction, not scope creep.

- 2026-12-08 (campaign DIA-261112-exon): `.opencode/tui.json` deletion is
  DEFERRED, not done in this series. Two independent preconditions are unmet:
  (1) the spec precondition at
  `openspec/changes/opencode-v2-migration/tasks.md` around line 315 requires a
  V2 panel probe, and no such probe evidence exists on disk; (2) the file is
  blocked-by-reference - three hard gates
  (`scripts/check-omo-version-sync.sh`, `scripts/validate-observer-dedupe.sh`,
  `.opencode/scripts/validate-opencode-config.sh`) and two bats assertions read
  it, so the deletion must land after the daemon restart with the probe
  evidence, not before.

## Re-verify

> To be filled at re-verify time.
