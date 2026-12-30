#!/usr/bin/env bash
# RED tests for concise default output (VERBOSE gate) in
# scripts/run-parallel-validators.sh and scripts/__tests__/bats-wrapper.sh,
# plus the VERBOSE Makefile wiring.
#
# Contract under test:
#   - run-parallel-validators default output (VERBOSE unset or 0) prints one
#     [PASS] summary line per passing validator, suppresses raw passing
#     output, reports suppressed warning counts for the validator that warned,
#     prints totals, and hints Set VERBOSE=1 for full validator output.
#   - Default failure output dumps only the failing validator output, delimited
#     by a [FAIL] header naming the command and an END marker line; passing
#     validator spam is not dumped.
#   - VERBOSE=1 or the --verbose argv flag prints raw output for ALL validators
#     and preserves exit status.
#   - bats-wrapper default quiet output suppresses per-test TAP lines for
#     passing suites and prints a concise summary with file count, tests passed
#     count, and elapsed seconds; failures print failing TAP and diagnostics
#     plus a VERBOSE=1 re-run hint; VERBOSE=1, --tap, and --formatter tap keep
#     raw TAP (and formatter flags are forwarded to bats).
#   - Makefile defines VERBOSE ?= 0, threads it into test-config, and documents
#     VERBOSE=1 in help/comment text.

load test-helper

HELPER="$REPO_ROOT/scripts/run-parallel-validators.sh"
WRAPPER="$REPO_ROOT/scripts/__tests__/bats-wrapper.sh"
MAKEFILE="$REPO_ROOT/Makefile"

fail_with_output() {
  local message="$1" text="${2:-}"
  echo "$message" >&2
  if [ -n "$text" ]; then
    echo "--- output ---" >&2
    printf '%s\n' "$text" >&2
  fi
  return 1
}

output_has_regex() {
  local text="$1" regex="$2"
  printf '%s\n' "$text" | grep -Eq -- "$regex"
}

assert_concise_success_output() {
  local out="$1" pass_count warn_lines warn_count assoc passed_lines summary_line
  pass_count="$(printf '%s\n' "$out" | grep -cF -- '[PASS]' || true)"
  [ "$pass_count" -eq 2 ] || fail_with_output "expected exactly 2 [PASS] summary lines, got $pass_count" "$out"

  output_has_regex "$out" '\[PASS\].*VALIDATOR_ALPHA|VALIDATOR_ALPHA.*\[PASS\]' \
    || fail_with_output "missing [PASS] summary line naming VALIDATOR_ALPHA" "$out"
  output_has_regex "$out" '\[PASS\].*VALIDATOR_BETA|VALIDATOR_BETA.*\[PASS\]' \
    || fail_with_output "missing [PASS] summary line naming VALIDATOR_BETA" "$out"

  warn_lines="$(printf '%s\n' "$out" | grep -Ei -- 'warnings?[[:space:]]+suppressed' || true)"
  [ -n "$warn_lines" ] || fail_with_output "missing suppressed-warning count line" "$out"
  warn_count="$(printf '%s\n' "$warn_lines" | wc -l | tr -d ' ')"
  [ "$warn_count" -eq 1 ] || fail_with_output "expected one suppressed-warning line, got $warn_count" "$out"
  output_has_regex "$warn_lines" '(^|[^0-9])2([^0-9]|$)' \
    || fail_with_output "suppressed-warning line does not report count 2" "$out"

  assoc="$(printf '%s\n' "$out" | awk '
    /VALIDATOR_ALPHA/ { last = "ALPHA" }
    /VALIDATOR_BETA/ { last = "BETA" }
    tolower($0) ~ /warnings?[[:space:]]+suppressed/ {
      print (last == "" ? "NONE" : last)
      found = 1
    }
    END { if (!found) print "NONE" }
  ')"
  [ "$assoc" = "ALPHA" ] || fail_with_output "suppressed-warning line is not associated with VALIDATOR_ALPHA" "$out"

  if printf '%s\n' "$out" | grep -F -- 'VALIDATOR_BETA' | grep -Eiq -- 'warnings?[[:space:]]+suppressed'; then
    fail_with_output "clean validator VALIDATOR_BETA unexpectedly shows warnings suppressed" "$out"
  fi

  passed_lines="$(printf '%s\n' "$out" | grep -Ei -- 'passed' || true)"
  [ -n "$passed_lines" ] || fail_with_output "missing totals line containing passed count" "$out"
  printf '%s\n' "$passed_lines" | grep -Eq -- '(^|[^0-9])2([^0-9]|$)' \
    || fail_with_output "totals line does not report 2 passed" "$out"

  printf '%s\n' "$out" | grep -Fq -- 'Set VERBOSE=1 for full validator output' \
    || fail_with_output "missing VERBOSE=1 hint on default success output" "$out"
}

