# DIA-261119-ud0v - S3.1-3.2 (group 4): delete needs-input tier; repair pre-push hook, bats, and batch-D manifest

---

id: DIA-261119-ud0v
title: "S3.1-3.2 (group 4): delete needs-input tier; repair pre-push hook, bats, and batch-D manifest"
area: scripts
severity: Medium
status: OPEN
blocked_by: [DIA-261119-kq8x] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "DEVELOPER WAIVER 2026-12-07 (campaign DIA-261112-exon): the blocked_by edge is overridden for the dead-V1 needs-input deletion set because deleting dead modules does not depend on the probe matrix that blocker owns; bash-write-gate and the live permission-ask watchdog are hard-retained and untouched" # free-text: developer signal + reason; empty = no override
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
evidence: []

---

## Description

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

Inspected 2026-12-04 for campaign DIA-261112-exon; LEFT OPEN - the needs-input tier is NOT deleted.

Landed:

- 4.1 locked disposition is recorded in ADR 16 (.sdd/dev-infra/architecture.md:171): delete the observer tier and permission-fast-resolve, keep only the small permission-ask watchdog.
- 4a precursor exists: .opencode/plugins/permission-ask-watchdog.ts PRESENT, 152 lines, feature-detecting ctx.permission.list/reply at :63-66 (plugin surface narrow type at :23-31).
- 4.2 partial: scripts/ticker-render.sh ABSENT (deleted in commit 4b250404).

NOT landed - verified present on disk at 2026-12-04:

- .opencode/plugins/needs-input-observer.ts PRESENT, 1671 lines.
- .opencode/plugins/lib/permission-fast-resolve.ts PRESENT, 216 lines.
- All six V1 suites PRESENT under .opencode/plugins/**tests**/: needs-input-observer.dia189, .fast-resolve, .per-permission-rows, .platform-gate, .reload-dedup, .ticker-expiry.
- scripts/verify-pre-push.sh:170 still names needs-input-observer.dia189.test.mjs; the coupled assertions at scripts/**tests**/verify-pre-push.bats:194, :199 and :378 still hardcode that suite name.
- scripts/**tests**/batch-d-infra.test.mjs:655 still lists ./.opencode/plugins/needs-input-observer.ts in the batch-D manifest.
- .husky/pre-push exists (260 bytes) and delegates to scripts/verify-pre-push.sh; it has NOT been repaired because its target suite still exists.
- The toast/title machinery still lives inside needs-input-observer.ts.

Sequencing, not abandonment: ADR 16 (.sdd/dev-infra/architecture.md:171) defers this 4b deletion until the V2 plugin host is live (after Group 7), because the watchdog is inert on the V1 host (no ctx.permission member) and deleting the only ask-timeout protection early would remove it entirely.

## Re-verify

> To be filled at re-verify time.

## Updates

- 2026-12-04 A5 leftovers found in the V2 port review:
  permission-fast-resolve.ts is imported only by the plugin slated for deletion
  here, and the delegation-observer file still carries stale pre-port line
  references (~line 3156 / ~line 3193 in a 2017-line file) and stale
  `session.error` naming where V2 emits session.execution.failed. Delete and
  refresh together with this ticket.
- 2026-12-07 DEVELOPER WAIVER (campaign DIA-261112-exon, group 4). The
  blocked_by edge (DIA-261119-kq8x) is formally OPEN and is NOT closed here:
  the developer explicitly overrode it for this deletion set, on the grounds
  that deleting dead V1 modules does not depend on the probe matrix that
  blocker owns. The override is recorded in frontmatter gate_override; the
  blocked_by list is deliberately left unchanged so the open edge stays
  visible. Two hard constraints travel with the waiver and both files are
  UNTOUCHED by this commit: `.opencode/plugins/lib/bash-write-gate.ts` (bash
  write gate) and `.opencode/plugins/permission-ask-watchdog.ts` (the live
  permission ask watchdog that replaces the deleted tier). The remaining
  blocked_by edges stay open by design. Status stays OPEN - closing is a
  later bookkeeping step, not part of this commit.
  Deletion set landed: needs-input-observer.ts, lib/permission-fast-resolve.ts,
  the six needs-input-observer.\* suites, the pre-push toast leg, the coupled
  bats assertions, the batch-D S7 manifest entry, the stale comment references
  in delegation-observer.ts and lib/errors.ts, and the two stale docs
  (inventory.md, opencode-infrastructure.md).
