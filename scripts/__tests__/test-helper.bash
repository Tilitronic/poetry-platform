#!/usr/bin/env bash
# Shared helpers for bats unit tests under scripts/__tests__.
#
# Why these tests exist: dev-infra artifacts (scripts/dev-stack.sh,
# dev-entrypoint.sh) used to have zero test coverage. These are UNIT tests —
# Docker is never started, `docker` is replaced by a recording fake on PATH.
#
# Isolation strategy:
#   - dev-stack.sh is copied into $BATS_TEST_TMPDIR (with .env.example) and
#     invoked from there, so the real repo .env is never touched.
#   - dev-entrypoint.sh lives at the repo root and hardcodes /run/secrets and
#     /tmp/.X11-unix/X99. Without root we cannot create /run/secrets, so the
#     script runs inside `unshare -r -m` with tmpfs mounted over /run and /tmp
#     — the namespace's fresh /run/secrets and Xvfb lock are fully controllable.
#     Tests skip with a clear message when unprivileged user namespaces are
#     blocked (hardened hosts).

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPTS_DIR="$REPO_ROOT/scripts"

# copy_harness_config <tree>: stage the manifest reader + bash helper in an
# isolated fixture tree so copied scripts resolve their harness settings
# (absent manifest falls back to the reader's built-in repo defaults).
copy_harness_config() {
  local tree="$1"
  mkdir -p "$tree/scripts/lib"
  cp "$REPO_ROOT/scripts/harness-config.mjs" "$tree/scripts/harness-config.mjs"
  cp "$REPO_ROOT/scripts/lib/harness-config.sh" "$tree/scripts/lib/harness-config.sh"
}

# ---------------------------------------------------------------------------
# Minimal assertion helpers (kept local; no bats-assert dependency)
# ---------------------------------------------------------------------------

assert_status() {
  [ "$status" -eq "$1" ] || {
    echo "assert_status: expected $1, got $status" >&2
    echo "--- output ---" >&2
    echo "$output" >&2
    return 1
  }
}

assert_output_contains() {
  [[ "$output" == *"$1"* ]] || {
    echo "assert_output_contains: missing substring: $1" >&2
    echo "--- output ---" >&2
    echo "$output" >&2
    return 1
  }
}

assert_output_not_contains() {
  [[ "$output" != *"$1"* ]] || {
    echo "assert_output_not_contains: unexpected substring: $1" >&2
    echo "--- output ---" >&2
    echo "$output" >&2
    return 1
  }
}

assert_file_exists() {
  [ -e "$1" ] || { echo "assert_file_exists: missing file: $1" >&2; return 1; }
}

assert_file_not_exists() {
  [ ! -e "$1" ] || { echo "assert_file_not_exists: unexpected file: $1" >&2; return 1; }
}

assert_file_contains() {
  grep -qF -- "$2" "$1" || {
    echo "assert_file_contains: $1 missing substring: $2" >&2
    return 1
  }
}

# ---------------------------------------------------------------------------
# Fake docker CLI (dev-stack.sh tests)
# ---------------------------------------------------------------------------

