# DIA-261104-rhez - Ticket ledger hygiene: close done-but-open and obsolete tickets, rewrite template bodies

---

id: DIA-261104-rhez
title: "Ticket ledger hygiene: close done-but-open and obsolete tickets, rewrite template bodies"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-04
source: inventory
date: 2026-11-04
created: 2026-11-04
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
evidence:

- docs/dev-infra-audit/tickets/DIA-261104-rhez-ticket-ledger-hygiene-close-done-but-open-and-obsolete-tickets-rewrite-template-bodies.md
- DIA-261126-igip
- scripts/tickets

---

## Description

This ticket is the ledger-hygiene wave at HEAD `995cbbb3` (branch
`chore/post-v2-hygiene-igip-rhez`). Scope: the DIA ledger only
(`docs/dev-infra-audit/tickets/`), mutated exclusively through the sanctioned
`scripts/tickets update <id> [--status S] [--evidence URI] [--fix-file PATH]`
path; `README.md` belongs to `scripts/tickets rollup` and is never hand-edited.

Work: (1) close tickets whose work is provably done, each closure carrying a
commit SHA, a `path:line`, or an ADR/ticket supersession pointer; (2)
normalize legacy lifecycle statuses; (3) replace raw generator placeholders in
the bodies of the tickets this wave mutates; (4) re-audit the tickets that
stay OPEN and record one dated block in each.

Three EBDV decisions were accepted for this wave:

- Status normalization maps DONE / COMPLETE / IMPLEMENTED to CLOSED. VERIFIED
  and FIXED are retained as distinct gate states (28 and 2 tickets) and are
  NOT normalized.
- The template-body rewrite is bounded to the tickets this wave mutates; the
  remaining placeholder bodies are tracked as a follow-up worklist instead of
  being fabricated.
- The WSL2 / Docker-Desktop parity group `DIA-207`, `DIA-260831-ffuj`,
  `DIA-260831-tscn`, `DIA-261126-3svn` stays OPEN and untouched.

Evidence rule: a closure needs a commit SHA, a `path:line`, or an ADR/ticket
supersession pointer. Nothing is closed on assertion alone.

Out of scope: any code, script, hook or runtime-config edit; any network
operation; any status change for this branch's two campaign tickets
(`DIA-261126-igip`, `DIA-261104-rhez`), which stay OPEN until review.

## Verification

- [x] (i) `scripts/tickets stats` shows zero DONE / COMPLETE / IMPLEMENTED.
- [x] (ii) The two evidence-backed closures (`DIA-260827-txq2`,
      `DIA-261119-85dy`) are recorded with their commit SHAs and paths.
- [x] (iii) The 8 re-audited tickets carry a dated block and stay OPEN.
- [x] (iv) Every touched ticket body is prettier-clean (`pnpm verify:format`)
      and `scripts/tickets rollup --check` exits 0.
- [x] (v) `make test-shell` exits 0.

## Fix

Wave executed at HEAD `995cbbb3` (2026-12-13) on branch
`chore/post-v2-hygiene-igip-rhez`, ledger-only, through
`scripts/tickets update`.

Before (this tree, `scripts/tickets stats`): OPEN 79 / CLOSED 331 / DONE 17 /
IMPLEMENTED 2 / COMPLETE 2 / FIXED 2 / VERIFIED 28 / total 463.

After: OPEN 77 / CLOSED 354 / DONE 0 / IMPLEMENTED 0 / COMPLETE 0 / FIXED 2 /
VERIFIED 28 / total 463.

What changed:

- Two evidence-backed closures: `DIA-260827-txq2` (inherited snip / DCP /
  duplicate Ponytail plugins; evidence `25eb9289`, `69dcdaf1`) and
  `DIA-261119-85dy` (lint-staged from the committing worktree; evidence
  `bf9e7380`, `scripts/verify-pre-commit.sh:24-33`).
