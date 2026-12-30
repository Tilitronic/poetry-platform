#!/usr/bin/env bats
# Gate A unit tests for scripts/check-host-lsp.sh (host-scope 3-gate acceptance,
# proposal.md §Host-scope 3-gate acceptance). FAKE-mock pattern from
# check-tools.bats.
#
# The probe script is copied into an isolated temp tree (check-tools.bats
# pattern) so its lsp-versions.env resolution points at a controlled tree, and
# every `--version` probe is driven by a FAKE binary planted on PATH. INVARIANT:
# bats NEVER shells a real LSP binary — each test runs with an explicit
# PATH containing only the fakes dir + /usr/bin:/bin, so real
# typescript-language-server / yaml-language-server / pyright / rust-analyzer
# are unreachable by construction.
#
# rust-analyzer is CONTAINER-FIRST (DIA-106): the probe execs it THROUGH the
# dev container via `docker compose exec`. The container path is mocked with a
# fake `docker` on PATH (eval-lite.bats PATH-docker shim pattern): UP prints a
# canned `rust-analyzer --version` (version-match / version-mismatch against
# the 1.97.1 pin), DOWN fails every probe so the host PATH fallback runs
# (host-matches-pin / host-drifts-from-pin scenarios).
#
# TOLERANT GATE (DIA-071): a MISSING host tool is a warn (exit 0) by default —
# the dev container provides it — while a PRESENT tool at a drifted version
# still fails (drift detection is the gate's purpose). CHECK_HOST_LSP_STRICT=1
# restores the pre-DIA-071 hard-fail-on-missing behavior (covered below).

load test-helper

REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/../.." && pwd)"

# install_fakes <dir>: plants fake typescript-language-server /
# yaml-language-server / pyright / rust-analyzer in <dir>. Behavior is driven
# by env (set per test):
#   FAKE_TSLS_MISMATCH=1     typescript-language-server reports 99.0.0
#   FAKE_YAML_LS_MISMATCH=1  yaml-language-server reports 99.0.0
#   FAKE_PYRIGHT_MISMATCH=1  pyright reports pyright 99.0.0
#   FAKE_RA_MISMATCH=1       rust-analyzer reports rust-analyzer 99.0.0 (...)
#   FAKE_RA_OLD=1            rust-analyzer reports rust-analyzer 1.83.0 (...)
#                            (host rustup default, the DIA-106 designed drift)
install_fakes() {
  local dir="$1"
  mkdir -p "$dir"
  cat > "$dir/typescript-language-server" <<'FAKETSLS'
#!/usr/bin/env bash
[ "${FAKE_TSLS_MISMATCH:-}" = "1" ] && { printf '%s\n' "99.0.0"; exit 0; }
printf '%s\n' "5.3.0"
FAKETSLS
  cat > "$dir/yaml-language-server" <<'FAKEYAML'
#!/usr/bin/env bash
[ "${FAKE_YAML_LS_MISMATCH:-}" = "1" ] && { printf '%s\n' "99.0.0"; exit 0; }
printf '%s\n' "1.24.0"
FAKEYAML
  cat > "$dir/pyright" <<'FAKEPYRIGHT'
#!/usr/bin/env bash
[ "${FAKE_PYRIGHT_MISMATCH:-}" = "1" ] && { printf '%s\n' "pyright 99.0.0"; exit 0; }
printf '%s\n' "pyright 1.1.411"
FAKEPYRIGHT
  cat > "$dir/rust-analyzer" <<'FAKERA'
#!/usr/bin/env bash
[ "${FAKE_RA_MISMATCH:-}" = "1" ] && { printf '%s\n' "rust-analyzer 99.0.0 (fake 2026-08-06)"; exit 0; }
[ "${FAKE_RA_OLD:-}" = "1" ] && { printf '%s\n' "rust-analyzer 1.83.0 (fake 2026-08-06)"; exit 0; }
printf '%s\n' "rust-analyzer 1.97.1 (fake 2026-08-06)"
FAKERA
  chmod +x "$dir/typescript-language-server" "$dir/yaml-language-server" "$dir/pyright" "$dir/rust-analyzer"
}

