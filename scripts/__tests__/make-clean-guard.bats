#!/usr/bin/env bats
# `make clean` confirmation guard (P-01, DIA-261119-cbjr W4-A2).
#
# `make clean` runs `compose down -v`, which always destroys the postgres data,
# the V2 state/cache volumes and the V1 rollback snapshot. The target therefore
# requires CLEAN_CONFIRM=1 and must refuse BEFORE any compose invocation.
#
# All engine calls go through the shared fake-engine harness (test-helper
# mock_docker): nothing is started, stopped, built or removed. The assertions
# read the recorded argv in $FAKE_DOCKER_LOG, so "compose was not invoked" and
# "compose down -v was invoked" are both observable facts.

load test-helper

# run_clean [VAR=value ...]: invoke `make clean` from the real repo with the
# selected engine pinned to the fake docker on PATH. The fake compose ships in
# the Makefile's engine adapter, so COMPOSE_ENGINE=docker is authoritative.
run_clean() {
  env COMPOSE_ENGINE=docker "$@" make -C "$REPO_ROOT" clean
}

setup() {
  mock_docker
  rm -f "$FAKE_DOCKER_LOG"
  unset CLEAN_CONFIRM
}

@test "clean guard: no CLEAN_CONFIRM -> non-zero, names all three destruction targets, compose never invoked" {
  run run_clean

  [ "$status" -ne 0 ] || {
    echo "make clean proceeded without CLEAN_CONFIRM=1" >&2
    echo "$output" >&2
    return 1
  }
  # All three destruction targets must be named, not just "volumes".
  assert_output_contains "postgres data volume (pgdata)"
  assert_output_contains "V2 state and cache volumes (dev_v2_state, dev_v2_cache, pnpm_store_v2)"
  assert_output_contains "V1 rollback snapshot volumes (pnpm_store, dev_state, dev_cache)"
  assert_output_contains "CLEAN_CONFIRM=1 make clean"
  # Refusal happens BEFORE compose: the fake engine log stays absent/empty.
  [ ! -s "$FAKE_DOCKER_LOG" ] || {
    echo "compose was invoked despite the refusal:" >&2
    cat "$FAKE_DOCKER_LOG" >&2
    return 1
  }
}

@test "clean guard: CLEAN_CONFIRM=0 -> still non-zero (only the literal 1 confirms)" {
  run run_clean CLEAN_CONFIRM=0

  [ "$status" -ne 0 ] || {
    echo "make clean accepted CLEAN_CONFIRM=0" >&2
    return 1
  }
  [ ! -s "$FAKE_DOCKER_LOG" ]
}

@test "clean guard: CLEAN_CONFIRM=1 -> proceeds and runs compose down -v through the adapter" {
  run run_clean CLEAN_CONFIRM=1

  assert_status 0
  # The recorded call proves the destructive command is the one executed, and
  # that it went through the engine adapter's native compose form (no bare
  # docker/podman invocation from the Makefile).
  assert_file_contains "$FAKE_DOCKER_LOG" "compose down -v"
}
