# Section 2.5 gate record: final approved Commits A-D plan for config and plugin paths (DIA-261112-exon)

Ticket: DIA-261112-exon
Source: orchestrator, plan consolidated and registered from read-only section-2.5 gate research, developer ruled on every conflict
Date: 2026-12-08
Scope: section-2.5 step-1 gate record for the final developer-approved plan covering Commits A, B, C and D under campaign DIA-261112-exon

Status: plan of record; NOT routing-gate evidence. Registers the final
developer-approved Commits A-D plan and the developer rulings so a coder lane
may implement Commits A-D (config and plugin paths) under DIA-261112-exon. The
ai-specialist gate evidence for this ticket lives in other records (the
2026-12-07 cleanup-cycle section-2.5 gate findings record and the loop-stop
gate record). Nothing in this file is evidence that any plugin, script,
config, or prompt has been changed.

---
## 1. Scope

Four sequential commits on branch migration/DIA-261112-exon under campaign
DIA-261112-exon, closing DIA-261119-kq8x, DIA-261203-uwmi, DIA-261023-fuvx and
part of DIA-261119-km3j.

## 2. Commit A - remove V1 deadness from .opencode/plugins/delegation-observer.ts

- A1 adaptive routing: adaptive-routing-state.json, adaptiveDispatch,
  onTaskComplete, idempotencyCache, criticalHealthGate,
  rollbackAdaptiveDispatch, the globalThis routing timer (anchors :127, :177,
  :378-381, :550-566, :586-634, :693-735, :745-838, :957-998, :1619-1633,
  :1814-1843).
- A2 capability tokens: lib/capability.ts, the mint_capability tool
  registration (:1739-1781), the [CAPABILITY: ...] bypass (:1176-1206),
  isScopeExempt's capability branch (:685-689). Coupled: repair the FILE-LEVEL
  imports in .opencode/plugins/__tests__/dia217-ticket-gate.test.mjs:60 and
  dia261204-k6mf-lane-gating.test.mjs:67; delete lib-based capability suites;
  rewrite AGENTS.md:28-29 and state that bootstrap and
  ai-infra-application now go through a normal OPEN ticket created first via
  scripts/tickets new. isMetaTaskBypass stays - documented in DIA-261203-uwmi
  as a deliberate narrowing of ADR 16:167.
- A3 the A1 batch-dispatch check: turnToolCalls, isSafeTaskBatch,
  READ_ONLY_LANES, WRITER_LANES, extractWorktreeMarker;
  scripts/__tests__/batch-d-infra.test.mjs S1 describe (:216-323) dies on the
  esbuild export-footer link (11 subtests; :318 may be relocated).
- A4 circuit-breaker + apoptosis: lib/circuit-breaker.ts, apoptosisSessions,
  sessionWorktrees, runApoptosis, safeRemoveWorktree. APPROVED as the
  "separate review" demanded by DIA-261119-kq8x:95-99; UPDATE blocks owed on
  kq8x and on the closed DIA-261204-k6mf recording the replacement.
- A5 formatter RETAINED (ADR 16:175 stands): only trim the duplicated
  DIA-105 comment blanket in delegation-observer.ts, keep a concise comment
  and the runEditTimeFormatter call.
- A6 delete .opencode/tools/get-my-session-id.ts (ADR 16:172); record that
  lib/routing-gate.ts deliberately reads only
  .opencode/learnings/external-patterns + index, not the tickets directory
  (the ADR 16:167 discrepancy note, to be captured in uwmi).
- Gate A manifest afterwards: exactly SIX live lib modules - errors,
  ticket-gate, routing-gate, envelope-gate, bash-write-gate, formatter - in
  both gateA_symbols and retained, with the bats clean-plugin fixture updated
  (fulfils DIA-261023-fuvx and kq8x 3.8).

## 3. Commit B

- B1 verification-only ticket-gate carve-out: DROPPED ENTIRELY (developer
  ruling): the marker is self-declared and bash keeps full write capability
  via interpreters, so it would be a forgeable bypass of DIA-217. DIA-217
  stays strict.
- B2 narrow CONFIG_WORK_PATTERN in lib/routing-gate.ts to
  .opencode/*.jsonc, .opencode/plugins/**, .opencode/package.json; stop
  gating .md prompts, AGENTS.md, skills/**, commands/**. Coupled: rewrite
  AGENTS.md section 2.5 to say the mandatory ai-specialist gate covers only
  runtime configs and plugin code, while .md prompts/AGENTS.md/skills/commands
  follow the standard coder -> reviewer route; update
  orchestrator_append.md's routing-gate text; update
  scripts/__tests__/routing-order-gate.test.mjs (8 hard-broken breadth
  assertions at :73, :77, :81, :85, :90, :99, :104, :444, partial :121,
  conditional :69).
- B3 lightweight anti-loop detector in execute.before: error on the FOURTH
  consecutive byte-identical call of (tool + canonical JSON.stringify(input))
  within one session; the streak resets to 1 on any other tool or different
  arguments and is cleared on session.deleted. Rationale: it replaces
  ToolCircuitBreaker + Apoptosis.

## 4. Commit C - .opencode/opencode.jsonc hygiene

- C1 pin @dietrichgebert/ponytail@5.3.3 (measured from the cached package
  2026-12-08).
- C2 remove the provider.ollama block (:626-660); nothing else references it.
- C3 remove dead permission keys mint_capability, doom_loop, cancel_task,
  wait_for_user, list; cross-check scripts/audit-agent-tool-coverage.sh and
  decide whether orchestrator needs task_cancel/task_status (those are the
  v2-registered names).
- C4 "steps": DEFERRED to the permission-conversion group under
  DIA-261119-yuv6, because inserting a V2-native field into V1-shaped
  permission-carrying agent entries risks the mixed-format drop recorded at
  ADR 16:154.
- C5 coder bash permissions: add ONLY hard-anchored delete forms
  ("rm .scratch/*", "rm -f .scratch/*", "rm /workspace/.scratch/*",
  "rm -f /workspace/.scratch/*" - no */ prefix), add "git rm *": allow and a
  targeted "git restore *": allow placed BEFORE "git restore .": deny and
  "git restore --staged .": deny, drop the redundant "git checkout .*", and
  reconcile the two contradictory ordering comments (:373-374 vs :389-392) in
  favour of findLast.
