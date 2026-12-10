# DIA-261110-03hs - Update Docker image to OpenCode 2.x and OmO slim 3.x

---

id: DIA-261110-03hs
title: "Update Docker image to OpenCode 2.x and OmO slim 3.x"
area: docker
severity: Major
status: CLOSED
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
updated: 2026-12-10

# --- Session Attribution (v2 schema, optional) ---

session_id: ""
lane_id: ""
agent: ""
model: ""
parent_session_id: ""
attempts: 0
lease_expires_at: "" # ISO-8601; set on DISPATCHED, cleared on COMPLETE
files_touched: ["Dockerfile.dev", ".opencode/opencode.jsonc", "scripts/check-omo-version-sync.sh", "scripts/check-pin-sync.sh", "docker-compose.yml", "docs/dev-infra-audit/tickets/DIA-261110-03hs-update-docker-image-to-opencode-2-x-and-omo-slim-3-x.md"]
artifacts: ["commit 6bbafdf7 fix(dev-infra): npm-pinned opencode v2.3.2, opt-in dev-v2 profile (DIA-261119-vioa)", "commit fa8c24df fix(dev-infra): align the Dockerfile.dev OMO pin with the V2 tree (DIA-261112-exon)", "Dockerfile.dev:33 ARG OMO_VERSION=3.0.7 and the OpenCode ARG=2.3.2 npm install layer", ".opencode/opencode.jsonc:706 plugin-array entry oh-my-opencode-slim@3.0.7", "image poetry-platform-dev:2.3.2 (developer-built on the host 2026-12-09)"]
evidence: ["1 opencode --version -> 'opencode v2.3.2' exit 0 (inside poetry-dev, 2026-12-10)", "2 bash scripts/check-omo-version-sync.sh -> exit 0: 'ok: OMO pins aligned at 3.0.7 (service dev at /workspace)' and 'ok: active OMO pins aligned at 3.0.7'; covers both project declarations (opencode.jsonc plugin entry vs Dockerfile.dev ARG) plus the loaded cache pin", "3 developer-reported host run 2026-12-09 (attributed, not run by this lane): image poetry-platform-dev:2.3.2 built and poetry-dev recreated from it, running with hostname poetry-dev, ports 3000/8000/9000, rootless Podman keep-id", "4 opencode debug config -> exit 0, 59682 bytes, empty stderr (no load warnings); opencode debug agents --standalone -> exit 0, roster count 17 (14 project agents + compaction/summary/title); the three handwritten V2 plugins loaded under Bun is asserted by the host docker smoke (exit 0, developer-reported)", "5 make test-config -> exit 0 with 52 PASS lines; bash scripts/check-pin-sync.sh -> exit 0, 'summary: 4 ok, 0 fail, 0 skip' (node 24.18.0, pnpm 10.33.0, opencode 2.3.2 declared==runtime, bun 1.4.2)", "make test-harness -> exit 2, engine-bound not assertion-failing: 'scripts/container-engine.sh: line 91: docker: command not found' (make Error 127); make test-infra not attempted from here - it starts the stack and no engine is reachable"]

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

- [x] OpenCode is installed as the selected stable v2 CLI in the dev image;
      `opencode --version` reports the pinned version. PROVEN:
      `opencode --version` -> `opencode v2.3.2`, exit 0 (inside `poetry-dev`,
      2026-12-10); the image installs `@opencode/cli@2.3.2` from the vendor npm
      channel (`Dockerfile.dev`, commit `6bbafdf7`).
- [x] OmO slim is pinned to the selected stable release in the image and both
      project plugin declarations; `scripts/check-omo-version-sync.sh` passes.
      PROVEN: `bash scripts/check-omo-version-sync.sh` -> exit 0 with
      `ok: OMO pins aligned at 3.0.7 (service dev at /workspace)` and
      `ok: active OMO pins aligned at 3.0.7`. Both project declarations are
      covered by that one gate (`config_pin_of` vs `image_pin_of` + the
      drift check, then the loaded-cache pin): the `.opencode/opencode.jsonc`
      plugin-array entry (`:706`, `oh-my-opencode-slim@3.0.7`) and the
      `Dockerfile.dev` `ARG OMO_VERSION=3.0.7` (`:33`, commit `fa8c24df`). No
      project-local `tui.json` exists (retired), which the gate also enforces.
