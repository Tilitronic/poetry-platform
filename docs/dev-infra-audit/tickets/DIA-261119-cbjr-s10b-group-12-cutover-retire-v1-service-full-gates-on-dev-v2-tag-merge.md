# DIA-261119-cbjr - S10b (group 12): cutover - retire V1 service, full gates on dev-v2, tag, merge

---

id: DIA-261119-cbjr
title: "S10b (group 12): cutover - retire V1 service, full gates on dev-v2, tag, merge"
area: docker
severity: Major
status: CLOSED
blocked_by: [DIA-261119-qdek] # DIA-NNN refs, or empty; qdek is CLOSED (blocker cleared, see W4-C2 update)
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-19
source: inventory
date: 2026-11-19
created: 2026-11-19
updated: 2026-12-10

# --- Session Attribution (v2 schema, optional) ---

session_id: ""
lane_id: ""
agent: ""
model: ""
parent_session_id: ""
attempts: 0
lease_expires_at: "" # ISO-8601; set on DISPATCHED, cleared on COMPLETE
files_touched: ["docker-compose.yml", "Dockerfile.dev", "dev-entrypoint.sh", "Makefile", ".env.example", ".sdd/dev-infra/architecture.md", "docs/docker-dev.md", "docs/dev-infra-audit/inventory.md", "docs/dev-infra-audit/opencode-infrastructure.md", "scripts/check-pin-sync.sh", "scripts/check-omo-version-sync.sh", "scripts/verify-pre-push.sh", "scripts/verify-pre-commit.sh", "scripts/in-container.sh", "scripts/check-stack-ready.sh", "scripts/check-compose-config.sh", "scripts/author-studio-probe-guard.sh", "scripts/test-docker-smoke.sh", "scripts/__tests__/test-helper.bash", "scripts/__tests__/check-pin-sync.bats", "scripts/__tests__/check-omo-version-sync.bats", "scripts/__tests__/check-compose-config.bats", "scripts/__tests__/check-stack-ready.bats", "scripts/__tests__/verify-pre-push.bats", "scripts/__tests__/author-studio-probe-guard.bats", "scripts/__tests__/make-clean-guard.bats"]
artifacts: ["commit 248c0876 feat(infra): canonical dev service and fail-closed hooks (W4-A)", "commit 9fee3bb1 fix(infra): fail-closed clean guard and state-continuity accuracy (W4-A2)", "W4-A3 closure commit: test(infra): prove cutover runtime and state in smoke (one after 9fee3bb1)", "scripts/__tests__/make-clean-guard.bats (3 cases, fake engine only)", "scripts/test-docker-smoke.sh step 11 (cutover runtime + pin gates + plugin-load validator + persisted-path writability)", "commit 21c7114f fix(infra): retire the poetry-dev-v2 detector allowance (W4-B1)", "docs/dev-infra-audit/tickets/DIA-261119-cbjr-s10b-group-12-cutover-retire-v1-service-full-gates-on-dev-v2-tag-merge.md"]
evidence: ["W4-A 248c0876 - make test-config exit 0 (ok: OMO pins aligned at 3.0.7; validate-plugin-structure.sh: all structural gates PASS); make test-shell 1..710 exit 0 (710 ok, 0 not ok); bun test 255 pass / 0 fail / 470 expect(); tsc exit 0; tickets rollup --check exit 0", "W4-A2 9fee3bb1 - make test-config exit 0 (ok: OMO pins aligned at 3.0.7; all structural gates PASS); make test-shell 1..715 exit 0 (715 ok, 0 not ok); bun test 255 pass / 0 fail / 470 expect(); tsc exit 0; tickets rollup --check exit 0", "W4-A3 closure (one commit after 9fee3bb1) - tickets rollup --check exit 0 (rollup: counts already match - README unchanged); make test-config exit 0 (ok: OMO pins aligned at 3.0.7; all structural gates PASS); make test-shell 1..715 exit 0 (715 ok, 0 not ok); bun test 255 pass / 0 fail / 470 expect(); tsc exit 0", "SMOKE STEP 11 NOT EXECUTED IN-CONTAINER: stage 11 runs inside the running dev container via the host engine (compose exec). Only its inner commands were run standalone: opencode 2.3.2 == Dockerfile ARG; check-pin-sync exit 0; check-omo-version-sync exit 0; validate-plugin-loads exit 0 (3 plugins); the three persisted runtime dirs writable by dev.", "W4-C2 2026-12-10 (this lane, inside poetry-dev at HEAD 71958e11): make test-config exit 0 (52 PASS lines; ok: OMO pins aligned at 3.0.7; validate-plugin-structure.sh: all structural gates PASS); make test-shell exit 0 (1..716, 716 ok, 0 not ok); make test-typecheck exit 0 (no output); make test-harness exit 2 - NOT an assertion failure: scripts/container-engine.sh: line 91: docker: command not found (no docker/podman binary and no /var/run/docker.sock in this container), make Error 127", "W4-C2 2026-12-10 developer-reported host run 2026-12-09 (attributed, not run by this lane): image poetry-platform-dev:2.3.2 container poetry-dev running on hostname poetry-dev with ports 3000/8000/9000, rootless Podman keep-id, poetry-postgres healthy; V1 poetry-dev, eloquent_wiles and poetry-dev-v2 removed; eight volumes verified (dev_v2_state/dev_v2_cache/dev_v2_config/pnpm_store_v2 mounted at 1000:1000, dev_state/dev_cache/pnpm_store/pgdata preserved and unmounted); make clean without CLEAN_CONFIRM=1 rejected exit 2; bash scripts/test-docker-smoke.sh exit 0 including all W4-A3 cutover assertions; scripts/verify-pre-push.sh with poetry-dev stopped exit 1 'pre-push blocked: dev container not running'; live .husky/pre-commit probe inside the container exit 0; host ~/.opencode/bin/opencode 1.18.33 moved to opencode.v1-bak, after which the host check-pin-sync reports 3 ok / 0 fail / 1 skip"]

