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
files_touched: ["docker-compose.yml", "Dockerfile.dev", "dev-entrypoint.sh", "Makefile", ".env.example", ".sdd/dev-infra/architecture.md", "docs/docker-dev.md", "docs/dev-infra-audit/inventory.md", "docs/dev-infra-audit/opencode-infrastructure.md", "scripts/check-pin-sync.sh", "scripts/check-omo-version-sync.sh", "scripts/verify-pre-push.sh", "scripts/verify-pre-commit.sh", "scripts/in-container.sh", "scripts/check-stack-ready.sh", "scripts/check-compose-config.sh", "scripts/author-studio-probe-guard.sh", "scripts/test-docker-smoke.sh", "scripts/__tests__/test-helper.bash", "scripts/__tests__/check-pin-sync.bats", "scripts/__tests__/check-omo-version-sync.bats", "scripts/__tests__/check-compose-config.bats", "scripts/__tests__/check-stack-ready.bats", "scripts/__tests__/verify-pre-push.bats", "scripts/__tests__/author-studio-probe-guard.bats", "scripts/__tests__/make-clean-guard.bats"]
artifacts: ["commit 248c0876 feat(infra): canonical dev service and fail-closed hooks (W4-A)", "commit 9fee3bb1 fix(infra): fail-closed clean guard and state-continuity accuracy (W4-A2)", "W4-A3 closure commit: test(infra): prove cutover runtime and state in smoke (one after 9fee3bb1)", "scripts/__tests__/make-clean-guard.bats (3 cases, fake engine only)", "scripts/test-docker-smoke.sh step 11 (cutover runtime + pin gates + plugin-load validator + persisted-path writability)"]
evidence: ["W4-A 248c0876 - make test-config exit 0 (ok: OMO pins aligned at 3.0.7; validate-plugin-structure.sh: all structural gates PASS); make test-shell 1..710 exit 0 (710 ok, 0 not ok); bun test 255 pass / 0 fail / 470 expect(); tsc exit 0; tickets rollup --check exit 0", "W4-A2 9fee3bb1 - make test-config exit 0 (ok: OMO pins aligned at 3.0.7; all structural gates PASS); make test-shell 1..715 exit 0 (715 ok, 0 not ok); bun test 255 pass / 0 fail / 470 expect(); tsc exit 0; tickets rollup --check exit 0", "W4-A3 closure (one commit after 9fee3bb1) - tickets rollup --check exit 0 (rollup: counts already match - README unchanged); make test-config exit 0 (ok: OMO pins aligned at 3.0.7; all structural gates PASS); make test-shell 1..715 exit 0 (715 ok, 0 not ok); bun test 255 pass / 0 fail / 470 expect(); tsc exit 0", "SMOKE STEP 11 NOT EXECUTED IN-CONTAINER: stage 11 runs inside the running dev container via the host engine (compose exec). Only its inner commands were run standalone: opencode 2.3.2 == Dockerfile ARG; check-pin-sync exit 0; check-omo-version-sync exit 0; validate-plugin-loads exit 0 (3 plugins); the three persisted runtime dirs writable by dev."]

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
- [ ] 12.2 The V1 `dev` service is retired and the only workstation service is
      the promoted `dev` (image `poetry-platform-dev:2.3.2`, container/hostname
      `poetry-dev`, V2 build pins and V2 volume keys); `dev_cache`, `dev_state`
      and `pnpm_store` still exist as declared, unmounted volumes; the
      workspace is untouched; `postgres` stays shared. PENDING the Phase 4B
      host switchover proof: the compose tree is prepared and gate-proven, but
      "retired" is only true of the files until the old containers are removed
      on the host.
- [ ] 12.3 Full gate set on the promoted service: `make test-config`,
      `make test-shell`, `make test-harness`, `make test-typecheck`,
      `make test-infra`, `scripts/test-docker-smoke.sh`. (PARTIAL - captured
      verbatim, in-container subset:)
      `    make test-config   -> exit 0
  ok: OMO pins aligned at 3.0.7 (service dev at /workspace)
  ok: active OMO pins aligned at 3.0.7
  validate-plugin-structure.sh: all structural gates PASS
make test-shell    -> exit 0
  1..715 (715 ok, 0 not ok)
bun test (.opencode/plugins) -> exit 0
  255 pass / 0 fail / 470 expect() calls / Ran 255 tests across 18 files
npx --no-install tsc --noEmit -p tsconfig.json -> exit 0 (no output)
scripts/tickets rollup --check -> exit 0
  rollup: counts already match - README unchanged`
      Still missing: `make test-infra` and `scripts/test-docker-smoke.sh`, which
      need the live host stack (Phase 4B).
- [ ] 12.4 Migration branch merged; then the `dev_v2` worktree, the V2 image
      leftovers and - after the retention window - `dev_cache` / `dev_state` /
      `pnpm_store` and the V1 image are retired. Volume-destruction contract:
      `make clean` REFUSES to run without the confirmation variable
      (`CLEAN_CONFIRM=1`); the confirmed form runs `down -v` and destroys ALL
      project volumes, including the V1 rollback snapshot and the postgres data
      volume. Stopping containers safely is the plain `down` path (`make down`,
      or `compose down` without the volume flag) - it removes no volume.
      (NOT DONE: merge is a developer action, and the V1 keys are removed only
      after it.)
- [ ] 12.5 Post-merge verification and handoff: re-run the docker smoke and the
      four gates on the merged tree; record tag, snapshot, rollback
      instructions and the V1 retirement evidence. (NOT DONE.)
- [x] Dual-container split retired: no `dev-v2` service, no `v2` profile, no
      `_PORT_V2` / `_V2` interpolation hooks, no 9100/8100/3100 host ports.
      Pinned by `scripts/__tests__/check-compose-config.bats` (W4-A cases).
- [x] Gates can no longer go vacuously green: `verify-pre-push.sh` blocks a host
      push while the stack is down; `check-pin-sync.sh` has one unconditional
      declared-vs-runtime OpenCode check and fails closed when the runtime is
      missing INSIDE the container while keeping the host-outside skip;
      `check-omo-version-sync.sh` fails closed when the `dev` service, the
      compose file, or (in-container) the loaded pin cache is absent.
- [x] `make clean` ALWAYS requires `CLEAN_CONFIRM=1` and names the postgres
      data, the V2 state/cache volumes and the V1 rollback snapshot before any
      compose call (P-01, W4-A2). Proven against the fake engine in
      `scripts/__tests__/make-clean-guard.bats` (refusal without a recorded
      compose invocation; `compose down -v` recorded under confirmation).
- [x] Client config is volume-backed (P-03, W4-A2): `dev_v2_config` mounts
      `/home/dev/.config/opencode`, because the image ships that directory
      EMPTY and the runtime mints `service.json` on first use (evidence in the
      Phase 4A2 update).
- [ ] Live host proof (Phase 4B): switchover performed on the host - both old
      containers removed explicitly (a removed parallel service becomes an
      orphan, `compose down` does not stop it), state/session carry-over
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