# mock_docker: installs fake `docker` AND fake `podman` on PATH; every
# invocation is recorded to $FAKE_DOCKER_LOG and answered from env:
#   FAKE_DOCKER_DAEMON_UP       yes|no   (<engine> info exit code)
#   FAKE_DOCKER_TURBO_INSTALLED yes|no   (node_modules/.bin/turbo exists?)
#   FAKE_DOCKER_SERVICES        string  (compose ps output)
#   FAKE_DOCKER_FAIL_STEP       string  (substring whose `compose exec`
#                                        invocation exits 1)
# The docker fake logs its bare args ("compose ..."); the podman fake prefixes
# "podman " ("podman compose ...") so command-recording tests can prove which
# native engine a caller invoked (DIA-260912-y2uo: no cross-engine fallback).
# Both fakes share the canned answers above.
mock_docker() {
  FAKE_DOCKER_LOG="${FAKE_DOCKER_LOG:-$BATS_TEST_TMPDIR/docker.log}"
  export FAKE_DOCKER_LOG
  local bindir="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$bindir"
  cat > "$bindir/docker" <<'FAKEDOCKER'
#!/usr/bin/env bash
# Fake docker CLI for unit tests. Records every call; canned answers only.
printf '%s\n' "$*" >> "${FAKE_DOCKER_LOG:?FAKE_DOCKER_LOG not set}"

case "${1:-}" in
  info)
    [ "${FAKE_DOCKER_DAEMON_UP:-yes}" = "yes" ] && exit 0 || exit 1
    ;;
  compose)
    shift
    # consume global compose flags (-f <file>)
    if [ "${1:-}" = "-f" ]; then shift 2; fi
    case "${1:-}" in
      exec)
        shift
        # consume flags (-T/-it/--/--user <user>) until the container name
        while [ $# -gt 0 ]; do
          case "$1" in
            --user) shift 2 ;;
            -T|-it|--|--) shift ;;
            *) break ;;
          esac
        done
        shift # container name
        if [ -n "${FAKE_DOCKER_FAIL_STEP:-}" ] && [[ "$*" == *"$FAKE_DOCKER_FAIL_STEP"* ]]; then
          exit 1
        fi
        case "$*" in
          "test -x node_modules/.bin/turbo")
            [ "${FAKE_DOCKER_TURBO_INSTALLED:-yes}" = "yes" ] && exit 0 || exit 1
            ;;
        esac
        exit 0
        ;;
      ps)
        printf '%s\n' "${FAKE_DOCKER_SERVICES:-}"
        exit 0
        ;;
    esac
    exit 0
    ;;
esac
exit 0
FAKEDOCKER
  cat > "$bindir/podman" <<'FAKEPODMAN'
#!/usr/bin/env bash
# Fake podman CLI for unit tests. Same canned answers as the docker fake;
# logs with a "podman " prefix so the selected engine is provable.
printf '%s\n' "podman $*" >> "${FAKE_DOCKER_LOG:?FAKE_DOCKER_LOG not set}"

case "${1:-}" in
  info)
    [ "${FAKE_DOCKER_DAEMON_UP:-yes}" = "yes" ] && exit 0 || exit 1
    ;;
  compose)
    shift
    # consume global compose flags (-f <file>)
    if [ "${1:-}" = "-f" ]; then shift 2; fi
    case "${1:-}" in
      exec)
        shift
        # consume flags (-T/-it/--/--user <user>) until the container name
        while [ $# -gt 0 ]; do
          case "$1" in
            --user) shift 2 ;;
            -T|-it|--|--) shift ;;
            *) break ;;
          esac
        done
        shift # container name
        if [ -n "${FAKE_DOCKER_FAIL_STEP:-}" ] && [[ "$*" == *"$FAKE_DOCKER_FAIL_STEP"* ]]; then
          exit 1
        fi
        case "$*" in
          "test -x node_modules/.bin/turbo")
            [ "${FAKE_DOCKER_TURBO_INSTALLED:-yes}" = "yes" ] && exit 0 || exit 1
            ;;
        esac
        exit 0
        ;;
      ps)
        printf '%s\n' "${FAKE_DOCKER_SERVICES:-}"
        exit 0
        ;;
    esac
    exit 0
    ;;
esac
exit 0
FAKEPODMAN
  chmod +x "$bindir/docker" "$bindir/podman"
  PATH="$bindir:$PATH"
  export PATH
}

# mock_docker_down: plants a fake `docker` on PATH whose every probe FAILS
# (exit 1, no output) — the "dev container DOWN" path, so host fallbacks run.
# Per design.md Decision 7 any probe failure means "dev container
# unavailable". Prepends the shim dir to PATH and echoes it; callers that
# build an explicit hermetic PATH (env PATH=...) can use the echoed dir and
# ignore the prepend. Consolidated from check-host-lsp.bats + eval-lite.bats
# (DIA-125).
mock_docker_down() {
  local bindir="$BATS_TEST_TMPDIR/fakebin"
  mkdir -p "$bindir"
  cat > "$bindir/docker" <<'FAKEDOCKER'
#!/usr/bin/env bash
# Fake docker: container DOWN -> every probe fails.
exit 1
FAKEDOCKER
  chmod +x "$bindir/docker"
  PATH="$bindir:$PATH"
  export PATH
  echo "$bindir"
}