---

## Description

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

Derived from Group 12 of `openspec/changes/opencode-v2-migration/tasks.md`
("12. Final cutover and V1 retirement (S10b)"); 12.3's heavy stages run on the
host and are not reproducible from inside a container.

- [x] 12.2 The V1 `dev` service is retired and the only workstation service is
      the promoted `dev` (image `poetry-platform-dev:2.3.2`, container/hostname
      `poetry-dev`, V2 build pins and V2 volume keys); `dev_cache`, `dev_state`
      and `pnpm_store` still exist as declared, unmounted volumes; the
      workspace is untouched; `postgres` stays shared. DONE on the host
      (developer-reported host run, 2026-12-09 - attributed, not executed by
      this lane): the old V1 `poetry-dev`, the dangling `eloquent_wiles` and the
      transitional `poetry-dev-v2` are stopped and removed; the canonical
      `poetry-dev` runs from image `poetry-platform-dev:2.3.2` on hostname
      `poetry-dev` with published ports 3000/8000/9000 under rootless Podman
      with `keep-id`, and `poetry-postgres` reports healthy; eight volumes were
      verified - `dev_v2_state`, `dev_v2_cache`, `dev_v2_config` and
      `pnpm_store_v2` mounted on `poetry-dev` with ownership normalized to
      `1000:1000`, while the V1 rollback snapshot (`dev_state`, `dev_cache`,
      `pnpm_store`) plus `pgdata` are preserved intact and UNMOUNTED.
