#!/usr/bin/env bats
# Unit tests for scripts/check-pin-sync.sh (seam: validator script).
#
# 3 static pairs (.mise.toml [tools] x Dockerfile.dev ARGs) for node, pnpm and
# bun:
#   T1  static pairs match                      -> exit 0 + summary: 3 ok, 0 fail, 0 skip
#   T2  single pin mismatch (node, Dockerfile.dev) -> exit 1 + fail line
#   T3  multiple pin mismatches (report-ALL)     -> exit 1 + all fail lines
#   T4  .mise.toml missing                      -> exit 2 (INFRA)
#   T5  Dockerfile.dev missing                  -> exit 2 (INFRA)
#   T6  duplicate [tools] key in .mise.toml     -> exit 2 (INFRA ruling)
#   T7  duplicate ARG in Dockerfile.dev         -> exit 2 (INFRA ruling)
#   T8  quote variations                        -> exit 0 after stripping
#   T9  CRLF line endings                       -> exit 0 after stripping
#   T10 whitespace variations                   -> exit 0 after stripping
#   T12 single bun mismatch (Dockerfile.dev)    -> exit 1 + fail line
#   T17 missing BUN_VERSION ARG                 -> exit 2 (INFRA)
#   T18 static pins drift (report-ALL)          -> exit 1 + three fail lines
#   S4  real .mise.toml / Dockerfile.dev structural integrity
#
# FAKE-mock invariant: behavioral tests NEVER read the real repo .mise.toml /
# Dockerfile.dev -- every fixture is planted under $BATS_TEST_TMPDIR via
# setup_pin_sync_tree (test-helper.bash). The ONE exception is the S4-style
# structural assertion below, which reads the real repo files.
#
# PATH is hermetic: setup plants an `opencode` stub answering a deliberately
# stale version, proving the validator ignores any host OpenCode binary.

load test-helper

bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/../.." && pwd)"

setup() {
  local dir="$BATS_TEST_TMPDIR/hostbin"
  mkdir -p "$dir"
  printf '#!/usr/bin/env bash\nprintf "9.9.9\\n"\n' > "$dir/opencode"
  chmod +x "$dir/opencode"
  PATH="$dir:$PATH"
  export PATH
}

# Local stderr assertion: `run --separate-stderr` captures fail lines (stderr)
# separately from ok lines (stdout); test-helper has no stderr helper.
assert_stderr_contains() {
  [[ "$stderr" == *"$1"* ]] || {
    echo "assert_stderr_contains: missing substring: $1" >&2
    echo "--- stderr ---" >&2
    echo "$stderr" >&2
    return 1
  }
}

# ---- T1: three static pairs match; host OpenCode is ignored -----------------
@test "check-pin-sync: T1 three static pairs match -> exit 0 + summary: 3 ok, 0 fail, 0 skip" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "" "1.4.5" "1.4.5")"

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 0
  assert_output_contains "ok: node 24.18.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: pnpm 10.33.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: bun 1.4.5 (parity @ Dockerfile.dev)"
  assert_output_contains "summary: 3 ok, 0 fail, 0 skip"
  assert_output_not_contains "opencode"
  [[ "$stderr" != *"opencode"* ]] || {
    echo "T1: validator still emitted an OpenCode verdict:" >&2
    echo "$stderr" >&2
    return 1
  }
}

# ---- T2: single node mismatch ---------------------------------------------
@test "check-pin-sync: T2 single pin mismatch (node, Dockerfile.dev) -> exit 1 + fail line + summary: 2 ok, 1 fail, 0 skip" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.19.0" "10.33.0" "" "1.4.5" "1.4.5")"

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 1
  assert_stderr_contains "fail: node — .mise.toml=24.18.0 Dockerfile.dev=24.19.0"
  assert_output_contains "summary: 2 ok, 1 fail, 0 skip"
}

