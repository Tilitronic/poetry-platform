# Section 2.5 gate record: V2 pending-marker detectors are dead - variant (c) decision (DIA-261204-b5we)

Ticket: DIA-261204-b5we
Source: ai-specialist
Date: 2026-12-07
Scope: section-2.5 step-1 gate findings for DIA-261204-b5we (delegation-observer pending-marker detectors, flag-file machinery, and the docs that describe the mechanical trigger)

Status: routing-gate evidence record. Registers the step-1 gate findings and
the developer decision so a coder lane may implement variant (c) under
DIA-261204-b5we. Nothing in this file is evidence that any plugin, script, or
prompt has been changed.

---
## 1. Subject: both pending-marker detectors can never fire on OpenCode 2.3.2

On OpenCode 2.3.2 a completed subagent dispatch carries NO completion marker
in the task result, so two delegation-observer detectors can never fire: the
PERSISTENCE_RECOMMENDED detector (conspect-pending) and the ANALYSIS GATE
detector (analysis-pending). Success is only the event status; metadata.status
stays "running"; the child's final text arrives later as a synthetic
child-completion message the plugin does not subscribe to. The plugin's own V2
comment at delegation-observer.ts:1476-1480 already states this, so it is a
contradiction in the code, not a hypothesis.

## 2. Decision (developer, 2026-12-07): variant (c)

Declare BOTH gates pure orchestrator discipline, delete both dead detector
branches and the flag-file machinery, delete their tests and the stale session
artifacts, and rewrite the docs that describe the mechanical trigger.

Variants rejected:
- (a) execute.after only ever sees the running-notice object and cannot read
  the child's final text.
- (b) would require subscribing to internal synthetic child-completion metadata
  with no stable SDK contract and complicates hot-reload state.

## 3. Inventory summary (file:line anchors, so an implementer never re-discovers)

- .opencode/plugins/delegation-observer.ts: dead detector blocks 1637-1754
  (both lanes' consts, taskResultBody/flagText, both mkdirSync/writeFileSync
  writers at 1688 and 1733), orphaned `const text` at 1573, comment touch-ups
  at 8 and 344, KEEP the ground-truth comment at 1476-1480.
- .opencode/plugins/lib/**: zero participation (only unrelated MARKER regexes
  in lib/ticket-gate.ts).
- .opencode/plugins/__tests__/** (21 files): zero suites assert the flag
  behaviour, so the bun baseline 333 pass / 0 fail / 21 files is UNCHANGED.
  One stale comment-only mention in
  delegation-observer.subagent-result.test.mjs:10,22-24.
- scripts/validate-plugin-structure.sh: zero hits; Gate A symbol map 35-41
  covers capability/ticket-gate/formatter/circuit-breaker/errors only,
  deletion-safe.
- scripts/pending-gate-clear (125 lines) + scripts/__tests__/pending-gate-clear.bats
  (14 tests): flag machinery, dead once the writers go. bats suite total drops
  by 14; auto-discovered, no Makefile edit.
- .opencode/oh-my-opencode-slim/orchestrator_append.md:72-78 (item 4 mechanical
  trigger) and the close at 83-84 need rewriting to discipline; items 1-3 and 5
  stay.
- .opencode/oh-my-opencode-slim/orchestrator.md:30 ANALYSIS GATE bullet:
  rewrite to discipline; keep the seven locked drift markers intact
  (scripts/check-orchestrator-prompt-drift.sh does not lock this bullet).
- .opencode/skills/research-pipeline/SKILL.md:73-76, 85: rewrite Phase 5 to
  orchestrator verification; delete the "edit the JSON" and pending-gate-clear
  instructions.
- openspec/changes/opencode-v2-migration/tasks.md:154: unchecked 3.6 AUD-m2 box
  is exactly this change.
- AGENTS.md: zero references, no edit.
- Historical records that must NOT be rewritten: ~10 closed tickets, CHANGELOG
  ledger, 3 learnings records, 8 frozen knowledge/ana reports.

## 4. Collateral finding: DIA-260928-f3c4 is superseded

Open ticket DIA-260928-f3c4 is wholly about pending-gate-clear clearing the
plugin-written flag; variant (c) supersedes it and it must be closed as
superseded or it will keep surfacing unblockable work in
`scripts/tickets frontier`.

## 5. Session artifacts (untracked, safe to delete)

Ignored by .gitignore:68 .opencode/session/, safe to delete:
- analysis-pending.json (status verified, stale pre-V2)
- conspect-pending.json.bak (detected_at 2026-09-21)
- persistence-pending.json (legacy orphan, detected_at 2026-08-14)

The implementer should still confirm with one
`git ls-files .opencode/session/` before removing.

## 6. Correction of a prior suspicion (record it, it matters)

The previous cycle flagged a possible DIA-094 hostname-gate hole because the
dev host is `poetry-dev-v2` while AGENTS.md section 6 names `poetry-dev`.
Measured verdict: NO hole. scripts/in-container.sh:15 defines an explicit
allowlist `DEV_CONTAINER_HOSTNAMES="poetry-dev poetry-dev-v2"` and lines 17-26
do a space-padded whole-token `case` match, so poetry-dev-v2 is recognised and
a lookalike like poetry-dev-evil is not. Only the AGENTS.md wording is stale
(doc fix, out of this ticket's scope). Record this so the suspicion is not
re-raised as a defect.

## 7. Risk: the rewritten gate must not be file-backed

Orchestrator prose currently instructs "check for this file at session start
and after each researcher completion" - after deletion that instruction is
permanently unsatisfiable, so the rewrite must make the gate read-verified
discipline, not file-backed.

Outcome 2026-12-08: the follow-on Commits A-D plan (2026-12-08-dia-261112-exon-commits-a-b-c-d-plan.md) builds on this record's finding and was gated twice on 2026-12-08.