# setup_hermetic_host_context: fake hostname on PATH + isolated
# POETRY_COMMANDS_DIR, so tests exercise the HOST + container-running
# delegation path regardless of where the suite runs (DIA-071, 2026-08-12).
# When the suite runs INSIDE poetry-dev the real hostname IS poetry-dev, so
# is_in_dev_container would flip to the direct-execution path and recurse
# into the real gate chain (unbounded hang). A fake hostname keeps every
# non-direct test in the delegation path; the dedicated "runs steps
# directly" tests shadow it with their own poetry-dev fake. The isolated
# POETRY_COMMANDS_DIR (mirror of the POETRY_WORKSPACE override) keeps the
# /home/qualt guard hermetic regardless of the real repo's
# .opencode/commands state.
setup_hermetic_host_context() {
  local hostbindir="$BATS_TEST_TMPDIR/hostbin"
  mkdir -p "$hostbindir"
  printf '#!/usr/bin/env bash\necho "host-machine"\n' > "$hostbindir/hostname"
  chmod +x "$hostbindir/hostname"
  export PATH="$hostbindir:$PATH"
  export POETRY_COMMANDS_DIR="$BATS_TEST_TMPDIR/commands"
  mkdir -p "$POETRY_COMMANDS_DIR"
}

# setup_dev_stack_tree: copies scripts/dev-stack.sh + its engine-adapter
# dependencies (container-engine.sh + compose-env.sh) + .env.example into an isolated
# temp tree so the script never touches the real repo .env. Echoes the tree
# root.
setup_dev_stack_tree() {
  local tree="$BATS_TEST_TMPDIR/stack"
  mkdir -p "$tree/scripts"
  cp "$SCRIPTS_DIR/dev-stack.sh" "$tree/scripts/dev-stack.sh"
  cp "$SCRIPTS_DIR/container-engine.sh" "$tree/scripts/container-engine.sh"
  cp "$SCRIPTS_DIR/compose-env.sh" "$tree/scripts/compose-env.sh"
  cp "$REPO_ROOT/.env.example" "$tree/.env.example"
  echo "$tree"
}

# ---------------------------------------------------------------------------
# check-tools.sh / check-pin-sync.sh fixtures (FAKE-mock seam)
# ---------------------------------------------------------------------------

# install_check_tools_fakes <dir>: plants fake mise/node/pnpm/opencode/bun in
# <dir> and prepends it to PATH. Behavior is driven by env (set per test):
#   FAKE_MISE_WHICH_FAIL=1          mise which exits 1 (shim not active)
#   FAKE_MISE_CURRENT_MISMATCH=1    mise current reports a wrong version
#   FAKE_NODE_MISMATCH=1            node --version reports a wrong version
#   FAKE_PNPM_MISMATCH=1            pnpm --version reports a wrong version
install_check_tools_fakes() {
  local dir="$1"
  mkdir -p "$dir"
  cat > "$dir/mise" <<'FAKEMISE'
#!/usr/bin/env bash
case "${1:-}" in
  trust) exit 0 ;;
  install) exit 0 ;;
  which)
    [ "${FAKE_MISE_WHICH_FAIL:-}" = "1" ] && exit 1
    printf '%s\n' "/fake/installs/${2}/current/bin/${2}"
    exit 0
    ;;
  current)
    if [ "${FAKE_MISE_CURRENT_MISMATCH:-}" = "1" ]; then
      printf '%s\n' "99.0.0"
      exit 0
    fi
    case "${2:-}" in
      node) printf '%s\n' "24.18.0" ;;
      pnpm) printf '%s\n' "10.33.0" ;;
      opencode) printf '%s\n' "1.18.32" ;;
      bun) printf '%s\n' "1.4.5" ;;
      *) exit 1 ;;
    esac
    ;;
  *) exit 1 ;;
esac
FAKEMISE
  cat > "$dir/node" <<'FAKENODE'
#!/usr/bin/env bash
[ "${FAKE_NODE_MISMATCH:-}" = "1" ] && { printf '%s\n' "v99.0.0"; exit 0; }
printf '%s\n' "v24.18.0"
FAKENODE
  cat > "$dir/pnpm" <<'FAKEPNPM'