# ---- T3: multiple pin mismatches (report-ALL) -----------------------------
@test "check-pin-sync: T3 multiple pin mismatches (report-ALL) -> exit 1 + all fail lines" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.19.0" "10.34.0" "" "1.4.5" "1.4.5")"

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 1
  assert_stderr_contains "fail: node — .mise.toml=24.18.0 Dockerfile.dev=24.19.0"
  assert_stderr_contains "fail: pnpm — .mise.toml=10.33.0 Dockerfile.dev=10.34.0"
  assert_output_contains "summary: 1 ok, 2 fail, 0 skip"
}

# ---- T4: .mise.toml missing (INFRA) --------------------------------------
@test "check-pin-sync: T4 .mise.toml missing -> exit 2 (INFRA) + source-defective fail line" {
  tree="$(setup_pin_sync_tree 0 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0")"

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 2
  assert_stderr_contains "fail: source defective: .mise.toml not found at $tree/.mise.toml"
  assert_output_contains "summary: 0 ok, 0 fail (infra)"
}

# ---- T5: Dockerfile.dev missing (INFRA) -----------------------------------
@test "check-pin-sync: T5 Dockerfile.dev missing -> exit 2 (INFRA) + source-defective fail line" {
  tree="$(setup_pin_sync_tree 1 0 "24.18.0" "10.33.0" "24.18.0" "10.33.0")"

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 2
  assert_stderr_contains "fail: source defective: Dockerfile.dev not found at $tree/Dockerfile.dev"
  assert_output_contains "summary: 0 ok, 0 fail (infra)"
}

# ---- T6: duplicate node key in .mise.toml (INFRA) -------------------------
@test "check-pin-sync: T6 duplicate [tools] key in .mise.toml -> exit 2 (INFRA) + duplicate-key fail line" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "dup-mise")"

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 2
  assert_stderr_contains "fail: source defective: .mise.toml has duplicate key 'node' under [tools]"
  assert_output_contains "summary: 0 ok, 0 fail (infra)"
}

# ---- T7: duplicate NODE_VERSION ARG (INFRA) -------------------------------
@test "check-pin-sync: T7 duplicate ARG in Dockerfile.dev -> exit 2 (INFRA) + duplicate-ARG fail line" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "dup-docker")"

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 2
  assert_stderr_contains "fail: source defective: Dockerfile.dev has duplicate ARG 'NODE_VERSION'"
  assert_output_contains "summary: 0 ok, 0 fail (infra)"
}

# ---- T8: quote variations -------------------------------------------------
@test "check-pin-sync: T8 quote variations (single/double/unquoted) -> exit 0 after stripping" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "quotes" "1.4.5" "1.4.5")"

  run bash "$tree/scripts/check-pin-sync.sh"

  assert_status 0
  assert_output_contains "ok: node 24.18.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: pnpm 10.33.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: bun 1.4.5 (parity @ Dockerfile.dev)"
  assert_output_contains "summary: 3 ok, 0 fail, 0 skip"
}

# ---- T9: CRLF line endings ------------------------------------------------
@test "check-pin-sync: T9 CRLF line endings -> exit 0 after stripping" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "crlf" "1.4.5" "1.4.5")"

  run bash "$tree/scripts/check-pin-sync.sh"

  assert_status 0
  assert_output_contains "ok: node 24.18.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: pnpm 10.33.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: bun 1.4.5 (parity @ Dockerfile.dev)"
  assert_output_contains "summary: 3 ok, 0 fail, 0 skip"
}

# ---- T10: whitespace variations -------------------------------------------
@test "check-pin-sync: T10 whitespace variations (extra spaces around =) -> exit 0 after stripping" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "whitespace" "1.4.5" "1.4.5")"

  run bash "$tree/scripts/check-pin-sync.sh"

  assert_status 0
  assert_output_contains "ok: node 24.18.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: pnpm 10.33.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: bun 1.4.5 (parity @ Dockerfile.dev)"
  assert_output_contains "summary: 3 ok, 0 fail, 0 skip"
}

