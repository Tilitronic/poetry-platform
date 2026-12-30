#!/usr/bin/env bats
# Unit tests for scripts/check-compose-config.sh (seam 9: host-side compose-config gate).
#
# PHASE 5 contract (design.md "Host-Side Compose-Config Gate Boundary"):
#   - Runs `<engine> compose config --quiet` via scripts/container-engine.sh
#   - HARD FAIL (non-zero, actionable) when engine CLI is unavailable
#   - NEVER silently skips
#   - In-container `make test-config` path prints visible host-scoped skip note
#
# Uses mock_docker from test-helper.bash (canonical fake, records invocations).
# No Docker daemon needed; the check is client-side.

load test-helper

bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/../.." && pwd)"

# Source shared in-container detection (S6, DIA-260922-cp0m).
source "$REPO_ROOT/scripts/in-container.sh"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

# setup_compose_config_tree: copies container-engine.sh + compose-env.sh +
# check-compose-config.sh into an isolated temp tree and plants a minimal
# docker-compose.yml. Echoes the tree root.
setup_compose_config_tree() {
  local tree="$BATS_TEST_TMPDIR/compose-config"
  mkdir -p "$tree/scripts"
  cp "$REPO_ROOT/scripts/container-engine.sh" "$tree/scripts/container-engine.sh"
  if [ -f "$REPO_ROOT/scripts/compose-env.sh" ]; then
    cp "$REPO_ROOT/scripts/compose-env.sh" "$tree/scripts/compose-env.sh"
  fi
  if [ -f "$REPO_ROOT/scripts/check-compose-config.sh" ]; then
    cp "$REPO_ROOT/scripts/check-compose-config.sh" "$tree/scripts/check-compose-config.sh"
  fi
  if [ -f "$REPO_ROOT/scripts/in-container.sh" ]; then
    cp "$REPO_ROOT/scripts/in-container.sh" "$tree/scripts/in-container.sh"
  fi
  copy_harness_config "$tree"
  # Plant a minimal docker-compose.yml so `compose config` has something to validate
  cat > "$tree/docker-compose.yml" <<'EOF'
services:
  dev:
    image: debian:13-slim
EOF
  echo "$tree"
}

# plant_hostname <dir> <name>: writes a fake `hostname` script into <dir>
# echoing <name> and prepends <dir> to PATH, so is_in_dev_container (sourced
# from in-container.sh) evaluates against <name> regardless of the real
# hostname. Lets these tests run on ANY host AND inside the container without
# skipping.
plant_hostname() {
  local dir="$1" name="$2"
  mkdir -p "$dir"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "%s"\n' "$name" > "$dir/hostname"
  chmod +x "$dir/hostname"
  PATH="$dir:$PATH"
  export PATH
}

# plant_non_container_hostname <dir>: fake hostname echoing a NON-container
# name (back-compat wrapper over plant_hostname).
plant_non_container_hostname() {
  plant_hostname "$1" "test-host"
}

# compose_service_block <service>: print the body of a service in the real
# docker-compose.yml (from the two-space-indented service key until the next
# service key). Service keys sit at 2 spaces; deeper keys/lists never match.
compose_service_block() {
  awk -v svc="  $1:" '
    index($0, svc) == 1 { grab = 1; next }
    grab && /^  [A-Za-z0-9_-]+:/ { exit }
    grab { print }
  ' "$REPO_ROOT/docker-compose.yml"
}

# compose_port_pairs <service>: print "host container" for every published
# mapping in the service's `ports:` list. ${VAR:-default} expands to its
# default, surrounding quotes and a trailing /protocol suffix are dropped.
# Emits NOTHING when no mapping parses - callers must fail on an empty parse
# (vacuity guard), never read "zero lines" as "no violations".
compose_port_pairs() {
  compose_service_block "$1" | awk '
    /^[[:space:]]*ports:/ { p = 1; next }
    p && /^[[:space:]]*-[[:space:]]/ { sub(/^[[:space:]]*-[[:space:]]*/, ""); print; next }
    p && /^[[:space:]]*[A-Za-z_][A-Za-z0-9_.-]*:/ { p = 0 }
  ' | sed -E -e "s/^['\"]//" -e "s/['\"]\$//" -e 's#/[A-Za-z0-9]+$##' \
      -e 's/\$\{[A-Za-z0-9_]+:-([^}]*)\}/\1/g' \
    | awk -F: 'NF >= 2 && $1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+$/ { print $1, $2 }'
}