# mock_docker_up <version>: plants a fake `docker` on PATH whose
# `compose ... exec dev bash -lc 'rust-analyzer --version'` probe prints the
# canned version (container UP path). Echoes the shim dir (pass to run_probe).
mock_docker_up() {
  local version="${1:-1.97.1}"
  local bindir="$BATS_TEST_TMPDIR/fakebin"
  mkdir -p "$bindir"
  cat > "$bindir/docker" <<EOF
#!/usr/bin/env bash
# Fake docker for check-host-lsp tests: container UP -> the rust-analyzer
# probe prints the canned version.
if [ "\${1:-}" = "compose" ]; then
  for a in "\$@"; do
    if [ "\$a" = "exec" ]; then
      printf '%s\n' "rust-analyzer ${version} (fake container 2026-08-06)"
      exit 0
    fi
  done
fi
exit 1
EOF
  chmod +x "$bindir/docker"
  echo "$bindir"
}

# mock_podman_up: same container probe as mock_docker_up, but records the
# native Podman invocation so COMPOSE_ENGINE=podman migration is observable.
mock_podman_up() {
  local version="${1:-1.97.1}"
  local bindir="$BATS_TEST_TMPDIR/fake-podman"
  mkdir -p "$bindir"
  cat > "$bindir/podman" <<EOF
#!/usr/bin/env bash
printf '%s\n' "podman \$*" >> "\${MOCK_ENGINE_LOG:?MOCK_ENGINE_LOG not set}"
if [ "\${1:-}" = "compose" ]; then
  for a in "\$@"; do
    if [ "\$a" = "exec" ]; then
      printf '%s\n' "rust-analyzer ${version} (fake podman container 2026-08-06)"
      exit 0
    fi
  done
fi
exit 1
EOF
  chmod +x "$bindir/podman"
  echo "$bindir"
}

# run_probe <tree> <fakes_dir> [docker_dir] [strict]: runs check-host-lsp.sh
# with a hermetic PATH (fakes dir + optional fake docker dir + /usr/bin:/bin
# only) so no real LSP binary or real docker can ever be shelled. Pass a
# non-empty 4th arg to set CHECK_HOST_LSP_STRICT=1 (pre-DIA-071 hard gate).
# NOTE: mock_docker_down (container-DOWN shim) lives in test-helper.bash
# (DIA-125 dedup), loaded above.
run_probe() {
  local tree="$1"
  local fakes="$2"
  local docker_dir="${3:-}"
  local strict="${4:-}"
  local probe_path="${fakes}:/usr/bin:/bin"
  if [ -n "${docker_dir}" ]; then
    probe_path="${fakes}:${docker_dir}:/usr/bin:/bin"
  fi
  if [ -n "${strict}" ]; then
    run env PATH="${probe_path}" COMPOSE_ENGINE=docker CHECK_HOST_LSP_STRICT=1 bash "$tree/scripts/check-host-lsp.sh"
  else
    run env PATH="${probe_path}" COMPOSE_ENGINE=docker bash "$tree/scripts/check-host-lsp.sh"
  fi
}

# setup_tree <with_env 0|1>: copies check-host-lsp.sh into an isolated tree
# and (optionally) seeds it with a lsp-versions.env copy. Echoes the tree root.
setup_tree() {
  local tree="$BATS_TEST_TMPDIR/tree"
  mkdir -p "$tree/scripts"
  cp "$REPO_ROOT/scripts/check-host-lsp.sh" "$tree/scripts/check-host-lsp.sh"
  cp "$REPO_ROOT/scripts/container-engine.sh" "$tree/scripts/container-engine.sh"
  cp "$REPO_ROOT/scripts/compose-env.sh" "$tree/scripts/compose-env.sh"
  copy_harness_config "$tree"
  if [ "${1:-1}" = "1" ]; then
    cp "$REPO_ROOT/scripts/lsp-versions.env" "$tree/scripts/lsp-versions.env"
  fi
  echo "$tree"
}

run_probe_podman() {
  local tree="$1"
  local fakes="$2"
  local docker_dir="$3"
  local podman_dir="$4"
  local probe_path="${fakes}:${docker_dir}:${podman_dir}:/usr/bin:/bin"
  run env PATH="${probe_path}" COMPOSE_ENGINE=podman MOCK_ENGINE_LOG="$BATS_TEST_TMPDIR/engine.log" bash "$tree/scripts/check-host-lsp.sh"
}

