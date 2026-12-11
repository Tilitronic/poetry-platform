# DIA-261119-ui01 - S9 (group 6): port delegation-observer to V2 SDK - layout, dispatcher, tools, watchdog, layer-2 hook

---

id: DIA-261119-ui01
title: "S9 (group 6): port delegation-observer to V2 SDK - layout, dispatcher, tools, watchdog, layer-2 hook"
area: delegation-observer
severity: Major
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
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

- commit e8169c36b9dd638648bde898c78ac7759ff12c0e on branch migration/DIA-261112-exon
- two-axis review PASS with no Blocker/Critical/Major
- advisory config audit PASS with no security regression
- decision-variants 458 checked / 458 passed / 0 failed
- make test-config exit 0
- plugin suite 383 pass / 0 fail across 25 files / 653 expects
- make test-shell 745 ok / 0 not ok
- make test-typecheck 0 diagnostics

---

## Description

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

Blocked-by assessment, 2026-12-04 (campaign DIA-261112-exon).

Decoupling (developer decision, 2026-12-04): DIA-261119-xy1n NO LONGER gates this ticket. The group-2 probe matrix does not gate the plugin SDK port; the only genuinely interactive TUI item in it (`--auto` acceptance by the TUI, scripts/overnight.sh:230) is not a prerequisite for porting the plugin export shape. The developer decoupled the two on that basis in this session.

Frontmatter still reads `blocked_by: [DIA-261119-9fua, DIA-261119-xy1n]`: scripts/tickets exposes no blocked-by setter (`scripts/tickets help`: update accepts only --status, --evidence, --fix-file, --reverify-file), and hand-editing frontmatter is out of scope for this lane. Treat the frontmatter edge as a display artifact.

State of both edges at 2026-12-04:

- DIA-261119-9fua: CLOSED on 2026-12-04 as landed in substance (journal retired in 4b250404; stall-sweep cancelled by ADR 16 at .sdd/dev-infra/architecture.md:168; fetch-source retained as-is by ADR 16 at :172). See its Fix section.
- DIA-261119-xy1n: still OPEN, and intentionally so (a separate lane is settling what can be settled without an interactive TUI). Decoupled per the paragraph above.

Effective blocker set for this ticket is therefore EMPTY.

## Port plan (2026-12-04, developer-approved)

Frontmatter edge cleared in this lane: `blocked_by` set to `[]` on 2026-12-04 (developer waived the absent CLI setter), superseding the display-artifact paragraph above.

Contract reference: `.opencode/learnings/external-patterns/2026-12-04-opencode-232-plugin-v2-contract.md`
(loader schema, live 2.3.2 ctx, hook mapping, risk list). Not duplicated here.

Packages (approved, exact pins):

- add "@opencode/plugin": "2.3.2"
- bump "@opencode-ai/plugin": "1.19.6" (exact; satisfies envsitter-guard's ^1.19.3; 1.18.32 and 1.19.6 dist trees are byte-identical so the choice is consumer-range only). Fall back to "^1.19.3" ONLY if bun lockfile dedup strictly requires it, and record why.
- default export shape is { id, setup } only. The legacy `server` property is dropped: 2.3.2's compiled loader schema has no `server` key and rejects {id, server} with Missing key at ["default"]["effect"] / ["default"]["setup"].

Slices:

- Slice 1: permission-ask-watchdog.ts (152 L) - port, migrate its bun test suite to the V2 {id, setup(ctx)} shape, prove live load plus a real pending-ask timeout and rejection on a standalone 2.3.2 server. Lands FIRST because it is the only ask-timeout protection on V2.
- Slice 2: delegation-observer.ts - port with the four behavioral fixes: (1) session.error -> session.execution.failed, (2) session.created payload properties.info.{id,parentID} -> data.{sessionID,parentID}, (3) ctx.client.app.log (4 sites) -> console.warn fallback or a verified V2 logger, (4) ctx.client.session.messages -> session.usage.updated fed cache, plus a live probe of that event's cadence; add session.deleted eviction across all 9 per-session Maps; add session.usage.updated feeding lastContextUsage. Prove live IMMUTABLE_GIT_ENVELOPE injection and that the retained gates actually execute on a standalone 2.3.2 server.
- needs-input-observer.ts: NOT ported. Deletion stays with DIA-261119-ud0v immediately after Group 7 lands, and only after Slice 1 is verified loading, so ask-timeout protection never has a gap.

Open risks carried into the port: V2 logging seam unverified; session.usage.updated cadence unverified; permission.hook("evaluate") ordering vs ask-surfacing is INFERENCE; hot-reload cleanup ordering undocumented. ADR 16:167 wording ("event.input.agent and event.input.sessionID") is known wrong - the evidenced payload has sessionID at top level and input as tool args; correction deferred to memory-manager / DIA-261126-q9r9, and coder must NOT edit .opencode/memory/adr.md.

## Re-verify

Closed 2026-12-04: V2 port committed and proven.

- HEAD e8169c36b9dd638648bde898c78ac7759ff12c0e on branch migration/DIA-261112-exon.
- Two-axis review PASS with no Blocker/Critical/Major.
- Advisory config audit PASS with no security regression.
- Captured gates: decision-variants 458 checked / 458 passed / 0 failed; make
  test-config exit 0; plugin suite 383 pass / 0 fail across 25 files / 653
  expects; make test-shell 745 ok / 0 not ok; make test-typecheck 0
  diagnostics.