first_line_number_matching() {
  local text="$1" regex="$2"
  printf '%s\n' "$text" | grep -nE -- "$regex" | head -1 | cut -d: -f1
}

make_wrapper_tree() {
  local tree="$BATS_TEST_TMPDIR/wrapper-tree"
  local tests_dir="$tree/scripts/__tests__"
  mkdir -p "$tests_dir" "$tree/.opencode/scripts"
  cp "$WRAPPER" "$tests_dir/bats-wrapper.sh"
  cp "$REPO_ROOT/scripts/context7-docs.mjs" "$tree/scripts/context7-docs.mjs"
  cp "$REPO_ROOT/scripts/context7-docs.mjs" "$tests_dir/context7-docs.mjs"

  cat > "$tests_dir/suite-a.bats" <<'SUITE'
#!/usr/bin/env bats
@test "passing one" { true; }
SUITE
  cat > "$tests_dir/suite-b.bats" <<'SUITE'
#!/usr/bin/env bats
@test "passing two" { true; }
SUITE
  echo "$tree"
}

install_fake_bats() {
  local bindir="$1"
  mkdir -p "$bindir"
  cat > "$bindir/bats" <<'FAKEBATS'
#!/usr/bin/env bash
if [ "${1:-}" = "--version" ]; then
  echo "Bats 1.14.0"
  exit 0
fi
printf '%s\n' "$@" >> "${FAKE_BATS_LOG:?FAKE_BATS_LOG not set}"
if [ "${FAKE_BATS_STREAM:-pass}" = "fail" ]; then
  printf '%s\n' '1..2'
  printf '%s\n' 'ok 1 passing one'
  printf '%s\n' 'not ok 2 failing test'
  printf '%s\n' '# (in test file test-suite.bats, line 5)'
  printf '%s\n' '# some diagnostic'
  exit "${FAKE_BATS_STATUS:-1}"
fi
printf '%s\n' '1..2'
printf '%s\n' 'ok 1 passing one'
printf '%s\n' 'ok 2 passing two'
exit "${FAKE_BATS_STATUS:-0}"
FAKEBATS
  chmod +x "$bindir/bats"
}

assert_wrapper_summary() {
  local out="$1" summary_line
  summary_line="$(printf '%s\n' "$out" | grep -E -- '[0-9]+[[:space:]]+files' | grep -E -- '[0-9]+[[:space:]]+tests' || true)"
  [ -n "$summary_line" ] || fail_with_output "missing concise summary line with file and test counts" "$out"
  printf '%s\n' "$summary_line" | grep -Eq -- '[0-9]+([.][0-9]+)?s([^A-Za-z]|$)' \
    || fail_with_output "concise summary line missing elapsed seconds" "$out"
}

assert_bats_log_has_formatter_tap() {
  local log="$1"
  [ -s "$log" ] || fail_with_output "fake bats argv log is empty or missing" ""
  awk '
    { lines[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++) {
        if (lines[i] == "--formatter=tap") exit 0
        if (lines[i] == "--formatter" && i < NR && lines[i + 1] == "tap") exit 0
      }
      exit 1
    }
  ' "$log"
}