#!/usr/bin/env bash
[ "${FAKE_PNPM_MISMATCH:-}" = "1" ] && { printf '%s\n' "99.0.0"; exit 0; }
printf '%s\n' "10.33.0"
FAKEPNPM
  cat > "$dir/opencode" <<'FAKEOPENCODE'
#!/usr/bin/env bash
printf '%s\n' "1.18.32"
FAKEOPENCODE
  cat > "$dir/bun" <<'FAKEBUN'
#!/usr/bin/env bash
printf '%s\n' "1.4.5"
FAKEBUN
  chmod +x "$dir/mise" "$dir/node" "$dir/pnpm" "$dir/opencode" "$dir/bun"
  PATH="$dir:$PATH"
  export PATH
}

# setup_check_tools_tree <with_mise_toml 0|1>: copies check-tools.sh into an
# isolated tree and (optionally) seeds it with a .mise.toml copy. Echoes root.
setup_check_tools_tree() {
  local tree="$BATS_TEST_TMPDIR/tree"
  mkdir -p "$tree/scripts"
  cp "$REPO_ROOT/scripts/check-tools.sh" "$tree/scripts/check-tools.sh"
  if [ "${1:-1}" = "1" ]; then
    cp "$REPO_ROOT/.mise.toml" "$tree/.mise.toml"
  fi
  echo "$tree"
}

# setup_pin_sync_tree <with_mise_toml 0|1> <with_dockerfile_dev 0|1>
#   <mise_node_pin> <mise_pnpm_pin>
#   <docker_dev_node_pin> <docker_dev_pnpm_pin> [variant]
#   [<mise_opencode_pin> <mise_bun_pin>
#    <docker_dev_opencode_pin> <docker_dev_bun_pin>]
# Copies check-pin-sync.sh into an isolated tree and plants controlled
# .mise.toml / Dockerfile.dev fixtures. The optional variant selects fixture
# formatting (applies per source):
#   default       -- node = "<pin>", pnpm = "<pin>", ARG NODE_VERSION=<pin>
#   quotes        -- mixed single/double/unquoted spellings
#   crlf          -- CRLF line endings in all fixture files
#   whitespace    -- extra spaces around '=' and inside values
#   dup-mise      -- duplicate node key under [tools] (INFRA fixture)
#   dup-docker    -- duplicate ARG NODE_VERSION in Dockerfile.dev (INFRA fixture)
# Positions $8-$11 are the opencode/bun pins for 4-pin fixtures (PHASE 2).
# When absent, the defaults match the Dockerfile.dev pin values so existing
# 2-pin callers produce matching opencode/bun entries without changes.
# Echoes the tree root.
setup_pin_sync_tree() {
  local with_mise="${1:-1}" with_docker_dev="${2:-1}"
  local mise_node="${3:-24.18.0}" mise_pnpm="${4:-10.33.0}"
  local docker_dev_node="${5:-24.18.0}" docker_dev_pnpm="${6:-10.33.0}"
  local variant="${7:-}"
  local mise_opencode="${8:-1.18.32}" mise_bun="${9:-1.4.5}"
  local docker_dev_opencode="${10:-1.18.32}" docker_dev_bun="${11:-1.4.5}"
  local tree="$BATS_TEST_TMPDIR/pin-sync"
  mkdir -p "$tree/scripts"
  cp "$REPO_ROOT/scripts/check-pin-sync.sh" "$tree/scripts/check-pin-sync.sh"
  # P-04 (DIA-261119-cbjr): the validator sources the shared in-container
  # detector from its own directory, so every fixture tree carries it.
  cp "$REPO_ROOT/scripts/in-container.sh" "$tree/scripts/in-container.sh"
  copy_harness_config "$tree"
  if [ "$with_mise" = "1" ]; then
    case "$variant" in
      dup-mise)
        cat > "$tree/.mise.toml" <<EOF
[tools]
node = "$mise_node"
node = "$mise_node"
pnpm = "$mise_pnpm"
opencode = "$mise_opencode"
bun = "$mise_bun"
EOF
        ;;
      dup-opencode-mise)
        cat > "$tree/.mise.toml" <<EOF