@test "check-host-lsp: all tools present at pinned versions -> exit 0 with 4 ok lines and summary" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fakes "$fakes"
  tree="$(setup_tree)"
  docker_dir="$(mock_docker_up 1.97.1)"

  run_probe "$tree" "$fakes" "$docker_dir"

  assert_status 0
  assert_output_contains "ok: typescript-language-server 5.3.0 (host, version matches scripts/lsp-versions.env)"
  assert_output_contains "ok: yaml-language-server 1.24.0 (host, version matches scripts/lsp-versions.env)"
  assert_output_contains "ok: pyright 1.1.411 (host, version matches scripts/lsp-versions.env)"
  assert_output_contains "ok: rust-analyzer 1.97.1 (container poetry-dev, version matches scripts/lsp-versions.env)"
  assert_output_contains "summary: 4 ok, 0 fail, 0 warn, 0 skip"
}

@test "check-host-lsp: one tool missing on PATH (tolerant, DIA-071) -> exit 0 with warn line plus 3 ok lines" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fakes "$fakes"
  rm "$fakes/typescript-language-server"
  tree="$(setup_tree)"
  docker_dir="$(mock_docker_up 1.97.1)"

  run_probe "$tree" "$fakes" "$docker_dir"

  assert_status 0
  assert_output_contains "warn: typescript-language-server — not found on host PATH. The dev container provides it"
  assert_output_contains "ok: yaml-language-server 1.24.0 (host, version matches scripts/lsp-versions.env)"
  assert_output_contains "ok: pyright 1.1.411 (host, version matches scripts/lsp-versions.env)"
  assert_output_contains "ok: rust-analyzer 1.97.1 (container poetry-dev, version matches scripts/lsp-versions.env)"
  assert_output_contains "summary: 3 ok, 0 fail, 1 warn, 0 skip"
}

@test "check-host-lsp: CHECK_HOST_LSP_STRICT=1 restores hard-fail when a tool is missing" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fakes "$fakes"
  rm "$fakes/pyright"
  tree="$(setup_tree)"
  docker_dir="$(mock_docker_up 1.97.1)"

  run_probe "$tree" "$fakes" "$docker_dir" strict

  assert_status 1
  assert_output_contains "fail: pyright — not found on PATH. Run scripts/install-host-lsp.sh"
  assert_output_contains "summary: 3 ok, 1 fail, 0 warn, 0 skip — see above"
}

@test "check-host-lsp: version mismatch on one tool -> exit 1 with fail line naming the mismatch" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fakes "$fakes"
  export FAKE_PYRIGHT_MISMATCH=1
  tree="$(setup_tree)"
  docker_dir="$(mock_docker_up 1.97.1)"

  run_probe "$tree" "$fakes" "$docker_dir"

  assert_status 1
  assert_output_contains "fail: pyright — 99.0.0 on PATH, expected 1.1.411. Run scripts/install-host-lsp.sh"
  assert_output_contains "summary: 3 ok, 1 fail, 0 warn, 0 skip — see above"
}

@test "check-host-lsp: yaml-language-server version mismatch -> exit 1 with fail line naming the mismatch" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fakes "$fakes"
  export FAKE_YAML_LS_MISMATCH=1
  tree="$(setup_tree)"
  docker_dir="$(mock_docker_up 1.97.1)"

  run_probe "$tree" "$fakes" "$docker_dir"

  assert_status 1
  assert_output_contains "fail: yaml-language-server — 99.0.0 on PATH, expected 1.24.0. Run scripts/install-host-lsp.sh"
  assert_output_contains "summary: 3 ok, 1 fail, 0 warn, 0 skip — see above"
}

@test "check-host-lsp: yaml-language-server missing on PATH (tolerant, DIA-071) -> exit 0 with warn line" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fakes "$fakes"
  rm "$fakes/yaml-language-server"
  tree="$(setup_tree)"
  docker_dir="$(mock_docker_up 1.97.1)"

  run_probe "$tree" "$fakes" "$docker_dir"

  assert_status 0
  assert_output_contains "warn: yaml-language-server — not found on host PATH. The dev container provides it"
  assert_output_contains "summary: 3 ok, 0 fail, 1 warn, 0 skip"
}