- 21 status normalizations DONE / COMPLETE / IMPLEMENTED -> CLOSED, each with
  `--evidence DIA-261104-rhez`: DIA-052, DIA-053, DIA-054, DIA-153, DIA-187,
  DIA-188, DIA-189, DIA-211, DIA-221, DIA-227, DIA-234, DIA-260819-mh6p,
  DIA-260825-oyh, DIA-260827-bry9, DIA-260827-ic3r, DIA-260827-uv,
  DIA-260917-jrph, DIA-260917-mqjs, DIA-260918-vsq8, DIA-260918-yug6,
  DIA-260929-3ydp.
- 8 re-audit blocks appended (status untouched, all still OPEN):
  `DIA-260824-iirx`, `DIA-260922-cp0m`, `DIA-260918-ubxv`, `DIA-260920-2w0o`,
  `DIA-260827-gt8l`, `DIA-260827-6g6r`, `DIA-260917-bm5k`, `DIA-260827-glya`
  (the last two are flagged NEEDS OWNER).
- Bounded body rewrites: `DIA-261119-85dy` (Description + Verification),
  `DIA-260918-yug6` (Description), this ticket (Description, Verification,
  Fix, Follow-up).
- `DIA-261126-igip` Fix appended with the scanner wave evidence and four
  verification boxes ticked; the ticket stays OPEN.

Captured verification at HEAD `081bf267` (review-response pass; outputs recorded
verbatim):

- `pnpm verify:format` -> exit 0, "All matched files use Prettier code style!"
  on two consecutive runs in this wave.
- `scripts/tickets rollup --check` -> exit 0, "rollup: counts already match".
- `make test-shell` -> exit 0, 755 ok / 0 not-ok (`1..755`).
- `make test-config` -> exit 0, "validate-plugin-structure.sh: all structural
  gates PASS".
- `make test-typecheck` -> exit 0 (prerequisite of `test-config`).
- `pnpm typecheck --force` -> exit 0, 6 successful / 6 total, 0 cached.
- `bun test` (`.opencode/plugins/__tests__`) -> exit 0, 255 pass / 0 fail, 470
  expect() calls across 18 files.
- `openspec validate --all --strict` -> exit 0, 60 passed / 0 failed.

Deliberately NOT touched: the VERIFIED (28) and FIXED (2) statuses, the WSL2 /
Docker-Desktop parity group (`DIA-207`, `DIA-260831-ffuj`, `DIA-260831-tscn`,
`DIA-261126-3svn`), and the statuses of `DIA-261126-igip` / `DIA-261104-rhez`
(closure happens after review).

## Follow-up

73 tickets still carry the raw generator placeholders in Description and/or
Verification, regenerated mechanically after this wave's rewrites (the two
campaign tickets are excluded):

DIA-231, DIA-260821-3blw, DIA-260821-8kpc, DIA-260821-cku1, DIA-260821-m7vk,
DIA-260821-qw29, DIA-260822-m035, DIA-260824-1c3e, DIA-260824-8k62,
DIA-260824-ifcf, DIA-260825-aapj, DIA-260825-b80t, DIA-260825-f1o7,
DIA-260825-fjnc, DIA-260825-j0s4, DIA-260825-n5x4, DIA-260825-q7bu,
DIA-260825-wprb, DIA-260826-6mhy, DIA-260826-766f, DIA-260826-7qmt,
DIA-260826-jcte, DIA-260826-pjm, DIA-260826-u27h, DIA-260826-zvu4,
DIA-260827-15xv, DIA-260827-aa5i, DIA-260827-at5o, DIA-260827-uqw0,
DIA-260827-wfcx, DIA-260827-x99j, DIA-260827-xsah, DIA-260827-z9hq,
DIA-260827-zmgh, DIA-260829-kxqu, DIA-260830-3q7e, DIA-260901-nm7j,
DIA-260901-s4ij, DIA-260901-vior, DIA-260903-o7n0, DIA-260903-oj59,
DIA-260909-uv53, DIA-260911-y52j, DIA-260916-7jek, DIA-260916-ch3o,
DIA-260918-czsi, DIA-260926-3mts, DIA-260928-gpcc, DIA-260928-nm2u,
DIA-260928-rzty, DIA-260928-tcdd, DIA-260929-6339, DIA-260929-sjwm,
DIA-261021-cs3v, DIA-261022-5n2v, DIA-261104-78tl, DIA-261104-dexw,
DIA-261104-xw9y, DIA-261112-exon, DIA-261119-9fua, DIA-261119-cbjr,
DIA-261119-km3j, DIA-261119-kq8x, DIA-261119-ri5b, DIA-261119-ud0v,
DIA-261119-ui01, DIA-261119-vioa, DIA-261119-yuv6, DIA-261120-35wu,
DIA-261120-9589, DIA-261126-3svn, DIA-261126-q9r9, DIA-261204-l2kw.

