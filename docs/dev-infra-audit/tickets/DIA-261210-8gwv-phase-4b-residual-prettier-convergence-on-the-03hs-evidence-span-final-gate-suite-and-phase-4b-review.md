# DIA-261210-8gwv - Phase 4B residual: prettier convergence on the 03hs evidence span, final gate suite and Phase 4B review

---

id: DIA-261210-8gwv
title: "Phase 4B residual: prettier convergence on the 03hs evidence span, final gate suite and Phase 4B review"
area: docs
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-10
source: inventory
date: 2026-12-10
created: 2026-12-10
updated: 2026-12-10

# --- Session Attribution (v2 schema, optional) ---

session_id: ""
lane_id: ""
agent: ""
model: ""
parent_session_id: ""
attempts: 0
lease_expires_at: "" # ISO-8601; set on DISPATCHED, cleared on COMPLETE
files_touched: ["docs/dev-infra-audit/tickets/DIA-261110-03hs-update-docker-image-to-opencode-2-x-and-omo-slim-3-x.md", "docs/dev-infra-audit/tickets/DIA-261119-cbjr-s10b-group-12-cutover-retire-v1-service-full-gates-on-dev-v2-tag-merge.md", "docs/dev-infra-audit/tickets/DIA-261112-exon-opencode-version-migration-breaking-change-inventory-blockers-and-remove-or-adapt-rating.md", "openspec/changes/archive/2026-12-10-opencode-v2-migration/design.md", "openspec/changes/archive/2026-12-10-opencode-v2-migration/tasks.md", "scripts/__tests__/test-helper.bash", "scripts/__tests__/test-config-wiring.bats", "docs/dev-infra-audit/tickets/DIA-261210-8gwv-phase-4b-residual-prettier-convergence-on-the-03hs-evidence-span-final-gate-suite-and-phase-4b-review.md"]
artifacts: ["commit f6367f9a chore(format): keep the 03hs evidence span prettier-stable (W4-E)", "commit 5b1dda56 docs(tickets): refresh the rollup row for DIA-261210-8gwv (W4-E)", "commit dab03748 test(scripts): resolve the migration tasks.md from its archived location (W4-F)", "commit 35a0458f fix(scripts): scope the disabled-agent skip to the V2 schema (W4-G)", "commit 8e0ff25e docs: close the Phase 4B review findings (W4-H)", "docs/dev-infra-audit/tickets/DIA-261210-8gwv-phase-4b-residual-prettier-convergence-on-the-03hs-evidence-span-final-gate-suite-and-phase-4b-review.md: final gate table + review disposition (W4-I)"]
evidence: ["03hs span: first prettier --write reports '(unchanged)' and --check exits 0; second write also '(unchanged)' with the same sha1 a5c1e4b1adcff3d1272fbf072aafaa2dd882e93a - converged, not a single pass", "grep -n -B1 -A2 PROVEN on 03hs: lines 52-55 keep the span on line 54 and line 54 still carries the list-item continuation indent, so the evidence stays inside the - [x] item", "make test-config -> exit 0, 52 PASS lines, 14 agents audited, 0 gaps, 245 WARN, 0 HARD", "make test-shell -> exit 0, plan 1..721, 721 ok, 0 not ok", "bun test -> 255 pass, 0 fail, 470 expect calls across 18 files; npx tsc --noEmit -> 0 diagnostics; make test-typecheck -> exit 0; pnpm typecheck -> 6/6 tasks", "pnpm verify:format -> exit 0 ('All matched files use Prettier code style!')", "scripts/tickets rollup --check -> exit 0 ('rollup: counts already match - README unchanged'); only the two pre-existing row-order warnings (DIA-260819-9oxi, DIA-260918-vsq8)", "openspec validate --all --strict -> exit 0, 'Totals: 60 passed, 0 failed (60 items)'", "all of the above measured at commit 8e0ff25eb4bf7d970332b86fb398be406f47a24d on a clean tree, inside poetry-dev", "make test-infra / make test-harness / bash scripts/test-docker-smoke.sh NOT run: host-bound (no container engine in-container; make test-harness exits 2 with 'docker: command not found')"]

