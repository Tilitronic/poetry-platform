#!/usr/bin/env bats
# Contract tests for scripts/review-bundle.mjs (campaign ticket DIA-261231-1x6m).
#
# The bundler is a zero-dependency Node 22+/Bun 1.3+ CLI that writes a
# deterministic review context bundle from a base revision:
#   - header metadata, optional ticket body, git log, diff --stat, changed-file
#     TOC with bundle line numbers, unified diff -U12
#   - excludes .opencode/.tmp/**
#   - bounds per-file diff output with --max-file-lines (default 600)
#   - exits non-zero on an invalid --base
#
# Every fixture is a throwaway git repo under BATS_TEST_TMPDIR; the real repo
# is never mutated.

load test-helper

REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/../.." && pwd)"
REVIEW_BUNDLE="$REPO_ROOT/scripts/review-bundle.mjs"

setup() {
  unset HARNESS_MANIFEST
  REPO="$BATS_TEST_TMPDIR/repo"
}

require_review_bundle() {
  # Keep the RED signal explicit: without the production script a missing-file
  # error from node/bun would otherwise masquerade as a negative-path pass.
  assert_file_exists "$REVIEW_BUNDLE"
}

make_git_repo() {
  local root="$1"
  local large_lines="${2:-0}"
  mkdir -p "$root/.opencode/.tmp" "$root/docs/dev-infra-audit/tickets"
  if ! git -C "$root" init -q -b main 2>/dev/null; then
    git -C "$root" init -q
    git -C "$root" symbolic-ref HEAD refs/heads/main
  fi
  git -C "$root" config user.email "bats@example.com"
  git -C "$root" config user.name "bats test"

  # 40-line context file; the feature commit edits line 20. With -U12 the
  # hunk must include lines 8..19 and 21..32 as context.
  : > "$root/context-file.txt"
  local i
  for i in $(seq -w 1 40); do
    printf 'ctx-line-%s\n' "$i" >> "$root/context-file.txt"
  done

  cat > "$root/docs/dev-infra-audit/tickets/DIA-261231-1x6m-fixture-ticket.md" <<'EOF'
---
id: DIA-261231-1x6m
title: Review bundle fixture
status: OPEN
---
TICKET_BODY_MARKER_12345
EOF

  printf 'TMP_SECRET_TOKEN_XYZ baseline\n' > "$root/.opencode/.tmp/tracked-note.txt"

  git -C "$root" add -A
  git -C "$root" commit -q -m "base commit"

  git -C "$root" checkout -q -b feature/review-branch

  sed -i '20s/.*/changed-line-20/' "$root/context-file.txt"
  mkdir -p "$root/feature"
  printf 'new-file-line-1\nnew-file-line-2\n' > "$root/feature/new-file.txt"
  printf 'TMP_SECRET_TOKEN_XYZ modified\n' > "$root/.opencode/.tmp/tracked-note.txt"

  if [ "$large_lines" -gt 0 ]; then
    : > "$root/large-file.txt"
    i=1
    while [ "$i" -le "$large_lines" ]; do
      printf 'large-line-%04d\n' "$i" >> "$root/large-file.txt"
      i=$((i + 1))
    done
  fi

  git -C "$root" add -A
  git -C "$root" commit -q -m "feature: update context"

  BASE="$(git -C "$root" rev-parse HEAD~1)"
  HEAD_SHA="$(git -C "$root" rev-parse HEAD)"
  TICKET_REL="docs/dev-infra-audit/tickets/DIA-261231-1x6m-fixture-ticket.md"
}

# run_bundle_clean <runtime> <script> <cwd> <outfile> <errfile> [args...]
# Runs from the fixture repo with stdout/stderr separated so tests can assert
# zero stderr noise on success.
run_bundle_clean() {
  local runtime="$1"
  local script="$2"
  local cwd="$3"
  local out="$4"
  local err="$5"
  shift 5
  run bash -c 'runtime="$1"; script="$2"; cwd="$3"; out="$4"; err="$5"; shift 5; cd "$cwd" || exit 1; "$runtime" "$script" "$@" >"$out" 2>"$err"' \
    _ "$runtime" "$script" "$cwd" "$out" "$err" "$@"
}

assert_clean_stderr() {
  local err="$1"
  if [ -s "$err" ]; then
    echo "expected empty stderr, got:" >&2
    cat "$err" >&2
    return 1
  fi
}

assert_file_matches() {
  local pattern="$1"
  local file="$2"
  grep -Eq -- "$pattern" "$file" || {
    echo "assert_file_matches: $file missing pattern: $pattern" >&2
    sed -n '1,160p' "$file" >&2
    return 1
  }
}

assert_file_matches_i() {
  local pattern="$1"
  local file="$2"
  grep -Eiq -- "$pattern" "$file" || {
    echo "assert_file_matches_i: $file missing pattern: $pattern" >&2
    sed -n '1,160p' "$file" >&2
    return 1
  }
}

assert_file_not_matches() {
  local pattern="$1"
  local file="$2"
  if grep -Eq -- "$pattern" "$file"; then
    echo "assert_file_not_matches: $file unexpectedly matches: $pattern" >&2
    grep -En -- "$pattern" "$file" >&2 || true
    return 1
  fi
}

