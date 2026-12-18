#!/usr/bin/env bats
# RED tests for parallel test-shell support in
# scripts/__tests__/bats-wrapper.sh (DIA-261218-scee).
#
# Contract under test:
#   - Default full run with GNU parallel available invokes bats with
#     `--jobs <N>` (N = nproc when BATS_JOBS is unset) and
#     `--no-parallelize-within-files`, passing file-level `.bats` targets
#     including the marker suite (no directory target).
#   - BATS_JOBS=4 passes `--jobs 4` and the sequential-intra-file flag.
#   - BATS_JOBS=1 falls back to serial: no `--jobs` and no
#     `--no-parallelize-within-files`.
#   - GNU parallel absent from PATH falls back to serial: no `--jobs`.
#   - A fake `bats` records argv and exits 0, so tests never recurse into real
#     suites.

load test-helper

WRAPPER="$REPO_ROOT/scripts/__tests__/bats-wrapper.sh"

make_wrapper_tree() {
  local tree="$BATS_TEST_TMPDIR/wrapper-tree"
  local tests_dir="$tree/scripts/__tests__"
  mkdir -p "$tests_dir" "$tree/.opencode/scripts"
  cp "$WRAPPER" "$tests_dir/bats-wrapper.sh"
  cp "$REPO_ROOT/scripts/context7-docs.mjs" "$tree/scripts/context7-docs.mjs"
  cp "$REPO_ROOT/scripts/context7-docs.mjs" "$tests_dir/context7-docs.mjs"

  cat > "$tests_dir/parallel-marker-suite.bats" <<'SUITE'
#!/usr/bin/env bats
@test "marker suite must be passed as a file-level target" { false; }
SUITE
  cat > "$tests_dir/other-suite.bats" <<'SUITE'
#!/usr/bin/env bats
@test "second stand-in suite" { true; }
SUITE
  echo "$tree"
}

install_fake_bats() {
  local bindir="$1"
  mkdir -p "$bindir"
  cat > "$bindir/bats" <<'FAKEBATS'
#!/usr/bin/env bash
if [ "${1:-}" = "--version" ]; then
  echo "Bats 1.11.0"
  exit 0
fi
printf '%s\n' "$@" >> "${FAKE_BATS_LOG:?FAKE_BATS_LOG not set}"
exit 0
FAKEBATS
  chmod +x "$bindir/bats"
}

install_fake_bats_and_parallel() {
  local bindir="$1"
  install_fake_bats "$bindir"
  cat > "$bindir/parallel" <<'FAKEPARALLEL'
#!/usr/bin/env bash
case "${1:-}" in
  --version) echo "GNU parallel 20240222" ;;
  --help) echo "GNU parallel fake" ;;
esac
exit 0
FAKEPARALLEL
  chmod +x "$bindir/parallel"
}

# bats_log_has_jobs <log> <expected>: true when the recorded bats argv has
# `--jobs <expected>` (or `--jobs=<expected>`). Values after `--jobs` are
# skipped by target parsing below.
bats_log_has_jobs() {
  local log="$1" expected="$2"
  awk -v want="$expected" '
    {
      if (expect_next) {
        if ($0 == want) found = 1
        expect_next = 0
        next
      }
      if ($0 == "--jobs") { expect_next = 1; next }
      if (index($0, "--jobs=") == 1 && substr($0, 8) == want) found = 1
    }
    END { exit(found ? 0 : 1) }
  ' "$log"
}

bats_log_has_any_jobs_flag() {
  grep -Eq -- '^--jobs(=|$)' "$1"
}

# bats_targets_from_log <log>: prints non-flag target arguments, skipping the
# value that follows `--jobs`.
bats_targets_from_log() {
  awk '
    {
      if (skip_next) { skip_next = 0; next }
      if ($0 == "--jobs") { skip_next = 1; next }
      if ($0 ~ /^-/) next
      print
    }
  ' "$1"
}