[tools]
node = "$mise_node"
pnpm = "$mise_pnpm"
opencode = "$mise_opencode"
opencode = "$mise_opencode"
bun = "$mise_bun"
EOF
        ;;
      quotes)
        cat > "$tree/.mise.toml" <<EOF
[tools]
node="$mise_node"
pnpm='$mise_pnpm'
opencode="$mise_opencode"
bun='$mise_bun'
EOF
        ;;
      whitespace)
        printf '[tools]\nnode   =   "%s"\npnpm = "%s"\nopencode = "%s"\nbun   =   "%s"\n' "$mise_node" "$mise_pnpm" "$mise_opencode" "$mise_bun" > "$tree/.mise.toml"
        ;;
      crlf)
        printf '[tools]\r\nnode = "%s"\r\npnpm = "%s"\r\nopencode = "%s"\r\nbun = "%s"\r\n' "$mise_node" "$mise_pnpm" "$mise_opencode" "$mise_bun" > "$tree/.mise.toml"
        ;;
      *)
        cat > "$tree/.mise.toml" <<EOF
[tools]
node = "$mise_node"
pnpm = "$mise_pnpm"
opencode = "$mise_opencode"
bun = "$mise_bun"
EOF
        ;;
    esac
  fi
  if [ "$with_docker_dev" = "1" ]; then
    case "$variant" in
      dup-docker)
        cat > "$tree/Dockerfile.dev" <<EOF
ARG NODE_VERSION=$docker_dev_node
ARG NODE_VERSION=$docker_dev_node
ARG PNPM_VERSION=$docker_dev_pnpm
ARG OPENCODE_VERSION=$docker_dev_opencode
ARG BUN_VERSION=$docker_dev_bun
EOF
        ;;
      dup-opencode-docker)
        cat > "$tree/Dockerfile.dev" <<EOF
ARG NODE_VERSION=$docker_dev_node
ARG PNPM_VERSION=$docker_dev_pnpm
ARG OPENCODE_VERSION=$docker_dev_opencode
ARG OPENCODE_VERSION=$docker_dev_opencode
ARG BUN_VERSION=$docker_dev_bun
EOF
        ;;
      quotes)
        cat > "$tree/Dockerfile.dev" <<EOF
ARG NODE_VERSION=$docker_dev_node
ARG PNPM_VERSION="$docker_dev_pnpm"
ARG OPENCODE_VERSION=$docker_dev_opencode
ARG BUN_VERSION="$docker_dev_bun"
EOF
        ;;
      whitespace)
        printf '  ARG NODE_VERSION=%s\nARG PNPM_VERSION=%s   \nARG OPENCODE_VERSION=%s\n  ARG BUN_VERSION=  %s\n' "$docker_dev_node" "$docker_dev_pnpm" "$docker_dev_opencode" "$docker_dev_bun" > "$tree/Dockerfile.dev"
        ;;
      crlf)
        printf 'ARG NODE_VERSION=%s\r\nARG PNPM_VERSION=%s\r\nARG OPENCODE_VERSION=%s\r\nARG BUN_VERSION=%s\r\n' "$docker_dev_node" "$docker_dev_pnpm" "$docker_dev_opencode" "$docker_dev_bun" > "$tree/Dockerfile.dev"
        ;;
      *)
        cat > "$tree/Dockerfile.dev" <<EOF
ARG NODE_VERSION=$docker_dev_node
ARG PNPM_VERSION=$docker_dev_pnpm
ARG OPENCODE_VERSION=$docker_dev_opencode
ARG BUN_VERSION=$docker_dev_bun
EOF
        ;;
    esac
  fi
  echo "$tree"
}

# ---------------------------------------------------------------------------
# Budget-gate fixture primitives (campaign ticket DIA-260909-9i1o)
# ---------------------------------------------------------------------------
# Only byte-equivalent setup lives here: manifest writing with an explicit
# baseline count, campaign-ticket seeding, git repo init, and hook/range
# invocation wrappers. Tree shapes, commits, scenario data, and assertions
# stay suite-local per design D2. Callers needing a non-default tickets
# directory pass TICKETS_DIR=<dir> as an extra env assignment; env applies
# later assignments over earlier ones, so the override wins.