@test "default concise mode (VERBOSE unset) summarizes passing validators and suppresses raw output" {
  local c1 c2
  c1=': VALIDATOR_ALPHA; printf "V1_""RAW_LINE_ONE\n"; printf "ok: ""spam\n"; printf "WARN: ""old warning\n" >&2; printf "warn: ""another\n" >&2; printf "V1_""RAW_LINE_TAIL\n"'
  c2=': VALIDATOR_BETA; printf "V2_""RAW_LINE_ONE\n"; printf "ok: ""spam\n"; printf "V2_""RAW_LINE_TAIL\n"'

  run env -u VERBOSE bash "$HELPER" "$c1" "$c2"

  assert_status 0
  assert_output_not_contains "ok: spam"
  assert_output_not_contains "WARN: old warning"
  assert_output_not_contains "warn: another"
  assert_output_not_contains "V1_RAW_LINE_ONE"
  assert_output_not_contains "V1_RAW_LINE_TAIL"
  assert_output_not_contains "V2_RAW_LINE_ONE"
  assert_output_not_contains "V2_RAW_LINE_TAIL"
  assert_concise_success_output "$output"
}

@test "default concise mode (VERBOSE=0) summarizes passing validators and suppresses raw output" {
  local c1 c2
  c1=': VALIDATOR_ALPHA; printf "V1_""RAW_LINE_ONE\n"; printf "ok: ""spam\n"; printf "WARN: ""old warning\n" >&2; printf "warn: ""another\n" >&2; printf "V1_""RAW_LINE_TAIL\n"'
  c2=': VALIDATOR_BETA; printf "V2_""RAW_LINE_ONE\n"; printf "ok: ""spam\n"; printf "V2_""RAW_LINE_TAIL\n"'

  run env VERBOSE=0 bash "$HELPER" "$c1" "$c2"

  assert_status 0
  assert_output_not_contains "ok: spam"
  assert_output_not_contains "WARN: old warning"
  assert_output_not_contains "warn: another"
  assert_output_not_contains "V1_RAW_LINE_ONE"
  assert_output_not_contains "V1_RAW_LINE_TAIL"
  assert_output_not_contains "V2_RAW_LINE_ONE"
  assert_output_not_contains "V2_RAW_LINE_TAIL"
  assert_concise_success_output "$output"
}

@test "default concise failure mode dumps only failing output delimited and preserves status" {
  local c1 c2 header_line stdout_line stderr_line end_line
  c1=': VALIDATOR_FAILING; printf "FAIL_""STDOUT_LINE\n"; printf "FAIL_""STDERR_LINE\n" >&2; exit 7'
  c2=': VALIDATOR_PASSING; printf "ok: ""spam\n"; printf "PASSING_""SPAM_LINE\n"'

  run env VERBOSE=0 bash "$HELPER" "$c1" "$c2"

  assert_status 7
  assert_output_contains "FAIL_STDOUT_LINE"
  assert_output_contains "FAIL_STDERR_LINE"
  assert_output_not_contains "ok: spam"
  assert_output_not_contains "PASSING_SPAM_LINE"

  header_line="$(first_line_number_matching "$output" '\[FAIL\].*VALIDATOR_FAILING|VALIDATOR_FAILING.*\[FAIL\]')"
  stdout_line="$(first_line_number_matching "$output" 'FAIL_STDOUT_LINE')"
  stderr_line="$(first_line_number_matching "$output" 'FAIL_STDERR_LINE')"
  end_line="$(first_line_number_matching "$output" '(^|[^A-Za-z])[Ee][Nn][Dd]([^A-Za-z]|$)')"

  [ -n "$header_line" ] || fail_with_output "missing [FAIL] header naming VALIDATOR_FAILING" "$output"
  [ -n "$stdout_line" ] || fail_with_output "missing failing stdout line" "$output"
  [ -n "$stderr_line" ] || fail_with_output "missing failing stderr line" "$output"
  [ -n "$end_line" ] || fail_with_output "missing END marker line after failing output" "$output"

  [ "$header_line" -lt "$stdout_line" ] && [ "$header_line" -lt "$stderr_line" ] \
    || fail_with_output "FAIL header does not precede failing output lines" "$output"
  [ "$end_line" -gt "$stdout_line" ] && [ "$end_line" -gt "$stderr_line" ] \
    || fail_with_output "END marker line does not follow failing output lines" "$output"
}

