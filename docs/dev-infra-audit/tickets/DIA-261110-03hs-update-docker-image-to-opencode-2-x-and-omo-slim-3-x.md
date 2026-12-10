# DIA-261110-03hs - Update Docker image to OpenCode 2.x and OmO slim 3.x

---

id: DIA-261110-03hs
title: "Update Docker image to OpenCode 2.x and OmO slim 3.x"
area: docker
severity: Major
status: OPEN
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-10
source: inventory
date: 2026-11-10
created: 2026-11-10
updated: 2026-11-10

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

The dev image in `Dockerfile.dev` already installs OpenCode from the vendor npm
channel: `ARG OPENCODE_VERSION=2.3.2` (`Dockerfile.dev:26-31`) and
`npm install -g @opencode/cli@${OPENCODE_VERSION}` (`Dockerfile.dev:283`). The
V1 release-asset premise this ticket was filed on is therefore resolved - no v1
tarball URL and no asset SHA256 digests remain. OmO slim is pinned at 3.0.7
(`ARG OMO_VERSION=3.0.7`), declared at `.opencode/opencode.jsonc:655`, and
`scripts/check-omo-version-sync.sh` is the pin-sync gate.

Live remainder: the five unchecked build/smoke checkboxes under Verification.
They must be executed from the dev container.

## Verification

- [ ] OpenCode is installed as the selected stable v2 CLI in the dev image;
      `opencode --version` reports the pinned version.
- [ ] OmO slim is pinned to the selected stable release in the image and both
      project plugin declarations; `scripts/check-omo-version-sync.sh` passes.
- [ ] The image builds on the supported container architecture(s) and a
      recreated `poetry-dev` starts successfully.
- [ ] OpenCode loads the project configuration and OmO slim without startup
      errors; run a bounded runtime smoke test.
- [ ] Relevant config and pin-sync validation passes.

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.

## UPDATE (2026-12-09 V2 retarget)

Removed from the premise: the V1 GitHub release-asset install (tarball URL plus
per-asset SHA256 digests) and the "current published CLI package is 2.2.7"
claim. `Dockerfile.dev` now installs `@opencode/cli@2.3.2` from the vendor npm
channel, and `.opencode/tui.json` no longer exists (the TUI surface was
retired), so the pin-sync set is `Dockerfile.dev` + `.opencode/opencode.jsonc`
checked by `scripts/check-omo-version-sync.sh`.

Live remainder: the five unchecked build/smoke checkboxes above - image build on
the supported architecture(s), a recreated container start, a bounded runtime
smoke test, and the config/pin-sync validation.

## UPDATE 2026-12-10 W4-B2

Live-switchover defect fixes plus the formatting gate. No `.opencode/` path is
touched by this commit.

1. `dev-entrypoint.sh` stale X99 lock: the Xvfb launch block now runs
   `rm -f /tmp/.X99-lock /tmp/.X11-unix/X99`. A SIGKILLed `podman stop`
   followed by a `start` on the same container left `/tmp/.X99-lock` behind
   while the socket was gone, so `Xvfb :99` refused the display. The comment
   block above that line now names the case.
2. `scripts/__tests__/dev-entrypoint.bats`: the stale-lock case was hardened.
   Its namespace fixture (`test-helper.bash`) now creates BOTH stale paths and
   the recording fake Xvfb flags any survivor as `STALE_STILL_PRESENT=...`; the
   test asserts neither survives. Verified RED against the pre-fix line
   (`not ok 6 ... STALE_STILL_PRESENT=/tmp/.X99-lock`).
3. `scripts/__tests__/verify-pre-commit.bats`: the main-worktree in-container
   case asserted the literal `npx cwd=/workspace`, which only holds where the
   repo is mounted at `/workspace`. The hook resolves
   `git rev-parse --show-toplevel`; `/workspace` is only the last-resort
   fallback, so the assertion is now `npx cwd=$REPO_ROOT` and the test name
   states the real contract (lint-staged runs at the repo root).
4. Formatting: the ticket
   `DIA-261119-xy1n-s6-group-2-probe-matrix-on-dev-v2-omo-ponytail-envsitter-pins-permission-surfaces-path-api.md`
   was re-formatted with `npx prettier --write` (formatting only, no content
   edit).

Gate results (inside `poetry-dev`):

- `make test-shell` -> exit 0 -> `1..715`, 715 ok, 0 not ok
- `pnpm verify:format` -> exit 0 -> `All matched files use Prettier code style!`
- `make test-config` -> exit 0 -> 51 PASS lines
- `scripts/tickets rollup --check` -> exit 0 -> `rollup: counts already match - README unchanged`

The `status:` line and the acceptance checkboxes are deliberately unchanged -
a separate closure lane owns them.