# compose_volume_sources <service>: print the SOURCE (host) half of every
# entry in the service's `volumes:` list. Shape-independent: plain names,
# ./path, ${VAR} and ~ all parse because only the text before the first ':'
# is taken. The shared repo bind '.' is excluded (both services mount it on
# purpose, D1a N1). Emits NOTHING when nothing parses - callers must fail on
# an empty parse (vacuity guard).
compose_volume_sources() {
  compose_service_block "$1" | awk '
    /^[[:space:]]*volumes:/ { v = 1; next }
    v && /^[[:space:]]*-[[:space:]]/ { sub(/^[[:space:]]*-[[:space:]]*/, ""); print; next }
    v && /^[[:space:]]*[A-Za-z_][A-Za-z0-9_.-]*:/ { v = 0 }
  ' | sed -E -e "s/^['\"]//" -e "s/['\"]\$//" \
    | awk -F: '{ if ($1 != ".") print $1 }'
}

# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

setup() {
  # Hermetic engine selection (DIA-260909-9api, container-engine.bats:32):
  # ignore any inherited COMPOSE_ENGINE; tests that need an override export
  # it explicitly.
  unset COMPOSE_ENGINE
}

# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

@test "check-compose-config: script must exist (feature prerequisite)" {
  [ -f "$REPO_ROOT/scripts/check-compose-config.sh" ] || {
    echo "FEATURE ABSENT: scripts/check-compose-config.sh does not exist yet" >&2
    return 1
  }
  [ -x "$REPO_ROOT/scripts/check-compose-config.sh" ] || {
    echo "scripts/check-compose-config.sh exists but is not executable" >&2
    return 1
  }
}

@test "check-compose-config: engine CLI present + valid config -> exit 0" {
  [ -f "$REPO_ROOT/scripts/check-compose-config.sh" ] || skip "script not yet implemented"
  plant_non_container_hostname "$BATS_TEST_TMPDIR/bin"
  mock_docker
  local tree
  tree="$(setup_compose_config_tree)"

  run bash "$tree/scripts/check-compose-config.sh"

  assert_status 0
  # Prove the adapter was actually invoked (S3: reuse mock_docker recording)
  grep -q "compose config" "$FAKE_DOCKER_LOG"
}

@test "check-compose-config: engine CLI absent -> HARD FAIL with actionable message" {
  [ -f "$REPO_ROOT/scripts/check-compose-config.sh" ] || skip "script not yet implemented"
  local tree
  tree="$(setup_compose_config_tree)"

  # S4 + Obs-3: genuinely hermetic PATH. Build a temp bin with ONLY the
  # binaries the script's code path invokes (bash, hostname) and deliberately
  # NO docker, NO podman. When COMPOSE_ENGINE=podman, container_engine_select
  # returns "podman" immediately (no command -v / readlink needed); the script's
  # P3 guard then checks `command -v podman` which fails under this PATH.
  local hermetic_bin="$BATS_TEST_TMPDIR/hermetic-bin"
  mkdir -p "$hermetic_bin"
  ln -sf "$(command -v bash)" "$hermetic_bin/bash"
  # Plant a fake hostname that returns a NON-container name so is_in_dev_container
  # evaluates to FALSE. The real hostname returns "poetry-dev" in-container, which
  # would trigger the host-scoped skip guard. This mock keeps the test hermetic.
  cat > "$hermetic_bin/hostname" <<'FAKEHOSTNAME'
#!/usr/bin/env bash
printf '%s\n' "test-host"
FAKEHOSTNAME
  chmod +x "$hermetic_bin/hostname"
  ln -sf "$(command -v dirname)" "$hermetic_bin/dirname"
  # Precondition assertion: prove podman is NOT in the hermetic bin.
  # If this ever fails, the test must fail LOUDLY — never silently revert.
  [ ! -x "$hermetic_bin/podman" ] || {
    echo "PRECONDITION FAILED: podman found in hermetic bin — cannot test CLI-absence path" >&2
    return 1
  }

  run env COMPOSE_ENGINE=podman PATH="$hermetic_bin" bash "$tree/scripts/check-compose-config.sh"

  assert_status 1
  # P3: the message must name the missing engine and tell the developer to install
  assert_output_contains "not found on PATH"
  # Must NOT silently succeed or skip
  [[ "$output" != *"skip"* ]] || {
    echo "check-compose-config: FAIL -- silently skipped instead of hard-failing" >&2
    return 1
  }
}

