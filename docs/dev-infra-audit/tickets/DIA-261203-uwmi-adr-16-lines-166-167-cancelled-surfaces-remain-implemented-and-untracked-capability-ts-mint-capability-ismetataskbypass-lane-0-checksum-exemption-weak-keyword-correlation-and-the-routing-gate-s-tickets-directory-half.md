# DIA-261203-uwmi - ADR 16 lines 166-167 cancelled surfaces remain implemented and untracked: capability.ts, mint_capability, isMetaTaskBypass, lane-0 checksum exemption, weak/keyword correlation, and the routing gate's tickets-directory half

---

id: DIA-261203-uwmi
title: "ADR 16 lines 166-167 cancelled surfaces remain implemented and untracked: capability.ts, mint_capability, isMetaTaskBypass, lane-0 checksum exemption, weak/keyword correlation, and the routing gate's tickets-directory half"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-03
source: inventory
date: 2026-12-03
created: 2026-12-03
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

ADR 16 (`.sdd/dev-infra/architecture.md`, lines 158-185) defines the OpenCode V2 clean-core end state. Group 6 of the migration (DIA-261112-exon) implemented the journal-retirement half. Eight of the ADR's cancellations and amendments are still live in the tree and have NO open ticket owning them, so the end state can be lost by attrition.

A re-run of the ledger search at creation time (2026-12-03) confirms no OPEN ticket owns any item: `scripts/tickets search` for capability / mint*capability / bypass / routing-gate / "ticket gate" / "ADR 16" / migration returns only CLOSED tickets (DIA-260902-eqgg, DIA-260825-n5x4, DIA-260901-s4ij) plus one OPEN ticket, DIA-261112-exon, which merely records these items in its own "2026-12-03 - OPEN items from ADR 16 not yet ticketed (P6)" section. One related OPEN ticket exists: DIA-261126-q9r9 (the ADR 16 authoring/policy ticket) whose binding decision 1 cancels the DIA-061 handoff checksum and the DIA-093 lane-0 \_handoff* dispatch - adjacent to, but not the same as, the ticket-gate lane-0 checksum exemption in item 6 below. `scripts/tickets list --status OPEN` shows no ticket for the capability surface, the bypass paths, the weak-correlation branch, or the routing-gate tickets-directory half.

## Untracked items (all anchors re-verified 2026-12-03)