# ---- T12: single bun mismatch ---------------------------------------------
@test "check-pin-sync: T12 single bun mismatch (Dockerfile.dev) -> exit 1 + fail line + summary: 2 ok, 1 fail, 0 skip" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "" "1.4.5" "1.99.0")"

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 1
  assert_stderr_contains "fail: bun — .mise.toml=1.4.5 Dockerfile.dev=1.99.0"
  assert_output_contains "summary: 2 ok, 1 fail, 0 skip"
}

# ---- T17: missing BUN_VERSION ARG (INFRA) ---------------------------------
@test "check-pin-sync: T17 missing BUN_VERSION ARG in Dockerfile.dev -> exit 2 (INFRA)" {
  local tree="$BATS_TEST_TMPDIR/pin-sync"
  mkdir -p "$tree/scripts"
  cp "$REPO_ROOT/scripts/check-pin-sync.sh" "$tree/scripts/check-pin-sync.sh"
  cat > "$tree/.mise.toml" <<'EOF'
[tools]
node = "24.18.0"
pnpm = "10.33.0"
bun = "1.4.5"
EOF
  cat > "$tree/Dockerfile.dev" <<'EOF'
ARG NODE_VERSION=24.18.0
ARG PNPM_VERSION=10.33.0
EOF

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 2
  assert_stderr_contains "fail: source defective: Dockerfile.dev is missing ARG 'BUN_VERSION'"
  assert_output_contains "summary: 0 ok, 0 fail (infra)"
}

# ---- T18: static pins drift (report-ALL) ----------------------------------
@test "check-pin-sync: T18 static pins drift (report-ALL) -> exit 1 + three fail lines + summary: 0 ok, 3 fail, 0 skip" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.19.0" "10.34.0" "" "1.4.5" "1.99.0")"

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 1
  assert_stderr_contains "fail: node — .mise.toml=24.18.0 Dockerfile.dev=24.19.0"
  assert_stderr_contains "fail: pnpm — .mise.toml=10.33.0 Dockerfile.dev=10.34.0"
  assert_stderr_contains "fail: bun — .mise.toml=1.4.5 Dockerfile.dev=1.99.0"
  assert_output_contains "summary: 0 ok, 3 fail, 0 skip"
}

# ---- S4: real .mise.toml / Dockerfile.dev structural integrity ------------
@test "check-pin-sync: real .mise.toml and Dockerfile.dev pin sources (S4)" {
  # S4-style structural assertion -- the ONE case that reads the real repo files
  # (documented exception to the FAKE-mock invariant; mirrors check-tools.bats).
  assert_file_contains "$REPO_ROOT/.mise.toml" "[tools]"
  assert_file_contains "$REPO_ROOT/.mise.toml" 'node = "24.18.0"'
  assert_file_contains "$REPO_ROOT/.mise.toml" 'pnpm = "10.33.0"'
  assert_file_contains "$REPO_ROOT/.mise.toml" "derived from Dockerfile.dev ARGs"
  assert_file_contains "$REPO_ROOT/.mise.toml" 'bun = "1.4.5"'
  ! grep -qE '^opencode[[:space:]]*=' "$REPO_ROOT/.mise.toml" || {
    echo "S4: .mise.toml must not pin opencode" >&2
    return 1
  }
  assert_file_contains "$REPO_ROOT/Dockerfile.dev" 'ARG NODE_VERSION=24.18.0'
  assert_file_contains "$REPO_ROOT/Dockerfile.dev" 'ARG PNPM_VERSION=10.33.0'
  assert_file_contains "$REPO_ROOT/Dockerfile.dev" 'ARG BUN_VERSION=1.4.5'
  ! grep -qE '^[[:space:]]*ARG[[:space:]]+OPENCODE_VERSION=' "$REPO_ROOT/Dockerfile.dev" || {
    echo "S4: Dockerfile.dev must not declare OPENCODE_VERSION" >&2
    return 1
  }
}
