# DIA-261126-igip - gitignore dotenv gaps and pre-commit secret scanning

---

id: DIA-261126-igip
title: "gitignore dotenv gaps and pre-commit secret scanning"
area: secrets
severity: Critical
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "waived" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "Developer-approved waiver (EBDV-4 variant A): the section 2.4 design artifact is this ticket's ## Design section instead of an openspec change, because the developer directed this wave and DIA-261126-igip + DIA-261104-rhez serve as the spec." # free-text: developer signal + reason; empty = no override
discovered: 2026-11-26
source: inventory
date: 2026-11-26
created: 2026-11-26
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

- .opencode/learnings/external-patterns/2026-11-26-dia-261112-exon-envsitter-guard-v2-capability-gaps.md
- scripts/scan-staged-secrets.sh
- d6aac429

---

## Description

Two repo-side gaps found by the DIA-261112-exon envsitter-guard capability
gate. Neither is closed by the envsitter-guard plugin, on V1 or V2, so both
need native fixes.

### Gap (a) - .gitignore does not cover every dotenv file name

`.gitignore` lines 26-28 ignore `.env`, `.env.local` and `.env.*.local` only.
It does NOT ignore `.env.production`, `.env.staging`, `api.env`, `config.env`
or any other `*.env`-named file, so a real dotenv file carrying live values
can be committed without any ignore rule firing.

### Gap (b) - no secret scanning in the pre-commit path

`scripts/verify-pre-commit.sh` performs lint-staged autofix and a `/home/qualt`
path-pollution check only. There is no secret scanner anywhere in the
pre-commit or pre-push path: no gitleaks, no trufflehog, no entropy check.
A secret that is already tracked, or added under a name the ignore rules miss,
passes the hook unchallenged.

### Candidate fixes (do not implement here)

- Broaden the dotenv ignore patterns to cover `*.env` while keeping
  `.env.example` tracked (it already is; `*.env` does not match it, but a
  broader `.env*`-style pattern would need an explicit `!.env.example`).
- Add a secret scanner to the pre-commit path.
- NOTE: a scanner choice is a dependency decision and needs its own gate
  (AGENTS.md section 2.5 / section 2.4 routing) before any dependency is added.

### Links

- Campaign ticket: DIA-261112-exon
  'opencode-version-migration-breaking-change-inventory-blockers-and-remove-or-adapt-rating'.
- Analysis: `.opencode/learnings/external-patterns/2026-11-26-dia-261112-exon-envsitter-guard-v2-capability-gaps.md`
  (gap list measured against repo-native guards; the pre-commit finding
  corrects a widely-held assumption that a scanner was already present).
- Related permission-side follow-up: close `.env` read/edit and bash/grep
  exposure with native deny rules (tracked under DIA-261112-exon tasks).

## Verification

- [x] `.gitignore` ignores `.env.production`, `.env.staging`, `api.env` and
      `config.env` (for example `git check-ignore -v .env.production` resolves
      to a gitignore rule) while `.env.example` stays visible to git
      (`git check-ignore .env.example` exits 1).
      Evidence: `.gitignore:30-40` now carries `.env`, `.env.*` and `*.env`
      with `!.env.example`, `!.env.sample`, `!.env.template` and
      `!scripts/lsp-versions.env` as the four tracked exceptions.
- [x] A secret scanner runs in `scripts/verify-pre-commit.sh` (or the pre-push
      path) and a seeded fake secret in a staged file fails the hook.
      Evidence: `scripts/scan-staged-secrets.sh` is invoked at
      `scripts/verify-pre-commit.sh:98`; the 38 cases in
      `scripts/__tests__/scan-staged-secrets.bats` seed real-shaped secrets and
      assert the block.
- [x] `make test-shell` exits 0 (any hook change carries its bats coverage).
      Evidence: `make test-shell` exit 0, 761 ok / 0 not-ok at this head.
- [x] Scanner dependency choice is recorded through its own gate before the
      dependency lands.
      Evidence: no dependency was added - the scanner is bash + git only, so
      the dependency gate has nothing to approve.

## Design

Test strategy - two layers:

- `scripts/__tests__/scan-staged-secrets.bats` is the hermetic unit layer: each
  rule family (DOTENV dotenv-name blocking and the template allowlist; SECRET
  provider prefixes and generic key assignments), every bypass class found in
  review, zero-leakage assertions (no value, line or hunk reaches stdout or
  stderr) and the fail-closed paths. The bypass classes carry a named case
  each: documentation prose next to an `=` (false positive), a diff whose first
  file is a deletion (`+++ /dev/null` blanking the parse state), a multi-file
  diff where the secret sits in the SECOND file (per-file state reset and path
  attribution), a rename that launders a dotenv source into an allowed template
  destination, a git-quoted rename source path (tab / non-ASCII, where C-quoting
  used to hide the `.env` suffix), the tracked `ALLOW_PATH` pin file renamed to
  an ordinary name (must pass), a failed `git diff` (fail closed instead of a
  silent pass), and the guard blocking its own fixtures.
