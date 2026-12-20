# DIA-261218-scee - test suite performance optimization: parallel test-shell and test-config plus verify-fast

---

id: DIA-261218-scee
title: "test suite performance optimization: parallel test-shell and test-config plus verify-fast"
area: tests-infra
severity: Low
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-18
source: fix-lane
date: 2026-12-18
created: 2026-12-18
updated: 2026-12-18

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

- commit:d454652dd8cafc2d5be68ea06fb1264fe0fb2fc7
- commit:3fba811e1ad8c9f1ad93b95112982fef4bef1a57
- commit:ccdd5b7037a935f93278d1832601f5a9baabe686
- commit:ea3ed559cef348889936f848ad24f4f08319d903
- make test-config exit 0 4s/3s 2 passes baseline 6s
- make test-shell exit 0 22s/23s 2 passes 828 tests baseline 139s
- scripts/**tests** 24/24 pass
- make verify-fast exit 0 1s
- cross-ref:DIA-260927-shgj

---

## Description

Speed up the local test feedback loop without changing validation coverage.
Three optimizations:

1. Parallelize `make test-shell` via `scripts/__tests__/bats-wrapper.sh`:
   when GNU `parallel` is available on PATH, run bats with `--jobs <N>`
   (`N` from `BATS_JOBS`, defaulting to `nproc`) and
   `--no-parallelize-within-files` over explicit file-level `.bats` targets.
   `BATS_JOBS=1` or a missing GNU `parallel` falls back to the existing
   serial invocation with no `--jobs` or sequential-intra-file flag.
2. Parallelize the read-only validators in `make test-config` via a new
   `scripts/run-parallel-validators.sh` helper. The helper runs each argv
   command string concurrently, captures stdout+stderr per command, prints
   the buffers in argv order (deterministic, non-interleaved), and propagates
   the first failing exit status while still printing all outputs. The
   `test-config` recipe wires all bash validators and node suites through the
   helper and keeps the existing validator command strings and host-scoped
   echo note.
3. Add `make verify-fast`: runs Prettier `--check --ignore-unknown` over
   changed existing files (relative to `origin/main...HEAD` plus tracked
   uncommitted changes, restricted with `--diff-filter=ACMR`) and a cached
   `pnpm typecheck` without `--force`.

RED tests live under `scripts/__tests__/`:
`bats-wrapper-parallel.bats`, `run-parallel-validators.bats`, and
`verify-fast.bats`.

## Verification

- [x] `make test-config` remains green; parallel helper output is buffered in
      argv order and propagates the first failure exit status.
- [x] `make test-shell` runs with `--jobs <N>` and
      `--no-parallelize-within-files` over `.bats` file targets when GNU
      `parallel` is available, and falls back to serial when `BATS_JOBS=1` or
      `parallel` is absent.
- [x] `make test-shell` wall-clock time reduces from the 139 s baseline.
- [x] `scripts/__tests__/bats-wrapper-parallel.bats` passes.
- [x] `scripts/__tests__/run-parallel-validators.bats` passes, including the
      Makefile wiring check for bash validators and node suites.
- [x] `make verify-fast` target exists, is in `.PHONY`, dry-run shows
      Prettier `--check --ignore-unknown` over `origin/main...HEAD` plus
      tracked uncommitted changes (`--diff-filter=ACMR`, `git diff`), and
      shows cached `pnpm typecheck` with no `--force`.
- [x] `scripts/__tests__/verify-fast.bats` passes.
- [x] Existing `scripts/__tests__/test-config-wiring.bats` remains green.

## Fix

Final implementation and disposition B:

- scripts/**tests**/bats-wrapper.sh requires parallel --version to exit 0
  and identify GNU parallel before enabling --jobs and
  --no-parallelize-within-files; non-GNU and failing probes fall back to
  serial. Explicit sorted .bats targets, BATS_JOBS bounds (1..1024, up to 4
  digits), and SERIAL_BATS escape hatch (unused) are in place.
- scripts/run-parallel-validators.sh runs each argv command concurrently,
  buffers stdout+stderr per command, prints buffers in argv order, returns
  the first failing status, and cleans up on EXIT/INT/TERM. Finding #7
  grandchild process-group cleanup is accepted as low residual risk for
  short read-only validators (no setsid/PGID complexity).
- Makefile test-config wires validators/node suites through the helper;
  verify-fast uses fail-closed NUL-delimited diff discovery, bash shell,
  Prettier -- terminator, cached pnpm typecheck, EXIT cleanup trap, and
  separate INT=130 plus HUP/TERM=143 traps.
- Developer-approved OpenSpec waiver applies: self-contained Makefile and
  test-runner optimization with no separate proposal/design/tasks artifacts.
- Accepted pre-existing environment drift: vendored Bats 1.11.0 vs pinned
  1.14.0 warning existed before this change; not reinstalled on this branch.

## Re-verify

Final verification on 2026-12-18 (branch perf/parallelize-test-suites):

- Optimized/new suites: 24/24 pass, 0 fail (bats-wrapper-parallel.bats,
  run-parallel-validators.bats, verify-fast.bats).
- Affected existing suites: 76/76 pass, 0 fail (bats-wrapper.bats,
  test-config-wiring.bats, validate-changelog.bats).
- make test-config: pass 1 exit 0 in 4 s; pass 2 exit 0 in 3 s (baseline
  6 s; about 1.5x-2.0x faster).
- make test-shell: pass 1 exit 0 in 22 s; pass 2 exit 0 in 23 s (828 bats
  tests each pass, 0 failures; baseline 139 s / 804 tests; about 6.0x-6.3x
  faster).