@test "VERBOSE=1 prints raw output of all validators and preserves failing status" {
  local c1 c2 c3
  c1='printf "VERBOSE_PASS_ALPHA\n"'
  c2='printf "VERBOSE_FAIL_OUT\n"; printf "VERBOSE_FAIL_ERR\n" >&2; exit 7'
  c3='printf "VERBOSE_PASS_BETA\n"'

  run env VERBOSE=1 bash "$HELPER" "$c1" "$c2" "$c3"

  assert_status 7
  assert_output_contains "VERBOSE_PASS_ALPHA"
  assert_output_contains "VERBOSE_FAIL_OUT"
  assert_output_contains "VERBOSE_FAIL_ERR"
  assert_output_contains "VERBOSE_PASS_BETA"
}

@test "--verbose argv flag prints raw output of all validators and preserves failing status" {
  local c1 c2 c3
  c1='printf "FLAG_PASS_ALPHA\n"'
  c2='printf "FLAG_FAIL_OUT\n"; printf "FLAG_FAIL_ERR\n" >&2; exit 9'
  c3='printf "FLAG_PASS_BETA\n"'

  run env -u VERBOSE bash "$HELPER" --verbose "$c1" "$c2" "$c3"

  assert_status 9
  assert_output_contains "FLAG_PASS_ALPHA"
  assert_output_contains "FLAG_FAIL_OUT"
  assert_output_contains "FLAG_FAIL_ERR"
  assert_output_contains "FLAG_PASS_BETA"
}

@test "bats-wrapper default quiet mode (VERBOSE unset) hides TAP and prints concise summary" {
  local tree wrapper fakebin
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin"
  install_fake_bats "$fakebin"
  FAKE_BATS_LOG="$BATS_TEST_TMPDIR/bats-args-quiet-unset.log"
  export FAKE_BATS_LOG

  run env -u VERBOSE PATH="$fakebin:$PATH" bash "$wrapper"

  assert_status 0
  assert_output_not_contains "ok 1 "
  assert_output_not_contains "ok 2 "
  assert_wrapper_summary "$output"
}

@test "bats-wrapper default quiet mode (VERBOSE=0) hides TAP and prints concise summary" {
  local tree wrapper fakebin
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin-zero"
  install_fake_bats "$fakebin"
  FAKE_BATS_LOG="$BATS_TEST_TMPDIR/bats-args-quiet-zero.log"
  export FAKE_BATS_LOG

  run env VERBOSE=0 PATH="$fakebin:$PATH" bash "$wrapper"

  assert_status 0
  assert_output_not_contains "ok 1 "
  assert_output_not_contains "ok 2 "
  assert_wrapper_summary "$output"
}

@test "bats-wrapper default quiet failure shows failing TAP, diagnostics, and rerun hint" {
  local tree wrapper fakebin
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin-fail"
  install_fake_bats "$fakebin"
  FAKE_BATS_LOG="$BATS_TEST_TMPDIR/bats-args-quiet-fail.log"
  export FAKE_BATS_LOG
  FAKE_BATS_STREAM=fail
  export FAKE_BATS_STREAM
  FAKE_BATS_STATUS=1
  export FAKE_BATS_STATUS

  run env -u VERBOSE PATH="$fakebin:$PATH" bash "$wrapper"

  [ "$status" -ne 0 ] || fail_with_output "expected non-zero status for failing TAP stream" "$output"
  assert_output_contains "not ok 2"
  assert_output_contains "# (in test file"
  assert_output_contains "# some diagnostic"
  assert_output_not_contains "ok 1 "

  assert_output_contains "VERBOSE=1"
  output_has_regex "$output" '(re-?run|rerun).*(fail|file)|(fail|file).*(re-?run|rerun)' \
    || fail_with_output "failure output missing re-run failing file hint" "$output"
}