---

## Description

Phase 4B closed `DIA-261119-tnx5`, `DIA-261119-qdek`, `DIA-261119-cbjr` and
`DIA-261110-03hs`, and archived the migration change under
`openspec/changes/archive/2026-12-10-opencode-v2-migration/`. This ticket owns
the one remaining defect from that closure plus the two gates that need a
separate lane: the prettier non-convergence introduced by commit `b42f83ec` in
the `DIA-261110-03hs` evidence span (the inline code span `opencode --version`
was split across a lazy continuation line, so each `prettier --write` moved the
continuation indent until it would have terminated the `- [x]` item), the final
full gate suite, and the joint Phase 4B review.

## Verification

- [x] The 03hs evidence span is prettier-stable (two consecutive `--write` +
      `--check` passes converge).
- [x] `pnpm verify:format` exits 0 on the clean tree.
- [x] The evidence line still renders inside its `- [x]` list item (grep output
      recorded).
- [x] `scripts/tickets rollup --check` exits 0.
- [x] The full gate suite is green. All of it was measured at commit
      `8e0ff25e` on a clean tree: `make test-config` exit 0 with 52 PASS
      lines, 14 agents audited, 0 gaps, 245 WARN, 0 HARD; `make test-shell`
      exit 0 with plan `1..721`, 721 ok, 0 not ok; `bun test` 255 pass / 0
      fail / 470 expect / 18 files; `npx tsc --noEmit` 0 diagnostics;
      `make test-typecheck` exit 0; `pnpm typecheck` 6/6 tasks;
      `pnpm verify:format` exit 0; `scripts/tickets rollup --check` exit 0;
      `openspec validate --all --strict` exit 0 with 60 passed / 0 failed.
- [x] The joint Phase 4B review (reviewer + ai-auditor at fixed point
      `03013671`) is dispositioned with no open Blocker/Major/High finding.
      Reviewer (two axes) returned 0 Blocker, 2 Major (Spec), 3 Minor + 3 Nit
      (Standards); ai-auditor returned 0 Blocker, 0 High, 1 Major (M1, the
      V1-schema leak), 3 Minor, 0 Nit. All accepted findings are fixed: M1 and
      m1/m2/m3 in `35a0458`, the two Spec Majors plus the Standards nits in
      `8e0ff25e`.

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.

## UPDATE 2026-12-10 W4-E

Fixed the non-convergent span in
`DIA-261110-03hs-update-docker-image-to-opencode-2-x-and-omo-slim-3-x.md`
(`:53-55`). The prose now ends the line at `PROVEN:` and carries the whole
`opencode --version` span on the next continuation line, so no inline code span
crosses a line boundary and prettier has nothing to normalise. Same words, same
meaning.

Convergence proof on that file (not a single pass):

- pass 1 `prettier --write` -> `(unchanged)`, `--check` exit 0
- pass 2 `prettier --write` -> `(unchanged)`, `--check` exit 0
- sha1 stayed `a5c1e4b1adcff3d1272fbf072aafaa2dd882e93a` across both passes

List-item survival: `grep -n -B1 -A2 PROVEN` shows `:52 - [x] OpenCode is
installed...`, `:53 ... PROVEN:`, `:54` the full span with the 6-space
continuation indent, `:55` the rest of the evidence - still one list item, not
an indented code block.

Gates: `pnpm verify:format` exit 0 (`All matched files use Prettier code
style!`); `scripts/tickets rollup --check` exit 0 (`counts already match`), with
only the two pre-existing row-order warnings. The remaining two verification
boxes need the gate lane and the review lane; this ticket stays OPEN for them.

## UPDATE 2026-12-10 W4-F