# budget_write_manifest <tree> <prod> <shell> <basecount> <campaigns-json>
budget_write_manifest() {
  cat > "$1/manifest.json" <<EOF
{
  "prod_ceiling": $2,
  "shell_ceiling": $3,
  "patterns": [
    {"id": "opencode-mock", "canonical": "mock.module(\"@opencode-ai/plugin\",", "baseline_count": $4, "authorized_site": "plugin-harness.mjs"}
  ],
  "campaigns": [$5],
  "mode": "blocking"
}
EOF
}

# budget_seed_campaign_ticket [tickets_dir] [label]: seeds the OPEN
# DIA-260903-o7n0 campaign record has_backing resolves (filename prefix +
# status OPEN). The label keeps each suite's fixture comment byte-identical.
budget_seed_campaign_ticket() {
  local dir="${1:-$BATS_TEST_TMPDIR/tickets}"
  local label="${2:-campaign fixture}"
  mkdir -p "$dir"
  cat > "$dir/DIA-260903-o7n0-zz-campaign.md" <<EOF
---
status: OPEN
---
# DIA-260903-o7n0 campaign fixture ($label)
EOF
}

# budget_git_init <tree>: hermetic repo init + test identity.
budget_git_init() {
  local tree="$1"
  if ! git -C "$tree" init -q -b main 2>/dev/null; then
    git -C "$tree" init -q
    git -C "$tree" symbolic-ref HEAD refs/heads/main
  fi
  git -C "$tree" config user.email "bats@example.com"
  git -C "$tree" config user.name "bats test"
}

# budget_run_hook <tree> <msgfile> [extra env assignments...]
budget_run_hook() {
  local tree="$1" msg="$2"; shift 2
  local manifest="${BUDGET_MANIFEST_OVERRIDE:-$tree/manifest.json}"
  run env BUDGET_MANIFEST="$manifest" TICKETS_DIR="$BATS_TEST_TMPDIR/tickets" BUDGET_PLUGIN_ROOT="$tree/plug" "$@" bash "$tree/gate-under-test.sh" "$msg"
}

# budget_run_hook_in_repo <tree> <msgfile> [extra env assignments...]: runs
# with CWD inside the fixture repo and a RELATIVE manifest override.
budget_run_hook_in_repo() {
  local tree="$1" msg="$2"; shift 2
  run env BUDGET_MANIFEST="manifest.json" TICKETS_DIR="$BATS_TEST_TMPDIR/tickets" "$@" bash -c "cd '$tree' && exec bash '$tree/gate-under-test.sh' '$msg'"
}

# budget_run_range <tree> <range> [extra env assignments...]
budget_run_range() {
  local tree="$1" range="$2"; shift 2
  local manifest="${BUDGET_MANIFEST_OVERRIDE:-$tree/manifest.json}"
  run env BUDGET_MANIFEST="$manifest" TICKETS_DIR="$BATS_TEST_TMPDIR/tickets" BUDGET_PLUGIN_ROOT="$tree/plug" "$@" bash "$tree/gate-under-test.sh" --range "$range"
}

# budget_run_range_in_repo <tree> <range> [extra env assignments...]: range
# mode with CWD inside the fixture repo and a RELATIVE manifest override.
budget_run_range_in_repo() {
  local tree="$1" range="$2"; shift 2
  run env BUDGET_MANIFEST="manifest.json" TICKETS_DIR="$BATS_TEST_TMPDIR/tickets" BUDGET_PLUGIN_ROOT="$tree/plug" "$@" bash -c "cd '$tree' && exec bash '$tree/gate-under-test.sh' --range '$range'"
}

# ---------------------------------------------------------------------------
# dev-entrypoint.sh tests (user-namespace isolation)
# ---------------------------------------------------------------------------

require_unshare() {
  if ! command -v unshare >/dev/null 2>&1; then
    skip "unshare unavailable; cannot isolate /run/secrets"
  fi
  if ! unshare -r -m true 2>/dev/null; then
    skip "unprivileged user namespaces blocked; cannot isolate /run/secrets"
  fi
}