@test "bats-wrapper VERBOSE=1 prints raw TAP lines" {
  local tree wrapper fakebin
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin-verbose"
  install_fake_bats "$fakebin"
  FAKE_BATS_LOG="$BATS_TEST_TMPDIR/bats-args-verbose.log"
  export FAKE_BATS_LOG

  run env VERBOSE=1 PATH="$fakebin:$PATH" bash "$wrapper"

  assert_status 0
  assert_output_contains "ok 1 "
  assert_output_contains "ok 2 "
}

@test "bats-wrapper --tap prints raw TAP lines" {
  local tree wrapper fakebin
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin-tap"
  install_fake_bats "$fakebin"
  FAKE_BATS_LOG="$BATS_TEST_TMPDIR/bats-args-tap.log"
  export FAKE_BATS_LOG

  run env -u VERBOSE PATH="$fakebin:$PATH" bash "$wrapper" --tap

  assert_status 0
  assert_output_contains "ok 1 "
  assert_output_contains "ok 2 "
}

@test "bats-wrapper --formatter tap forwards formatter flag and prints raw TAP" {
  local tree wrapper fakebin
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin-formatter-space"
  install_fake_bats "$fakebin"
  FAKE_BATS_LOG="$BATS_TEST_TMPDIR/bats-args-formatter-space.log"
  export FAKE_BATS_LOG

  run env -u VERBOSE PATH="$fakebin:$PATH" bash "$wrapper" --formatter tap

  assert_status 0
  assert_output_contains "ok 1 "
  assert_output_contains "ok 2 "
  assert_bats_log_has_formatter_tap "$FAKE_BATS_LOG" \
    || fail_with_output "fake bats argv log does not contain forwarded --formatter tap" "$(cat "$FAKE_BATS_LOG")"
}

@test "bats-wrapper --formatter=tap forwards formatter flag and prints raw TAP" {
  local tree wrapper fakebin
  tree="$(make_wrapper_tree)"
  wrapper="$tree/scripts/__tests__/bats-wrapper.sh"
  fakebin="$BATS_TEST_TMPDIR/fakebin-formatter-equals"
  install_fake_bats "$fakebin"
  FAKE_BATS_LOG="$BATS_TEST_TMPDIR/bats-args-formatter-equals.log"
  export FAKE_BATS_LOG

  run env -u VERBOSE PATH="$fakebin:$PATH" bash "$wrapper" --formatter=tap

  assert_status 0
  assert_output_contains "ok 1 "
  assert_output_contains "ok 2 "
  assert_bats_log_has_formatter_tap "$FAKE_BATS_LOG" \
    || fail_with_output "fake bats argv log does not contain forwarded --formatter=tap" "$(cat "$FAKE_BATS_LOG")"
}

@test "Makefile defines VERBOSE default, threads it into test-config, and documents VERBOSE=1" {
  assert_file_contains "$MAKEFILE" "VERBOSE ?= 0"

  run make -C "$REPO_ROOT" -n test-config
  assert_status 0
  output_has_regex "$output" 'VERBOSE=0.*run-parallel-validators\.sh' \
    || fail_with_output "test-config dry run does not schedule VERBOSE=0 for run-parallel-validators.sh" "$output"

  run make -C "$REPO_ROOT" -n test-config VERBOSE=1
  assert_status 0
  output_has_regex "$output" 'VERBOSE=1.*run-parallel-validators\.sh' \
    || fail_with_output "test-config VERBOSE=1 dry run does not schedule VERBOSE=1 for run-parallel-validators.sh" "$output"

  grep -Eq '^[[:space:]]*(#|@?echo).*VERBOSE=1' "$MAKEFILE" \
    || fail_with_output "Makefile help/comment does not mention VERBOSE=1" ""
}