`make test-shell` was red (exit 2) on test 444:
`gate wiring: tasks.md group-1 make targets all exist and no script invokes the
phantom check-omo-version-sync target (tasks.md 1.6)` in
`scripts/__tests__/test-config-wiring.bats`, with
`awk: cannot open "/workspace/openspec/changes/opencode-v2-migration/tasks.md"`.
Root cause: in-range commit `1e939840` (the close-out/archive commit) moved the
change directory to `openspec/changes/archive/2026-12-10-opencode-v2-migration/`
while the test hardcoded the live path.

Fix (test-only, no assertion change): the case now resolves `tasks_md` from the
live change directory first and falls back to the archive glob
`openspec/changes/archive/*-opencode-v2-migration/tasks.md`, and the `awk`
reads that variable. The resolver fails loudly when neither location exists
(message names both probed paths) and when the archive glob matches more than
one directory (message lists the matches). The same `awk` expression, the same
expected make targets and the same phantom-target grep are untouched.

Re-run tallies: `bash scripts/__tests__/bats-wrapper.sh --filter
test-config-wiring.bats` -> exit 0, 49 ok / 0 not ok (test 444's case is `ok`);
`make test-shell` -> exit 0, plan `1..716`, 716 ok, 0 not ok.

Negative proof in a `.scratch/` copy of the suite (tracked files never touched):
empty probe root -> `not ok`, `tasks.md not found; probed:` + both paths,
return 1; two archive matches -> `not ok`, `ambiguous archived tasks.md,
expected exactly one match:` + both paths, return 1; live copy restored with
the real Makefile -> `ok`.

## UPDATE 2026-12-10 W4-G

Audit fix-loop round 1 on the W4-B0 change: one Major and three Minor findings,
all accepted and fixed in the same files.

1. M1 (Major) - the skip leaked into the legacy V1 schema. The parser selected
   V2 `agents` OR V1 `agent` without retaining which won, so a V1 entry carrying
   `disabled: true` was silently skipped even though V1 spelled the switch
   `disable` and that key was inert - i.e. a LIVE agent went unaudited. Fixed:
   `parse.py` now retains `agents_key` and applies the `disabled is True` skip
   only when the selected block is the V2 `agents` block; every V1 `agent`
   entry is audited. New case: a V1 `agent` fixture with `disabled: true` plus
   an uncovered write-capable tool is audited and emits its HARD row.
2. m1 (Minor) - the zero-agent diagnostic became untrue. Both zero-agent paths
   (`scripts/audit-agent-tool-coverage.sh:392` bash, `:521` crossref)
   used to say no agent block was read; after filtering, a block can be read
   correctly with zero live entries left. Both now read `0 enabled agents
audited - no live agent entries remain (no agent block was read, or every
entry is disabled)`. Exit 1 for the non-blanket case and the global-blanket
   exception are unchanged. New case: all agents disabled + non-blanket global
   block -> exit 1 with the corrected message.
3. m2 (Minor) - the predicate is now pinned by a table-driven case: string
   `"true"`, `null`, `false`, numeric `1` and the V1 spelling `disable: true`
   each leave the agent AUDITED (WARN row for the uncovered tool).
4. m3 (Minor) - gate-record factual errors corrected in
   `.opencode/learnings/external-patterns/2026-12-10-audit-agent-tool-coverage-disabled-agents.md`:
   the false `--doc-drift` claim is gone (`--doc-drift` builds `agentNames` from
   ALL keys, `.opencode/scripts/lib/jsonc-parse.js:267-286,378,441-447`; the
   disabled skip lives in the `--deny-baseline` loop, `:584-619`), the
   "Verified findings" section is labelled a pre-`dddd18c6` snapshot, the
   MEASURED rejected-variant number is recorded (wildcard deny on one agent:
   340 -> 322 warnings, its 19 rows become one blanket WARN; provenance =
   the W4-B0 block in the 03hs ticket), and the Outcome line names commit
   `dddd18c6`.

Gate results (inside `poetry-dev`):

- `bash -n scripts/audit-agent-tool-coverage.sh` -> exit 0
- `bats scripts/__tests__/audit-agent-tool-coverage.bats` -> exit 0 -> plan
  `1..26`, 26 ok, 0 not ok
- `make test-config` -> exit 0 -> `14 agents audited, 0 gaps, 245 warnings`
  (unchanged V2 count), `severity=WARN` = 245, `severity=HARD` = 0
- `make test-shell` -> exit 0 -> plan `1..719`, 719 ok, 0 not ok (was `1..716`;
  the three new cases are the delta)
- RED proof for M1 (new V1 fixture against `git show HEAD:...`): exit 1 ->
  `FAIL: ... 0 agents audited - no agent block was read (neither native
'agents' nor 'agent'), refusing to pass vacuously` + `0 agents audited, 0
gaps, 0 warnings` (the live V1 agent vanished and the message blamed a missing
  block); with the fix -> exit 1 -> `FAIL: ... agent=legacy tool=subagent
default=allow severity=HARD` + `1 agents audited, 1 gaps, 0 warnings`.

No runtime agent config was touched (the rejected Variant B), and no ticket
other than this one was edited.

## UPDATE 2026-12-10 W4-H

Phase 4B review findings, six items, one commit
(`docs: close the Phase 4B review findings (W4-H)`). No runtime agent config, no
container lifecycle command and no V1 volume was touched; no ticket was
reopened (the epic and its four children stay `CLOSED`).

- P1 (Major, Spec) - `DIA-261119-cbjr` box 12.3 was ticked for the FULL six-gate
  set while `make test-harness` exited 2 (no engine) and `make test-infra` never
  ran. Split: 12.3 ticks only what ran - `make test-config`, `make test-shell`,
  `make test-typecheck` in-container plus the developer-reported host
  `scripts/test-docker-smoke.sh` - and the two host-bound targets moved as an
  UNCHECKED `[ ]` item into "Deferred to the host merge/tag runbook" with their
  exact commands. One line records the accepted deviation: tasks.md 12.3 "all
  exit 0; no step is skipped" is NOT satisfied in-container. Status stays
  `CLOSED`; no other box changed.
- P2 (Major, Spec) - the three corrections ADR 17 binds to the archive step had
  never landed (the archive was a pure rename). In
  `openspec/changes/archive/2026-12-10-opencode-v2-migration/`: `design.md:289`
  now states the V1 volumes (`dev_state`, `dev_cache`, `pnpm_store`) plus their
  image are RETAINED, UNMOUNTED, as the rollback snapshot until the branch is
  merged and retired after the retention window; `design.md:67` (N3) and
  `tasks.md:99` (task 1.8) now state the single-hostname `poetry-dev` contract
  and name the landing commit `21c7114f`. Box states unchanged - nothing
  retro-checked.
- S2 (Minor, Standards) - `scripts/__tests__/test-helper.bash` hardcoded the two
  display paths in three places. The namespace bootstrap now defines
  `STALE_PATHS="/tmp/.X99-lock /tmp/.X11-unix/X99"` ONCE and exports it; both the
  fake-Xvfb survivor loop and the `: >` seeding consume it, so a display-number
  change cannot make the `STALE_STILL_PRESENT` assertion vacuous.
  `dev-entrypoint.sh` untouched.
- S3 (Minor, Standards) - the resolver's two loud-failure branches had no
  committed pin. Extracted as `resolve_migration_tasks_md` in the same suite and
  covered by two new cases over `$BATS_TEST_TMPDIR` trees with `REPO_ROOT`
  pointed at them: no `tasks.md` anywhere -> exit 1 + `tasks.md not found;
probed:`; two `*-opencode-v2-migration/tasks.md` matches -> exit 1 +
  `ambiguous archived tasks.md`.
- Nit S4 - `DIA-261110-03hs` said "the five unchecked build/smoke checkboxes" in
  two places while all five are `[x]`; both now point at
  `## UPDATE 2026-12-10 W4-C3 (closure)`.
- Nit S5 - the epic evidence line said `CLOSED 291 -> 295`; annotated
  `CLOSED 291 -> 296 (295 at the first rollup, refreshed to 296 by 5b1dda5)`.
  Status untouched.

Gate results (inside `poetry-dev`, hostname `poetry-dev`):

- `make test-shell` -> exit 0 -> plan `1..721`, 721 ok, 0 not ok (was `1..719`;
  the two resolver cases are the delta)
- `pnpm verify:format` -> exit 0 -> `All matched files use Prettier code style!`
- `openspec validate --all --strict` -> exit 0 -> `Totals: 60 passed, 0 failed
(60 items)`
- `scripts/tickets rollup --check` -> exit 0 -> `rollup: counts already match -
README unchanged`; only the two pre-existing row-order warnings
  (`DIA-260819-9oxi`, `DIA-260918-vsq8`)
- targeted: `bats test-config-wiring.bats` -> plan `1..51`, 51 ok / 0 not ok (the
  new cases are `ok 43` / `ok 44`); `bats dev-entrypoint.bats` -> 12 ok / 0 not
  ok / 1 skip; the shared `STALE_PATHS` list was proven non-vacuous by planting
  both paths inside the namespace and reading them back from a child shell.

The W4-C2 claim in `DIA-261119-cbjr` that every remaining acceptance box is `[x]`
is superseded by P1: the acceptance list now carries only what was actually
verified, and the host-bound remainder sits unchecked in the deferral section.

## UPDATE 2026-12-10 W4-I (closure)

Final gate run at commit `8e0ff25e` on a clean tree, inside `poetry-dev`:

| Gate                               | Exit | Decisive line                                              |
| ---------------------------------- | ---- | ---------------------------------------------------------- |
| `make test-config`                 | 0    | 52 PASS lines; 14 agents audited, 0 gaps, 245 WARN, 0 HARD |
| `make test-shell`                  | 0    | plan `1..721`, 721 ok, 0 not ok                            |
| `bun test`                         | 0    | 255 pass / 0 fail / 470 expect / 18 files                  |
| `npx tsc --noEmit`                 | 0    | 0 diagnostics                                              |
| `make test-typecheck`              | 0    | clean                                                      |
| `pnpm typecheck`                   | 0    | 6/6 tasks                                                  |
| `pnpm verify:format`               | 0    | All matched files use Prettier code style!                 |
| `scripts/tickets rollup --check`   | 0    | counts already match - README unchanged                    |
| `openspec validate --all --strict` | 0    | Totals: 60 passed, 0 failed (60 items)                     |

The only `rollup --check` diagnostics were the two pre-existing row-order
warnings (`DIA-260819-9oxi`, `DIA-260918-vsq8`); both predate this ticket.

Review disposition (fixed point `03013671`): reviewer on two axes returned 0
Blocker, 2 Major (Spec), 3 Minor + 3 Nit (Standards); ai-auditor returned 0
Blocker, 0 High, 1 Major (M1, the V1-schema leak), 3 Minor, 0 Nit. Every
accepted finding is fixed - M1 plus m1/m2/m3 in `35a0458`, the two Spec Majors
plus the Standards Minor and nits in `8e0ff25e`. No Blocker, Major or High
finding remains open.

Merge readiness: the ticket's own acceptance is satisfied and the branch
`migration/DIA-261112-exon` is merge-ready as far as the in-container gates
prove. It is NOT merged, carries no tag, and the host-bound gates below are a
prerequisite for the merge runbook, not a defect of this ticket:

- `make test-infra`
- `make test-harness` - exits 2 in-container with
  `docker: command not found` (engine-bound, not assertion-failing)
- `bash scripts/test-docker-smoke.sh`

Phase 4B residual scope is closed: the 03hs evidence span converges, the full
in-container suite is green, and the review findings are dispositioned.