@test "check-compose-config: compose config validation fails -> non-zero exit" {
  [ -f "$REPO_ROOT/scripts/check-compose-config.sh" ] || skip "script not yet implemented"
  # ponytail: duplicate fake retained for a targeted compose-config-failure
  # path, extend mock_docker with FAKE_DOCKER_COMPOSE_CONFIG_FAIL if a third
  # consumer appears.
  # Plant a docker fake that succeeds on everything except `compose config`.
  # This is more targeted than mock_docker_down: it proves the compose-config
  # failure path specifically, not just "every probe fails".
  local bindir="$BATS_TEST_TMPDIR/fakebin"
  mkdir -p "$bindir"
  cat > "$bindir/docker" <<'FAKEDOCKER'
#!/usr/bin/env bash
# Fake docker: succeeds on everything except `compose config`.
printf '%s\n' "$*" >> "${FAKE_DOCKER_LOG:-/dev/null}"
case "${1:-}" in
  compose)
    shift
    while [ $# -gt 0 ] && [ "${1:-}" = "-f" ]; do shift 2; done
    case "${1:-}" in
      config) exit 1 ;;
    esac
    exit 0
    ;;
esac
exit 0
FAKEDOCKER
  chmod +x "$bindir/docker"
  # Fake hostname: returns non-container name so is_in_dev_container is FALSE.
  # The run() call passes PATH="$bindir:$PATH" so this mock takes precedence.
  cat > "$bindir/hostname" <<'FAKEHOSTNAME'
#!/usr/bin/env bash
printf '%s\n' "test-host"
FAKEHOSTNAME
  chmod +x "$bindir/hostname"
  PATH="$bindir:$PATH"
  export PATH
  local tree
  tree="$(setup_compose_config_tree)"

  run env COMPOSE_ENGINE=docker bash "$tree/scripts/check-compose-config.sh"

  assert_status 1
  assert_output_contains "compose config --quiet failed"
}

@test "check-compose-config: in-container path prints visible host-scoped skip note" {
  [ -f "$REPO_ROOT/scripts/check-compose-config.sh" ] || skip "script not yet implemented"
  # Obs-2: mock_docker initializes FAKE_DOCKER_LOG so the negative assertion
  # is meaningful (not a vacuous read of an unset variable).
  mock_docker
  local tree
  tree="$(setup_compose_config_tree)"

  # Simulate in-container: the script detects in-container by hostname
  # (check-compose-config.sh sources in-container.sh: hostname = "poetry-dev").
  # Override the hostname command with a fake that returns "poetry-dev".
  local fakebin="$BATS_TEST_TMPDIR/fakebin2"
  mkdir -p "$fakebin"
  cat > "$fakebin/hostname" <<'FAKEHOST'
#!/usr/bin/env bash
printf '%s\n' "poetry-dev"
FAKEHOST
  chmod +x "$fakebin/hostname"

  run env PATH="$fakebin:$PATH" bash "$tree/scripts/check-compose-config.sh"

  # The output must contain a visible note about host-scoping
  assert_output_contains "host"
  # Must NOT invoke the engine adapter (no docker calls logged)
  [ ! -s "$FAKE_DOCKER_LOG" ] || {
    echo "check-compose-config: FAIL -- adapter invoked during in-container path" >&2
    return 1
  }
}

# ---------------------------------------------------------------------------
# W4-A cutover shape (DIA-261119-cbjr / ADR 17): ONE canonical `dev` service
# carrying the promoted V2 build and volumes, and no parallel service at all.
# Asserted against the real docker-compose.yml at file level (no engine
# needed). The retired `dev-v2` block, its `v2` profile and the disjoint
# 9100/8100/3100 host ports must never come back: a re-appearing parallel
# service would silently split the volumes the cutover relies on.
# ---------------------------------------------------------------------------