- [x] The image builds on the supported container architecture(s) and a
      recreated `poetry-dev` starts successfully. PROVEN on the host
      (developer-reported host run, 2026-12-09 - attributed, not executed by
      this lane): image `poetry-platform-dev:2.3.2` was built and `poetry-dev`
      was recreated from it and is running (container and hostname
      `poetry-dev`, published ports 3000/8000/9000, rootless Podman with
      `keep-id`).
- [x] OpenCode loads the project configuration and OmO slim without startup
      errors; run a bounded runtime smoke test. PROVEN in-container
      (2026-12-10): `opencode debug config` -> exit 0, a 59682-byte document
      with empty stderr (zero load warnings; the bound is the 59 KB document),
      and `opencode debug agents --standalone` -> exit 0 with roster count 17
      (14 project agents plus the built-in `compaction` / `summary` / `title`
      helpers; the five disabled built-ins do not resolve). The three
      handwritten V2 plugins loading under Bun is asserted by the host docker
      smoke (exit 0, developer-reported host run 2026-12-09) - not by this
      lane, because no engine is reachable inside the container.
- [x] Relevant config and pin-sync validation passes. PROVEN (2026-12-10):
      `make test-config` -> exit 0 with 52 PASS lines, and
      `bash scripts/check-pin-sync.sh` -> exit 0 with
      `summary: 4 ok, 0 fail, 0 skip` (`node 24.18.0`, `pnpm 10.33.0`,
      `opencode` declared 2.3.2 == runtime 2.3.2, `bun 1.4.2`; a host run
      without the runtime reports 3 ok / 0 fail / 1 skip, which is the
      documented host-outside skip, developer-reported).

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

## UPDATE 2026-12-10 W4-B0

Tool-coverage audit noise on the five disabled built-ins. No config change:
`.opencode/opencode.jsonc` is untouched.

