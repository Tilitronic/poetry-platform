# DIA-261204-b5we - V2 pending-marker detectors are dead: conspect-pending and analysis-pending never arm on 2.3.2

---

id: DIA-261204-b5we
title: "V2 pending-marker detectors are dead: conspect-pending and analysis-pending never arm on 2.3.2"
area: plugins
severity: Major
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "grilled" # grilled | waived | bypassed | partial | skipped
gate_triggers: ["cross-cutting"] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "dead-code deletion + prompt contract correction: zero plugin runtime behaviour change (the detectors never fired on 2.3.2), but the documented enforcement contract changed from plugin-mechanical to orchestrator discipline; design.md:176 (AUD-B3) pre-specifies deletion, not relocation." # free-text: developer signal + reason; empty = no override
discovered: 2026-12-04
source: inventory
date: 2026-12-04
created: 2026-12-04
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

## Decision-variants (Evidence-Backed Decision Variants, recorded 2026-12-07)

Section-2.5 step-1 gate evidence: `.opencode/learnings/external-patterns/2026-12-07-dia-261204-b5we-v2-pending-marker-detectors.md`.
Design authority, which already specifies the outcome: `openspec/changes/opencode-v2-migration/design.md:176`

- "The `conspect-pending.json` and `analysis-pending.json` detectors are **deleted**, not relocated."

### Variant A: gate both detectors on the already-computed `succeeded` value (rejected)

Gate each detector on `succeeded` instead of on the text marker, so a
successful researcher/conspecter dispatch arms the flag.

- Evidence: `openspec/changes/opencode-v2-migration/design.md:172-175`
  ("`execute.after` sees that immediate return, never `<task_result>`"); the
  plugin's own ground-truth comment at
  `.opencode/plugins/delegation-observer.ts:1475-1479` says `metadata.status`
  stays "running" and success is ONLY `event.status`.
- Pros: minimal edit, no state change.
- Cons: fatal - `execute.after` only ever receives the running-notice object,
  so the child's final text is not readable there at all. `succeeded` is true
  for every completed dispatch regardless of whether PERSISTENCE_RECOMMENDED
  was returned, so the detector could not distinguish the flag; it would arm
  the gate on every researcher return (a false-positive machine) and still be
  unable to read `knowledge/<res-id>/`.
- Effort: ~10 lines. Section-10 routing: config-change lane (plugin source).

### Variant B: subscribe to the synthetic child-completion message metadata as the text source (rejected)

Take the text from the synthetic child-completion message
(`source=subagent`, `childID`, `state=completed`) instead of from
`execute.after`.

- Evidence: `openspec/changes/opencode-v2-migration/design.md:175` (completion
  tracking moves to `ctx.event.subscribe()`); the ticket's own Description
  records that the message carries that metadata and the plugin does not
  subscribe to it.
- Pros: would actually see the child's final text.
- Cons: the metadata is INTERNAL with no stable SDK contract (an OpenCode minor
  bump can change it silently, exactly the class of defect this ticket is
  fixing); it complicates hot-reload state (a subscription carrying per-child
  maps must survive plugin reload); and the ticket itself forbids inventing a
  bus event name, so the mechanism would key on undocumented metadata. This
  re-creates the same "permanently false and invisible" failure mode one layer
  down, with no way to detect the drift.
- Effort: 60-100 lines plus harness. Section-10 routing: config-change lane.

### Variant C: declare both gates pure orchestrator discipline and delete the dead branches, flag machinery, tooling and tests (CHOSEN)

Delete both detector branches, the `conspect-pending.json` /
`analysis-pending.json` writers, `scripts/pending-gate-clear` and its bats
suite, the stale session artifacts; rewrite the orchestrator prompt, the
skill and the ANALYSIS GATE bullet so the gate is what it in fact already is:
the orchestrator reading the returned text and verifying the artifacts by read.

- Evidence: this ticket's second acceptance criterion ("the orchestrator append
  doc states that the mechanical trigger is retired") anticipates exactly this
  outcome, and `openspec/changes/opencode-v2-migration/design.md:176` already
  specifies "deleted, not relocated". Precedent: the Group 6 retirement
  (DIA-261112-exon, section "2026-12-03 - Group 6 landed", item 1, and
  DIA-261119-9fua:57): "no speculative code should outlive its consumer - their
  two test suites were deleted whole rather than left passing vacuously", which
  is how empty-result detection and `failureCap` became orchestrator
  self-discipline.
