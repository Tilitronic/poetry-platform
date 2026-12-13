# DIA-261119-85dy - verify-pre-commit runs lint-staged from the main worktree so every linked-worktree commit fails

---

id: DIA-261119-85dy
title: "verify-pre-commit runs lint-staged from the main worktree so every linked-worktree commit fails"
area: dev-infra
severity: Major
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-19
source: fix-lane
date: 2026-11-19
created: 2026-11-19
updated: 2026-12-13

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

- bf9e7380
- scripts/verify-pre-commit.sh:24-33

---

## Description

`scripts/verify-pre-commit.sh` ran lint-staged from the hardcoded main
checkout, so every commit made from a linked worktree aborted.

Root cause: git hands a linked-worktree commit a `GIT_INDEX_FILE` pointing at
that worktree's index. lint-staged unsets `GIT_DIR` but not `GIT_INDEX_FILE`,
so a lint-staged run whose cwd was the main checkout evaluated the linked
worktree's index against the wrong tree and failed.

Fix: the hook resolves `WORKSPACE` from the committing repository's top level
(`scripts/verify-pre-commit.sh:24-33`); `POETRY_WORKSPACE` stays a test seam
and `/workspace` the last-resort fallback when no git toplevel resolves.

## Verification

- [x] `scripts/__tests__/verify-pre-commit.bats:261` - a linked-worktree
      commit runs lint-staged at the committing top level, never at
      `/workspace`.
- [x] `scripts/__tests__/verify-pre-commit.bats:282` - a main-worktree commit
      still runs lint-staged at the repo root.
- [x] `scripts/__tests__/verify-pre-commit.bats:297` - host dispatch runs
      exactly one lint-staged invocation.
- [x] `scripts/__tests__/verify-pre-commit.bats:360` - host dispatch names the
      linked worktree's container path, never the host path.
- [x] `make test-shell` exits 0 with those four cases green.

## Fix

Fixed on HEAD 995cbbb3 (2026-12-13, DIA-261104-rhez):

- Root cause and fix at `scripts/verify-pre-commit.sh:24-33`:
  `WORKSPACE="${POETRY_WORKSPACE:-$(git rev-parse --show-toplevel 2>/dev/null || echo /workspace)}"`
  plus the `GIT_INDEX_FILE` rationale comment. The hook now resolves the
  committing repository's top level instead of the hardcoded main checkout.
  Why: git hands a linked-worktree commit a GIT_INDEX_FILE pointing at that
  worktree's index, and lint-staged unsets GIT_DIR but not GIT_INDEX_FILE, so
  running from the main checkout evaluated the index against the wrong tree
  and aborted every such commit.
- Regression coverage in `scripts/__tests__/verify-pre-commit.bats`: `:261`
  (a linked-worktree commit runs lint-staged at the committing top level),
  `:282` (a main-worktree commit stays at the repo root), `:297` (exactly one
  delegated lint-staged invocation), `:360` (host dispatch names the linked
  worktree's container path, never the host path).
- Origin commit `bf9e7380` (ancestor of HEAD), subject "fix(dev-infra):
  resolve lint-staged cwd from the committing worktree (DIA-261119-85dy)".
- `make test-shell` exits 0.

## Re-verify

> To be filled at re-verify time.