- C6 append two lines to .opencode/oh-my-opencode-slim/coder.md: tracked
  deletions via git rm <file>, targeted rollback via git restore <file>
  (rm only inside .scratch/), and prefer ast_grep_search for TS/JS symbol
  lookup.

## 5. Commit D - .opencode/ cleanup, SCOPED DOWN BY THE 2026-12-08 REFERENCE SCAN

The 2026-12-08 reference scan shrank this commit; the shrinkage is the main
finding of this record.

- ALREADY GONE, nothing to do: .opencode/commands/telemetry-report.md,
  telemetry-inspect.md, rag.md; scripts/restore-telemetry-commands.sh;
  scripts/verify-telemetry-guard.sh; scripts/promo-preset-apply;
  .opencode/oh-my-opencode-slim/src/ (deleted 2026-10-22, DIA-261022-5n2v).
- TO DO: delete .opencode/promo-registry.json (91 lines, stale since
  2026-09-24, zero code readers) and .opencode/skills/promo-review/ (no preset
  or skills-array wiring in oh-my-opencode-slim.jsonc, no validator pin; it
  reviews only the deleted registry); update .opencode/skills/README.md:43 and
  docs/dev-infra-audit/inventory.md:61, :67.
- TO DO, latent defect fix: scripts/test-builtin-containment.sh:11 and the P2b
  loop at :126-133 currently iterate "for cmd in frontier rag" while rag.md
  does not exist, so grep exits 2 and the loop passes VACUOUSLY. Narrow to
  frontier only. Do not touch frontier.md.
- TO DO: drop both "(tui.json aligned to the same pin)" parentheticals from
  .opencode/oh-my-opencode-slim/REFERENCE-ONLY.md:6-7, :19-20 and fix the
  "vendored fork" wording to "live prompt-override dir".
- DEFERRED BEHIND THE PANEL PROBE: .opencode/tui.json is NOT deleted in this
  cycle. openspec tasks.md:315 makes a V2 panel probe the precondition, no
  such probe exists on disk, and CHANGELOG.md:1373 records a deliberate keep.
  The file is also BLOCKED-BY-REFERENCE by three hard gates
  (scripts/check-omo-version-sync.sh:120,124,128,132,134;
  scripts/validate-observer-dedupe.sh:50,97-100;
  .opencode/scripts/validate-opencode-config.sh:20,33-36) plus two bats
  assertions (:38-43 retarget, :52-57 delete). Deletion lands after the
  daemon restart, with the probe evidence.
  Resolution (2026-12-08): the deferral resolved in Wave 1 commit bec4e9e8
  after the host V2 panel probe returned PASS (developer-attested 2026-12-08,
  no on-disk artifact).
- REPORT-ONLY, no action: .opencode/NOTES/ holds one tracked file
  (otlp-genai-pin.md, 20 lines, its subject cancelled by ADR 16:168,
  "Consumers: None today"); .opencode/images/ is empty and gitignored.
- EXCLUDED: .opencode/tools/ (fetch-source retained by ADR 16:172;
  get-my-session-id is Commit A) and .opencode/package-lock.json +
  .opencode/package.json (untracked, owned by DIA-261204-l2kw).

## 6. Test-count discipline (rule; it already caused one defect this campaign)

Predicted counts are ranges, never pins. Node subtests are expected to land
somewhere in 102..113 because A3 removes 10-11 from batch-d-infra
(65 -> 54 or 55) and B2 removes 8-10 from routing-order-gate (40 -> 30..32, or
40 with flipped polarity); bats is expected at 730-731 (the structure-gate
bats tests are rewritten in place, and D removes exactly one
check-omo-version-sync block). The implementer MEASURES and explains every
deviation; a number that does not reproduce must never be written into a
ticket or a CHANGELOG as evidence - the 138-vs-123 defect of 2026-12-07 is the
precedent.

## 7. Conflicts resolved (each settled, resolver named)

- ADR 16:175 (formatter RETAINED) vs proposed deletion -> RETAINED, no ADR
  amendment. (resolver: developer)
- DIA-261119-kq8x:95-99 (circuit-breaker needs separate review) -> this cycle
  IS that review, developer-approved. (resolver: developer)
- ADR 16:154 mixed-format hazard -> C4 deferred, no V2 key enters a V1 agent
  object. (resolver: developer)
- DIA-261204-k6mf decision (b) (ticket gate fail-closed) -> B1 dropped, the
  gate stays strict. (resolver: developer)
- ADR 16:167 cancelled both bypasses -> capability half removed now; narrow
  isMetaTaskBypass retained deliberately and recorded in uwmi. (resolver:
  developer)
- AGENTS.md section 2.5 scope (prompts/skills/commands were in-scope for the
  ai-specialist gate) -> B2 narrows the mechanical gate while the prose is
  amended to match, so directive and gate agree rather than diverge.
  (resolver: developer)
- openspec tasks.md:315 panel-probe precondition -> tui.json deferred behind
  the probe rather than deleted blind. (resolver: developer)