| #   | ADR line | required end state                                                                                                                            | current state                                                                                                                                               | anchor                                                                                                                                                                                                                                                                                                                                                                                                                              |
| --- | -------- | --------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | :166     | `lib/capability.ts` and the capability-token bypass DELETED                                                                                   | 136-line file still present, still imported                                                                                                                 | `.opencode/plugins/lib/capability.ts` (136 lines, confirmed); imported at `.opencode/plugins/delegation-observer.ts:58`                                                                                                                                                                                                                                                                                                             |
| 2   | :166     | `mint_capability` tool CANCELLED                                                                                                              | tool still registered                                                                                                                                       | `.opencode/plugins/delegation-observer.ts:2267` (tool registration; block starts at :2261, token instruction at :2282)                                                                                                                                                                                                                                                                                                              |
| 3   | :166     | `AGENTS.md:36` capability-token bypass path retired                                                                                           | bypass path still documented, at `AGENTS.md:29` (section 2.3 bullet; the ADR's `:36` reference is stale)                                                    | `AGENTS.md:29`                                                                                                                                                                                                                                                                                                                                                                                                                      |
| 4   | :167     | ticket gate SIMPLIFIED to a ~40-line execute.before check requiring an explicit DIA id resolving to an OPEN / IN-PROGRESS / DISPATCHED ticket | `lib/ticket-gate.ts` (383 lines) still implements the full correlation engine                                                                               | `.opencode/plugins/lib/ticket-gate.ts:279` (`isMetaTaskBypass`), called at `.opencode/plugins/delegation-observer.ts:1341`                                                                                                                                                                                                                                                                                                          |
| 5   | :167     | BOTH bypass paths CANCELLED: `[CAPABILITY: CAP-...]` and `isMetaTaskBypass` (`scripts/tickets new` carve-out)                                 | both still active                                                                                                                                           | `[CAPABILITY:]` parsing at `.opencode/plugins/delegation-observer.ts:703` and `:1288` (NOT in `lib/ticket-gate.ts`, which has no CAPABILITY literal); `isMetaTaskBypass` at `.opencode/plugins/lib/ticket-gate.ts:279`, used at `:310`, called at `.opencode/plugins/delegation-observer.ts:1341`                                                                                                                                   |
| 6   | :167     | lane-0 checksum exemption CANCELLED                                                                                                           | exemption still live in code                                                                                                                                | `.opencode/plugins/delegation-observer.ts:692-700` (`isScopeExempt`: `checksum.*verif` / `handoff integrit` skips routing gates) and `:1643-1660` (mechanical boot-gate checksum exemption in the section-10 ticket-gate path). The orchestrator/AGENTS prompt text no longer advertises a lane-0 step (`orchestrator.md:3`, `orchestrator_append.md:244`, `AGENTS.md:229`), so the live surface is the plugin code, not the prompt |
| 7   | :167     | no-ID weak/keyword correlation CANCELLED                                                                                                      | the `ticket_gate_weak_correlation` warn-and-allow branch is live and pinned by a regression test                                                            | `.opencode/plugins/lib/ticket-gate.ts:325` and `:337` (both warn-and-allow returns); pinned by `scripts/test-ticket-gate.sh` check 4 (`:98-108`)                                                                                                                                                                                                                                                                                    |
| 8   | :167     | routing-order gate reads `docs/dev-infra-audit/tickets/` AND `.opencode/learnings/external-patterns/`                                         | reads learnings only; the tickets-directory half is INTENTIONALLY not implemented (a ticket file existing does not prove the section-2.5 gate research ran) | `.opencode/plugins/lib/routing-gate.ts` (246 lines; no `docs/dev-infra-audit/tickets` read - the gate takes `learningsDir` + `learningsIndexPath` only)                                                                                                                                                                                                                                                                             |

Item 8 is a deliberate divergence, not an oversight: the code and the ADR must be reconciled one way or the other, either by implementing the tickets-directory check or by amending ADR 16 line 167 to say the routing gate verifies learnings evidence only.

## Spot-check corrections (applied at ticket creation, 2026-12-03)

1. Item 3: the ADR's `AGENTS.md:36` anchor is stale; the two-escape-hatch capability paragraph is at `AGENTS.md:29`. The claim itself (bypass path still documented) holds.
2. Item 5: the `[CAPABILITY: CAP-...]` parse does not live in `lib/ticket-gate.ts` (no CAPABILITY literal there). It lives in `.opencode/plugins/delegation-observer.ts:703` and `:1288`; the gate module only carries `isMetaTaskBypass`. "Same anchors as 2 and 4" was therefore half wrong.
3. Item 6: the draft's anchor (campaign ticket open-items list + orchestrator prompt bypass paragraph) is wrong about the live surface. The prompt text has already been retired (`orchestrator.md:3`, `orchestrator_append.md:244`, `AGENTS.md:229` say there is no checksum/lane-0 step); the exemption itself is still live in plugin code at `delegation-observer.ts:692-700` and `:1643-1660`. The item is still open, with corrected anchors.
4. Items 1, 2, 4, 7, 8 re-verified exactly as claimed (line counts 136 / 383 / 246; `isMetaTaskBypass` at `:279` and called at `:1341`; both weak-correlation returns present; routing-gate ticket-free).
5. Item 8's ADR text says the routing gate is "152 lines"; the file is 246 lines today. Behavioural claim (learnings only) holds; the size figure is stale.
6. No item was found already resolved, so none is marked resolved. The "dead parameter removed rather than implemented" detail for item 8 is consistent with the current signature but was not re-verified against git history at creation time.

## Why this matters

Items 1-7 describe narrower, simpler governance code than what runs today. Leaving them unowned means the migration's stated end state diverges from the tree with nothing flagging the drift, and each item is small enough that nobody will rediscover it unprompted.

## Verification

- [x] Each of items 1-8 has an owner: either an implementing ticket or an explicit ADR 16 edit recording why it is retained.
- [x] Item 8 is resolved by implementing the tickets-directory read, or by amending ADR 16 line 167 so code and spec agree.
- [x] After the change, `scripts/validate-plugin-structure.sh` and its anti-resurrection guards still pass, and the ticket-gate regression matrix is replaced by behavioural node suites plus the structural gate.

## Fix

See the 2026-12-16 UPDATE below for the canonical record: ADR 16
reconciliation, gate-module comment cleanup, source-anchor fixes, accurate
test-author commit description, and reviewer round-1 corrections. Status was
CLOSED on 2026-12-16 after reviewer targeted re-review passed (see Re-verify
and closure UPDATE below).

## Re-verify

Reviewer targeted re-review cycle 1/2 passed all 11/11 prior findings
verified-closed with no regressions. Coder gate evidence: make test-config
exit 0; make test-shell exit 0; plugin bun test 255 pass / 0 fail / 473
expects / 18 files; pnpm typecheck --force exit 0; pnpm verify:format exit 0;
scripts/tickets rollup --check exit 0; validate-memory-shelf exit 0. ADR 16
reconciliation and structural pins green.

## Updates

- 2026-12-04 A1 doc drift - the orchestrator append doc still describes the
  config-work routing gate as satisfied by a prior ai-specialist PARACRINE
  dispatch.started row in the same session. The implemented gate reads the
  on-disk learnings corpus for a record whose header names the ticket and
  attributes the ai-specialist lane (the journal was deleted with ADR 16). The
  doc as written causes a hard ROUTING GATE block. Fix is doc-only and must NOT
  move the byte-pinned orchestrator prompt surface without a fresh config
  review.

- 2026-12-04 residual doc-drift notes carried out of the k6mf and bnr2
  closeouts. Three items, all tracked here so the retired rule text and its
  stale probes get one sweep when this record is worked:

  (a) The retired DIA-063 keyword-correlation rule is still documented as live
  in AGENTS.md around line 28 - the weak-correlation, warns-and-allows
  path. No implementation and no cover remain behind it. Fix is doc-only
  and must NOT move the byte-pinned orchestrator prompt surface without a
  fresh config review.

  (b) Two static probes still reference the retired section-10 rule: the
  routing-order test asserts a mocked section-10 error prefix that
  production can no longer emit, and the plugin-structure bats fixture
  still lists the retired symbol names. Both are stale references, not live
  rules - repoint or delete them when this record is worked.

  (c) The no-ask guard inspects bash maps only. An ask value on a non-shell
  permission key, in the policies block, or in the model-preset config
  would be invisible to it. Currently zero ask values exist in any of those
  surfaces, so this is coverage breadth, not an active violation.

- 2026-12-07 prompt byte ruling recorded on DIA-261119-ri5b "S10a (group 7):
  prove V2 runtime on dev-v2 - plugin load, extended docker smoke, gate
  record": 40978 is the RESOLVED runtime surface measured live at e8169c36
  (commit-scoped, not a source-tree property) and must be re-measured at this
  cycle's merge point; the composed static source then was 6136 + 2 + 33755 =
  39893, the 1085-byte delta being OMO assembly glue. See that ticket's UPDATE
  block.

- 2026-12-04 breaker denial-prefix trust basis (carried out of k6mf): live tool
  denials in the 2026-12-04 session arrived as a permission-rejected error
  whose message is exactly "Permission denied: " followed by the operation
  (observed for read, glob and edit). The breaker exclusion matches that exact
  prefix on the structured error message only. The remaining unverified point
  is that the host delivers it on the after-hook error channel rather than only
  in free-form output - verify that before widening the exclusion.

## UPDATE 2026-12-07 (DIA-261112-exon cleanup cycle): what landed, and what did NOT close

The cleanup cycle (campaign DIA-261112-exon) landed the drift-clearing items
recorded above. Commit by commit:

e2153652 (fix(config): clear the four accumulated drift items on DIA-261203-uwmi)

- ITEM 1: the config-work routing gate description is now on-disk-learnings
  based (`lib/routing-gate.ts` `hasPriorAiSpecialistGate`), not the retired
  session-scoped PARACRINE `dispatch.started` row. Gate-enforced clause,
  discipline bullet and template header all updated.
- ITEM 2: the AGENTS.md rule was rewritten to the live rule - one governing
  id, that id must name an OPEN ticket, no weak-correlation pass and no
  warn-and-allow; escapes are the meta-task carve-out, a pre-minted capability
  token, and the no-ticket-required lanes.
- ITEM 3a: dead `parseTaskIdFromTaskOutput` (V1 result-text parser) removed
  from `delegation-observer.ts`; the child id comes from
  `result.metadata.sessionID` only.
- ITEM 3b/3c: two stale probes repointed - the mocked section-10 error-prefix
  assertions dropped from `scripts/__tests__/routing-order-gate.test.mjs`, the
  bats fixtures rewritten against the live five-lib surface, and the
  bash-write-tripwire seed repointed to the live `metadata.sessionID` result
  shape.
- ITEM 4: the prompt-byte ruling recorded as an UPDATE block on the CLOSED
  DIA-261119-ri5b.

70c03da0 (fix(config): apply the DIA-261203-uwmi review findings)

- A1: the R1 mirror block in `orchestrator_append.md` (third copy of the dead
  weak/keyword rule) rewritten against the live code.
- A2: the AGENTS.md lead-in scope fixed - it no longer frames the gate as the
  deleted section-10 config-work correlation.
- A3: the dead bats leg asserting `TICKET_ID_FIND_RE` outside its import
  removed.
- A4: the missing imported-but-unused (total=2, usage=0) negative fixture
  added and proved against the gate.
- B1: the `skills` key and its comment block removed from
  `.opencode/opencode.jsonc`; absence is the documented default.
- B2: bash tripwire attribution made fail-closed caller-side - an unattributed
  session gets the scope lane and a model-visible deny instead of a silent
  pass, because the child id arrives only as
  `event.result.metadata.sessionID`.

3b8387c6 (DIA-261112-exon)

- One gate comment brought to past tense: the retained `appendMessageRow`
  manifest entry now reads as a deliberate anti-resurrection guard.
- Adjacent bookkeeping in 1740bf9c: plugin count 3 -> 2 in
  `docs/dev-infra-audit/opencode-infrastructure.md`, and the Gate B comment
  that still named the deleted `lib/permission-fast-resolve.ts` seam.

What this UPDATE does NOT do - read this before assuming the ticket is done:

- The three checkboxes in `## Verification` remain UNCHECKED. None of them is
  satisfied by the commits above.
- Items 1-8 still lack per-item owners: no implementing ticket and no ADR 16
  retention edit exists for any of them. Clearing doc drift is not the same
  work as deciding each item's disposition.
- Item 8 is still unresolved: the routing gate reads the learnings corpus only,
  while ADR 16 line 167 says it reads `docs/dev-infra-audit/tickets/` as well.
  Code and ADR disagree and nothing has been amended.
- The ticket-gate regression matrix still has to be updated to match the
  simplified gate. Retiring the weak-correlation and section-10 assertions
  leaves the matrix smaller than the gate it is supposed to pin; that rewrite
  is still owed.

`## Fix` and `## Re-verify` stay placeholders: this is a progress UPDATE, not a
closeout.

## UPDATE 2026-12-08 (DIA-261112-exon A-E2 series): ADR-16 closure facts, and what still blocks this ticket

Recorded against committed code at adfecf64. This UPDATE does not tick the
three checkboxes above; "Checkbox disposition" at the end says exactly why.

(a) The capability-token half is genuinely REMOVED, not relocated.
`lib/capability.ts` is deleted (Commit A 59a06445; path absent at adfecf64), the
`mint_capability` tool registration and the `[CAPABILITY: CAP-...]` ticket-gate
bypass are gone with it, and no capability token is accepted anywhere -
`grep -rn "mint_capability\|CAPABILITY:" .opencode/plugins/` returns zero hits.
The directive layer says the same: AGENTS.md:29 records that "The
capability-token escape and its `mint_capability` tool are REMOVED
(DIA-261112-exon, ADR 16:167): `lib/capability.ts` is deleted and no
`[CAPABILITY: CAP-...]` token is accepted anywhere." AGENTS.md section 2.5 is
the workflow half of that directive and names no capability escape, so 2.3
states the removal and nothing contradicts it. Items 1, 2, 3 and the
capability half of item 5 are RESOLVED; DIA-261119-kq8x 3.3 records the same.

(b) The narrow `isMetaTaskBypass` is DELIBERATELY RETAINED - a documented
narrowing of ADR 16:167, not an oversight. Current scope: it fires only for the
literal `scripts/tickets new` invocation outside quoted spans, or for the
bookkeeping + closed-ticket pair (AGENTS.md:29; `fieldHasShape` /
`isProceduralField` in `lib/ticket-gate.ts`); the bare `[META-TASK]` marker
authorizes nothing and natural-language substrings are not bypass signals. It
survives for a mechanical reason: a fresh ticket's ID is generated with a random
suffix, so the dispatch that creates the ticket cannot cite its own future ID -
removing the carve-out would deadlock ticket creation. Items 4 and the second
half of item 5 are RESOLVED BY RETENTION, with that rationale recorded here.

(c) `lib/routing-gate.ts` deliberately reads ONLY
`.opencode/learnings/external-patterns` plus `.opencode/learnings/index.md`,
never `docs/dev-infra-audit/tickets/` - the gate takes `learningsDir` +
`learningsIndexPath` and no tickets path (`delegation-observer.ts:72-73` passes
exactly those two). The code documents its own trust-model limit verbatim above
`AI_SPECIALIST_ATTRIBUTION_RE`: "Trust-model limit, accepted not fixed
(DIA-261112-exon): this proves a qualifying record EXISTS on disk for the
ticket; it cannot prove the research happened. A forged or stale record
satisfies it, but git history shows it." Item 8 is therefore a
RESOLVED-BY-DESIGN divergence justified in code - but ADR 16:167 itself has NOT
been amended, so checkbox 2 below stays unmet.

(d) Loop-stop diagnostic residual, ACCEPTED by the developer under the V1 ruling
(Commit E 039f43e8): the duplicate-call streak is recorded at the top of
`execute.before` by design, before any policy gate; `lastError` holds only the
MOST RECENT gate rejection and is dropped whenever the call key changes; and the
4th call's own would-be gate error is never captured, because LOOP STOP throws
before the gates run. The 4th call therefore replays the diagnostic from the
preceding repetition, which is the actionable one. Accepted as a deliberate
trade-off, not a defect.

(e) Cross-reference, NOT closed by this series: the multi-argument "ride-along"
escape in the `.scratch` permission allows (a second rm path riding along on the
broad allow) is a PRE-EXISTING, separately tracked class - DIA-260928-rzty
(escaped delete confirmed; the two-argument ask guards never take effect), with
its evidence sweep on DIA-260928-e5vz and the residual risk accepted at
`.sdd/scratch-lifecycle/architecture.md:38-42`. Commit E closed the rm-shaped
traversal half (`"rm */..*": "deny"`) and Commit E2 the rmdir-shaped half
(`"rmdir */..*": "deny"`); neither touches the multi-argument ride-along.

Checkbox disposition (2026-12-08): NONE of the three is ticked, so this ticket
stays OPEN.

- Checkbox 1 ("each of items 1-8 has an owner: either an implementing ticket or
  an explicit ADR 16 edit recording why it is retained"): items 1-7 are resolved
  by the deletions and retirements recorded above and need no owner. Item 8 is
  the blocker - it has NO implementing ticket and NO ADR 16 edit; its
  justification lives in code and in this UPDATE, which is neither of the two
  forms the checkbox names.
- Checkbox 2 ("item 8 is resolved by implementing the tickets-directory read, or
  by amending ADR 16 line 167 so code and spec agree"): NEITHER was done. The
  code reads learnings only and `.sdd/dev-infra/architecture.md:167` still says
  the gate reads the tickets directory as well, so code and spec still disagree.
- Checkbox 3 ("validate-plugin-structure.sh and its anti-resurrection guards
  still pass, and the ticket-gate regression matrix is updated to match the
  simplified gate rather than deleted wholesale"): the first half is measured
  true (make test-config exit 0 at adfecf64, "validate-plugin-structure.sh: all
  structural gates PASS"), but the matrix half does not match the wording -
  `scripts/test-ticket-gate.sh` was RETIRED (Makefile test-config comment,
  DIA-261204-k6mf F5) with its coverage moved to the behavioural
  `dia217-ticket-gate.test.mjs` suite plus the structural gate, i.e. REPLACED,
  not "updated". Ticking it would misstate the record.

What remains for closure: (i) an ADR 16:167 amendment (or the tickets-directory
implementation) for item 8 - the single load-bearing gap; (ii) ADR text
recording the deliberate `isMetaTaskBypass` narrowing; (iii) an explicit
resolution of the checkbox-3 wording against the retired matrix. Items 1-7 need
no further work.

## UPDATE 2026-12-16 (DIA-261203-uwmi): ADR 16 reconciled, gate modules cleaned

Current on-disk state at this update:

- ADR 16 amended in .sdd/dev-infra/architecture.md (Context, Decision 1
  traceability anchor, Decision 2 Layer 2/Layer 3, Decision 3 preset bullet,
  Consequences). Item 8 states the routing gate reads only
  .opencode/learnings/external-patterns/ plus .opencode/learnings/index.md,
  never docs/dev-infra-audit/tickets/, because a ticket file existing on disk
  does not prove section-2.5 research ran. Ticket-gate wording requires an
  OPEN ticket only (IN-PROGRESS/DISPATCHED hard-block) and drops the stale
  ~40-line size claim; the Traceability Table anchor is corrected to lines
  201-220, row 15 at :219. Module line counts updated to live post-cleanup
  sizes: ticket-gate 306 lines (314 before this dead-comment cleanup) and
  routing-gate 273 lines; retained call-site anchors updated to
  delegation-observer.ts:322-447 and :471-593.
- isMetaTaskBypass narrowing recorded in ADR 16: capability-token path
  ([CAPABILITY: CAP-...] plus mint_capability) cancelled/deleted; narrow strict
  procedural scripts/tickets new carve-out deliberately retained because a
  fresh ticket's random-suffix ID cannot be cited by its own creating dispatch.
  References .opencode/plugins/lib/ticket-gate.ts strict shape and AGENTS.md
  section 2.3.
- q9r9 decision 5 reconciled: single active preset (mimo-balanced) per later
  ruling recorded on DIA-261119-yuv6 (W3-B commit e5b29287; the ticket's F-10
  entry is the observer-seat ruling, not the preset retirement), with the
  shared orchestrator prompt hoisted at
  .opencode/oh-my-opencode-slim/orchestrator.md.
- Gate module and entry-module comment cleanup (zero behavior change):
  ticket-gate.ts is 306 lines with section numbering 1-8 (dead V1 comment
  remnant, stray alias markers, duplicate sentence and double blank line
  removed); routing-gate.ts is 273 lines with its stale session-scoped comment
  updated; delegation-observer.ts:459-470 check-order and fail-closed comments
  corrected (file-not-found and not-OPEN documented as hard blocks, scan
  errors fail closed). Exported symbols, code and isMetaTaskBypass behavior
  are unchanged.
- Source anchors: AGENTS.md line 28 now cites both escape ranges,
  delegation-observer.ts:87-100 and :472-506; scripts/validate-plugin-loads.sh
  stale .server-guard comment corrected.
- Test-author lane: commit db50d22f2d5ed7e4e5471155c615e879cc8153a5 was NOT
  comment-only - it also semantically re-pointed the F1 test (agent
  ai-specialist -> coder, added ticket_id, renamed the test, rewrote
  payloads/fixture) and updated stale weak-correlation/checksum wording;
  follow-up commit ecae72c071588af1870df7c348af68e6064ea370 added a
  falsification control that strengthened coverage and refreshed the
  containment comment. No test files or test scripts were edited in the
  implementation commits.
- Historical correction: the 2026-12-08 UPDATE (a) quotes AGENTS.md:29 as
  saying the capability-token escape and mint_capability are REMOVED. The
  current AGENTS.md line 29 is the DIA-217 procedural carve-out paragraph and
  has no capability-token text; no capability bypass remains in AGENTS.md or
  code.
- Verification checkboxes ticked: item ownership and ADR retention edits are
  covered by this ADR amendment; checkbox 3 wording updated to record the
  matrix replacement by behavioural node suites plus the structural gate
  (scripts/test-ticket-gate.sh was retired by DIA-261204-k6mf F5).
- Reviewer round-1 findings applied in this 2026-12-16 fix loop: ADR OPEN-only
  status and live check-size wording, observer fail-closed comments,
  Traceability Table anchor, AGENTS.md both-range escape anchors, ticket
  evidence de-duplication, and the db50d22f commit description correction.
- Review and final closure gates are still pending; status stays OPEN.

## UPDATE 2026-12-16 (closure)

Reviewer targeted re-review cycle 1/2 verdict: all 11/11 prior findings
verified-closed, no regressions. Final coder gates recorded in Re-verify above
are green; the three Verification checkboxes are ticked with on-disk evidence.
Status set to CLOSED via scripts/tickets update.