1. Rejected Variant B (add a wildcard deny to the disabled agents): a
   `{action:"*", resource:"*"}` rule moves the agent into the audit's separate
   blanket branch, so its per-tool rows collapse into a single
   `blanket permission=deny` WARN instead of disappearing. Measured on a scratch
   copy of the live config with the pre-change audit: 340 -> 322 warnings
   (scout's 19 per-tool rows become one blanket row). It cannot silence the
   rows by construction, and it is inert at runtime because a `disabled: true`
   agent is not dispatchable.
2. Chosen Variant A: `scripts/audit-agent-tool-coverage.sh` now skips agents
   whose parsed entry has a literal `"disabled": true` (the same semantic the
   doc-drift gate already applies in
   `.opencode/scripts/lib/jsonc-parse.js`), so neither the per-tool WARN nor the
   per-tool FAIL fires for them and the audited-agent count excludes them.
3. Fail-closed rule (comment in the script): the skip keys on the VALUE being
   literally `true`, never on a missing `permissions`/`permission` key and never
   on a string or non-boolean value, so a live agent that lost its rules is
   still audited and still FAILs. The anti-vacuity guard ("refusing to pass
   vacuously") is unchanged; the 14 live agents keep the count non-zero.
4. Regression case added to `scripts/__tests__/audit-agent-tool-coverage.bats`
   (`audit: disabled agents are skipped ...`): in one run a disabled agent
   yields no row while an enabled agent and an agent with no permission block
   both WARN/FAIL on the same uncovered tools. Verified RED against the
   pre-change script (3 agents, 3 gaps, 3 warnings, `agent=parked` rows
   present).

Gate results (inside `poetry-dev`):

- `bash -n scripts/audit-agent-tool-coverage.sh` -> exit 0
- `bats scripts/__tests__/audit-agent-tool-coverage.bats` -> exit 0 ->
  `1..23`, 23 ok, 0 not ok
- `make test-config` -> exit 0 -> 245 `severity=WARN` lines (before: 340), 0
  HARD, `14 agents audited, 0 gaps, 245 warnings` (before: 19 agents)
- `make test-shell` -> exit 0 -> `1..716`, 716 ok, 0 not ok

The `status:` line and the acceptance checkboxes are deliberately unchanged -
a separate closure lane owns them.

## UPDATE 2026-12-10 W4-C3 (closure)

Closure lane: evidence capture plus this ticket file. No `.opencode/`, script,
Docker or test change was made by this lane.

Verbatim command results captured inside `poetry-dev` (hostname `poetry-dev`,
HEAD `71958e11` -> `ebf8479`, 2026-12-10):

```
$ opencode --version
opencode v2.3.2
EXIT=0

$ bash scripts/check-omo-version-sync.sh
ok: OMO pins aligned at 3.0.7 (service dev at /workspace)
ok: active OMO pins aligned at 3.0.7
EXIT=0

$ opencode debug config   (> .scratch, stderr captured separately)
EXIT=0 ; document 59682 bytes ; stderr 0 bytes (no warn/error lines)

$ opencode debug agents --standalone
EXIT=0 ; roster count 17
ai-auditor ai-specialist analyzer architector code-navigator coder \
compaction conspecter designer memory-manager observer openspec-plan \
orchestrator researcher reviewer summary title

$ make test-config
EXIT=0 ; 52 PASS lines ; "ok: OMO pins aligned at 3.0.7" ;
"validate-plugin-structure.sh: all structural gates PASS"

$ bash scripts/check-pin-sync.sh
ok: node 24.18.0 (parity @ Dockerfile.dev)
ok: pnpm 10.33.0 (parity @ Dockerfile.dev)
ok: opencode dev declared from Dockerfile.dev ARG=2.3.2 runtime=2.3.2 matches declared
ok: bun 1.4.2 (parity @ Dockerfile.dev)
summary: 4 ok, 0 fail, 0 skip
EXIT=0
```

Both project-side OMO declarations are covered by the one gate:
`Dockerfile.dev:33` (`ARG OMO_VERSION=3.0.7`) against
`.opencode/opencode.jsonc:706` (`"oh-my-opencode-slim@3.0.7"`), compared by
`check_drift` before the loaded-cache pin is asserted. The `tui.json` file is
retired, so the gate's `require_absent_tui` guard is what replaces the old
optional pin leg.

Host evidence (developer-reported host run, 2026-12-09 - attributed, NOT
executed by this lane):

- Image `poetry-platform-dev:2.3.2` built on the host; `poetry-dev` recreated
  from it and running (container and hostname `poetry-dev`, published ports
  3000/8000/9000, rootless Podman with `keep-id`); `poetry-postgres` healthy.
- `bash scripts/test-docker-smoke.sh` -> exit 0, including the W4-A3 cutover
  assertion that the three handwritten V2 plugins load under Bun, plus
  `opencode` 2.3.2, `check-pin-sync` 4 ok / 0 fail / 0 skip and
  `check-omo-version-sync` 3.0.7.
- The host-level `~/.opencode/bin/opencode` 1.18.33 was moved aside to
  `opencode.v1-bak`, after which the host `check-pin-sync.sh` reports 3 ok /
  0 fail / 1 skip (the documented host-outside runtime skip).

Engine-bound surface and its exact host commands (no container engine is
reachable from inside this container: no `docker`/`podman` on PATH and no
`/var/run/docker.sock`):

- `make test-harness` was ATTEMPTED and failed for the engine reason, not an
  assertion: `scripts/container-engine.sh: line 91: docker: command not found`,
  `make: *** [Makefile:372: test-harness] Error 127`, exit 2. Host command:
  `make test-harness`.
- `make test-infra` was NOT attempted here - it starts the stack and this lane
  is forbidden from starting or stopping containers. Host command:
  `make test-infra`.

`status` set to `CLOSED`; all five acceptance boxes are ticked with the
evidence above and no residual item remains open.