# _build_ns_script <file> <with_xvfb 0|1>: writes the namespace bootstrap
# script to <file>. Shared by run_entrypoint_ns / run_entrypoint_xvfb_ns (they
# differ only in whether tmpfs is also mounted over /tmp and a fake Xvfb is
# planted — the xvfb=1 branch is used when the lock file must be creatable).
_build_ns_script() {
  local file="$1"
  local with_xvfb="${2:-0}"
  if [ "$with_xvfb" = "1" ]; then
    cat > "$file" <<'NS'
#!/usr/bin/env bash
set -euo pipefail
mount -t tmpfs tmpfs /run
mount -t tmpfs tmpfs /tmp
# Single source for the two display paths the entrypoint must clear
# (dev-entrypoint.sh:53). Exported because the fake Xvfb is a CHILD process;
# both it and the seeding branch below consume the same list, so a display
# number change cannot leave the STALE_STILL_PRESENT assertion vacuous.
STALE_PATHS="/tmp/.X99-lock /tmp/.X11-unix/X99"
export STALE_PATHS
mkdir -p /run/secrets /tmp/fakebin
cat > /tmp/fakebin/Xvfb <<'FAKEXVFB'
#!/usr/bin/env bash
# Record the invocation, then flag any display file the entrypoint failed to
# clear - a real Xvfb aborts while /tmp/.X99-lock still exists.
printf '%s\n' "$*" >> /tmp/fake-xvfb.log
for f in $STALE_PATHS; do
  [ -e "$f" ] && printf 'STALE_STILL_PRESENT=%s\n' "$f" >> /tmp/fake-xvfb.log
done
FAKEXVFB
chmod +x /tmp/fakebin/Xvfb
if [ -n "${NS_XVFB_LOCK:-}" ]; then
  for f in $STALE_PATHS; do
    mkdir -p "${f%/*}"
    # the SIGKILLed-stop leftover: display files with no live Xvfb behind them
    : > "$f"
  done
fi
export PATH="/tmp/fakebin:$PATH"
exec "$@"
NS
  else
    cat > "$file" <<'NS'
#!/usr/bin/env bash
set -euo pipefail
mount -t tmpfs tmpfs /run
if [ -z "${NS_NO_SECRETS:-}" ]; then
  mkdir -p /run/secrets
  if [ -n "${NS_SECRETS_DIR:-}" ] && [ -d "$NS_SECRETS_DIR" ]; then
    cp -a "$NS_SECRETS_DIR/." /run/secrets/
  fi
fi
exec "$@"
NS
  fi
  chmod +x "$file"
}

# install_fake_priv_drop: plants fake gosu/runuser/su on PATH that exec the
# command as the CURRENT (mapped-root) user. Inside `unshare -r` the namespace
# root has no `dev` passwd entry, so the entrypoint's real privilege-drop
# (runuser -u dev) fails with "user dev does not exist". The container's real
# drop is untouched — this shim only makes the unit tests runnable. Echoes the
# shim dir so callers can prepend it to PATH.
install_fake_priv_drop() {
  # Install into /var/tmp, NOT $BATS_TEST_TMPDIR (which lives under /tmp): the
  # xvfb namespace test mounts a fresh tmpfs over /tmp, hiding anything under it
  # — including a shim placed there — so the entrypoint's privilege-drop lookup
  # would miss it and fall through to the real `su` (which fails with "user dev
  # does not exist"). /var/tmp is never shadowed by the test namespaces.
  # Fallback stays OUTSIDE /tmp for the same reason (DIA-260825-nts7 F3): a
  # $BATS_TEST_TMPDIR fallback would silently hide the shims exactly when the
  # xvfb variant runs; a fixed /var/tmp dir fails loud instead.
  local dir
  dir="$(mktemp -d /var/tmp/poetry-nsbin.XXXXXX 2>/dev/null)" || dir="/var/tmp/poetry-nsbin.$$"
  mkdir -p "$dir"
  cat > "$dir/runuser" <<'RU'
#!/usr/bin/env bash
# test shim: exec command as current user (no real privilege drop)
while [ $# -gt 0 ]; do
  case "$1" in
    -u|--user) shift 2 ;;
    --) shift; break ;;
    -*) shift ;;
    *) break ;;
  esac