@test "check-host-lsp: SKIP_RUST=1 -> skip line for rust-analyzer, exit 0" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fakes "$fakes"
  rm "$fakes/rust-analyzer"
  export SKIP_RUST=1
  tree="$(setup_tree)"

  run_probe "$tree" "$fakes"

  assert_status 0
  assert_output_contains "skip: rust-analyzer (SKIP_RUST=1 set; not required for TS/Python LSP work)"
  assert_output_contains "summary: 3 ok, 0 fail, 0 warn, 1 skip"
}

@test "check-host-lsp: missing tool warns + drifting tool fails -> all reported, exit 1, single summary" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fakes "$fakes"
  rm "$fakes/typescript-language-server"
  export FAKE_RA_MISMATCH=1
  tree="$(setup_tree)"
  docker_dir="$(mock_docker_down)"

  run_probe "$tree" "$fakes" "$docker_dir"

  assert_status 1
  assert_output_contains "warn: typescript-language-server — not found on host PATH. The dev container provides it"
  assert_output_contains "fail: rust-analyzer — 99.0.0 on PATH, expected 1.97.1. Run scripts/install-host-lsp.sh"
  assert_output_contains "summary: 2 ok, 1 fail, 1 warn, 0 skip — see above"
}

@test "check-host-lsp: container path version mismatch -> exit 1 with fail line naming the container version" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fakes "$fakes"
  tree="$(setup_tree)"
  docker_dir="$(mock_docker_up 1.83.0)"

  run_probe "$tree" "$fakes" "$docker_dir"

  assert_status 1
  assert_output_contains "fail: rust-analyzer - 1.83.0 in dev container, expected 1.97.1 (scripts/lsp-versions.env). Rebuild: docker compose build dev && docker compose up -d dev"
  assert_output_contains "summary: 3 ok, 1 fail, 0 warn, 0 skip — see above"
}

@test "check-host-lsp: container down + host matches pin -> exit 0 with host ok line" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fakes "$fakes"
  tree="$(setup_tree)"
  docker_dir="$(mock_docker_down)"

  run_probe "$tree" "$fakes" "$docker_dir"

  assert_status 0
  assert_output_contains "ok: rust-analyzer 1.97.1 (host, version matches scripts/lsp-versions.env)"
  assert_output_contains "summary: 4 ok, 0 fail, 0 warn, 0 skip"
}

@test "check-host-lsp: container down + host version drifts from pin (designed) -> exit 1" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fakes "$fakes"
  export FAKE_RA_OLD=1
  tree="$(setup_tree)"
  docker_dir="$(mock_docker_down)"

  run_probe "$tree" "$fakes" "$docker_dir"

  assert_status 1
  assert_output_contains "fail: rust-analyzer — 1.83.0 on PATH, expected 1.97.1. Run scripts/install-host-lsp.sh"
  assert_output_contains "summary: 3 ok, 1 fail, 0 warn, 0 skip — see above"
}

@test "check-host-lsp: lsp-versions.env missing -> exit 1 with remediation pointer" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fakes "$fakes"
  tree="$(setup_tree 0)"

  run_probe "$tree" "$fakes"

  assert_status 1
  assert_output_contains "lsp-versions.env not found"
  assert_output_contains "docs/dev-infra/host-lsp-setup.md"
}

@test "check-host-lsp: COMPOSE_ENGINE=podman routes container probe through native podman compose" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fakes "$fakes"
  tree="$(setup_tree)"
  docker_dir="$(mock_docker_up 1.83.0)"
  podman_dir="$(mock_podman_up 1.97.1)"

  run_probe_podman "$tree" "$fakes" "$docker_dir" "$podman_dir"

  assert_status 0
  assert_output_contains "ok: rust-analyzer 1.97.1 (container poetry-dev, version matches scripts/lsp-versions.env)"
  assert_file_contains "$BATS_TEST_TMPDIR/engine.log" "podman compose -f"
  if grep -q '^docker ' "$BATS_TEST_TMPDIR/engine.log"; then
    echo "check-host-lsp bypassed the selected podman engine" >&2
    return 1
  fi
}