assert_file_level_bats_targets() {
  local log="$1" targets target
  targets="$(bats_targets_from_log "$log")"
  printf '%s\n' "$targets" | grep -Fq -- "parallel-marker-suite.bats" || {
    echo "missing file-level marker suite target in bats argv:" >&2
    cat "$log" >&2
    return 1
  }
  printf '%s\n' "$targets" | grep -Fq -- "other-suite.bats" || {
    echo "missing second file-level .bats target in bats argv:" >&2
    cat "$log" >&2
    return 1
  }
  while IFS= read -r target; do
    [ -n "$target" ] || continue
    case "$target" in
      *.bats)
        [ -f "$target" ] || {
          echo "bats .bats target does not exist: $target" >&2
          return 1
        }
        ;;
      *)
        echo "expected file-level .bats target, got: $target" >&2
        cat "$log" >&2
        return 1
        ;;
    esac
  done <<<"$targets"
}

@test "full run with GNU parallel passes --jobs <nproc> and --no-parallelize-within-files over file targets" {
  local tree wrapper fakebin expected_jobs
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin"
  install_fake_bats_and_parallel "$fakebin"
  FAKE_BATS_LOG="$BATS_TEST_TMPDIR/bats-args.log"
  export FAKE_BATS_LOG
  expected_jobs="$(nproc)"

  run env PATH="$fakebin:$PATH" bash "$wrapper"

  assert_status 0
  assert_file_exists "$FAKE_BATS_LOG"
  bats_log_has_jobs "$FAKE_BATS_LOG" "$expected_jobs" || {
    echo "expected --jobs $expected_jobs in bats argv" >&2
    cat "$FAKE_BATS_LOG" >&2
    return 1
  }
  assert_file_contains "$FAKE_BATS_LOG" "--no-parallelize-within-files"
  assert_file_level_bats_targets "$FAKE_BATS_LOG"
}

@test "BATS_JOBS=4 overrides the job count and keeps sequential-intra-file execution" {
  local tree wrapper fakebin
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin"
  install_fake_bats_and_parallel "$fakebin"
  FAKE_BATS_LOG="$BATS_TEST_TMPDIR/bats-args.log"
  export FAKE_BATS_LOG

  run env PATH="$fakebin:$PATH" BATS_JOBS=4 bash "$wrapper"

  assert_status 0
  assert_file_exists "$FAKE_BATS_LOG"
  bats_log_has_jobs "$FAKE_BATS_LOG" 4 || {
    echo "expected --jobs 4 in bats argv" >&2
    cat "$FAKE_BATS_LOG" >&2
    return 1
  }
  assert_file_contains "$FAKE_BATS_LOG" "--no-parallelize-within-files"
  assert_file_level_bats_targets "$FAKE_BATS_LOG"
}

@test "BATS_JOBS=1 falls back to serial with no --jobs or sequential-intra-file flag" {
  local tree wrapper fakebin
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin"
  install_fake_bats_and_parallel "$fakebin"
  FAKE_BATS_LOG="$BATS_TEST_TMPDIR/bats-args.log"
  export FAKE_BATS_LOG

  run env PATH="$fakebin:$PATH" BATS_JOBS=1 bash "$wrapper"

  assert_status 0
  assert_file_exists "$FAKE_BATS_LOG"
  [ -s "$FAKE_BATS_LOG" ] || {
    echo "expected bats to be invoked in serial fallback" >&2
    return 1
  }
  if bats_log_has_any_jobs_flag "$FAKE_BATS_LOG"; then
    echo "serial fallback unexpectedly passed --jobs" >&2
    cat "$FAKE_BATS_LOG" >&2
    return 1
  fi
  if grep -Fq -- "--no-parallelize-within-files" "$FAKE_BATS_LOG"; then
    echo "serial fallback unexpectedly passed --no-parallelize-within-files" >&2
    cat "$FAKE_BATS_LOG" >&2
    return 1
  fi
}