- Pros: honest (the gate keeps working the way it actually works today); it
  removes ~120 plugin lines, a 125-line script, 14 bats tests and a schema
  mismatch that had its own open ticket; no contract to drift; zero behaviour
  change (the detectors were dead).
- Cons: the gate is no longer mechanically enforced, so a forgetful
  orchestrator can close a lane with unverified artifacts; the discipline is
  only as good as the prompt text (it is a HARD GATE in the prompt, and the
  researcher's RETURNED OUTPUT still carries PERSISTENCE_RECOMMENDED, which is
  the real signal).
- Effort: ~1 commit. Section-10 routing: config-change lane (plugin + prompts).

### Variant D: abort / status quo - leave two permanently-false detectors in place (rejected)

Do nothing; keep the dead branches, the flag tooling and the docs that claim a
mechanical trigger.

- Evidence: the ground-truth comment at
  `.opencode/plugins/delegation-observer.ts:1475-1479` and the ticket's own
  measurement; `openspec/changes/opencode-v2-migration/design.md:176` treats
  retention as an explicit deviation.
- Pros: no change, no risk.
- Cons: keeps code that can never run, keeps a 125-line script that can never
  clear anything (DIA-260928-f3c4 exists ONLY because of that impossibility),
  keeps 14 bats tests green-but-vacuous, and keeps prompts instructing the
  orchestrator to check a file that is never written - a documented gate that
  never arms is worse than a documented discipline that does.
- Effort: zero. Section-10 routing: none.

Chosen: Variant C, because it is the only variant that both matches the
measured 2.3.2 contract and satisfies this ticket's own acceptance criteria,
it follows the Group 6 precedent of retiring consumer-less protections whole
rather than leaving them passing vacuously, and it reduces plugin and script
LOC instead of adding a second undocumented contract.

Decided by the developer on 2026-12-07 (recorded in the section-2.5 gate record
named above); this implementer lane only implements variant C.

## Verification

- [x] A real dispatch that returns a persistence recommendation causes the
      conspect-pending flag file to appear, OR both dead branches are deleted
      and the orchestrator append doc states that the mechanical trigger is
      retired.
- [x] The chosen option is recorded on this ticket with its supporting
      evidence.
- [x] `make test-config` exits 0 and the delegation-observer plugin suite is
      green.

## Update 2026-12-07 - review disposition

Accepted residual risk (A2, accepted-by-design, recorded precisely): both gates
are now prompt-only. An orchestrator that skips the BY READ verification can
close a researcher lane, or dispatch the analyzer, with unverified artifacts and
leave no durable trace. There is no mechanical detector by design (variant c),
and the failure mode is silent.

The A1 gate-record nuance lives in the `gate_override` frontmatter field (the
grilling-gate validator permits a non-empty override on a non-bypassed state).

## Fix

Variant C, implemented 2026-12-07.

1. `.opencode/plugins/delegation-observer.ts` - deleted the two dead detector
   branches (PERSISTENCE_RECOMMENDED detector incl. `isResearcherLane`,
   `taskResultBody`, `flagText` and the `conspect-pending.json` writer with its
   `res_id` extraction; ANALYSIS GATE detector incl. `isConspecterLane` and the
   `analysis-pending.json` writer), the orphaned
   `const text = typeof output?.output === "string" ...`, and the now-unused
   `mkdirSync` import. KEPT the ground-truth comment (now :1475-1479),
   `agentName`, `childSessionAgent` and every routing/apoptosis/bash-tripwire
   path. Comment touch-ups: the header marker list and the session-state-root
   comment (which also corrected a stale `.gitignore:82` citation to `:68`).
   Net -120 lines.
2. `scripts/pending-gate-clear` and `scripts/__tests__/pending-gate-clear.bats`
   - DELETED (14 bats `@test` blocks). Caller grep over Makefile, scripts/,
     package.json, .husky/ and .opencode/ found no surviving invocation; bats
     auto-discovers suites, so no Makefile edit was needed.
3. Stale session artifacts DELETED after `git ls-files .opencode/session/`
   returned empty (all untracked, ignored by `.gitignore:68`):
   `analysis-pending.json`, `conspect-pending.json.bak`,
   `persistence-pending.json`.
