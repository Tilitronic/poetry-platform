# DIA-261126-q9r9 - V2 policy amendment - supersede ADR15 core scope (5 developer decisions)

---

id: DIA-261126-q9r9
title: "V2 policy amendment - supersede ADR15 core scope (5 developer decisions)"
area: opencode-config
severity: Major
status: OPEN
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-26
source: inventory
date: 2026-11-26
created: 2026-11-26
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

This ticket records the 2026-11-26 V2 policy amendment that superseded ADR 15
core scope and produced ADR 16 in .sdd/dev-infra/architecture.md. The title
retains the historical "5 developer decisions" wording, but the binding
decision block below carries six developer decisions. Status as of 2026-12-16:
decisions 1-4 are complete on disk; decision 5 is superseded by a later ruling
and awaits developer disposition; decision 6 (baseline gate) remains open and
developer-owned. The ticket stays OPEN.

## Verification

- [x] Decision 1 HANDOFF: automatic handoff contract removed and manual slash commands present (commit 386b8f21; lib/handoff.ts and scripts/validate-handoff.sh absent; make-handoff.md and read-handoff.md present).
- [x] Decision 2 WATCHDOG: permission-ask timeout watchdog present and other needs-input mechanisms deleted (commit 136734c2; later V2-contract updates 87e787b2 and 64b2a50a; needs-input-observer.ts and lib/permission-fast-resolve.ts absent).
- [x] Decision 3 ROSTER: council lane deleted and 13 operational lanes remain (commit 44899422; no council lane in AGENTS.md or active config).
- [x] Decision 4 FETCH-SOURCE: fetch-source-tool.ts and lib/destination-policy.ts present with the 4-tier capture chain retained (V2-tool registration commit 4c6b3b65).
- [ ] Decision 5 SECOND PRESET: superseded on disk by the later DIA-261119-yuv6 preset retirement (single active preset mimo-balanced; shared orchestrator prompt hoisted). Developer disposition pending; NOT closed here.
- [ ] Decision 6 BASELINE GATE: developer-owned and OPEN. make test-config must exit 0 and the four-step policies smoke test must run in poetry-dev-v2 on OpenCode 2.3.2; no recorded four-step pass on 2.3.2 exists, and the claimed 78 pass vs recorded exit 2 at the OMO version-sync step conflict is unresolved. DO NOT tick this box.

## Fix

Status as of 2026-12-16 (DIA-261126-q9r9 stays OPEN):

- Decisions 1-4 are complete on disk:
  - Decision 1 HANDOFF: commit 386b8f21 removed the automatic handoff
    contract; .opencode/plugins/lib/handoff.ts and scripts/validate-handoff.sh
    are absent, and .opencode/commands/make-handoff.md plus
    .opencode/commands/read-handoff.md are present.
  - Decision 2 WATCHDOG: commit 136734c2 added
    .opencode/plugins/permission-ask-watchdog.ts (later V2-contract updates
    87e787b2 and 64b2a50a); needs-input-observer.ts and
    lib/permission-fast-resolve.ts are absent.
  - Decision 3 ROSTER: commit 44899422 deleted the council lane and kept 13
    operational lanes; AGENTS.md and the active config carry no council lane.
  - Decision 4 FETCH-SOURCE: .opencode/plugins/fetch-source-tool.ts and
    .opencode/plugins/lib/destination-policy.ts are present (fetch-source
    registered as a V2 tool in commit 4c6b3b65; 4-tier capture chain retained).
- Decision 5 SECOND PRESET is SUPERSEDED on disk by the later
  DIA-261119-yuv6 change (W3-B commit e5b29287, ticket section
  "Preset + registry"): openai-first-cost-balanced was retired and
  mimo-balanced is the single active preset; the shared orchestrator prompt
  remains hoisted at .opencode/oh-my-opencode-slim/orchestrator.md. Note: the
  DIA-261119-yuv6 F-10 entry records the observer-seat ruling, not this preset
  retirement. Developer disposition of the superseding change is pending.
- Decision 6 BASELINE GATE remains OPEN and developer-owned: make test-config
  must exit 0 and the four-step policies smoke test must run in poetry-dev-v2
  on OpenCode 2.3.2. No recorded four-step pass exists (the 2026-12-03
  policies-smoke-test learnings record defines the procedure only, not a
  destination run result), and the claimed 78 pass conflicts with a recorded
  exit 2 at the OMO version-sync step. That conflict is unresolved. No
  decision-6 checkbox is ticked.

## DEVELOPER DECISIONS (binding, 2026-11-26)

1. HANDOFF: cancel the automatic plugin handoff contract (DIA-085 resolution chain, DIA-124 hard rule, DIA-061 checksum, DIA-093 lane-0 dispatch). Replace with two slash commands, make-handoff and read-handoff, writing and reading .opencode/session/handoffs/HANDOFF-<date>-<branch>.md. Per-session file naming replaces the single-file design so parallel worktrees do not clobber. Consequence: the Batch-Approval Boot Gate section is removed together with lib/handoff.ts and its tests in one commit.
2. WATCHDOG: keep a ~35-line permission-ask timeout watchdog. OpenCode v2 has no ask timeout, so unattended runs would hang forever without it. All other needs-input mechanisms (ticker, WinRT toast, session renaming, fast-resolve) are deleted.
3. ROSTER: delete council (agent block, 6 councillor-\* permissions, seat block, and the COUNCIL DELEGATION section of analyzer_append.md). Keep 13 operational lanes. Seat-model staleness to be confirmed by a separate verification lane before the prompt edit lands.
4. FETCH-SOURCE: keep fetch-source.ts and the 4-tier capture chain as is. Minimum source-archival requirement for the research pipeline is unchanged.
5. SECOND PRESET: keep both presets. Hoist the shared orchestrator prompt out of the two inline copies into one file so the drift gate stays satisfied at zero maintenance cost.
6. BASELINE GATE (open, developer-owned): make test-config must exit 0 and the four-step policies smoke test must run in poetry-dev-v2 on OpenCode 2.3.2 before any deletion. Claims of 78 pass currently conflict with a recorded exit 2 at the OMO version-sync step and must be resolved first.

## Re-verify

Re-verify pending. This ticket stays OPEN: decision 5 (second preset) is
superseded on disk by the later DIA-261119-yuv6 preset retirement and awaits
developer disposition, and decision 6 (baseline gate) remains open and
developer-owned with no recorded four-step policies smoke-test pass on OpenCode
2.3.2 and the unresolved 78-pass vs exit-2 conflict. Review/final closure gates
are still pending.
