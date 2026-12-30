#!/usr/bin/env bats
# RED tests for scripts/run-parallel-validators.sh (DIA-261218-scee).
#
# Contract under test:
#   - The helper takes commands as separate argv strings and runs them
#     concurrently.
#   - Each command's stdout+stderr is captured and the whole buffer is printed
#     in argv order (deterministic, non-interleaved).
#   - A failing command still yields all buffers and the helper exits with the
#     failing command's exact status.
#   - The test-config Makefile recipe wires bash validators AND node suites
#     through the helper while keeping the existing command strings.

load test-helper

HELPER="$REPO_ROOT/scripts/run-parallel-validators.sh"

token_line() {
  printf '%s\n' "$1" | grep -nF -- "$2" | head -1 | cut -d: -f1
}

assert_tokens_exist() {
  local output="$1"; shift
  local token line
  for token in "$@"; do
    line="$(token_line "$output" "$token" || true)"
    [ -n "$line" ] || {
      echo "missing output token: $token" >&2
      printf '%s\n' "$output" >&2
      return 1
    }
  done
}

@test "helper prints each command's buffered stdout+stderr grouped in argv order" {
  local c1 c2 output out1 err1 end1 out2 err2 end2 max1 min2
  c1='printf "CMD1_OUT\n"; printf "CMD1_ERR\n" >&2; sleep 0.2; printf "CMD1_END\n"'
  c2='printf "CMD2_OUT\n"; printf "CMD2_ERR\n" >&2; sleep 0.1; printf "CMD2_END\n"'

  run env VERBOSE=1 bash "$HELPER" "$c1" "$c2"

  assert_status 0
  assert_tokens_exist "$output" CMD1_OUT CMD1_ERR CMD1_END CMD2_OUT CMD2_ERR CMD2_END

  out1="$(token_line "$output" CMD1_OUT || true)"
  err1="$(token_line "$output" CMD1_ERR || true)"
  end1="$(token_line "$output" CMD1_END || true)"
  out2="$(token_line "$output" CMD2_OUT || true)"
  err2="$(token_line "$output" CMD2_ERR || true)"
  end2="$(token_line "$output" CMD2_END || true)"

  max1=0
  for token in "$out1" "$err1" "$end1"; do
    [ "$token" -gt "$max1" ] && max1="$token"
  done
  min2=999999
  for token in "$out2" "$err2" "$end2"; do
    [ "$token" -lt "$min2" ] && min2="$token"
  done
  [ "$max1" -lt "$min2" ] || {
    echo "command outputs are not grouped in argv order" >&2
    printf '%s\n' "$output" >&2
    return 1
  }
}

@test "helper runs commands concurrently rather than serially" {
  local dir dw c1 c2
  dir="$BATS_TEST_TMPDIR/barrier"
  dw="$BATS_TEST_TMPDIR"
  mkdir -p "$dir"
  export BARRIER_DIR="$dir"

  cat > "$dw/cmd1.sh" <<'EOF'
#!/usr/bin/env bash
touch "$BARRIER_DIR/one"
i=0
while [ ! -e "$BARRIER_DIR/two" ] && [ "$i" -lt 100 ]; do
  sleep 0.02
  i=$((i + 1))
done
if [ ! -e "$BARRIER_DIR/two" ]; then
  echo 'CMD1_BLOCKED'
  exit 9
fi
echo 'CMD1_OK'
EOF
  cat > "$dw/cmd2.sh" <<'EOF'
#!/usr/bin/env bash
touch "$BARRIER_DIR/two"
i=0
while [ ! -e "$BARRIER_DIR/one" ] && [ "$i" -lt 100 ]; do
  sleep 0.02
  i=$((i + 1))
done
if [ ! -e "$BARRIER_DIR/one" ]; then
  echo 'CMD2_BLOCKED'
  exit 9
fi
echo 'CMD2_OK'
EOF
  printf -v c1 'bash %q' "$dw/cmd1.sh"
  printf -v c2 'bash %q' "$dw/cmd2.sh"

  run env VERBOSE=1 timeout 5 bash "$HELPER" "$c1" "$c2"

  assert_status 0
  assert_output_contains "CMD1_OK"
  assert_output_contains "CMD2_OK"
}

