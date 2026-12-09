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
