#!/usr/bin/env bash
# Verification gate for the husky pre-push hook. Runs the full suite:
#   prettier --check, eslint, typecheck, JS tests (vitest), python pytest.
#
# Execution context:
#   - inside the dev container -> run pnpm directly in /workspace, no engine probe
#   - on the host              -> delegate each step via the selected native
#     compose command (scripts/container-engine.sh)
#
# A push is ALWAYS verified (DIA-261119-cbjr): on the host with the dev stack
# down the hook now BLOCKS with guidance to start it, instead of exiting 0 with
# a skip line that silently passed the push from both contexts. Each failing step aborts the script with a non-zero exit code, which
# makes the hook block the push.
set -euo pipefail

# Recursion guard (ana015): if this script is already running in the process
# tree (e.g., verify-pre-push.sh -> make test-shell -> bats -> nested
# verify-pre-push.sh), skip the gates to prevent unbounded recursion. The flag
# propagates through process spawns (bash -> make -> bats -> test -> nested
# script). Test-side: verify-pre-push.bats setup() unsets this flag so every
# test exercises the public entry behavior with a clean environment (hook
# context inherits the flag).
if [ -n "${VERIFY_PRE_PUSH_RUNNING:-}" ]; then
  echo "!! verify-pre-push.sh: already running (recursion guard; skipping)"
  exit 0
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Overridable so bats unit tests can point it at an isolated temp tree instead
# of the real container mount.
WORKSPACE="${POETRY_WORKSPACE:-/workspace}"

# Host-side engine contract (DIA-260912-y2uo): host engine calls route through
# the selected native compose command. No direct docker/podman invocation.
ENGINE_ADAPTER="$ROOT/scripts/container-engine.sh"

# Source shared in-container detection (S6, DIA-260922-cp0m).
source "$ROOT/scripts/in-container.sh"

container_running() {
  bash "$ENGINE_ADAPTER" dev-running
}

# run_workspace <command string>: executes <command> from the workspace root in
# the right context — directly inside the container, or delegated on the host.
run_workspace() {
  local cmd="$1"
  echo "==> $cmd"
  if is_in_dev_container; then
    (cd "$WORKSPACE" && bash -lc "$cmd")
  else
    # < /dev/null: the pre-push hook is invoked by git with the pushed ref spec
    # on stdin; forwarding that into the container would leak it into any
    # delegated command that reads stdin (e.g. the dev-entrypoint no-command
    # bats test executes `bash dev-entrypoint.sh`, which then tries to run the
    # ref spec line as a command -> "No such file or directory" -> exit 127 ->
    # spurious test failure under the hook). Closing stdin keeps every
    # delegated gate hermetic; the in-container branch above needs no redirect
    # (stdin is a terminal there).
    # DESIGN: run_workspace never forwards stdin; pipe data via files or args.
    bash "$ENGINE_ADAPTER" compose -f "$ROOT/docker-compose.yml" exec -T --user dev dev bash -lc "cd \"${WORKSPACE}\" && ${cmd}" < /dev/null
  fi
}



# Host-side compose-config validation (PHASE 5, T12.3): client-side compose
# validation runs above the container-down block. It needs no daemon (only the
# engine CLI), so it can still report a broken compose file before the stack
# readiness check steers the developer to `make up`. A missing CLI blocks the
# push with actionable guidance.
if ! is_in_dev_container; then
  bash "$ROOT/scripts/check-compose-config.sh" || exit 1
fi

if is_in_dev_container; then
  # In-container: the steps below run locally through run_workspace. No engine
  # probe is attempted here - the engine may be absent from the image and the
  # verification still has to happen.
  echo "== poetry-platform pre-push: running inside dev container =="
else
  if ! container_running; then
    echo "!! pre-push blocked: dev container not running - start the stack with 'make up', then push again" >&2
    exit 1
  fi
  echo "== poetry-platform pre-push: delegating to dev container =="
fi

# Fast checks first: format, js, js-tests, python; the slow shell suite is last.
# The host-local bun behavioral gate (DIA-260827-36ht) left with the V1
# needs-input tier (DIA-261119-ud0v): its only suite no longer exists, so
# keeping the invocation would hard-fail EVERY push under `set -e`.
export VERIFY_PRE_PUSH_RUNNING=1
run_workspace "pnpm verify:format"
run_workspace "pnpm verify:js"
run_workspace "pnpm verify:js-tests"
run_workspace "pnpm verify:python"
# PHASE 5 / ADR 11: test-shell is host-runnable bats (Docker mocked) and the
# compose-overrides suite needs the REAL docker CLI, which the dev image no
# longer carries after PHASE 5. Run it directly on the host (or directly
# if already in-container) instead of delegating through the container engine.
echo "==> make test-shell (host-local, PHASE 5 / ADR 11)"
(cd "$ROOT" && make test-shell)

echo "== poetry-platform pre-push: verification passed =="