- `scripts/__tests__/verify-pre-commit.bats` is the wiring layer: the scanner
  runs before the lint-staged step and a staged `.env` blocks before the DIA-094
  container gate (`:322`, `:337`).
- Gate: `make test-shell`, which auto-discovers every bats file under
  `scripts/__tests__/`, so a new suite needs no registration.
- Method: RED before GREEN, per rule family. Each family got its failing test
  first, then the implementation; every review finding got a regression case
  before its fix, so the bypass class stays closed.

Rollback plan:

- The guard is additive: no persisted state, no migration, no dependency, no
  schema. Reverting the wave commits (`1da86cba`, `995cbbb3`, `886d03bb`,
  `081bf267`, `11376971`, `f238f428`, `4599c864`, `d6aac429`) restores the
  previous hook and the previous `.gitignore`; `git revert` is sufficient and
  safe because nothing else depends on the new files.
- Incident escape hatch: `git commit --no-verify` bypasses the hook for one
  commit without reverting the wave.
- Failure mode if the guard is wrong: a blocked commit - loud and recoverable,
  with the index and working tree untouched. It cannot corrupt the index or
  leak a value: it only reads `git diff --cached` and writes diagnostics to
  stderr.

## Fix

### Fix at 081bf267

- New `scripts/scan-staged-secrets.sh`; no dependency added - bash + git only,
  so the "scanner dependency choice" AC is met by a zero-dependency
  implementation.
- DOTENV rule: a staged `.env`, `.env.*` or `*.env` file blocks, with a
  template allowlist (`.env.example` / `*.env.example` / `.env.sample` /
  `.env.template`) that stays committed. A rename is checked on BOTH sides,
  so an allowed destination never launders a dotenv source, and the
  `ALLOW_PATH` exception applies to both source and destination. Paths come
  from `--name-status -z -M` as NUL-delimited fields: git never C-quotes a
  tab/non-ASCII path (which could hide its `.env` suffix), and `-M` forces
  rename detection even when `diff.renames=false`; copy detection stays off
  (`-C` absent), so a copy is reported `A` and its added lines are scanned by
  the SECRET rule.
- SECRET rule: an ADDED diff line matching a high-confidence provider prefix
  (AWS key id, GitHub token / fine-grained PAT, Slack token, OpenAI /
  Anthropic style key, PRIVATE KEY header) or a generic `*_KEY` / secret /
  token / password assignment to a 16+ char literal blocks.
- Diagnostics go to stderr only and never echo the matched value, line or
  hunk: a secret printed to a terminal, a log or a CI transcript is still
  leaked. They name only the rule id and the path.
- Fails closed when no git repository resolves from the CWD, and when the
  `git diff` status itself fails.
- Wired in `scripts/verify-pre-commit.sh` after `guard_no_home_qualt` (`:93`)
  and BEFORE the DIA-094 container gate (`:100`), so it blocks with the stack
  down.
- `.gitignore` dotenv block (lines 30-40) covers `.env`, `.env.*` and `*.env`
  with `!.env.example`, `!.env.sample`, `!.env.template` and
  `!scripts/lsp-versions.env` as tracked exceptions; the bare `.env` line is
  kept for readers although `*.env` already matches it.
- Coverage: `scripts/__tests__/scan-staged-secrets.bats` (38 tests) plus the
  hook suite `scripts/__tests__/verify-pre-commit.bats` (12 cases; `:322` the
  scanner wiring order, `:337` a staged `.env` blocked before the container
  gate).
- `make test-shell` = 761 ok / 0 not-ok.
- Commits `1da86cba` (tests), `995cbbb3` (scanner, wiring, gitignore),
  `886d03bb` (documentation false-positive fix), `081bf267` (review fixes) and
  `1137697` (per-file parser reset, rename hole).
- Review findings closed in `081bf267`: diff-parser `+++ ` bypass, fail-open
  `git diff` status, too-narrow value charset, `*_KEY` mismatch, guard blocking
  its own fixtures, `--diff-filter` T, template / ignore mismatch, placeholder
  vocabulary, CRLF case.
- Review findings closed in `1137697`: per-file diff state (later files were
  attributed to the first file's path, and a deletion as the first change
  skipped every later added line), rename laundering of a dotenv source into an
  allowed destination, and header/comment alignment with `KEY_NAME_RE` and the
  `ACMRT` filter.
- `git ls-files secrets/` lists only `secrets/README.md`.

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
- Design waiver recorded: `gate_state: "waived"` in frontmatter and the
  `## Design` section on this ticket (EBDV-4 variant A).
