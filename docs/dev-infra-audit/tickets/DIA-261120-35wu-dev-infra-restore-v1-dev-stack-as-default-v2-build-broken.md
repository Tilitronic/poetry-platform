# DIA-261120-35wu - dev-infra: restore v1 dev stack as default (v2 build broken)

---

id: DIA-261120-35wu
title: "dev-infra: restore v1 dev stack as default (v2 build broken)"
area: docker
severity: Critical
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-20
source: inventory
date: 2026-11-20
created: 2026-11-20
updated: 2026-12-04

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

- 6bbafdf7 (npm-pinned opencode v2.3.2)
- docker-compose.yml:112-115 (notarget root cause, closed)
- Dockerfile.dev:283-284 (build-time version assert)

---

## Description

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

Closed 2026-12-04 as OBSOLETE-BY-FIX (campaign DIA-261112-exon).

Premise falsified: the V2 stack builds and runs. This host IS the v2 image - hostname poetry-dev-v2, `opencode --version` -> v2.3.2, OMO 3.0.7 (`bash scripts/check-omo-version-sync.sh` -> exit 0, "ok: OMO pins aligned at 3.0.7 (V2 service dev-v2 at /workspace)"). The build-time version assert that produced it is Dockerfile.dev:283-284 (`npm install -g @opencode/cli@${OPENCODE_VERSION} && opencode --version`).

The old failure, named and closed:

- docker-compose.yml:112-115 comment: a 0.0.0 default made npm resolve "notarget" and the build failed.
- Fixed by 6bbafdf7 "fix(dev-infra): npm-pinned opencode v2.3.2, opt-in dev-v2 profile".

Nothing remains to restore:

- .mise.toml has no opencode key and says so: "opencode is NOT pinned here"; [tools] holds only node, pnpm, bun.
- Dockerfile.dev:31 `ARG OPENCODE_VERSION=2.3.2` is the only install path; the `dev` service builds from the same Dockerfile.dev (docker-compose.yml:32-34, image poetry-platform-dev:latest at :42).
- No prebuilt V1 image tag is referenced anywhere in the compose file; every service either builds from Dockerfile.dev or uses an upstream postgres image (docker-compose.yml:167).
- Restoring V1 as the default would silently load ZERO plugins: .opencode/opencode.jsonc:670 uses the V2 `plugins` key, and V1 reads only `plugin` (campaign record, 2026-11-26 boundary constraint).

Note: the surviving rollback CLAIM in openspec/changes/opencode-v2-migration/design.md ("The V1 service and volumes remain the rollback path until S12 merges") is being corrected on 2026-12-04 under the developer's V2-only directive.

## Re-verify

> To be filled at re-verify time.
