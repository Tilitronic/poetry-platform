#!/usr/bin/env bash
# Autofix gate for the husky pre-commit hook. Runs lint-staged, which applies
# eslint --fix / prettier --write / ruff --fix+format / bash -n to staged files.
#
# Execution context:
#   - inside the dev container -> run npx lint-staged directly in the
#     committing worktree's top level (DIA-261119-85dy)
#   - on the host              -> prove readiness through the engine adapter,
#     then delegate via the selected native compose command
#
# Unlike pre-push, this hook never degrades to a pass on a broken context
# (D1): pre-push blocks the push when the stack is down, and this autofix gate
# fails closed for the same reason - a commit-time formatter that silently
# skipped would let unformatted code into the staging area. The developer can
# start the stack (`make up`) or bypass explicitly with `git commit --no-verify`.
#
# DIA-094 strict gate (DIA-260912-y2uo): the host path requires ALL THREE
# adapter stages — selected-engine reachability, selected-stack dev running
# status, AND non-mutating `compose exec -T dev true`. Status alone never
# passes; each failure is distinct and never falls back to the other engine.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/harness-config.sh"
# Overridable so bats unit tests can point it at an isolated temp tree instead
# of the real container mount.
# DIA-261119-85dy: default is the committing repository's top level, resolved
# from the hook's own cwd (git hands a linked-worktree commit GIT_INDEX_FILE
# pointing at that worktree's index; lint-staged unsets GIT_DIR but not
# GIT_INDEX_FILE, so running from the hardcoded main checkout evaluates the
# index against the wrong tree and aborts every such commit). POETRY_WORKSPACE
# stays a test seam; the /workspace echo is the last-resort fallback when no
# git toplevel resolves (same primitive as the home-qualt source below).
WORKSPACE="${POETRY_WORKSPACE:-$(git rev-parse --show-toplevel 2>/dev/null || echo "$HARNESS_CONTAINER_WORKDIR")}"
# Directory scanned by the /home/qualt guard; overridable so bats unit tests
# can point it at an isolated fixture tree instead of the real repo commands
# dir (mirror of the WORKSPACE/POETRY_WORKSPACE seam above).
COMMANDS_DIR="${POETRY_COMMANDS_DIR:-$ROOT/.opencode/commands}"

# Source shared in-container detection (S6, DIA-260922-cp0m).
source "$ROOT/scripts/in-container.sh"

# Host-side engine contract (DIA-260912-y2uo). Resolves COMPOSE_ENGINE
# (authoritative) or autodetects and exposes the selected native compose
# invocation. All host engine calls below go through it; there is no direct
# docker/podman invocation and no cross-engine fallback.
ENGINE_ADAPTER="$ROOT/scripts/container-engine.sh"

# container_workspace: CONTAINER path of the committing worktree, for the HOST
# branch's delegated cd (campaign DIA-261119-vioa, review finding P1). That cd
# runs INSIDE the dev container via compose exec, which mounts the repo at
# /workspace, so the host toplevel in WORKSPACE does not exist there (e.g.
# /home/me/poetry/.worktrees/foo). Mapping rule: toplevel == dirname of the
# absolute git-common-dir (main checkout) -> /workspace; otherwise a linked
# worktree -> /workspace/.worktrees/<basename of toplevel>.
container_workspace() {
  local top main_root
  top="$(git rev-parse --show-toplevel)"
  main_root="$(cd "$(dirname "$(git rev-parse --git-common-dir)")" && pwd)"
  if [ "$top" = "$main_root" ]; then
    printf '%s\n' "$HARNESS_CONTAINER_WORKDIR"
  else
    printf '%s\n' "$HARNESS_CONTAINER_WORKDIR/.worktrees/$(basename "$top")"
  fi
}

# run_workspace <command string>: executes <command> from the workspace root in
# the right context — directly inside the container, or delegated on the host
# through the selected native compose command.
run_workspace() {
  local cmd="$1"
  echo "==> $cmd"
  if is_in_dev_container; then
    (cd "$WORKSPACE" && bash -lc "$cmd")
  else
    # DIA-261119-vioa P1: cd the CONTAINER path of the committing worktree,
    # never the host path (the container cannot see host-only paths).
    # POETRY_WORKSPACE (test seam) still wins over the computed value.
    local ws
    ws="${POETRY_WORKSPACE:-$(container_workspace)}"
    bash "$ENGINE_ADAPTER" compose -f "$ROOT/docker-compose.yml" exec -T dev bash -lc "cd \"${ws}\" && ${cmd}"
  fi
}

# /home/qualt regression guard (F-6, DIA-179): the body lives in
# scripts/guards/home-qualt.sh so both hooks share one canonical definition
# (canonical grep tests: scripts/__tests__/guards-home-qualt.bats). Sourced on
# the host BEFORE container detection/delegation so the husky hooks reject
# dirty files even when the dev container is down.
source "$(git rev-parse --show-toplevel)/scripts/guards/home-qualt.sh"

# Fire the guard before any container logic: husky invokes this hook on the
# host, so the regression is blocked at commit time on the host.
guard_no_home_qualt

# Staged-secret / staged-dotenv guard (DIA-261126-igip): also fired before
# container detection, so a staged .env or live key is refused even when the dev
# container is down. Owned by its own script; it resolves the repo from the CWD.
bash "$ROOT/scripts/scan-staged-secrets.sh"

if is_in_dev_container; then
  echo "== ${HARNESS_PROJECT_NAME} pre-commit: running inside dev container =="
else
  # Strict 3-stage DIA-094 gate via the engine adapter. On failure the gate's
  # own diagnostic is printed first (it names the selected engine and the
  # failed stage); the hook adds only the remediation pointer.
  gate_out="$(bash "$ENGINE_ADAPTER" gate 2>&1)" && gate_rc=0 || gate_rc=$?
  if [ "$gate_rc" -ne 0 ]; then
    echo "$gate_out" >&2
    case "$gate_out" in
      *engine-reachability*)
        echo "!! dev container not running — start with 'make up', then commit again." >&2
        ;;
    esac
    exit 1
  fi
  echo "$gate_out"
  echo "== ${HARNESS_PROJECT_NAME} pre-commit: delegating to dev container =="
fi

# --allow-empty: a commit with no staged files must not fail the hook (E1).
run_workspace "npx lint-staged --allow-empty"

echo "== ${HARNESS_PROJECT_NAME} pre-commit: autofix passed =="