@test "W4-A: the canonical dev service mounts the full repo at /workspace and roots at the repo root" {
  local block
  block="$(compose_service_block dev)"
  [ -n "$block" ] || { echo "docker-compose.yml: missing service block 'dev'" >&2; return 1; }
  # INVARIANT (DIA-261125-p1kd): the service roots at the image WORKDIR
  # /workspace, so it must not point working_dir at another tree.
  if grep -qE '^[[:space:]]*working_dir:[[:space:]]+' <<<"$block" \
    && ! grep -qE '^[[:space:]]*working_dir:[[:space:]]+/workspace[[:space:]]*$' <<<"$block"; then
    echo "dev must not set working_dir outside /workspace:" >&2
    echo "$block" >&2
    return 1
  fi
  # Full-repo mount: source is exactly '.', optional mode suffix (:z etc).
  grep -qE '^[[:space:]]*-[[:space:]]+\.:/workspace(:[a-zA-Z]+)?[[:space:]]*$' <<<"$block" || {
    echo "dev must mount the full repo as '- .:/workspace' (NOT a single directory):" >&2
    echo "$block" >&2
    return 1
  }
  # NEGATIVE: no './<subdir>:/workspace' bind -- it would hide /workspace/.git/objects.
  if grep -qE '^[[:space:]]*-[[:space:]]+\./[^:]+:/workspace(:[a-zA-Z]+)?[[:space:]]*$' <<<"$block"; then
    echo "dev must not bind a subdirectory over /workspace (breaks git object store):" >&2
    echo "$block" >&2
    return 1
  fi
}

@test "W4-A: the canonical dev service carries the promoted pins, pinned image tag, poetry-dev identity and V2 volumes" {
  local compose="$REPO_ROOT/docker-compose.yml"
  local block dev_srcs top_volumes src
  block="$(compose_service_block dev)"
  [ -n "$block" ] || { echo "docker-compose.yml: missing service block 'dev'" >&2; return 1; }
  # Promoted build args (ADR 17 decision 2): OpenCode 2.6.1, OMO-Slim 3.0.9,
  # env-overridable under the canonical (non-V2) names.
  grep -qF 'OPENCODE_VERSION: ${OPENCODE_VERSION:-2.6.1}' <<<"$block" || {
    echo "dev must pass the OpenCode 2.6.1 build ARG:" >&2; echo "$block" >&2; return 1; }
  grep -qF 'OMO_VERSION: ${OMO_VERSION:-3.0.9}' <<<"$block" || {
    echo "dev must pass the OMO-Slim 3.0.9 build ARG:" >&2; echo "$block" >&2; return 1; }
  # Version-pinned image tag (ADR 17 decision 5): the old `:latest` tag would
  # let a stale V1 image start without a build.
  grep -qE '^[[:space:]]*image:[[:space:]]+poetry-platform-dev:2\.6\.1[[:space:]]*$' <<<"$block" || {
    echo "dev must pin its image tag to poetry-platform-dev:2.6.1 (never :latest):" >&2; echo "$block" >&2; return 1; }
  if grep -qE '^[[:space:]]*image:.*:latest[[:space:]]*$' <<<"$block"; then
    echo "dev image tag must not be :latest (stale cached V1 image risk):" >&2; echo "$block" >&2; return 1
  fi
  # Canonical identity survives the promotion.
  grep -qE '^[[:space:]]*container_name:[[:space:]]+poetry-dev[[:space:]]*$' <<<"$block" || {
    echo "dev lost its container_name poetry-dev:" >&2; echo "$block" >&2; return 1; }
  grep -qE '^[[:space:]]*hostname:[[:space:]]+poetry-dev[[:space:]]*$' <<<"$block" || {
    echo "dev lost its hostname poetry-dev:" >&2; echo "$block" >&2; return 1; }
  # State continuity by volume reuse (ADR 17 decision 3): the V2 keys are
  # mounted as-is, plus the NEW client-config volume (P-03), and the V1 keys
  # are NOT mounted.
  dev_srcs="$(compose_volume_sources dev)"
  [ -n "$dev_srcs" ] || { echo "dev: parsed ZERO volume sources (vacuity guard)" >&2; return 1; }
  [ "$(printf '%s\n' "$dev_srcs" | sort -u | paste -sd' ' -)" = "dev_v2_cache dev_v2_config dev_v2_state pnpm_store_v2" ] || {
    echo "dev must mount exactly {pnpm_store_v2,dev_v2_state,dev_v2_cache,dev_v2_config}; parsed: $(printf '%s ' $(printf '%s\n' "$dev_srcs" | sort -u))" >&2
    return 1; }
  grep -qF 'pnpm_store_v2:/workspace/node_modules' <<<"$block" || {
    echo "dev must mount pnpm_store_v2 at the repo-root node_modules path:" >&2; echo "$block" >&2; return 1; }
  # P-03: the client config/credential must live in a volume, not the container
  # layer (the runtime mints service.json there and a recreate would lose it).
  grep -qF 'dev_v2_config:/home/dev/.config/opencode' <<<"$block" || {
    echo "dev must mount dev_v2_config over /home/dev/.config/opencode:" >&2; echo "$block" >&2; return 1; }
  # Top-level volumes: pgdata + the four V2 volumes. The V1 rollback snapshot
  # volumes are gone; Docker rejects/creates dead volumes from them.
  top_volumes="$(awk '/^volumes:/{f=1;next} /^[A-Za-z]/{f=0} f' "$compose")"
  for src in pgdata pnpm_store_v2 dev_v2_cache dev_v2_state dev_v2_config; do
    grep -qE "^  ${src}:" <<<"$top_volumes" || {
      echo "top-level volumes: missing named volume '$src'" >&2; return 1; }
  done
  for src in pnpm_store dev_state dev_cache; do
    if grep -qE "^  ${src}:[[:space:]]*$" <<<"$top_volumes"; then
      echo "top-level volumes: V1 rollback volume '$src' must be gone" >&2
      return 1
    fi
  done
}