- [x] 12.3 In-container gate set on the promoted service: `make test-config`,
      `make test-shell`, `make test-typecheck` plus the host-run
      `scripts/test-docker-smoke.sh`. In-container set re-run by this lane at
      HEAD `71958e11` (2026-12-10), exit codes verbatim:

      make test-config     -> exit 0 (52 PASS lines; "ok: OMO pins aligned at
                              3.0.7"; "validate-plugin-structure.sh: all
                              structural gates PASS")
      make test-shell      -> exit 0 (1..716, 716 ok, 0 not ok)
      make test-typecheck  -> exit 0 (no output)

      Host leg (developer-reported host run, 2026-12-09):
      `bash scripts/test-docker-smoke.sh` -> exit 0, including every W4-A3
      cutover assertion - `opencode` 2.3.2, `check-pin-sync` 4 ok / 0 fail /
      0 skip, `check-omo-version-sync` 3.0.7, the three handwritten V2 plugins
      loaded under Bun, and the three V2 volumes writable by `dev`.

      Accepted deviation (developer-directed 2026-12-10): DIA-261119-cbjr is CLOSED with 12.1/12.4/12.5 and the two host-bound 12.3 targets deferred to the host runbook; tasks.md 12.3 "all exit 0; no step is skipped" is NOT satisfied in-container and is tracked there.

      The two host-bound targets (`make test-harness`, `make test-infra`) stay
      unchecked and are carried by the runbook below: no container engine is
      reachable from inside this container.

- [x] Dual-container split retired: no `dev-v2` service, no `v2` profile, no
      `_PORT_V2` / `_V2` interpolation hooks, no 9100/8100/3100 host ports.
      Pinned by `scripts/__tests__/check-compose-config.bats` (W4-A cases).
- [x] Gates can no longer go vacuously green: `verify-pre-push.sh` blocks a host
      push while the stack is down; `check-pin-sync.sh` has one unconditional
      declared-vs-runtime OpenCode check and fails closed when the runtime is
      missing INSIDE the container while keeping the host-outside skip;
      `check-omo-version-sync.sh` fails closed when the `dev` service, the
      compose file, or (in-container) the loaded pin cache is absent. Both
      fail-closed paths were exercised on the host 2026-12-09 (developer-
      reported): `scripts/verify-pre-push.sh` with `poetry-dev` stopped exited 1
      with `pre-push blocked: dev container not running`.
- [x] `make clean` ALWAYS requires `CLEAN_CONFIRM=1` and names the postgres
      data, the V2 state/cache volumes and the V1 rollback snapshot before any
      compose call (P-01, W4-A2). Proven against the fake engine in
      `scripts/__tests__/make-clean-guard.bats` (refusal without a recorded
      compose invocation; `compose down -v` recorded under confirmation) and on
      the host 2026-12-09 (developer-reported): `make clean` without
      `CLEAN_CONFIRM=1` was REJECTED with exit 2.
- [x] Client config is volume-backed (P-03, W4-A2): `dev_v2_config` mounts
      `/home/dev/.config/opencode`, because the image ships that directory
      EMPTY and the runtime mints `service.json` on first use (evidence in the
      Phase 4A2 update). The volume is live on the host (developer-reported
      host run, 2026-12-09, ownership normalized to `1000:1000`).

## Deferred to the host merge/tag runbook (post-merge, developer-run)

Why these items no longer sit in the acceptance list: the V1 containers were
removed before the tag step, so the annotated tag becomes the MERGE-TIME
rollback anchor rather than a pre-retirement snapshot; and merge plus
post-merge verification are developer actions that were never in scope for the
orchestrator. Items carry their original wording (trailing status notes updated
to the closure state) plus the exact commands for the host run.

- [ ] 12.1 Annotated tag `opencode-v2-irreversible` exists, created immediately
      before V1 retirement, with pins, image ids, snapshot path, volume state
      and rollback window recorded in its annotation. (NOT DONE at closure:
      belongs to the tag step, run on the host after merge.)
      Commands:

      git tag -a opencode-v2-irreversible -F .scratch/opencode-v2-tag-annotation.txt
      git tag -n99 opencode-v2-irreversible

      The annotation text must carry: OpenCode 2.3.2 / OMO-Slim 3.0.7 pins, the
      `poetry-platform-dev:2.3.2` image id, the snapshot path of the V1
      rollback volumes, their current state (preserved, unmounted), and the
      rollback window after which they are retired.

- [ ] 12.3 (host-bound targets) Full gate set on the promoted service, host
      leg: `make test-harness`, `make test-infra`. (NOT RUN in-container: the
      recipe drives `compose exec` through the engine adapter, and
      `make test-harness` exits 2 here with `docker: command not found` - no
      engine binary and no socket inside this container; `make test-infra`
      never ran.)
      Commands (host, container engine required):

      make test-harness
      make test-infra

- [ ] 12.4 Migration branch merged; then the `dev_v2` worktree, the V2 image
      leftovers and - after the retention window - `dev_cache` / `dev_state` /
      `pnpm_store` and the V1 image are retired. Volume-destruction contract:
      `make clean` REFUSES to run without the confirmation variable
      (`CLEAN_CONFIRM=1`); the confirmed form runs `down -v` and destroys ALL
      project volumes, including the V1 rollback snapshot and the postgres data
      volume. Stopping containers safely is the plain `down` path (`make down`,
      or `compose down` without the volume flag) - it removes no volume.
      (NOT DONE at closure: merge is a developer action, and the V1 keys are
      removed only after it.)
      Commands:

      git checkout main && git merge --no-ff migration/DIA-261112-exon
      git worktree remove .worktrees/opencode-v2
      podman images poetry-platform-dev        # identify the V1 image id recorded in the tag annotation
      podman rmi <v1-image-id>
      podman volume rm poetry-platform_dev_state poetry-platform_dev_cache poetry-platform_pnpm_store

      The last line runs only after the retention window; it destroys the
      rollback snapshot and must never be combined with `make clean`.

- [ ] 12.5 Post-merge verification and handoff: re-run the docker smoke and the
      four gates on the merged tree; record tag, snapshot, rollback
      instructions and the V1 retirement evidence. (NOT DONE at closure.)
      Commands:

      make test-config && make test-shell && make test-typecheck
      bash scripts/test-docker-smoke.sh
      make test-harness
      make test-infra

- [ ] Live host proof (Phase 4B): switchover performed on the host - both old
      containers removed explicitly (a removed parallel service becomes an
      orphan, `compose down` does not stop it), state/session carry-over
      confirmed, `make test-infra` + docker smoke captured. (Switchover itself
      is DONE - see 12.2; the remaining part is the merged-tree
      `make test-infra` + docker smoke capture that 12.5 also carries.)
      Commands (host, container engine required):

      bash scripts/test-docker-smoke.sh
      make test-infra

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

Note (W4-C2, history preserved): that allowance is SUPERSEDED - commit
`21c7114f` (W4-B1) removed the `poetry-dev-v2` entry, so
`DEV_CONTAINER_HOSTNAMES` is `poetry-dev` only (`scripts/in-container.sh:15`),
and the two bats cases that accepted the old hostname are inverted to reject it.

**Deferred items:**

1. The practice-protected migration design document still carries one line
   claiming the V1 volumes are not a rollback path; corrected at the archive
   step (ADR 17 "Known divergence").
2. Host switchover proof (stop the old container, start the promoted `dev`,
   confirm authenticated state / session DB / global TUI config carry over).
3. Retirement of the V1 volumes and keys after merge (`make clean` guard and
   the unmounted keys go together).

Ticket stays OPEN pending live host proof.

## UPDATE (2026-12-09 Phase 4A2)

Review-disposition fix loop on W4-A. One commit
(`fix(infra): fail-closed clean guard and state-continuity accuracy (W4-A2)`);
248c0876 is not amended or rebased. This update supersedes the 4A wording for
`make clean` (it is no longer conditionally guarded) and the 4A claim that the
"global TUI config" carries over untouched (only `/home/dev/.config/opencode`
is volume-backed; `/home/dev/.local/state` is container-local).

Findings, one line each:

- P-01 CLOSED: `make clean` is unconditionally fail-closed - it requires
  `CLEAN_CONFIRM=1`, names the postgres data volume, the V2 state/cache volumes
  and the V1 rollback snapshot, and exits before compose. Proven by
  `make-clean-guard.bats` against the fake engine (no real `down -v`).
- P-02 CLOSED: `docs/docker-dev.md` now states that a removed parallel service
  becomes an ORPHAN - `compose down` does not stop it - and that the operator
  must remove both containers explicitly (`podman rm -f --ignore poetry-dev
poetry-dev-v2`; docker equivalent noted) before `make up`, so two containers
  can never mount the V2 state/cache volumes concurrently.
- P-03 CLOSED - path chosen: ADD A NAMED VOLUME (`dev_v2_config` over
  `/home/dev/.config/opencode`). Evidence: the live directory holds only
  `service.json` (mode 0600, a random 43-char password, mtime 2026-11-26 -
  days after the 2026-11-20 image build); the Dockerfile only `mkdir -p`s the
  directory and never writes it; `dev-entrypoint.sh` only chowns paths and
  writes nothing there; the installed OpenCode bundle writes
  `configFile = <XDG_CONFIG_HOME>/opencode/service.json` and mirrors the same
  password into `<XDG_STATE_HOME>/opencode/service.json`, so the credential is
  runtime-minted, not image-materialized, and a recreate would mint a new one.
  The entrypoint chowns the new volume and seeds nothing (image default is an
  empty directory; the runtime writes its own credential) - the never-clobber
  rule is recorded in the code comment. Volume copy-up claim: a fresh named
  volume inherits the image directory content on first use, observed on this
  host for `dev_v2_cache` (files inside the mounted volume carry the image
  build timestamp 2026-11-20 15:47); for `dev_v2_config` the image directory is
  empty, so the volume starts empty. NOT claimed as executed proof - no engine
  command can run from inside a container.
- P-04 CLOSED: `check-pin-sync.sh` fails closed when the runtime is
  missing/unparseable INSIDE the container and keeps the skip only for the
  host-outside case (both pinned in bats, host case via a bare-host stub);
  `check-omo-version-sync.sh` fails closed on any unparseable/mismatched cache
  in both contexts and on a missing cache root in-container, because the image
  pre-populates `~/.cache/opencode/node_modules` (Dockerfile bake) - a host
  run keeps the skip.
- P-05 REJECTED (developer ruling): the pre-push recursion guard is unchanged.
- P-06 CLOSED: 12.2 unchecked and marked pending Phase 4B; gate exit codes and
  summary lines inlined under 12.3; `files_touched`/`artifacts` populated;
  status stays OPEN.
- P-07 CLOSED: the stale-tree hint now prefers `make install` /
  `pnpm install --force` and names the live `poetry-platform_pnpm_store_v2`
  volume; the coupled bats assertion checks the V2 name and the absence of the
  V1 `rm pnpm_store` advice.
- P-08 CLOSED: `.env.example` UID recipe uses `CLEAN_CONFIRM=1 make clean`;
  `opencode-infrastructure.md` active pre-conditions name the canonical
  `poetry-dev` container (dated historical results untouched).
- P-09 CLOSED (ruling honoured): the migration design/tasks documents are NOT
  edited; ADR 17 carries one sentence stating it supersedes their draft `-v2`
  naming assumption, corrected at the archive step.
- P-10 CLOSED: TODO comments naming this ticket and the removal point sit above
  the hostname allowance and above the two bats cases that accept the old
  hostname.
- P-11 CLOSED: the pre-commit header and the pre-push bats header now describe
  the blocking behaviour instead of warn-and-pass.
- P-12 CLOSED: the superseded traceability row's evidence cell carries
  "(superseded by ADR 17 -> canonical dev)".

Host context supplied by the developer (not re-verified from inside the
container): the old V1 container has already been deleted on the host, another
stale container was removed, and `.env` now carries a single canonical
publishing port (3000) with the duplicate removed.

Still deferred: the practice-protected design line, the Phase 4B host
switchover proof (including `make test-infra` + docker smoke), and the V1
volume retirement after merge. Ticket stays OPEN.

## UPDATE (2026-12-09 Phase 4A3)

Closure pass for the six residual items. Commit chain (no amend, no rebase):
`248c0876` (W4-A, canonical dev service) -> `9fee3bb1` (W4-A2, fail-closed clean
guard and state-continuity accuracy) -> **this commit** (`test(infra): prove
cutover runtime and state in smoke`, W4-A3). Earlier-commit identification:
`248c0876` is referenced as W4-A in the 4A2 section above; `9fee3bb1` is W4-A2;
W4-A3 is the commit that carries this update, one commit after `9fee3bb1`.

- Q-1 CLOSED: `scripts/test-docker-smoke.sh` gains step 11 inside the running
  dev container - (a) `opencode --version` equals the `Dockerfile.dev`
  `OPENCODE_VERSION` ARG and both gates exit 0 (`check-pin-sync.sh`,
  `check-omo-version-sync.sh`); (b) `validate-plugin-loads.sh` exits 0 for all
  handwritten V2 plugins; (c) a probe marker is created and removed in the
  runtime directory of each persisted path (`~/.config/opencode`,
  `~/.local/share/opencode`, `~/.cache/opencode`). No session count is
  asserted and no credential/auth file is touched. The volume MOUNT ROOTS are
  deliberately not probed: their ownership is an engine copy-up artefact
  (observed 999-owned on this host) while every runtime write lands below them;
  the probe targets what the runtime must actually be able to write.
- Q-2 CLOSED: the compose rollback-volume comment and item 12.4 now state the
  destruction contract truthfully - `make clean` refuses without
  `CLEAN_CONFIRM=1`; the confirmed form runs `down -v` and destroys ALL project
  volumes including the V1 snapshot and the postgres data; plain `down`
  (`make down`) removes no volume.
- Q-3 CLOSED: the UID/GID recipe in `docs/docker-dev.md` and `.env.example` is
  now the non-destructive `make down && make build && make up`, with an
  explicit warning that `make clean` is only for a full database-and-state
  wipe.
- Q-4/Q-6 CLOSED: `artifacts`/`evidence` frontmatter populated with the W4-A,
  W4-A2 and W4-A3 commits and their gate exit codes/summary lines; the
  frontmatter is flow-style so Prettier cannot reflow it into invalid YAML
  (a W4-A2 formatting casualty fixed here).
- Q-5 CLOSED: ADR 17 decision 3 is one harmonized statement - state and cache
  volumes carry over intact, client config persists from now on through its own
  volume, the container-local state directory stays ephemeral.
- Smoke step 11 is HOST-ONLY in execution: it drives `compose exec` through the
  engine adapter, so it cannot run from inside a container. Its inner commands
  were run standalone and all pass; the compose-wrapped stage is proven only on
  the host at Phase 4B.

Status stays OPEN; the host-switchover item stays unchecked.

## UPDATE (2026-12-09 W4-B1)

The single transitional detector allowance is gone. `scripts/in-container.sh`
now reads `DEV_CONTAINER_HOSTNAMES="poetry-dev"`; its 5-line TODO block is
deleted and the header rationale (exact match, never prefix match) is
unchanged.

- Both pinning cases inverted. `scripts/__tests__/check-compose-config.bats`
  ("task 1.8: detector allowlist accepts poetry-dev, rejects poetry-dev-v2 and
  lookalikes") keeps the `some-other-host` and `poetry-dev-evil` guards plus
  the `poetry-dev` accept assertion, and now requires the retired
  `poetry-dev-v2` hostname to be REJECTED. `scripts/__tests__/check-stack-ready.bats`
  ("retired hostname poetry-dev-v2 is rejected by in-container detection")
  requires exit != 0 AND the "not running inside the dev container" diagnostic
  - the detector rejects the retired hostname before any probe runs, so the
    `STACK_NOT_READY`-probe assertion was dropped. Both stale TODO blocks
    removed.
- Sweep (deliverable scope): `grep -rn "poetry-dev-v2" scripts/ .husky/
Makefile docker-compose.yml Dockerfile.dev dev-entrypoint.sh` leaves only
  the two inverted cases (assertion text + planted mock) - no live pin. One
  extra live pin surfaced and was fixed in the same commit:
  `scripts/check-stack-ready.sh` diagnostic prose still offered "plus the
  transitional poetry-dev-v2 until the host switchover"; it now names only
  `poetry-dev`. Historical hits under `docs/` and `openspec/` are
  stale-by-design and untouched.
- Gate: `make test-shell` exit 0 - `1..715`, ok=715, not_ok=0 (the two
  inverted cases report `ok 93` and `ok 213`). `bash -n scripts/in-container.sh`
  exit 0.

Status stays OPEN.

## UPDATE 2026-12-10 W4-C2 (closure)

Bookkeeping + documentation lane (doc-only edit: this ticket file). No
production code, config, script or test was changed.

**Blocker cleared:** `blocked_by` names `DIA-261119-qdek`, whose `status` is
`CLOSED` (verified in its frontmatter). The `blocked_by` line is left untouched
as history; nothing blocks this ticket now.

**Acceptance list re-scoped (honest scope, not a blanket tick).** 12.2 and 12.3
are ticked against the evidence below. 12.1, 12.4, 12.5 and the live-host-proof
box moved with their original wording to "Deferred to the host merge/tag
runbook (post-merge, developer-run)" - the V1 containers were removed before the
tag step, so the annotated tag is now the merge-time rollback anchor rather than
a pre-retirement snapshot, and merge plus post-merge verification are developer
actions outside the orchestrator's scope. Every remaining box in the acceptance
list is `[x]`.

**Host evidence (developer-reported host run, 2026-12-09 - attributed, NOT run
by this lane):**

- Container state: the old V1 `poetry-dev`, the dangling `eloquent_wiles` and
  the transitional `poetry-dev-v2` are stopped and REMOVED. The canonical
  `poetry-dev` is running from image `poetry-platform-dev:2.3.2`, hostname
  `poetry-dev`, published ports 3000/8000/9000, rootless Podman with `keep-id`;
  `poetry-postgres` reports healthy.
- Volumes (eight verified on the host): `dev_v2_state`, `dev_v2_cache`,
  `dev_v2_config`, `pnpm_store_v2` mounted on `poetry-dev` with ownership
  normalized to `1000:1000`; the V1 rollback snapshot `dev_state`, `dev_cache`,
  `pnpm_store` plus `pgdata` preserved intact and UNMOUNTED.
- `make clean` without `CLEAN_CONFIRM=1` was REJECTED on the host (exit 2).
- `bash scripts/test-docker-smoke.sh` passed on the host (exit 0), including
  every W4-A3 cutover assertion: `opencode` 2.3.2, `check-pin-sync` 4 ok /
  0 fail / 0 skip, `check-omo-version-sync` 3.0.7, the three handwritten V2
  plugins loaded under Bun, and the three V2 volumes writable by `dev`.
- `scripts/verify-pre-push.sh` with `poetry-dev` stopped failed closed (exit 1,
  `pre-push blocked: dev container not running`).
- Live `.husky/pre-commit` probe (`git commit --allow-empty`) inside the
  canonical container passed (exit 0).
- The old host-level `~/.opencode/bin/opencode` 1.18.33 was moved aside to
  `opencode.v1-bak`, after which the host `check-pin-sync.sh` reports 3 ok /
  0 fail / 1 skip.

**Gate results captured by this lane** (inside `poetry-dev`, hostname
`poetry-dev`, HEAD `71958e11`, tree clean):

```
make test-config     -> exit 0   52 PASS lines; "ok: OMO pins aligned at 3.0.7";
                                 "validate-plugin-structure.sh: all structural
                                 gates PASS"
make test-shell      -> exit 0   1..716, 716 ok, 0 not ok
make test-typecheck  -> exit 0   no output (tsc --noEmit clean)
make test-harness    -> exit 2   NOT an assertion failure
```

`make test-harness` failure classified precisely: the recipe runs
`bash scripts/container-engine.sh compose exec -T --user dev dev bash -lc ...`
and the engine adapter dies before any test executes -

```
scripts/container-engine.sh: line 91: docker: command not found
make: *** [Makefile:372: test-harness] Error 127
```

Neither `docker` nor `podman` is on PATH in this container and
`/var/run/docker.sock` does not exist, so this is missing container
engine/socket, not a failing assertion. The bun plugin suite it drives passed on
the host inside the smoke run (see "three handwritten V2 plugins loaded under
Bun", exit 0).

**Untested surface, deferred to the host runbook** (no engine reachable from
inside this container, so nothing here is claimed as verified):

- `make test-harness` - host command: `make test-harness` (needs the running
  `poetry-dev` container and an engine adapter).
- `make test-infra` - host command: `make test-infra` (brings the stack up,
  runs test-shell + test-harness + the docker smoke + the api-server pytest
  suite).
- The merge-time items 12.1 / 12.4 / 12.5 / live-host-proof are in the deferral
  section above with their exact commands.

**Volume retention:** the V1 rollback volumes (`dev_state`, `dev_cache`,
`pnpm_store`) and `pgdata` are UNTOUCHED until the merge; this lane ran no
engine command, never `make clean`, and never stopped or started a container.

Status set to `CLOSED`.