@test "GNU parallel absent from PATH falls back to serial with no --jobs flag" {
  local tree wrapper minbin tool p bash_bin
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  minbin="$BATS_TEST_TMPDIR/minbin"
  mkdir -p "$minbin"
  bash_bin="$(type -P bash || true)"

  # Minimal sandbox PATH: ordinary tools plus a fake bats, deliberately no
  # parallel (even though the host has /usr/bin/parallel).
  sed "s|^#!.*|#!$bash_bin|" > "$minbin/bats" <<'FAKEBATS'
#!/usr/bin/env bash
if [ "${1:-}" = "--version" ]; then
  echo "Bats 1.11.0"
  exit 0
fi
printf '%s\n' "$@" >> "${FAKE_BATS_LOG:?FAKE_BATS_LOG not set}"
exit 0
FAKEBATS
  chmod +x "$minbin/bats"
  for tool in bash sh env node find dirname basename nproc getconf cat sed grep head tail tr sort uniq wc cut awk mktemp mkdir rm cp mv chmod git readlink; do
    p="$(type -P "$tool" || true)"
    [ -n "$p" ] && ln -s "$p" "$minbin/$tool"
  done
  if [ -e "$minbin/parallel" ]; then
    echo "test setup error: parallel leaked into minimal PATH sandbox" >&2
    return 1
  fi

  FAKE_BATS_LOG="$BATS_TEST_TMPDIR/bats-args.log"
  export FAKE_BATS_LOG

  run env PATH="$minbin" "$bash_bin" "$wrapper"

  assert_status 0
  assert_file_exists "$FAKE_BATS_LOG"
  [ -s "$FAKE_BATS_LOG" ] || {
    echo "expected bats to be invoked in serial fallback" >&2
    return 1
  }
  if bats_log_has_any_jobs_flag "$FAKE_BATS_LOG"; then
    echo "serial fallback unexpectedly passed --jobs" >&2
    cat "$FAKE_BATS_LOG" >&2
    return 1
  fi
  if grep -Fq -- "--no-parallelize-within-files" "$FAKE_BATS_LOG"; then
    echo "serial fallback unexpectedly passed --no-parallelize-within-files" >&2
    cat "$FAKE_BATS_LOG" >&2
    return 1
  fi
}

@test "non-GNU parallel or failing version probe falls back to serial" {
  local tree wrapper variant fakebin log
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"

  for variant in non_gnu failing; do
    fakebin="$BATS_TEST_TMPDIR/fakebin-$variant"
    install_fake_bats "$fakebin"
    if [ "$variant" = "non_gnu" ]; then
      cat > "$fakebin/parallel" <<'FAKEPARALLEL'
#!/usr/bin/env bash
case "${1:-}" in
  --version) echo "parallel 20240122 (moreutils-like)" ;;
esac
exit 0
FAKEPARALLEL
    else
      cat > "$fakebin/parallel" <<'FAKEPARALLEL'
#!/usr/bin/env bash
exit 1
FAKEPARALLEL
    fi
    chmod +x "$fakebin/parallel"
    log="$BATS_TEST_TMPDIR/bats-args-$variant.log"
    FAKE_BATS_LOG="$log"
    export FAKE_BATS_LOG

    run env PATH="$fakebin:$PATH" bash "$wrapper"

    assert_status 0
    [ -s "$log" ] || {
      echo "expected bats serial invocation for $variant parallel" >&2
      return 1
    }
    if bats_log_has_any_jobs_flag "$log"; then
      echo "non-GNU parallel ($variant) unexpectedly passed --jobs" >&2
      cat "$log" >&2
      return 1
    fi
    if grep -Fq -- "--no-parallelize-within-files" "$log"; then
      echo "non-GNU parallel ($variant) unexpectedly passed within-files flag" >&2
      cat "$log" >&2
      return 1
    fi
  done
}

@test "GNU-parallel-printing version probe that exits non-zero falls back to serial" {
  local tree wrapper fakebin log
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin-probe-nonzero"
  install_fake_bats "$fakebin"
  cat > "$fakebin/parallel" <<'FAKEPARALLEL'
#!/usr/bin/env bash
echo "GNU parallel 20240222"
exit 1
FAKEPARALLEL
  chmod +x "$fakebin/parallel"
  log="$BATS_TEST_TMPDIR/bats-args-probe-nonzero.log"
  FAKE_BATS_LOG="$log"
  export FAKE_BATS_LOG

  run env PATH="$fakebin:$PATH" bash "$wrapper"

  assert_status 0
  [ -s "$log" ] || {
    echo "expected bats serial invocation for non-zero GNU-printing probe" >&2
    return 1
  }
  if bats_log_has_any_jobs_flag "$log"; then
    echo "non-zero version probe unexpectedly passed --jobs" >&2
    cat "$log" >&2
    return 1
  fi
  if grep -Fq -- "--no-parallelize-within-files" "$log"; then
    echo "non-zero version probe unexpectedly passed within-files flag" >&2
    cat "$log" >&2
    return 1
  fi
}

