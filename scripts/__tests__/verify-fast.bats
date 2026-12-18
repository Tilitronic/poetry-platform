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