@test "base compose declares no userns_mode keep-id; Podman overlay keeps it; rootless-Docker uses user 0:0" {
  local base="$REPO_ROOT/docker-compose.yml"
  local podman="$REPO_ROOT/docker-compose.podman.yml"
  local rootless="$REPO_ROOT/docker-compose.rootless-docker.yml"
  # Docker hosts inherit the base file and reject keep-id, so userns_mode must
  # live only in the Podman overlay.
  if grep -qE '^[[:space:]]*userns_mode:' "$base"; then
    echo "base docker-compose.yml must not declare userns_mode (Docker rejects keep-id):" >&2
    grep -nE '^[[:space:]]*userns_mode:' "$base" >&2
    return 1
  fi
  if grep -q 'keep-id' "$base"; then
    echo "base docker-compose.yml must not reference keep-id:" >&2
    return 1
  fi
  grep -qE '^[[:space:]]*userns_mode:[[:space:]]*keep-id[[:space:]]*$' "$podman" || {
    echo "docker-compose.podman.yml must declare userns_mode: keep-id" >&2
    return 1
  }
  grep -qE "^[[:space:]]*user:[[:space:]]*['\"]?0:0['\"]?[[:space:]]*$" "$rootless" || {
    echo "docker-compose.rootless-docker.yml must declare user: '0:0'" >&2
    return 1
  }
  if grep -q 'keep-id' "$rootless"; then
    echo "docker-compose.rootless-docker.yml must not reinstate keep-id:" >&2
    return 1
  fi
}