@test "helper prints all buffers in argv order and exits with exact failing status 7" {
  local c1 c2 output fail_line ok_line
  c1='printf "FAIL7_OUT\n"; printf "FAIL7_ERR\n" >&2; sleep 0.05; exit 7'
  c2='printf "OK_OUT\n"; exit 0'

  run env VERBOSE=1 bash "$HELPER" "$c1" "$c2"

  assert_status 7
  assert_tokens_exist "$output" FAIL7_OUT FAIL7_ERR OK_OUT
  fail_line="$(token_line "$output" FAIL7_OUT || true)"
  ok_line="$(token_line "$output" OK_OUT || true)"
  [ "$fail_line" -lt "$ok_line" ] || {
    echo "failing command output did not precede second command output" >&2
    printf '%s\n' "$output" >&2
    return 1
  }
}

@test "helper single failing command propagates its exit status" {
  run bash "$HELPER" 'printf "SINGLE_OUT\n"; printf "SINGLE_ERR\n" >&2; exit 5'

  assert_status 5
  assert_output_contains "SINGLE_OUT"
  assert_output_contains "SINGLE_ERR"
}

@test "helper all-success returns 0 and prints outputs in argv order" {
  local a_line b_line
  run env VERBOSE=1 bash "$HELPER" 'printf "A_OUT\n"' 'printf "B_OUT\n"'

  assert_status 0
  assert_output_contains "A_OUT"
  assert_output_contains "B_OUT"
  a_line="$(token_line "$output" A_OUT || true)"
  b_line="$(token_line "$output" B_OUT || true)"
  [ "$a_line" -lt "$b_line" ] || {
    echo "successful command outputs are not in argv order" >&2
    printf '%s\n' "$output" >&2
    return 1
  }
}

@test "helper orders multiple failures by argv and returns first failing status" {
  local c1 c2 c3 m1_last m2_first m2_last m3_first
  c1='printf "M1_START\n"; sleep 0.2; printf "M1_END\n"; exit 7'
  c2='printf "M2_START\n"; sleep 0.02; printf "M2_END\n"; exit 9'
  c3='printf "M3_START\n"; sleep 0.08; printf "M3_END\n"; exit 0'

  run env VERBOSE=1 bash "$HELPER" "$c1" "$c2" "$c3"

  assert_status 7
  m1_last="$(token_line "$output" M1_END || true)"
  m2_first="$(token_line "$output" M2_START || true)"
  m2_last="$(token_line "$output" M2_END || true)"
  m3_first="$(token_line "$output" M3_START || true)"
  if [ -z "$m1_last" ] || [ -z "$m2_first" ] || [ -z "$m2_last" ] || [ -z "$m3_first" ]; then
    echo "missing output tokens for multi-failure ordering" >&2
    printf '%s\n' "$output" >&2
    return 1
  fi
  [ "$m1_last" -lt "$m2_first" ] && [ "$m2_last" -lt "$m3_first" ] || {
    echo "buffers are not grouped in argv order" >&2
    printf '%s\n' "$output" >&2
    return 1
  }
  assert_output_contains "M3_END"
}

@test "helper removes its temp dir after success and failure" {
  local root
  root="$BATS_TEST_TMPDIR/tmp-root"
  mkdir -p "$root"

  run env TMPDIR="$root" bash "$HELPER" 'printf "OK_OUT\n"'
  assert_status 0
  [ -z "$(ls -A "$root")" ] || {
    echo "temp leftovers after successful run: $(ls -A "$root")" >&2
    return 1
  }

  run env TMPDIR="$root" bash "$HELPER" 'printf "FAIL_OUT\n"; exit 3'
  assert_status 3
  [ -z "$(ls -A "$root")" ] || {
    echo "temp leftovers after failing run: $(ls -A "$root")" >&2
    return 1
  }
}