4. Docs rewritten from "mechanical trigger" to discipline, every other
   sentence intact: `.opencode/oh-my-opencode-slim/orchestrator_append.md`
   (Research Conspect Gate items 4-5 + the closing HARD GATE lines),
   `.opencode/oh-my-opencode-slim/orchestrator.md` (ANALYSIS GATE bullet;
   the seven locked drift markers are untouched and
   `scripts/check-orchestrator-prompt-drift.sh` still reports 7/7),
   `.opencode/skills/research-pipeline/SKILL.md` (Phase 5 + the "Analysis
   blocked until verified" guard). No instruction to check, edit or clear a
   `*-pending.json` file survives, and no `scripts/pending-gate-clear`
   reference survives in live prose.
5. `.opencode/plugins/__tests__/delegation-observer.subagent-result.test.mjs` -
   comment-only refresh (the file no longer describes a grep that does not
   exist); test count unchanged.
6. `openspec/changes/opencode-v2-migration/tasks.md` - 3.6 AUD-m2 checked off.
7. `DIA-260928-f3c4` closed as superseded (its acceptance criteria are all
   about `pending-gate-clear` clearing a flag the plugin can no longer write).

## Re-verify

Variant C re-verified at the fix commit (2026-12-07). Every gate below was run
at the final working-tree state; exit codes and summary lines are verbatim.

## Gates

- `make test-config` -> exit 0; `55 PASS` / `0 FAIL` lines (grep -c '^PASS:' =
  55, grep -c '^FAIL:' = 0); final line
  `validate-plugin-structure.sh: all structural gates PASS`; node subtest totals
  unchanged at 123 (batch-d-infra 65, routing-order-gate 40, envelope-gate 5,
  destination-policy 7, tripwire-classifier 6).
- `make test-shell` -> exit 0; TAP plan `1..731`, `ok` 731, `not ok` 0
  (baseline at 3b8387c6 was 745; the 14 deleted `pending-gate-clear` @test
  blocks account for exactly the -14).
- `bun test` in `.opencode/plugins` -> exit 0; `333 pass`, `0 fail`,
  `493 expect() calls`, `Ran 333 tests across 21 files` (baseline 333/0/21,
  unchanged - no suite asserted the flag behaviour).
- `npx tsc --noEmit -p .opencode/plugins/tsconfig.json` -> exit 0, 0
  diagnostics (no leftover unused local or import from the deletions).
- `scripts/validate-grilling-gate.sh` -> exit 0,
  `ok: DIA-261204-b5we...: gate_state 'waived' valid`.
- `scripts/validate-decision-variants.sh` -> exit 0,
  `ok: DIA-261204-b5we...: EBDV decision-variant block valid (4 variants, chosen recorded)`.
- `scripts/check-orchestrator-prompt-drift.sh` -> exit 0, `2 preset(s) checked,
7 markers each, 0 gaps` (the ANALYSIS GATE bullet is not a locked marker and
  all seven are intact).
- `openspec validate opencode-v2-migration` -> exit 0, `Change
'opencode-v2-migration' is valid`.

## Audit anchors (deletions)

- `.opencode/plugins/delegation-observer.ts` - the two detector blocks occupied
  original lines 1637-1754 and are gone; the seam now reads
  `:1632 pendingAdaptiveDispatches.delete(input.callID)` / `:1633 }` /
  `:1635 })`, i.e. the execute.after hook ends after the adaptive-routing
  completion handler. The orphaned `const text = typeof output?.output ===
"string" ...` (original :1573) is gone; `:1577 const taskId = metaSessionID`
  is now directly preceded by its A2 (B3) comment.
- KEPT: the 2.3.2 ground-truth comment at `:1475-1479`, `agentName` (`:1585`),
  `childSessionAgent` (live reads `:1372`, `:1710`), and the now-unused
  `mkdirSync` import removal is the only import change.
- `.opencode/plugins/__tests__/delegation-observer.subagent-result.test.mjs` -
  comment-only refresh at the "V1 markers" bullet and the RED-basis paragraph;
  test count unchanged (suite still green inside the 333).
- DELETED: `scripts/pending-gate-clear` (125 lines),
  `scripts/__tests__/pending-gate-clear.bats` (14 @test blocks),
  `.opencode/session/analysis-pending.json`,
  `.opencode/session/conspect-pending.json.bak`,
  `.opencode/session/persistence-pending.json`.
- Caller proof for the deleted script (grep over Makefile, scripts/,
  package.json, .husky/, .opencode/): zero invocations survived besides the two
  doc lines rewritten by this fix and historical/ignored records. No Makefile
  edit was required (bats auto-discovery).
- Session-artifact proof: `git ls-files .opencode/session/` printed nothing
  (every artifact untracked; ignored by `.gitignore:68`), so removal could not
  destroy tracked state.
- Docs rewritten to discipline (mechanical-trigger prose and every
  `*-pending.json` / `pending-gate-clear` instruction removed, all other
  sentences intact): `.opencode/oh-my-opencode-slim/orchestrator_append.md`
  (Research Conspect Gate item 4 + closing HARD GATE lines),
  `.opencode/oh-my-opencode-slim/orchestrator.md` (ANALYSIS GATE bullet),
  `.opencode/skills/research-pipeline/SKILL.md` (Phase 5 + guard-gate bullet).
- `openspec/changes/opencode-v2-migration/tasks.md:154` - 3.6 AUD-m2 checked
  off; `experimental.session.compacting` and `autocrine_gate_warn` are absent
  from `.opencode/plugins/` too, so the whole item is done.

## Ticket bookkeeping

- DIA-260928-f3c4 CLOSED as superseded by DIA-261204-b5we variant (c): its
  acceptance criteria require `pending-gate-clear` to clear a flag the plugin
  can no longer write, which is permanently unachievable.

## Not done here

- No behaviour change was introduced or needed: the deleted detectors never
  fired on OpenCode 2.3.2, so the gates remain exactly as effective as they
  were - the point of variant (c) is that the docs now say so.

## F1 measurement - the orchestrator DOES read the child's final text (2026-12-07)

Direct first-hand evidence, closing the reviewer's Major falsification. On
OpenCode 2.3.2 the ORCHESTRATOR receives the child's full final text via the
SYNTHETIC child-completion message (metadata `source=subagent`, `childID`,
`state=completed`). The PLUGIN does not subscribe to that message - which is
exactly why its `execute.after` detectors could never fire - but the
orchestrator reads it directly. Observed in orchestrator session
`ses_dae6aba7bffeic7GXtHWYz47bJ`: every dispatch of that session returned its
complete terminal report to the orchestrator as a subagent message. The
reviewer's premise (that the orchestrator does not see the text) was
UNMEASURED, not wrong; this measurement closes it. This ticket does NOT claim
that the plugin reads the text - it does not, and by variant (c) it must not.

## Review disposition (a6deee31)

- A1 gate fields - ACCEPT: `gate_state: "grilled"`,
  `gate_triggers: ["cross-cutting"]`, `gate_waivers: []`; the nuance is in
  `gate_override` (validator permits a non-empty override on a grilled state).
- A2 - ACCEPT-BY-DESIGN: recorded above as an accepted residual risk (both
  gates prompt-only, silent failure mode, no mechanical detector by design).
- A3 - ACCEPT: header comment corrected - the plugin writes no boot or pending
  marker; the only session JSON it writes is `adaptive-routing-state.json`.
- A4 - ACCEPT (partial): `.opencode/learnings/index.md` gained a one-line
  retirement pointer at both places that asserted the old mechanism (the bullet
  entry and the table row); the 2026-08-07 record itself is untouched because it
  documents the separate earlier `persistence-pending.json` mechanism.
- A5 - ACCEPT: `DIA-260928-f3c4` carries a SUPERSEDED banner as the first line
  under `## Fix`.
- A6 - ACCEPT: `orchestrator_append.md` item 5 now says "Phase 3 criteria
  table" (one word; the table lives in Phase 3 of the skill).
- S2 - REJECTED (YAGNI): the rationale is not deduplicated across the three
  prose surfaces.
- F2 - DEFERRED to the final verification lane: no captured output blocks here.

## Gate codes re-run at close (2026-12-07, verbatim summary lines)

- `make test-config` -> exit 0; `PASS=55 FAIL=0`; final line
  `validate-plugin-structure.sh: all structural gates PASS`; node subtests
  `tests 65 / pass 65 / fail 0`, `40/40/0`, `5/5/0`, `7/7/0`, `6/6/0` (= 123).
- `make test-shell` -> exit 0; `PLAN=1..731 OK=731 NOTOK=0`.
- `bun test` (`.opencode/plugins`) -> exit 0; `333 pass`, `0 fail`,
  `Ran 333 tests across 21 files`.
- `npx tsc --noEmit -p .opencode/plugins/tsconfig.json` -> exit 0, 0
  diagnostics.
- `scripts/validate-grilling-gate.sh` -> exit 0,
  `gate_state 'grilled' valid`.
- `scripts/validate-decision-variants.sh` -> exit 0,
  `EBDV decision-variant block valid (4 variants, chosen recorded)`.
- `scripts/tickets rollup --check` -> exit 0 after the close.

## Gates

- `make test-config` -> exit 0; `55 PASS` / `0 FAIL` lines (grep -c '^PASS:' =
  55, grep -c '^FAIL:' = 0); final line
  `validate-plugin-structure.sh: all structural gates PASS`; node subtest totals
  unchanged at 123 (batch-d-infra 65, routing-order-gate 40, envelope-gate 5,
  destination-policy 7, tripwire-classifier 6).
- `make test-shell` -> exit 0; TAP plan `1..731`, `ok` 731, `not ok` 0
  (baseline at 3b8387c6 was 745; the 14 deleted `pending-gate-clear` @test
  blocks account for exactly the -14).
- `bun test` in `.opencode/plugins` -> exit 0; `333 pass`, `0 fail`,
  `493 expect() calls`, `Ran 333 tests across 21 files` (baseline 333/0/21,
  unchanged - no suite asserted the flag behaviour).
- `npx tsc --noEmit -p .opencode/plugins/tsconfig.json` -> exit 0, 0
  diagnostics (no leftover unused local or import from the deletions).
- `scripts/validate-grilling-gate.sh` -> exit 0,
  `ok: DIA-261204-b5we...: gate_state 'waived' valid`.
- `scripts/validate-decision-variants.sh` -> exit 0,
  `ok: DIA-261204-b5we...: EBDV decision-variant block valid (4 variants, chosen recorded)`.
- `scripts/check-orchestrator-prompt-drift.sh` -> exit 0, `2 preset(s) checked,
7 markers each, 0 gaps` (the ANALYSIS GATE bullet is not a locked marker and
  all seven are intact).
- `openspec validate opencode-v2-migration` -> exit 0, `Change
'opencode-v2-migration' is valid`.

## Audit anchors (deletions)

- `.opencode/plugins/delegation-observer.ts` - the two detector blocks occupied
  original lines 1637-1754 and are gone; the seam now reads
  `:1632 pendingAdaptiveDispatches.delete(input.callID)` / `:1633 }` /
  `:1635 })`, i.e. the execute.after hook ends after the adaptive-routing
  completion handler. The orphaned `const text = typeof output?.output ===
"string" ...` (original :1573) is gone; `:1577 const taskId = metaSessionID`
  is now directly preceded by its A2 (B3) comment.
- KEPT: the 2.3.2 ground-truth comment at `:1475-1479`, `agentName` (`:1585`),
  `childSessionAgent` (live reads `:1372`, `:1710`), and the now-unused
  `mkdirSync` import removal is the only import change.
- `.opencode/plugins/__tests__/delegation-observer.subagent-result.test.mjs` -
  comment-only refresh at the "V1 markers" bullet and the RED-basis paragraph;
  test count unchanged (suite still green inside the 333).
- DELETED: `scripts/pending-gate-clear` (125 lines),
  `scripts/__tests__/pending-gate-clear.bats` (14 @test blocks),
  `.opencode/session/analysis-pending.json`,
  `.opencode/session/conspect-pending.json.bak`,
  `.opencode/session/persistence-pending.json`.
- Caller proof for the deleted script (grep over Makefile, scripts/,
  package.json, .husky/, .opencode/): zero invocations survived besides the two
  doc lines rewritten by this fix and historical/ignored records. No Makefile
  edit was required (bats auto-discovery).
- Session-artifact proof: `git ls-files .opencode/session/` printed nothing
  (every artifact untracked; ignored by `.gitignore:68`), so removal could not
  destroy tracked state.
- Docs rewritten to discipline (mechanical-trigger prose and every
  `*-pending.json` / `pending-gate-clear` instruction removed, all other
  sentences intact): `.opencode/oh-my-opencode-slim/orchestrator_append.md`
  (Research Conspect Gate item 4 + closing HARD GATE lines),
  `.opencode/oh-my-opencode-slim/orchestrator.md` (ANALYSIS GATE bullet),
  `.opencode/skills/research-pipeline/SKILL.md` (Phase 5 + guard-gate bullet).
- `openspec/changes/opencode-v2-migration/tasks.md:154` - 3.6 AUD-m2 checked
  off; `experimental.session.compacting` and `autocrine_gate_warn` are absent
  from `.opencode/plugins/` too, so the whole item is done.

## Ticket bookkeeping

- DIA-260928-f3c4 CLOSED as superseded by DIA-261204-b5we variant (c): its
  acceptance criteria require `pending-gate-clear` to clear a flag the plugin
  can no longer write, which is permanently unachievable.

## Not done here

- No behaviour change was introduced or needed: the deleted detectors never
  fired on OpenCode 2.3.2, so the gates remain exactly as effective as they
  were - the point of variant (c) is that the docs now say so.