@test "W4-A: the canonical dev service publishes 9000/8000 through the canonical env names" {
  local compose="$REPO_ROOT/docker-compose.yml"
  local block pairs host_set container_set
  block="$(compose_service_block dev)"
  [ -n "$block" ] || { echo "docker-compose.yml: missing service block 'dev'" >&2; return 1; }
  # The disjoint-port rationale died with the second container: the canonical
  # env names and defaults are the only port hooks (no _PORT_V2 leftovers).
  grep -qF ':-9000}:9000' <<<"$block" || {
    echo "dev must publish host port 9000 env-overridable:" >&2; echo "$block" >&2; return 1; }
  grep -qF ':-8000}:8000' <<<"$block" || {
    echo "dev must publish host port 8000 env-overridable:" >&2; echo "$block" >&2; return 1; }
  # The dead :3000 mapping (PUBLISHING_PORT) must not come back.
  if grep -qF ':3000' <<<"$block"; then
    echo "dev must not publish or reference the dead port 3000:" >&2; echo "$block" >&2; return 1
  fi
  if grep -qE '_PORT_V2' <<<"$block"; then
    echo "dev must not carry a _PORT_V2 interpolation hook:" >&2; echo "$block" >&2; return 1
  fi
  # Shared postgres network.
  grep -qE '^[[:space:]]*-[[:space:]]*poetry-net[[:space:]]*$' <<<"$block" || {
    echo "dev must join the shared poetry-net network:" >&2; echo "$block" >&2; return 1; }
  # STRICT parse of every published mapping, compared as sets (vacuity guard
  # on an empty parse).
  pairs="$(compose_port_pairs dev)"
  [ -n "$pairs" ] || {
    echo "dev: parsed ZERO published port mappings (vacuity guard - ports: shape drifted)" >&2
    return 1
  }
  host_set="$(awk '{print $1}' <<<"$pairs" | sort -nu | paste -sd' ' -)"
  container_set="$(awk '{print $2}' <<<"$pairs" | sort -nu | paste -sd' ' -)"
  [ "$host_set" = "8000 9000" ] || {
    echo "dev host ports must be exactly {9000,8000}; parsed: {$host_set}" >&2
    return 1
  }
  [ "$container_set" = "8000 9000" ] || {
    echo "dev container ports must be exactly {9000,8000}; parsed: {$container_set}" >&2
    return 1
  }
}

@test "W4-A: the retired dev-v2 service, its v2 profile and the disjoint ports are gone" {
  local compose="$REPO_ROOT/docker-compose.yml"
  [ -z "$(compose_service_block dev-v2)" ] || {
    echo "docker-compose.yml still declares the retired dev-v2 service:" >&2
    compose_service_block dev-v2 >&2
    return 1
  }
  ! grep -qE '^[[:space:]]*profiles:' "$compose" || {
    echo "docker-compose.yml still carries a profiles: entry (the v2 profile must be gone):" >&2
    return 1
  }
  ! grep -qE '_PORT_V2|OPENCODE_VERSION_V2|OMO_VERSION_V2' "$compose" || {
    echo "docker-compose.yml still carries a _V2 interpolation variable:" >&2
    return 1
  }
  ! grep -qE '91[0-9]{2}:' "$compose" || {
    echo "docker-compose.yml still publishes a disjoint V2 host port:" >&2
    return 1
  }
}

@test "task 1.8: detector allowlist accepts poetry-dev, rejects poetry-dev-v2 and lookalikes" {
  local hdir="$BATS_TEST_TMPDIR/allowlist-host"
  # Guards (run first): an arbitrary hostname and a poetry-dev prefix
  # lookalike must stay rejected -- the detector is an explicit allowlist,
  # not a prefix match.
  plant_hostname "$hdir" "some-other-host"
  run is_in_dev_container
  [ "$status" -ne 0 ] || {
    echo "detector accepted arbitrary hostname some-other-host" >&2; return 1; }
  plant_hostname "$hdir" "poetry-dev-evil"
  run is_in_dev_container
  [ "$status" -ne 0 ] || {
    echo "detector accepted prefix lookalike poetry-dev-evil (prefix match, not allowlist)" >&2; return 1; }
  plant_hostname "$hdir" "poetry-dev"
  run is_in_dev_container
  [ "$status" -eq 0 ] || {
    echo "detector rejected the V1 hostname poetry-dev" >&2; return 1; }
  # INVARIANT: the retired hostname poetry-dev-v2 must stay rejected.
  plant_hostname "$hdir" "poetry-dev-v2"
  run is_in_dev_container
  [ "$status" -ne 0 ] || {
    echo "detector accepted the retired hostname poetry-dev-v2 (transitional allowance must be gone)" >&2
    return 1
  }
}