done
exec "$@"
RU
  cat > "$dir/gosu" <<'GO'
#!/usr/bin/env bash
# test shim: drop the user arg, exec command as current user
shift
exec "$@"
GO
  cat > "$dir/su" <<'SU'
#!/usr/bin/env bash
# test shim: exec the -c command as current user
while [ $# -gt 0 ]; do
  if [ "$1" = "-c" ]; then shift; exec bash -c "$1"; fi
  shift
done
SU
  chmod +x "$dir/runuser" "$dir/gosu" "$dir/su"
  # Hermetic Xvfb: the entrypoint's Xvfb block runs BEFORE the privilege drop,
  # so with a real Xvfb on PATH every ns test launched it against the HOST
  # /tmp — zombie Xvfb processes, ~20MB Mesa .so caches per spawn, and an
  # rm -f against the host's /tmp/.X11-unix/X99. The no-op shim keeps the
  # "Xvfb installed" branch exercised without host side effects. Planted ONLY
  # when the host has a real Xvfb: on Xvfb-less hosts planting one would break
  # the "does not start Xvfb when Xvfb is not installed" test.
  if command -v Xvfb >/dev/null 2>&1; then
    cat > "$dir/Xvfb" <<'XV'
#!/usr/bin/env bash
# test shim: no-op Xvfb (entrypoint backgrounds it; exit immediately)
exit 0
XV
    chmod +x "$dir/Xvfb"
  fi
  echo "$dir"
}

# run_entrypoint_ns: run dev-entrypoint.sh inside `unshare -r -m` with tmpfs
# mounted over /run only (host /tmp stays visible, so fixture dirs and PATH
# shims that live under BATS_TEST_TMPDIR resolve). Fixtures via env (set by
# caller):
#   NS_SECRETS_DIR   directory copied into /run/secrets (default: none)
#   NS_NO_SECRETS    non-empty => /run/secrets is not created at all
run_entrypoint_ns() {
  require_unshare
  unset DISPLAY # hermetic: entrypoint sets it only when it starts Xvfb
  local ns="$BATS_TEST_TMPDIR/ns.sh"
  _build_ns_script "$ns" 0
  local nsbin
  nsbin="$(install_fake_priv_drop)"
  # stdin=/dev/null: bats run() inherits stdin, and the entrypoint's
  # no-arg default command is a bare interactive bash (DIA-260825-q7bu) -
  # with a live TTY on stdin that bash blocks forever, hanging the suite.
  PATH="$nsbin:$PATH" run unshare -r -m bash "$ns" bash "$REPO_ROOT/dev-entrypoint.sh" "$@" < /dev/null
  # teardown (DIA-260825-nts7 F3): the shim dir is per-call; remove it as soon
  # as the run captured, so repeated suite runs cannot accumulate dirs in
  # /var/tmp. Only a SIGKILL mid-test can leak one — acceptable ceiling.
  rm -rf "$nsbin"
}

# run_entrypoint_xvfb_ns: Xvfb-branch variant — ALSO mounts tmpfs over /tmp
# (the host /tmp/.X11-unix is a read-only mount here, so the lock file cannot
# be created from outside) and plants a recording fake Xvfb INSIDE the
# namespace. The fake logs its invocation to /tmp/fake-xvfb.log; tests read it
# back by cat-ing it from the exec'd command's stdout. Stale display state
# controlled via NS_XVFB_LOCK (non-empty => /tmp/.X11-unix/X99 and
# /tmp/.X99-lock pre-created, the SIGKILLed-stop state).
run_entrypoint_xvfb_ns() {
  require_unshare
  unset DISPLAY
  local ns="$BATS_TEST_TMPDIR/ns-xvfb.sh"
  _build_ns_script "$ns" 1
  local nsbin
  nsbin="$(install_fake_priv_drop)"
  # stdin=/dev/null: same hang guard as run_entrypoint_ns (DIA-260825-q7bu)
  PATH="$nsbin:$PATH" run unshare -r -m bash "$ns" bash "$REPO_ROOT/dev-entrypoint.sh" "$@" < /dev/null
  # teardown: same per-call cleanup as run_entrypoint_ns (DIA-260825-nts7 F3)
  rm -rf "$nsbin"
}