- make verify-fast: exit 0 in 1 s (6/6 cached typecheck).
- Commits: d454652d, 3fba811e, ccdd5b70, ea3ed559 plus final bookkeeping
  commit. Changelog entry added and validated; tickets rollup --check exit 0.
- Cross-linked deferred ticket DIA-260927-shgj closed by this work.

## UPDATE (2026-12-18)

Baseline recorded before test-author edits, on branch
`perf/parallelize-test-suites` from main
`9361e601131ee34d86eb3334fd7f437abbe7f8a5`:

- `make test-config`: exit 0, 6 s wall clock.
- `make test-shell`: exit 0, 139 s wall clock (804 bats tests).

Environment facts:

- hostname: `poetry-dev`
- `nproc`: 12
- GNU parallel: `/usr/bin/parallel`, `GNU parallel 20240222`
- system `bats`: not installed; vendored
  `scripts/__tests__/vendor/bats-core/bin/bats` reports `Bats 1.11.0`
- verified bats flags from `--help`: `-j, --jobs <jobs>` (requires GNU
  parallel or shenwei356/rush), `--no-parallelize-within-files` (serialize
  test execution within files; requires `--jobs >1`), and
  `--no-parallelize-across-files`. Note the actual flag is plural
  `--no-parallelize-within-files`.

RED tests authored (not yet implemented): `bats-wrapper-parallel.bats`,
`run-parallel-validators.bats`, `verify-fast.bats`.

GREEN implementation (commit `d454652dd8cafc2d5be68ea06fb1264fe0fb2fc7`) on
`perf/parallelize-test-suites`:

- RED: three new suites failed 10/12 (exit 1) before implementation.
- GREEN: same three suites passed 12/12 (exit 0).
- `make test-config`: pass 1 exit 0 in 3 s, pass 2 exit 0 in 4 s
  (baseline 6 s; about 1.5x to 2.0x faster).
- `make test-shell`: pass 1 exit 0 in 23 s, pass 2 exit 0 in 22 s
  (baseline 139 s; about 6.0x to 6.3x faster; 816 bats tests each pass).
- `SERIAL_BATS`: empty; two consecutive full parallel passes exposed no
  fixture races, so no pre-existing suite was modified.
- `make verify-fast`: exit 0 in 1 s (Prettier check on changed existing
  files, cached `pnpm typecheck`).
- Final `git status --porcelain`: clean after ticket/docs update commit.

Review cycle 1 fixes (commit `3fba811e1ad8c9f1ad93b95112982fef4bef1a57`):

- Developer-approved OpenSpec waiver (finding #5): self-contained Makefile and
  test-runner optimization; no separate proposal.md, design.md, or tasks.md
  artifacts required.
- Accepted pre-existing environment drift (finding #8): the vendored bats-core
  1.11.0 vs pinned 1.14.0 warning existed before this change; accepted for
  this branch and not reinstalled.
- Fail-closed `verify-fast` diff discovery uses NUL-delimited `git diff` under
  a bash target shell, filters existing files, deduplicates safely, and ends
  Prettier option parsing with `--`.
- GNU parallel detection probes `parallel --version` for GNU identity;
  non-GNU or failing probes take the serial fallback.
- BATS_JOBS rejects non-numeric, zero, overlong, and over-range values
  before numeric comparison and maps them to serial fallback (1).
- Validator helper traps INT and TERM, terminates and waits recorded
  background PIDs, and removes its temp dir.
- Tests extended by 10 new cases (22/22 pass across the three suites),
  including non-GNU parallel fallback, invalid BATS_JOBS values, sorted file
  targets, quick/filter parallel args, multi-failure argv ordering, temp-dir
  and TERM cleanup, fail-closed verify-fast, and option-like filenames.
- Fresh timings after fixes: `make test-config` pass 1 exit 0 in 4 s, pass 2
  exit 0 in 3 s; `make test-shell` pass 1 exit 0 in 23 s, pass 2 exit 0 in
  23 s (826 bats tests each pass, 0 failures); `make verify-fast` exit 0 in
  1 s.
- Ticket remains OPEN pending review cycle 1 closure.

Final disposition B closure (code commit `ea3ed559cef348889936f848ad24f4f08319d903`):

- Finding #4 partial fix: GNU parallel probe must exit 0 and identify GNU
  parallel; a GNU-printing probe that exits nonzero takes serial fallback
  with a dedicated test.
- Finding minor fix: verify-fast keeps EXIT cleanup trap and adds separate
  INT exit 130 plus HUP/TERM exit 143 traps, with a hermetic signal-trap
  test asserting statuses and temp-dir removal.
- Accepted residual risk (finding #7): grandchild process-group cleanup in
  scripts/run-parallel-validators.sh is explicitly accepted as low residual
  risk for ~3-second read-only validators; no setsid/PGID complexity added.
- Developer-approved OpenSpec waiver recorded: self-contained Makefile and
  test-runner optimization, no separate proposal/design/tasks artifacts.
- Accepted pre-existing environment drift recorded: vendored Bats 1.11.0 vs
  pinned 1.14.0 warning existed before this change; not reinstalled.
- Final verification: optimized/new suites 24/24 pass; affected existing
  suites 76/76 pass; make test-config pass 1 exit 0 in 4 s, pass 2 exit 0 in
  3 s (baseline 6 s, 1.5x-2x faster); make test-shell pass 1 exit 0 in 22 s,
  pass 2 exit 0 in 23 s (828 bats tests each, 0 failures; baseline 139 s /
  804 tests, about 6.0x-6.3x faster); make verify-fast exit 0 in 1 s.
- Cross-linked deferred ticket DIA-260927-shgj closed by this work.
- Changelog entry added and validated; tickets rollup --check exit 0.
- Ticket status OPEN -> CLOSED on 2026-12-18.
