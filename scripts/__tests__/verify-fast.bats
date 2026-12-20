#!/usr/bin/env bats
# RED tests for the `make verify-fast` target (DIA-261218-scee).
#
# Contract under test:
#   - `verify-fast` exists as a Makefile target and is listed in .PHONY.
#   - `make -n verify-fast` schedules Prettier `--check --ignore-unknown` over
#     changed existing files relative to `origin/main...HEAD` plus tracked
#     uncommitted changes (uses `git diff` and `--diff-filter=ACMR`), and a
#     cached `pnpm typecheck` invocation with no `--force`.
# Assertions operate on the expanded dry-run recipe rather than exact Makefile
# formatting or quoting.

load test-helper

# join_continuations: collapse make -n backslash-continued recipe lines into
# logical lines so flag checks do not depend on line wrapping.
join_continuations() {
  awk '
    {
      line = $0
      if (sub(/\\[[:space:]]*$/, "", line)) { buf = buf line " "; next }
      print buf line
      buf = ""
    }
    END { if (buf != "") print buf }
  '
}

@test "verify-fast target exists and is declared in .PHONY" {
  run grep -Eq '^verify-fast:' "$REPO_ROOT/Makefile"
  assert_status 0

  local phony_lines
  phony_lines="$(grep -E '^\.PHONY:' "$REPO_ROOT/Makefile" || true)"
  [ -n "$phony_lines" ] || {
    echo "no .PHONY declaration found in Makefile" >&2
    return 1
  }
  printf '%s\n' "$phony_lines" | grep -Eq '(^|[[:space:]])verify-fast([[:space:]]|$)' || {
    echo "verify-fast is not listed in .PHONY" >&2
    printf '%s\n' "$phony_lines" >&2
    return 1
  }
}

@test "make -n verify-fast shows prettier --check --ignore-unknown on changed files and cached pnpm typecheck" {
  local dry joined
  run make -C "$REPO_ROOT" -n verify-fast
  assert_status 0

  dry="$output"
  joined="$(printf '%s\n' "$dry" | join_continuations)"

  printf '%s\n' "$joined" | grep -Fq -- 'origin/main...HEAD' || {
    echo "verify-fast dry-run missing origin/main...HEAD diff range" >&2
    printf '%s\n' "$joined" >&2
    return 1
  }
  printf '%s\n' "$joined" | grep -Fq -- '--diff-filter=ACMR' || {
    echo "verify-fast dry-run missing --diff-filter=ACMR" >&2
    printf '%s\n' "$joined" >&2
    return 1
  }
  printf '%s\n' "$joined" | grep -Fq -- 'git diff' || {
    echo "verify-fast dry-run missing git diff for changed files" >&2
    printf '%s\n' "$joined" >&2
    return 1
  }

  local prettier_line
  prettier_line="$(printf '%s\n' "$joined" | grep -F -- 'prettier' || true)"
  [ -n "$prettier_line" ] || {
    echo "verify-fast dry-run missing prettier invocation" >&2
    printf '%s\n' "$joined" >&2
    return 1
  }
  printf '%s\n' "$prettier_line" | grep -Fq -- '--check' || {
    echo "prettier invocation missing --check" >&2
    printf '%s\n' "$prettier_line" >&2
    return 1
  }
  printf '%s\n' "$prettier_line" | grep -Fq -- '--ignore-unknown' || {
    echo "prettier invocation missing --ignore-unknown" >&2
    printf '%s\n' "$prettier_line" >&2
    return 1
  }

  printf '%s\n' "$joined" | grep -Eq -- '(^|[^[:alnum:]_])pnpm([[:space:]]+run)?[[:space:]]+typecheck([^[:alnum:]_]|$)' || {
    echo "verify-fast dry-run missing cached pnpm typecheck invocation" >&2
    printf '%s\n' "$joined" >&2
    return 1
  }
  if printf '%s\n' "$joined" | grep -Fq -- '--force'; then
    echo "verify-fast dry-run must not pass --force (typecheck must stay cached)" >&2
    printf '%s\n' "$joined" >&2
    return 1
  fi
}