find_bun() {
  if command -v bun >/dev/null 2>&1; then
    command -v bun
    return 0
  fi
  local candidate
  for candidate in "$HOME/.bun/bin/bun" /tmp/bun-1.4.5; do
    if [ -x "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

@test "review-bundle: default output path creates .opencode/.tmp/review-bundle.md with zero stderr" {
  require_review_bundle
  make_git_repo "$REPO"

  run_bundle_clean node "$REVIEW_BUNDLE" "$REPO" "$BATS_TEST_TMPDIR/stdout" "$BATS_TEST_TMPDIR/stderr" \
    --base "$BASE" --ticket "$TICKET_REL"

  assert_status 0
  assert_clean_stderr "$BATS_TEST_TMPDIR/stderr"
  assert_file_exists "$REPO/.opencode/.tmp/review-bundle.md"
}

@test "review-bundle: explicit --out writes to the requested path" {
  require_review_bundle
  make_git_repo "$REPO"
  local out="$BATS_TEST_TMPDIR/explicit/bundle.md"
  mkdir -p "$BATS_TEST_TMPDIR/explicit"

  run_bundle_clean node "$REVIEW_BUNDLE" "$REPO" "$BATS_TEST_TMPDIR/stdout" "$BATS_TEST_TMPDIR/stderr" \
    --base "$BASE" --ticket "$TICKET_REL" --out "$out"

  assert_status 0
  assert_clean_stderr "$BATS_TEST_TMPDIR/stderr"
  assert_file_exists "$out"
}

@test "review-bundle: content includes metadata, ticket body, log, stat, TOC, U12 hunks, excludes tmp" {
  require_review_bundle
  make_git_repo "$REPO"
  local out="$BATS_TEST_TMPDIR/content-bundle.md"

  run_bundle_clean node "$REVIEW_BUNDLE" "$REPO" "$BATS_TEST_TMPDIR/stdout" "$BATS_TEST_TMPDIR/stderr" \
    --base "$BASE" --ticket "$TICKET_REL" --out "$out"

  assert_status 0
  assert_clean_stderr "$BATS_TEST_TMPDIR/stderr"

  # Header metadata lines.
  assert_file_matches "FIXED_POINT:.*$BASE" "$out"
  assert_file_matches "HEAD:.*$HEAD_SHA" "$out"
  assert_file_contains "$out" "feature/review-branch"
  assert_file_contains "$out" "$TICKET_REL"

  # Active ticket body text.
  assert_file_contains "$out" "TICKET_BODY_MARKER_12345"

  # git log --oneline from FIXED_POINT..HEAD.
  assert_file_contains "$out" "feature: update context"

  # diff --stat.
  assert_file_matches "context-file\.txt.*\|" "$out"
  assert_file_matches "feature/new-file\.txt.*\|" "$out"

  # Changed-file TOC with bundle line numbers.
  assert_file_matches "context-file\.txt.*bundle line [0-9]+" "$out"
  assert_file_matches "feature/new-file\.txt.*bundle line [0-9]+" "$out"

  # Unified diff hunks with 12 lines of context (lines 8 and 32 are exactly 12
  # away from the edit at line 20; lines 7 and 33 must stay outside).
  assert_file_contains "$out" "@@"
  assert_file_contains "$out" "ctx-line-08"
  assert_file_contains "$out" "ctx-line-32"
  assert_file_not_matches "ctx-line-07" "$out"
  assert_file_not_matches "ctx-line-33" "$out"

  # .opencode/.tmp/** is excluded from the diff, stat and TOC.
  assert_file_not_matches "TMP_SECRET_TOKEN_XYZ" "$out"
  assert_file_not_matches "diff --git a/\.opencode/\.tmp" "$out"
  assert_file_not_matches "\.opencode/\.tmp/tracked-note\.txt.*\|" "$out"
  assert_file_not_matches "\.opencode/\.tmp/tracked-note\.txt.*bundle line" "$out"
}

@test "review-bundle: --max-file-lines 10 truncates a large file with a read-the-file notice" {
  require_review_bundle
  make_git_repo "$REPO" 40
  local out="$BATS_TEST_TMPDIR/truncated-bundle.md"

  run_bundle_clean node "$REVIEW_BUNDLE" "$REPO" "$BATS_TEST_TMPDIR/stdout" "$BATS_TEST_TMPDIR/stderr" \
    --base "$BASE" --ticket "$TICKET_REL" --out "$out" --max-file-lines 10

  assert_status 0
  assert_clean_stderr "$BATS_TEST_TMPDIR/stderr"
  assert_file_matches_i "large-file\.txt.*truncat|truncat.*large-file\.txt" "$out"
  assert_file_matches_i "\bread\b" "$out"
}

@test "review-bundle: default max-file-lines truncates a file larger than 600 lines" {
  require_review_bundle
  make_git_repo "$REPO" 650
  local out="$BATS_TEST_TMPDIR/default-truncated-bundle.md"

  run_bundle_clean node "$REVIEW_BUNDLE" "$REPO" "$BATS_TEST_TMPDIR/stdout" "$BATS_TEST_TMPDIR/stderr" \
    --base "$BASE" --ticket "$TICKET_REL" --out "$out"

  assert_status 0
  assert_clean_stderr "$BATS_TEST_TMPDIR/stderr"
  assert_file_matches_i "large-file\.txt.*truncat|truncat.*large-file\.txt" "$out"
}

@test "review-bundle: invalid --base exits non-zero with a stderr diagnostic" {
  require_review_bundle
  make_git_repo "$REPO"

  run_bundle_clean node "$REVIEW_BUNDLE" "$REPO" "$BATS_TEST_TMPDIR/stdout" "$BATS_TEST_TMPDIR/stderr" \
    --base 0000000000000000000000000000000000000000 --ticket "$TICKET_REL"

  if [ "$status" -eq 0 ]; then
    echo "expected non-zero exit for invalid --base" >&2
    return 1
  fi
  if [ ! -s "$BATS_TEST_TMPDIR/stderr" ]; then
    echo "expected non-empty stderr diagnostic for invalid --base" >&2
    return 1
  fi
}

@test "review-bundle: --ticket with a missing tickets directory fails cleanly" {
  require_review_bundle
  make_git_repo "$REPO"
  rm -rf "$REPO/docs/dev-infra-audit/tickets"
  local out="$BATS_TEST_TMPDIR/missing-tickets.md"

  run_bundle_clean node "$REVIEW_BUNDLE" "$REPO" "$BATS_TEST_TMPDIR/stdout" "$BATS_TEST_TMPDIR/stderr" \
    --base "$BASE" --ticket "$TICKET_REL" --out "$out"

  if [ "$status" -eq 0 ]; then
    echo "expected non-zero exit for missing tickets directory" >&2
    return 1
  fi
  assert_file_matches "review-bundle:" "$BATS_TEST_TMPDIR/stderr"
  if grep -Eq "^(Error|TypeError|    at )" "$BATS_TEST_TMPDIR/stderr"; then
    echo "expected clean diagnostic, got stack trace:" >&2
    cat "$BATS_TEST_TMPDIR/stderr" >&2
    return 1
  fi
  [ ! -e "$out" ]
}

@test "review-bundle: byte cap slices UTF-8 without splitting a multi-byte char" {
  require_review_bundle
  make_git_repo "$REPO"
  local ticket="$REPO/$TICKET_REL"
  printf '\nUNICODE_MARKER: ' >> "$ticket"
  python3 -c "import sys; open(sys.argv[1], 'a', encoding='utf-8').write(chr(0xe9) * 80 + chr(10))" "$ticket"
  local full="$BATS_TEST_TMPDIR/unicode-full.md"
  local cut="$BATS_TEST_TMPDIR/unicode-cut.md"

  run_bundle_clean node "$REVIEW_BUNDLE" "$REPO" "$BATS_TEST_TMPDIR/stdout" "$BATS_TEST_TMPDIR/stderr" \
    --base "$BASE" --ticket "$TICKET_REL" --out "$full"
  assert_status 0

  local offset
  offset="$(python3 - "$full" <<'PYEOF'
import sys
data = open(sys.argv[1], 'rb').read()
for index, byte in enumerate(data):
    if byte >= 0x80:
        print(index + 1)
        break
PYEOF
)"
  [ -n "$offset" ] || { echo "no non-ascii byte found in bundle" >&2; return 1; }

  run_bundle_clean node "$REVIEW_BUNDLE" "$REPO" "$BATS_TEST_TMPDIR/stdout" "$BATS_TEST_TMPDIR/stderr" \
    --base "$BASE" --ticket "$TICKET_REL" --out "$cut" --max-bytes "$offset"
  assert_status 0
  assert_clean_stderr "$BATS_TEST_TMPDIR/stderr"

  python3 - "$cut" <<'PYEOF'
import sys
raw = open(sys.argv[1], 'rb').read()
text = raw.decode('utf-8')
assert chr(0xfffd) not in text, 'replacement character introduced by byte split'
assert 'truncated bundle' in text, 'byte-cap truncation notice missing'
PYEOF
}

@test "review-bundle: bun runtime succeeds with zero stderr when bun is discoverable" {
  require_review_bundle
  local bun_bin
  if ! bun_bin="$(find_bun)"; then
    skip "bun runtime not discoverable (checked PATH, \$HOME/.bun/bin/bun, /tmp/bun-1.4.5)"
  fi
  make_git_repo "$REPO"
  local out="$BATS_TEST_TMPDIR/bun-bundle.md"

  run_bundle_clean "$bun_bin" "$REVIEW_BUNDLE" "$REPO" "$BATS_TEST_TMPDIR/stdout" "$BATS_TEST_TMPDIR/stderr" \
    --base "$BASE" --ticket "$TICKET_REL" --out "$out"

  assert_status 0
  assert_clean_stderr "$BATS_TEST_TMPDIR/stderr"
  assert_file_exists "$out"
  assert_file_matches "FIXED_POINT:.*$BASE" "$out"
}