Policy: every one of those needs owner-grounded content. A placeholder is
replaced only from facts a lane can verify (a commit SHA, a `path:line`, an
ADR, or the ticket's own existing Fix / Re-verify body); none is fabricated.
Two of the re-audited tickets still need a decision before their bodies can be
grounded: `DIA-260917-bm5k` (which 2026-08-01 audit artifact is meant) and
`DIA-260827-glya` (what `dya2608223M` names).

### Residual defects found during this wave (not fixed here)

1. `scripts/tickets` parses only indented evidence items (two spaces before
   the dash) while prettier normalises frontmatter lists to column 0, so a
   later `--evidence` run would silently drop column-0 entries
   (`scripts/tickets:1718-1760`).
2. `scripts/tickets rollup` does not reconcile per-ticket README rows:
   `docs/dev-infra-audit/tickets/README.md:243` still shows `DIA-260827-nza6`
   as OPEN while its frontmatter is CLOSED, and `README.md:321` shows
   `DIA-260918-czsi` as OPEN while its frontmatter is CLOSED; `rollup --check`
   exits 0 regardless. Those two CLOSED tickets also still carry stale
   `updated:` dates (`DIA-260827-nza6`: 2026-08-27, `DIA-260918-czsi`:
   2026-09-18). Two pre-existing row-order inversions are reported as warnings
   only - `rollup_sort_check` never affects the exit code.
3. The 73 remaining generator-placeholder bodies listed above still need
   owner-grounded content.

## Re-verify

### 2026-12-16 - closure re-verify (HEAD `d6aac429`)

- Review: CLEAN, 0 open Blocker/Major/High findings after 3
  developer-authorised re-review cycles.
- Scanner suite `scripts/__tests__/scan-staged-secrets.bats`: 38 cases green.
  Hook suite `scripts/__tests__/verify-pre-commit.bats`: 12 cases green.
- `make test-shell`: exit 0, 761 ok / 0 not-ok.
- `make test-config`: exit 0.
- `pnpm typecheck --force`: exit 0, 6/6 packages, 0 cached.
- `bun test`: pass.
- `pnpm verify:format`: exit 0 on two consecutive runs.
- `scripts/tickets rollup --check`: exit 0.
- `openspec validate --all --strict`: 60 passed / 0 failed.
- Closure/normalization outcome: OPEN 79 -> 77, CLOSED 331 -> 354 before this
  closure; DONE/COMPLETE/IMPLEMENTED now 0; FIXED 2 and VERIFIED 28 retained.
- Two evidence-backed closures recorded: `DIA-260827-txq2` and
  `DIA-261119-85dy`. 8 re-audited tickets recorded with dated blocks and
  remain OPEN: `DIA-260824-iirx`, `DIA-260922-cp0m`, `DIA-260918-ubxv`,
  `DIA-260920-2w0o`, `DIA-260827-gt8l`, `DIA-260827-6g6r`,
  `DIA-260917-bm5k`, `DIA-260827-glya`.
- This closure closes `DIA-261126-igip` and `DIA-261104-rhez`: OPEN 77 -> 75,
  CLOSED 354 -> 356.