# extract_verify_fast_makefile <dest>: copies only the verify-fast target and
# its recipe from the real Makefile so behavioral tests can run it hermetically
# without the Makefile's unrelated parse-time $(shell ...) probes.
extract_verify_fast_makefile() {
  local dest="$1"
  awk '
    /^verify-fast:/ { p = 1; print; next }
    p && /^[^[:space:]#]/ { exit }
    p { print }
  ' "$REPO_ROOT/Makefile" > "$dest"
}

install_fake_verify_tools() {
  local bindir="$1"
  mkdir -p "$bindir"
  cat > "$bindir/git" <<'FAKEGIT'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${FAKE_GIT_LOG:?FAKE_GIT_LOG not set}"
if [ -n "${FAKE_GIT_STARTED:-}" ]; then
  : > "$FAKE_GIT_STARTED"
  sleep "${FAKE_GIT_SLEEP:-0.3}"
fi
if [ "${FAKE_GIT_FAIL:-0}" = "1" ]; then
  echo "fatal: simulated git diff failure" >&2
  exit 128
fi
if [ -n "${FAKE_GIT_FILES_FILE:-}" ]; then
  cat "$FAKE_GIT_FILES_FILE"
fi
exit 0
FAKEGIT
  cat > "$bindir/npx" <<'FAKENPX'
#!/usr/bin/env bash
printf '%s\n' "$@" > "${FAKE_NPX_ARGS_LOG:?FAKE_NPX_ARGS_LOG not set}"
exit 0
FAKENPX
  cat > "$bindir/pnpm" <<'FAKEPNPM'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${FAKE_PNPM_LOG:?FAKE_PNPM_LOG not set}"
exit 0
FAKEPNPM
  chmod +x "$bindir/git" "$bindir/npx" "$bindir/pnpm"
}

make_verify_fast_tree() {
  local tree="$BATS_TEST_TMPDIR/verify-tree"
  mkdir -p "$tree"
  extract_verify_fast_makefile "$tree/Makefile"
  echo "$tree"
}

# extract_verify_fast_recipe_shell <dest>: render the verify-fast recipe to a
# runnable bash script (make $$ escapes resolved) so signal-trap behavior can
# be exercised hermetically without invoking make.
extract_verify_fast_recipe_shell() {
  local dest="$1"
  awk '
    /^verify-fast:/ { p = 1; next }
    p && /^\t/ { sub(/^\t/, ""); sub(/^@/, ""); print; next }
    p && /^[[:space:]]*$/ { next }
    p && /^[[:space:]]*#/ { next }
    p { exit }
  ' "$REPO_ROOT/Makefile" | sed 's/\$\$/$/g' > "$dest"
}

@test "verify-fast fails closed when git diff fails and does not run prettier or typecheck" {
  local tree fakebin git_log npx_log pnpm_log
  tree="$(make_verify_fast_tree)"
  fakebin="$BATS_TEST_TMPDIR/fakebin"
  install_fake_verify_tools "$fakebin"
  git_log="$BATS_TEST_TMPDIR/git.log"
  npx_log="$BATS_TEST_TMPDIR/npx.log"
  pnpm_log="$BATS_TEST_TMPDIR/pnpm.log"

  run env PATH="$fakebin:$PATH" \
    FAKE_GIT_LOG="$git_log" FAKE_GIT_FAIL=1 \
    FAKE_NPX_ARGS_LOG="$npx_log" FAKE_PNPM_LOG="$pnpm_log" \
    make -C "$tree" -f Makefile verify-fast

  [ "$status" -ne 0 ] || {
    echo "verify-fast false-greened despite git diff failure" >&2
    printf '%s\n' "$output" >&2
    return 1
  }
  assert_file_not_exists "$npx_log"
  assert_file_not_exists "$pnpm_log"
}

@test "verify-fast passes option-like filenames after -- and filters missing files" {
  local tree fakebin git_log filesfile npx_log pnpm_log sep_line opt_line
  tree="$(make_verify_fast_tree)"
  fakebin="$BATS_TEST_TMPDIR/fakebin"
  install_fake_verify_tools "$fakebin"
  git_log="$BATS_TEST_TMPDIR/git.log"
  filesfile="$BATS_TEST_TMPDIR/git-files.nul"
  npx_log="$BATS_TEST_TMPDIR/npx.log"
  pnpm_log="$BATS_TEST_TMPDIR/pnpm.log"

  : > "$tree/--option-like.txt"
  : > "$tree/regular.txt"
  printf '%s\0' "--option-like.txt" "missing-file.txt" "regular.txt" > "$filesfile"

  run env PATH="$fakebin:$PATH" \
    FAKE_GIT_LOG="$git_log" FAKE_GIT_FILES_FILE="$filesfile" \
    FAKE_NPX_ARGS_LOG="$npx_log" FAKE_PNPM_LOG="$pnpm_log" \
    make -C "$tree" -f Makefile verify-fast

  assert_status 0
  assert_file_exists "$git_log"
  assert_file_contains "$git_log" "-z"
  assert_file_exists "$npx_log"
  if grep -Fq -- "missing-file.txt" "$npx_log"; then
    echo "verify-fast passed a missing file to prettier" >&2
    cat "$npx_log" >&2
    return 1
  fi
  sep_line="$(grep -nxF -- "--" "$npx_log" | head -1 | cut -d: -f1 || true)"
  opt_line="$(grep -nxF -- "--option-like.txt" "$npx_log" | head -1 | cut -d: -f1 || true)"
  [ -n "$sep_line" ] && [ -n "$opt_line" ] || {
    echo "verify-fast prettier argv missing -- separator or option-like filename" >&2
    cat "$npx_log" >&2
    return 1
  }
  [ "$opt_line" -gt "$sep_line" ] || {
    echo "option-like filename appeared before -- separator" >&2
    cat "$npx_log" >&2
    return 1
  }
  assert_file_contains "$npx_log" "regular.txt"
  assert_file_exists "$pnpm_log"
}

@test "verify-fast signal traps remove temp dir and exit 130/143/143" {
  local recipe fakebin spec sig expected root pidfile marker sender_pid
  recipe="$BATS_TEST_TMPDIR/verify-fast-recipe.sh"
  extract_verify_fast_recipe_shell "$recipe"
  fakebin="$BATS_TEST_TMPDIR/fakebin"
  install_fake_verify_tools "$fakebin"

  for spec in INT:130 HUP:143 TERM:143; do
    sig="${spec%:*}"
    expected="${spec#*:}"
    root="$BATS_TEST_TMPDIR/tmp-$sig"
    mkdir -p "$root"
    pidfile="$BATS_TEST_TMPDIR/pid-$sig"
    marker="$BATS_TEST_TMPDIR/git-started-$sig"
    rm -f "$pidfile" "$marker"

    (
      i=0
      while [ ! -s "$pidfile" ] || [ ! -e "$marker" ]; do
        sleep 0.02
        i=$((i + 1))
        [ "$i" -lt 250 ] || exit 1
      done
      kill "-$sig" "$(cat "$pidfile")" 2>/dev/null || true
    ) &
    sender_pid=$!

    run env TMPDIR="$root" PATH="$fakebin:$PATH" \
      FAKE_GIT_LOG="$BATS_TEST_TMPDIR/git-$sig.log" \
      FAKE_GIT_STARTED="$marker" FAKE_GIT_SLEEP=0.3 \
      FAKE_NPX_ARGS_LOG="$BATS_TEST_TMPDIR/npx-$sig.log" \
      FAKE_PNPM_LOG="$BATS_TEST_TMPDIR/pnpm-$sig.log" \
      PID_FILE="$pidfile" \
      bash -c 'printf "%s\n" "$$" > "$PID_FILE"; exec bash "$0"' "$recipe"

    wait "$sender_pid" || true
    assert_status "$expected"
    [ -z "$(ls -A "$root")" ] || {
      echo "temp leftovers after $sig: $(ls -A "$root")" >&2
      return 1
    }
  done
}