@test "helper TERM trap kills running validators and removes temp dir" {
  local root childfile helper_pid child_pid status i
  root="$BATS_TEST_TMPDIR/tmp-sig"
  childfile="$BATS_TEST_TMPDIR/child.pid"
  mkdir -p "$root"

  env TMPDIR="$root" CHILD_PID_FILE="$childfile" bash "$HELPER" \
    'printf "%s\n" "$$" > "$CHILD_PID_FILE"; exec sleep 30' &
  helper_pid=$!
  i=0
  while [ ! -s "$childfile" ] && [ "$i" -lt 100 ]; do
    sleep 0.05
    i=$((i + 1))
  done
  if [ ! -s "$childfile" ]; then
    kill -TERM "$helper_pid" 2>/dev/null || true
    wait "$helper_pid" 2>/dev/null || true
    echo "validator did not start before timeout" >&2
    return 1
  fi
  child_pid="$(cat "$childfile")"

  kill -TERM "$helper_pid"
  status=0
  wait "$helper_pid" || status=$?
  [ "$status" -ne 0 ] || {
    echo "expected non-zero helper status after TERM, got 0" >&2
    return 1
  }
  i=0
  while kill -0 "$child_pid" 2>/dev/null && [ "$i" -lt 100 ]; do
    sleep 0.05
    i=$((i + 1))
  done
  if kill -0 "$child_pid" 2>/dev/null; then
    kill -KILL "$child_pid" 2>/dev/null || true
    echo "orphan validator process $child_pid still running" >&2
    return 1
  fi
  [ -z "$(ls -A "$root")" ] || {
    echo "temp leftovers after TERM: $(ls -A "$root")" >&2
    return 1
  }
}

# test_config_logical_commands: recipe body of the test-config target, comment
# lines dropped and backslash continuations joined into one line per logical
# recipe command.
test_config_logical_commands() {
  awk '/^[a-zA-Z0-9_.-]+:/ { if (found) exit; if ($0 ~ /^test-config:/) found = 1 } found' \
    "$REPO_ROOT/Makefile" | sed '/^[[:space:]]*#/d' | awk '
      {
        line = $0
        if (sub(/\\[[:space:]]*$/, "", line)) { buf = buf line " "; next }
        print buf line
        buf = ""
      }
      END { if (buf != "") print buf }
    '
}

@test "Makefile wiring: test-config invokes run-parallel-validators.sh with bash validators and node suites" {
  local recipe helper_line cmd
  recipe="$(test_config_logical_commands)"
  helper_line="$(printf '%s\n' "$recipe" | grep -F -- 'run-parallel-validators.sh' || true)"
  [ -n "$helper_line" ] || {
    echo "test-config recipe does not invoke scripts/run-parallel-validators.sh" >&2
    printf '%s\n' "$recipe" >&2
    return 1
  }
  printf '%s\n' "$helper_line" | grep -Fq -- 'scripts/run-parallel-validators.sh' || {
    echo "helper invocation missing scripts/run-parallel-validators.sh path" >&2
    printf '%s\n' "$helper_line" >&2
    return 1
  }

  for cmd in \
    'bash .opencode/scripts/validate-opencode-config.sh' \
    'bash scripts/validate-agent-names.sh' \
    'node scripts/__tests__/batch-d-infra.test.mjs' \
    'node scripts/__tests__/routing-order-gate.test.mjs'; do
    printf '%s\n' "$helper_line" | grep -Fq -- "$cmd" || {
      echo "helper invocation missing command string: $cmd" >&2
      printf '%s\n' "$helper_line" >&2
      return 1
    }
  done
}