@test "invalid or overlong BATS_JOBS values fall back to serial without aborting" {
  local tree wrapper fakebin bad idx log
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin"
  install_fake_bats_and_parallel "$fakebin"
  idx=0
  for bad in abc 0 0000004 999999999999999999999 2048; do
    idx=$((idx + 1))
    log="$BATS_TEST_TMPDIR/bats-args-bad-$idx.log"
    FAKE_BATS_LOG="$log"
    export FAKE_BATS_LOG

    run env PATH="$fakebin:$PATH" BATS_JOBS="$bad" bash "$wrapper"

    assert_status 0
    [ -s "$log" ] || {
      echo "expected bats serial invocation for BATS_JOBS='$bad'" >&2
      return 1
    }
    if bats_log_has_any_jobs_flag "$log"; then
      echo "BATS_JOBS='$bad' unexpectedly passed --jobs" >&2
      cat "$log" >&2
      return 1
    fi
    if grep -Fq -- "--no-parallelize-within-files" "$log"; then
      echo "BATS_JOBS='$bad' unexpectedly passed within-files flag" >&2
      cat "$log" >&2
      return 1
    fi
  done
}

@test "default run passes sorted explicit .bats file targets" {
  local tree wrapper fakebin log expected actual
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin"
  install_fake_bats_and_parallel "$fakebin"
  log="$BATS_TEST_TMPDIR/bats-args.log"
  FAKE_BATS_LOG="$log"
  export FAKE_BATS_LOG

  run env PATH="$fakebin:$PATH" bash "$wrapper"

  assert_status 0
  expected="$(printf '%s\n%s\n' \
    "$tree/scripts/__tests__/other-suite.bats" \
    "$tree/scripts/__tests__/parallel-marker-suite.bats")"
  actual="$(bats_targets_from_log "$log")"
  [ "$actual" = "$expected" ] || {
    echo "default bats targets are not sorted deterministically" >&2
    printf '%s\n' "expected:" "$expected" "actual:" "$actual" >&2
    return 1
  }
}

@test "--quick passes parallel args for the selected explicit suite" {
  local tree wrapper fakebin log expected_jobs
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin"
  install_fake_bats_and_parallel "$fakebin"
  log="$BATS_TEST_TMPDIR/bats-args-quick.log"
  FAKE_BATS_LOG="$log"
  export FAKE_BATS_LOG
  expected_jobs="$(nproc)"

  run env PATH="$fakebin:$PATH" bash "$wrapper" --quick other-suite

  assert_status 0
  bats_log_has_jobs "$log" "$expected_jobs" || {
    echo "quick mode missing --jobs $expected_jobs" >&2
    cat "$log" >&2
    return 1
  }
  assert_file_contains "$log" "--no-parallelize-within-files"
  assert_file_contains "$log" "other-suite.bats"
  if grep -Fq -- "parallel-marker-suite.bats" "$log"; then
    echo "quick mode unexpectedly selected non-requested suite" >&2
    cat "$log" >&2
    return 1
  fi
}

@test "--filter passes parallel args for matching suites only" {
  local tree wrapper fakebin log expected_jobs
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin"
  install_fake_bats_and_parallel "$fakebin"
  log="$BATS_TEST_TMPDIR/bats-args-filter.log"
  FAKE_BATS_LOG="$log"
  export FAKE_BATS_LOG
  expected_jobs="$(nproc)"

  run env PATH="$fakebin:$PATH" bash "$wrapper" --filter other

  assert_status 0
  bats_log_has_jobs "$log" "$expected_jobs" || {
    echo "filter mode missing --jobs $expected_jobs" >&2
    cat "$log" >&2
    return 1
  }
  assert_file_contains "$log" "--no-parallelize-within-files"
  assert_file_contains "$log" "other-suite.bats"
  if grep -Fq -- "parallel-marker-suite.bats" "$log"; then
    echo "filter mode unexpectedly selected non-matching suite" >&2
    cat "$log" >&2
    return 1
  fi
}
