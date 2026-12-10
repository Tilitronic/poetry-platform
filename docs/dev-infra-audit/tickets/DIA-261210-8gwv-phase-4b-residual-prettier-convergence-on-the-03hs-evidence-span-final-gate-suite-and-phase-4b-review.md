# DIA-261210-8gwv - Phase 4B residual: prettier convergence on the 03hs evidence span, final gate suite and Phase 4B review

---

id: DIA-261210-8gwv
title: "Phase 4B residual: prettier convergence on the 03hs evidence span, final gate suite and Phase 4B review"
area: docs
severity: Medium
status: OPEN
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
files_touched: ["docs/dev-infra-audit/tickets/DIA-261110-03hs-update-docker-image-to-opencode-2-x-and-omo-slim-3-x.md", "docs/dev-infra-audit/tickets/DIA-261210-8gwv-phase-4b-residual-prettier-convergence-on-the-03hs-evidence-span-final-gate-suite-and-phase-4b-review.md"]
artifacts: ["docs/dev-infra-audit/tickets/DIA-261110-03hs-update-docker-image-to-opencode-2-x-and-omo-slim-3-x.md", "docs/dev-infra-audit/tickets/DIA-261210-8gwv-phase-4b-residual-prettier-convergence-on-the-03hs-evidence-span-final-gate-suite-and-phase-4b-review.md"]
evidence: ["03hs span: first prettier --write reports '(unchanged)' and --check exits 0; second write also '(unchanged)' with the same sha1 a5c1e4b1adcff3d1272fbf072aafaa2dd882e93a - converged, not a single pass", "grep -n -B1 -A2 PROVEN on 03hs: lines 52-55 keep the span on line 54 and line 54 still carries the list-item continuation indent, so the evidence stays inside the - [x] item", "pnpm verify:format -> exit 0 ('All matched files use Prettier code style!')", "scripts/tickets rollup --check -> exit 0 ('rollup: counts already match - README unchanged'); only the two pre-existing row-order warnings"]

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
- [ ] The full gate suite is green: `make test-config`, `make test-shell`,
      `bun test`, `tsc --noEmit`, `pnpm verify:format`,
      `scripts/tickets rollup --check`, `openspec validate --strict` (a gate
      lane fills this).
- [ ] The joint Phase 4B review (reviewer + ai-auditor at fixed point
      `03013671`) is dispositioned with no open Blocker/Major/High finding (the
      review lane fills this).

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
