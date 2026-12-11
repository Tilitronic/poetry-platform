# DIA-261119-vioa - S0+S1.1 (groups 0-1): migration bootstrap and dev-v2 parallel container - worktree, baseline, compose service, isolated volumes, pin asserts, container detection

---

id: DIA-261119-vioa
title: "S0+S1.1 (groups 0-1): migration bootstrap and dev-v2 parallel container - worktree, baseline, compose service, isolated volumes, pin asserts, container detection"
area: docker
severity: Major
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-19
source: inventory
date: 2026-11-19
created: 2026-11-19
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

- ad8a0c83 (dev-v2 service introduced)
- docker-compose.yml:121-144 (dev-v2 service, isolated volumes)
- scripts/in-container.sh:15 (v2 hostname)

---

## Description

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

Closed 2026-12-04 as landed in substance (campaign DIA-261112-exon).

Evidence for the shipped service:

- docker-compose.yml:103 `profiles: [v2]` (opt-in only); :121 image `poetry-platform-dev-v2:latest`; :122-123 container_name and hostname `poetry-dev-v2`; :132-134 host ports 9100/8100/3100 env-overridable; :137 mount `.:/workspace:z`.
- Isolated volumes: docker-compose.yml:140 `pnpm_store_v2:/workspace/node_modules`, :143 `dev_v2_state:/home/dev/.local/share`, :144 `dev_v2_cache:/home/dev/.cache`, declared at :209-211. No dev-v2 mount names a V1 volume.
- Container detection: scripts/in-container.sh:15 `DEV_CONTAINER_HOSTNAMES="poetry-dev poetry-dev-v2"`.
- Build-time version assert: Dockerfile.dev:283-284 `npm install -g @opencode/cli@${OPENCODE_VERSION} && opencode --version`; `ARG OPENCODE_VERSION=2.3.2` at Dockerfile.dev:31.
- Gates green on 2026-12-04: `bash scripts/check-pin-sync.sh` -> exit 0, `summary: 4 ok, 0 fail, 0 skip` (includes `ok: opencode V2 declared from Dockerfile.dev ARG=2.3.2 runtime=2.3.2`); `bash scripts/check-omo-version-sync.sh` -> exit 0, `ok: OMO pins aligned at 3.0.7 (V2 service dev-v2 at /workspace)`.
- History: introduced ad8a0c83 (2026-11-19, dev-v2 service + per-service pin gates + v2 container detection); evolved 6bbafdf7, 406f7a3d, d62b576b.
- Worktree present: `git worktree list` shows /workspace/.worktrees/opencode-v2 at eb618657 on feature/DIA-261112-exon-opencode-v2, `git status --porcelain` empty.
- Host runtime: hostname poetry-dev-v2; `opencode --version` -> v2.3.2.

Supersession notes for openspec/changes/opencode-v2-migration/tasks.md section 1 (task text deliberately NOT rewritten):

- 1.1 and 1.7 ("working_dir: /workspace/.worktrees/opencode-v2", pwd under .worktrees/opencode-v2): SUPERSEDED by the 2026-11-25 repo-root amendment, commit 406f7a3d ("point dev-v2 at the repo root so V2 runs the migration tree"). Live dev-v2 pwd is /workspace; the repo-root amendment is recorded in the docker-compose.yml:94-98 comment block.
- 1.2 ("correct the V1 service's OPENCODE_VERSION to the measured 1.18.32"): OBSOLETE. No V1 pin exists: .mise.toml states "opencode is NOT pinned here" and lists only node/pnpm/bun; Dockerfile.dev:31 ARG=2.3.2 is the only install path; the dev service builds from the same Dockerfile.dev (docker-compose.yml:32-34). Superseded by the V2-only policy.
- 1.5 ("provisionally remove envsitter-guard@0.0.4"): SUPERSEDED. .opencode/opencode.jsonc:680 pins `envsitter-guard@0.1.1` exactly (commit d3594ad6), the V2-contract replacement.

Scope note: the tasks.md supersession lives in this ticket only. No checkbox or task text in tasks.md was edited, and no interline block was added, because this bookkeeping lane is limited to one authorised spec sentence (design.md Migration Plan).

## Re-verify

> To be filled at re-verify time.
