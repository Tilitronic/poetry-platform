# DIA-261119-kq8x - S2 (group 3): delete self-contained tier and explicit cuts; shrink structure gate

---

id: DIA-261119-kq8x
title: "S2 (group 3): delete self-contained tier and explicit cuts; shrink structure gate"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [DIA-261119-xy1n, DIA-261204-bnr2] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "waived" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "DEVELOPER WAIVER 2026-12-07: deleting a dead V1 plugin (preset-model-guard.ts + its 3 suites + fixture, sub-item 3.1 only) does not depend on the probe matrix owned by DIA-261119-xy1n, so that still-open edge is overridden, not satisfied; DIA-261204-bnr2 is already CLOSED. Waiver carries hard constraints: lib/bash-write-gate.ts and permission-ask-watchdog.ts stay untouched." # free-text: developer signal + reason; empty = no override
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

S2 sub-items, each re-proved against committed code at adfecf64 (campaign
DIA-261112-exon, Commits A-E2) - not against the earlier Commit A narrative:

- [x] 3.1 `.opencode/plugins/preset-model-guard.ts` deleted with its three
      suites and shared fixture (85b16450); path absent at adfecf64.
- [x] 3.2 `lib/circuit-breaker.ts` deleted, with `apoptosisSessions`,
      `sessionWorktrees`, `safeRemoveWorktree`, `runApoptosis` and the whole
      `session.idle` / `session.execution.failed` handlers (Commit A 59a06445).
      The "separate review" this ticket demanded at :95-99 IS that cycle - plan of
      record `.opencode/learnings/external-patterns/2026-12-08-dia-261112-exon-commits-a-b-c-d-plan.md`
      section 2. Path absent.
- [x] 3.2 formatter half: `lib/formatter.ts` RETAINED per ADR 16:175
      (`.sdd/dev-infra/architecture.md:175`) with only the duplicated DIA-105
      comment blanket trimmed. File present, imported by the plugin, and in the
      Gate A manifest.
- [x] 3.3 `lib/capability.ts` deleted and its AGENTS.md doc half with it
      (AGENTS.md:29 records the capability-token escape and `mint_capability` as
      REMOVED); path absent, and zero `mint_capability` / `CAPABILITY:` occurrences
      remain under `.opencode/plugins/`.
- [x] 3.4 `.opencode/tools/get-my-session-id.ts` deleted (ADR 16:172); path
      absent.
- [x] 3.5 `lib/bash-write-gate.ts` RETAINED and now IN the Gate A manifest with
      `classifyBashWrite`, so the DIA-261204-bnr2 retain constraint is structural
      rather than a comment.
- [x] 3.7 the paracrine row scan is gone: `lib/routing-gate.ts` no longer
      imports `TICKET_ID_FIND_RE` and resolves the dispatch id through
      `resolveGoverningTicketId` (`lib/ticket-gate.ts` exported, used at
      `routing-gate.ts:24` and `:182`).
- [x] 3.8 `scripts/validate-plugin-structure.sh` Gate A manifest is exactly the
      six live modules (errors, ticket-gate, routing-gate, envelope-gate,
      bash-write-gate, formatter) in both `gateA_symbols` and `retained`.
- [x] `scripts/__tests__/batch-d-infra.test.mjs` S1 plugin-classification
      describe retired - only the relocation comment at :269 remains.
- [x] Both `blocked_by` edges CLOSED: DIA-261119-xy1n (closed 2026-12-07) and
      DIA-261204-bnr2 (closed 2026-12-04), re-checked with `scripts/tickets show`
      on 2026-12-08.
- [x] Gates at adfecf64: make test-config exit 0 (54 PASS / 0 FAIL, 113 node
      subtests), make test-shell exit 0 (731 ok / 0 not ok), bun test exit 0 (254
      pass / 0 fail / 464 expect across 17 files), tsc --noEmit exit 0 (0
      diagnostics).

## Fix

Inspected 2026-12-04 for campaign DIA-261112-exon; LEFT OPEN - only part of S2 landed.

Landed:

- 3.2 partial: empty-result detection and failureCap were retired with the JSONL journal (commit 4b250404; both suites are ABSENT under .opencode/plugins/**tests**/). Evidence: campaign ticket DIA-261112-exon, section "2026-12-03 - Group 6 landed: journal retirement and the re-pointed gate", item 1.
- 3.7: the paracrine row scan is gone; .opencode/plugins/lib/routing-gate.ts:22 imports TICKET_ID_FIND_RE and :159 correlates on the dispatch ticket id.

NOT landed - verified present on disk at 2026-12-04:

- 3.1 .opencode/plugins/preset-model-guard.ts PRESENT, 275 lines.
- 3.2 .opencode/plugins/lib/circuit-breaker.ts PRESENT, 135 lines. The edit-time formatter half of 3.2 is superseded by ADR 16 (.sdd/dev-infra/architecture.md:175 retains lib/formatter.ts, 258 lines), so formatter is not work; circuit-breaker deletion is not superseded and remains outstanding.
- 3.3 .opencode/plugins/lib/capability.ts PRESENT, 136 lines. ADR 16 cancels it (.sdd/dev-infra/architecture.md:166) and AGENTS.md:29 still documents the [CAPABILITY: CAP-...] bypass, so the doc half of 3.3 is also outstanding.
- 3.4 .opencode/tools/get-my-session-id.ts PRESENT; ADR 16 (.sdd/dev-infra/architecture.md:172) schedules its deletion.
- 3.5 .opencode/plugins/lib/bash-write-gate.ts PRESENT, 289 lines. EXCLUDED FROM THIS TICKET'S SCOPE (hard constraint, DIA-261204-bnr2, 2026-12-04): this module is RETAINED, not deleted. It is the real guard for writes, and the permission `ask` rule is not a substitute for it because headless unattended resolution turns `ask` into allow. Do not delete, shrink, re-point or disable it under this ticket.
- 3.8 NOT shrunk: scripts/validate-plugin-structure.sh:31, :33 and :34 still map capability/formatter/circuit-breaker symbols, :37 keeps them in the `retained` array, and :63+ still lists the stall-sweep/formatter/circuit-breaker/capability symbols in `prohibited_symbols`.

Nothing in this ticket was closed; a partial deletion set would leave the tree half-migrated.

## Updates

- 2026-12-04 (campaign DIA-261112-exon): blocked_by gains DIA-261204-bnr2, and item 3.5 is excluded from scope. HARD CONSTRAINT: the bash write gate is the real guard for writes and must be RETAINED; the permission `ask` rule is NOT a guard, because headless unattended resolution turns `ask` into allow - see DIA-261204-bnr2.

- 2026-12-07 (campaign DIA-261119-kq8x, developer waiver): ONLY sub-item 3.1 (preset guard deletion) lands in this commit. Deleted `.opencode/plugins/preset-model-guard.ts` (275 lines), its three suites `__tests__/preset-model-guard.dia260918-t{1,3,5}.test.mjs`, and `__tests__/helpers/preset-model-guard-fixture.mjs`. Zero script references existed (verified by grep over `scripts/`); no validator or plugin array names the guard (auto-discovered), so no script repair is owed.

  Blocked-by state is recorded honestly, NOT faked as unblocked: `blocked_by` stays `[DIA-261119-xy1n, DIA-261204-bnr2]`. Of those, DIA-261204-bnr2 is already CLOSED; the DIA-261119-xy1n edge is OVERRIDDEN by developer waiver, not satisfied - a dead V1 plugin deletion does not depend on the probe matrix that blocker owns. Waiver constraints honoured: `lib/bash-write-gate.ts` and `permission-ask-watchdog.ts` were not touched.

  STAYS OPEN, explicitly NOT part of this commit: 3.2 the circuit-breaker module (`lib/circuit-breaker.ts`), 3.3 the capability module (`lib/capability.ts` + its AGENTS.md doc half), 3.4 the session-id tool (`.opencode/tools/get-my-session-id.ts`), and 3.8 the structure-gate shrink (`scripts/validate-plugin-structure.sh`). `status` remains OPEN.

- 2026-12-07 (campaign DIA-261112-exon, bookkeeping closeout at 3b8387c6).
  Item-by-item state after the cycle:

  3.1 DONE. `preset-model-guard.ts`, its three suites
  (`preset-model-guard.dia260918-t{1,3,5}.test.mjs`) and the shared fixture
  were deleted in 85b16450, under the recorded DIA-261119-xy1n waiver: that
  edge is OVERRIDDEN, not satisfied, and `blocked_by` stays
  `[DIA-261119-xy1n, DIA-261204-bnr2]` as-is.

  `lib/bash-write-gate.ts`: EXCLUDED from this ticket's scope and RETAINED per
  DIA-261204-bnr2. Do not delete, shrink, re-point or disable it. It is the
  real guard for writes; the permission `ask` rule is not a guard, because
  headless unattended resolution turns `ask` into allow. Its absence from the
  Gate A retained map in `scripts/validate-plugin-structure.sh:35-42` is now
  its own ticket - nothing structural currently stops its deletion.

  `permission-ask-watchdog.ts`: RETAINED - the small ask-timeout tier kept by
  ADR 16 (`.sdd/dev-infra/architecture.md:171`).

  3.2 `lib/circuit-breaker.ts`: NOT deleted. It was ported to V2 and stays
  live under DIA-261204-k6mf: imported at
  `.opencode/plugins/delegation-observer.ts:73` (`ToolCircuitBreaker`) and
  instantiated at `:842` (145 lines). V2 has no `doom_loop` action, so the
  module cannot be removed without a separate review.

  Still OPEN: 3.3 `lib/capability.ts` (+ its AGENTS.md doc half), 3.4
  `.opencode/tools/get-my-session-id.ts`, and 3.8 the
  `scripts/validate-plugin-structure.sh` shrink (`gateA_symbols` at :35 and
  `retained` at :42 still map capability/formatter/circuit-breaker).
  `status` remains OPEN.

