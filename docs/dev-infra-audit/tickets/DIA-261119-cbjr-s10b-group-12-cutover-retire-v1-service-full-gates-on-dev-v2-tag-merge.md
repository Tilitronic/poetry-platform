# DIA-261119-cbjr - S10b (group 12): cutover - retire V1 service, full gates on dev-v2, tag, merge

---

id: DIA-261119-cbjr
title: "S10b (group 12): cutover - retire V1 service, full gates on dev-v2, tag, merge"
area: docker
severity: Major
status: OPEN
blocked_by: [DIA-261119-qdek] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-19
source: inventory
date: 2026-11-19
created: 2026-11-19
updated: 2026-12-09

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

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

Derived from Group 12 of `openspec/changes/opencode-v2-migration/tasks.md`
("12. Final cutover and V1 retirement (S10b)"); 12.3's heavy stages run on the
host and are not reproducible from inside a container.

- [ ] 12.1 Annotated tag `opencode-v2-irreversible` exists, created immediately
      before V1 retirement, with pins, image ids, snapshot path, volume state
      and rollback window recorded in its annotation. (NOT DONE: belongs to the
      tag step after live proof; this ticket stays OPEN.)
- [x] 12.2 The V1 `dev` service is retired and the only workstation service is
      the promoted `dev` (image `poetry-platform-dev:2.3.2`, container/hostname
      `poetry-dev`, V2 build pins and V2 volume keys); `dev_cache`, `dev_state`
      and `pnpm_store` still exist as declared, unmounted volumes; the
      workspace is untouched; `postgres` stays shared.
- [ ] 12.3 Full gate set on the promoted service: `make test-config`,
      `make test-shell`, `make test-harness`, `make test-typecheck`,
      `make test-infra`, `scripts/test-docker-smoke.sh`. (PARTIAL: the
      host-runnable subset is captured in the Phase 4A update below;
      `test-infra` and the docker smoke need the live host stack.)
- [ ] 12.4 Migration branch merged; then the `dev_v2` worktree, the V2 image
      leftovers and - after the retention window - `dev_cache` / `dev_state` /
      `pnpm_store` and the V1 image are retired. (NOT DONE: merge is a
      developer action; `make clean` refuses to wipe the snapshot until the
      keys are removed.)
- [ ] 12.5 Post-merge verification and handoff: re-run the docker smoke and the
      four gates on the merged tree; record tag, snapshot, rollback
      instructions and the V1 retirement evidence. (NOT DONE.)
- [x] Dual-container split retired: no `dev-v2` service, no `v2` profile, no
      `_PORT_V2` / `_V2` interpolation hooks, no 9100/8100/3100 host ports.
      Pinned by `scripts/__tests__/check-compose-config.bats` (W4-A cases).
- [x] Gates can no longer go vacuously green: `verify-pre-push.sh` blocks a host
      push while the stack is down; `check-pin-sync.sh` has one unconditional
      declared-vs-runtime OpenCode check; `check-omo-version-sync.sh` fails
      closed when the `dev` service or the compose file is absent.
- [x] `make clean` refuses to wipe volumes while the V1 rollback keys are still
      declared (`CLEAN_CONFIRM=1` overrides), documented in
      `docs/docker-dev.md`.
- [ ] Live host proof: switchover performed on the host (old container stopped
      first because the canonical ports are shared), state/session carry-over
      confirmed, `make test-infra` + docker smoke captured. Blocks closing.

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.

## UPDATE (2026-12-09 Phase 4A)

Landed in one commit (W4-A, branch `migration/DIA-261112-exon`):

- Compose: the V2 service is folded into the canonical `dev` (build args
  OpenCode 2.3.2 / OMO-Slim 3.0.7, `container_name`/`hostname` `poetry-dev`,
  canonical env-overridable ports 9000/8000/3000) and its `dev-v2` block plus
  `profiles: [v2]` are deleted. The three V2 volume keys are mounted unchanged
  (`pnpm_store_v2`, `dev_v2_state`, `dev_v2_cache`), so state continuity is by
  volume reuse - no migration. The three V1 keys stay declared and unmounted as
  the rollback snapshot.
- Image tag: `poetry-platform-dev:2.3.2` (was `poetry-platform-dev:latest`), so
  a stale cached V1 image cannot be started by `make up` without a build.
  No script or doc referenced the old tag operationally.
- Hooks/scripts: `verify-pre-push.sh` now exits 1 on the host with the stack
  down (was a silent exit 0) and runs the in-container path without any engine
  probe; `check-pin-sync.sh` is one unconditional declared-ARG-vs-runtime check;
  `check-omo-version-sync.sh` resolves the `dev` service and fails closed when
  it (or the compose file) is absent; `make clean` is guarded.
- Overrides: the podman, rootless-docker and wsl files still target `dev` only
  and needed no new keys. The bare `dev: {}` block in the WSL override stays as
  the documented merge anchor (its bats case pins real merge behaviour).
- `.env.example`: unchanged - it carries no split-only variable (`_PORT_V2` /
  `OPENCODE_VERSION_V2` / `OMO_VERSION_V2` never lived there).
- Architecture: ADR 17 added; ADR 11 marked superseded in part, decisions 1
  and 4 still in force.

**Single transitional allowance:** `scripts/in-container.sh` keeps
`poetry-dev-v2` in `DEV_CONTAINER_HOSTNAMES` for exactly this commit. The
pre-commit detector reads that file from the working tree, so removing the entry
here would hard-block the cutover commit itself. It is removed after the host
switchover (follow-up to this ticket).

**Deferred items:**

1. The practice-protected migration design document still carries one line
   claiming the V1 volumes are not a rollback path; corrected at the archive
   step (ADR 17 "Known divergence").
2. Host switchover proof (stop the old container, start the promoted `dev`,
   confirm authenticated state / session DB / global TUI config carry over).
3. Retirement of the V1 volumes and keys after merge (`make clean` guard and
   the unmounted keys go together).

Ticket stays OPEN pending live host proof.