- 2026-12-08 (campaign DIA-261112-exon, Commit A): 3.2, 3.3, 3.4 and 3.8 all
  land. Item by item:

  3.2 `lib/circuit-breaker.ts`: DELETED. The "separate review" this ticket
  demanded at :95-99 IS this cycle - the developer-approved four-commit package
  recorded at
  `.opencode/learnings/external-patterns/2026-12-08-dia-261112-exon-commits-a-b-c-d-plan.md`
  section 2. Deleted with the module: its import and instantiation, the
  `apoptosisSessions` short-circuit in both hooks, `sessionWorktrees`,
  `safeRemoveWorktree`, `runApoptosis`, and the whole `session.idle` /
  `session.execution.failed` handlers (with the breaker gone they held only a
  role computation nothing read). Its replacement is a lightweight
  `execute.before` duplicate-call detector landing in Commit B of the same
  campaign - recorded as an UPDATE bullet on DIA-261204-k6mf. Suites deleted
  with it: `circuit-breaker.test.mjs`,
  `dia261204-k6mf-circuit-breaker.test.mjs`,
  `delegation-observer.v2-state-lifecycle.test.mjs` (its only two cases were
  apoptosis), plus the apoptosis cases in
  `delegation-observer.subagent-result.test.mjs`.

  3.3 `lib/capability.ts`: DELETED, and its AGENTS.md doc half with it.
  AGENTS.md:28-29 no longer names a capability token as an escape and states
  that bootstrap / ai-infra-application go through a normal OPEN ticket created
  first via `scripts/tickets new`. The `mint_capability` tool registration, the
  `[CAPABILITY: ...]` ticket-gate bypass and `isScopeExempt`'s capability
  branch are gone too (the helper had no other caller, so it died whole). ADR
  16:167 is now fully implemented for the capability half; the narrowed
  `isMetaTaskBypass` is the deliberate remainder recorded in DIA-261203-uwmi.
  Suites deleted: `capability.test.mjs`, `capability-tokens.test.mjs`, plus the
  capability cases in `dia217-ticket-gate.test.mjs`,
  `dia261204-k6mf-lane-gating.test.mjs`, `plugin-load-smoke.test.mjs` and
  `delegation-observer.tool-result-shape.test.mjs`.

  3.4 `.opencode/tools/get-my-session-id.ts`: DELETED (ADR 16:172). No code
  reference remains; only prose (`to-tickets/SKILL.md`, `_TEMPLATE.md`, older
  tickets) still names the tool, and prose is not a consumer.

  3.8 `scripts/validate-plugin-structure.sh`: SHRUNK to the six live lib
  modules - errors, ticket-gate, routing-gate, envelope-gate, bash-write-gate,
  formatter - in both `gateA_symbols` and `retained`, with the deleted modules'
  symbols kept in Gate B as anti-resurrection guards. 3.5
  `lib/bash-write-gate.ts` is now IN the retained map with its
  `classifyBashWrite` symbol, so the DIA-261204-bnr2 retain constraint is
  structural rather than a comment. Measured evidence and the bats fixture
  rewrite are on DIA-261023-fuvx, which this change closes.

  `status` stays OPEN in this commit: every sub-item is now answered, but
  closing this ticket was not part of Commit A's authorised scope - that is the
  campaign closeout's call.

- 2026-12-08 (campaign DIA-261112-exon, series closeout at adfecf64): CLOSED.
  Every S2 sub-item was re-checked against committed code rather than the
  Commit A narrative, and each is now satisfiable: 3.1 absent, 3.2
  circuit-breaker absent with the formatter retained per ADR 16:175 (comment
  blanket trim only), 3.3 absent together with its AGENTS.md doc half, 3.4
  absent, 3.5 retained and structurally pinned in the Gate A manifest, 3.7's
  paracrine scan replaced by `resolveGoverningTicketId`, 3.8's manifest exactly
  six modules, and the batch-d S1 describe retired.

  Both `blocked_by` edges are now CLOSED tickets, so the 2026-12-07 developer
  waiver is no longer load-bearing; `blocked_by` is left untouched as the
  historical edge record and was NOT rewritten to fake an unblocked state.
  `## Verification` now carries the anchored checklist in place of the creation
  placeholder. Gates at the closeout commit adfecf64: make test-config exit 0
  (54 PASS / 0 FAIL, 113 node subtests), make test-shell exit 0 (731 ok / 0 not
  ok), bun test exit 0 (254 pass / 0 fail / 464 expect, 17 files), tsc
  --noEmit exit 0 (0 diagnostics).

## Re-verify

> To be filled at re-verify time.
