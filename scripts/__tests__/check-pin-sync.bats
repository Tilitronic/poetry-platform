#!/usr/bin/env bats
# Unit tests for scripts/check-pin-sync.sh (seam: validator script).
#
# 20-case FAKE-mock matrix (T1-T18, T11a-c) covering every branch of the
# validator against Dockerfile.dev (4 comparisons: 4 pins x 1 Dockerfile):
#   T1  static pairs match, HOST runtime absent  -> exit 0 + 3 ok + skip (S2)
#   T2  single pin mismatch (node, Dockerfile.dev) -> exit 1 + fail line
#   T3  multiple pin mismatches (report-ALL)     -> exit 1 + all fail lines
#   T4  .mise.toml missing                      -> exit 2 (INFRA)
#   T5  Dockerfile.dev missing                  -> exit 2 (INFRA)
#   T6  duplicate [tools] key in .mise.toml     -> exit 2 (INFRA ruling)
#   T7  duplicate ARG in Dockerfile.dev         -> exit 2 (INFRA ruling)
#   T8  quote variations                        -> exit 0 after stripping
#   T9  CRLF line endings                       -> exit 0 after stripping
#   T10 whitespace variations                   -> exit 0 after stripping
#   T11a retired .mise.toml opencode key        -> ignored, no influence
#   T11b canonical dev service, ARG 2.6.1       -> exit 0, ARG used
#   T11c declared-vs-runtime mismatch            -> exit 1 + fail line
#   T12 single bun mismatch (Dockerfile.dev)       -> exit 1 + fail line
#   T13 duplicate opencode key in .mise.toml    -> not a source, never INFRA
#   T14 duplicate OPENCODE_VERSION ARG           -> exit 2 (INFRA)
#   T15 missing opencode key in .mise.toml       -> exit 0/1 (never INFRA)
#   T16 missing OPENCODE_VERSION ARG             -> exit 2 (INFRA)
#   T17 missing BUN_VERSION ARG                  -> exit 2 (INFRA)
#   T18 static pins drift (report-ALL)           -> exit 1 + three fail lines
#   T19 2.x ARG with a 1.x runtime (old skip shape) -> exit 1, never a skip
#   P-04 in-container runtime absent               -> exit 1, never a skip
#
# Legacy T11-T13 (tools/opencode-docker/Dockerfile tests) removed:
# DIA-260824-8k62 PHASE 3 retired the legacy runtime; check-pin-sync.sh
# now compares only Dockerfile.dev.
# The per-service V1/V2 resolution (campaign DIA-261119-vioa task 1.3) was
# collapsed by DIA-261119-cbjr (ADR 17): one canonical `dev` service, so the
# declared OpenCode value is ALWAYS the Dockerfile.dev ARG and no hostname
# branch or V1 skip branch survives.
#
# FAKE-mock invariant: behavioral tests NEVER read the real repo .mise.toml /
# Dockerfile.dev -- every fixture is planted under $BATS_TEST_TMPDIR via
# setup_pin_sync_tree (test-helper.bash). The ONE exception is the S4-style
# structural assertion below, which reads the real .mise.toml (mirrors
# check-tools.bats S4).
#
# PATH is hermetic: setup plants a stub `opencode` answering the per-test
# STUB_OPENCODE_VERSION, so no host tool version can decide a verdict (the
# suite used to fail on whatever the container had).
#
# `hostname` is NOT stubbed: since DIA-261119-cbjr the validator has no
# hostname branch, so the suite must pass identically on the host and in any
# container.

load test-helper

bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/../.." && pwd)"

# PATH is hermetic: a stub `opencode` answering STUB_OPENCODE_VERSION (default
# 1.18.32) shadows any real binary, so no case ever compares against whatever
# `opencode` the host happens to have installed.
setup() {
  export STUB_OPENCODE_VERSION="${STUB_OPENCODE_VERSION:-1.18.32}"
  plant_opencode_stub "$BATS_TEST_TMPDIR/hostbin"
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

# plant_opencode_stub <dir>: fake `opencode` on PATH printing
# $STUB_OPENCODE_VERSION (set by setup, overridable per test). The version is
# read at invocation time, so a test sets the variable rather than re-planting
# a binary -- an empty value models an unavailable runtime (skip on the host,
# failure inside the container; P-04).
plant_opencode_stub() {
  local dir="$1"
  mkdir -p "$dir"
  cat > "$dir/opencode" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "${STUB_OPENCODE_VERSION:-}"
STUB
  chmod +x "$dir/opencode"
  PATH="$dir:$PATH"
  export PATH
}

# plant_hostname <dir> <name>: fake `hostname` prepended to PATH so the
# two-context contract (P-04) is deterministic regardless of where the suite
# runs. "bare-host" is outside the detector allowlist -> host context.
plant_hostname() {
  local dir="$1" name="$2"
  mkdir -p "$dir"
  printf '#!/usr/bin/env bash\necho "%s"\n' "$name" > "$dir/hostname"
  chmod +x "$dir/hostname"
  PATH="$dir:$PATH"
  export PATH
}

# ---- T1: static pairs match; unavailable runtime is a HOST skip ------------
# S2: with no usable `opencode --version` OUTSIDE the container, the fourth
# verdict must be a skip: line and must NOT be counted (summary 3 ok). Inside
# the container the same condition FAILS closed - see the dedicated case below.
@test "check-pin-sync: T1 three static pairs match -> exit 0 + host skip line + summary: 3 ok, 0 fail, 1 skip" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "" "1.18.32" "1.4.5" "1.18.32" "1.4.5")"
  export STUB_OPENCODE_VERSION=""
  plant_hostname "$BATS_TEST_TMPDIR/hostctx" "bare-host"

  run bash "$tree/scripts/check-pin-sync.sh"

  assert_status 0
  assert_output_contains "ok: node 24.18.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: pnpm 10.33.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: bun 1.4.5 (parity @ Dockerfile.dev)"
  # S2: skip line, never a counted ok: line. Names the canonical service, the
  # ARG it resolved, and that this is the host context.
  assert_output_contains "skip: opencode dev declared from Dockerfile.dev ARG=1.18.32 (declared-vs-runtime assertion skipped: opencode --version unavailable on the host)"
  assert_output_contains "summary: 3 ok, 0 fail, 1 skip"
}

# ---- P-04: in-container runtime unavailable -> FAIL CLOSED ----------------
# The image ships the pinned CLI, so inside the container a missing/unparseable
# binary is a broken image: the gate must fail, never skip.
@test "check-pin-sync: P-04 in-container unavailable runtime fails closed (no skip)" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "" "1.18.32" "1.4.5" "1.18.32" "1.4.5")"
  export STUB_OPENCODE_VERSION=""
  plant_hostname "$BATS_TEST_TMPDIR/containerctx" "poetry-dev"

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 1
  assert_stderr_contains "fail: opencode binary unavailable inside the dev container (declared Dockerfile.dev ARG=1.18.32)"
  assert_output_contains "summary: 3 ok, 1 fail, 0 skip"
  [[ "$output" != *"skip: opencode"* ]] || {
    echo "P-04: in-container runtime absence still reported a skip:" >&2
    echo "$output" >&2
    return 1
  }
}

# ---- T2: single node mismatch ---------------------------------------------
@test "check-pin-sync: T2 single pin mismatch (node, Dockerfile.dev) -> exit 1 + fail line + summary: 3 ok, 1 fail, 0 skip" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.19.0" "10.33.0" "" "1.18.32" "1.4.5" "1.18.32" "1.4.5")"
  # The fixtures below declare opencode 1.18.32, so the runtime stub must
  # answer that version -- never whatever binary the host ships (its mismatch
  # would turn the fourth verdict into an unrelated fail).
  export STUB_OPENCODE_VERSION=1.18.32

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 1
  assert_stderr_contains "fail: node — .mise.toml=24.18.0 Dockerfile.dev=24.19.0"
  assert_output_contains "summary: 3 ok, 1 fail, 0 skip"
}

# ---- T3: multiple pin mismatches (report-ALL) -----------------------------
@test "check-pin-sync: T3 multiple pin mismatches (report-ALL) -> exit 1 + all fail lines" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.19.0" "10.34.0" "" "1.18.32" "1.4.5" "1.18.32" "1.4.5")"
  export STUB_OPENCODE_VERSION=1.18.32

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 1
  assert_stderr_contains "fail: node — .mise.toml=24.18.0 Dockerfile.dev=24.19.0"
  assert_stderr_contains "fail: pnpm — .mise.toml=10.33.0 Dockerfile.dev=10.34.0"
  assert_output_contains "summary: 2 ok, 2 fail, 0 skip"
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
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "quotes" "1.18.32" "1.4.5" "1.18.32" "1.4.5")"
  export STUB_OPENCODE_VERSION=1.18.32

  run bash "$tree/scripts/check-pin-sync.sh"

  assert_status 0
  assert_output_contains "ok: node 24.18.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: pnpm 10.33.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: opencode dev declared from Dockerfile.dev ARG=1.18.32 runtime=1.18.32 matches declared"
  assert_output_contains "ok: bun 1.4.5 (parity @ Dockerfile.dev)"
  assert_output_contains "summary: 4 ok, 0 fail, 0 skip"
}

# ---- T9: CRLF line endings ------------------------------------------------
@test "check-pin-sync: T9 CRLF line endings -> exit 0 after stripping" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "crlf" "1.18.32" "1.4.5" "1.18.32" "1.4.5")"
  export STUB_OPENCODE_VERSION=1.18.32

  run bash "$tree/scripts/check-pin-sync.sh"

  assert_status 0
  assert_output_contains "ok: node 24.18.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: pnpm 10.33.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: opencode dev declared from Dockerfile.dev ARG=1.18.32 runtime=1.18.32 matches declared"
  assert_output_contains "ok: bun 1.4.5 (parity @ Dockerfile.dev)"
  assert_output_contains "summary: 4 ok, 0 fail, 0 skip"
}

# ---- T10: whitespace variations -------------------------------------------
@test "check-pin-sync: T10 whitespace variations (extra spaces around =) -> exit 0 after stripping" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "whitespace" "1.18.32" "1.4.5" "1.18.32" "1.4.5")"
  export STUB_OPENCODE_VERSION=1.18.32

  run bash "$tree/scripts/check-pin-sync.sh"

  assert_status 0
  assert_output_contains "ok: node 24.18.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: pnpm 10.33.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: opencode dev declared from Dockerfile.dev ARG=1.18.32 runtime=1.18.32 matches declared"
  assert_output_contains "ok: bun 1.4.5 (parity @ Dockerfile.dev)"
  assert_output_contains "summary: 4 ok, 0 fail, 0 skip"
}

# ---- T11a: the retired .mise.toml opencode key is never consulted ---------
# ADR 17 / DIA-261119-cbjr: the ARG owns the OpenCode pin. A stray toolchain
# key (1.18.32) must not leak into the verdict when the ARG/runtime agree on
# 2.6.1 - otherwise a retired source could silently decide the gate again.
@test "check-pin-sync: T11a a stray .mise.toml opencode key cannot influence the verdict" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "" "1.18.32" "1.4.5" "2.6.1" "1.4.5")"
  export STUB_OPENCODE_VERSION=2.6.1

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 0
  assert_output_contains "ok: opencode dev declared from Dockerfile.dev ARG=2.6.1 runtime=2.6.1 matches declared"
  assert_output_contains "summary: 4 ok, 0 fail, 0 skip"
  [[ "$output$stderr" != *"1.18.32"* ]] || {
    echo "the retired .mise.toml opencode key (1.18.32) leaked into the report:" >&2
    echo "$output" >&2
    echo "$stderr" >&2
    return 1
  }
}

# ---- T11b: canonical dev service -> the image ARG is the declared value ---
@test "check-pin-sync: T11b canonical dev service resolves the image ARG -> exit 0 + line names 2.6.1" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "" "1.18.32" "1.4.5" "2.6.1" "1.4.5")"
  export STUB_OPENCODE_VERSION=2.6.1

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 0
  assert_output_contains "ok: opencode dev declared from Dockerfile.dev ARG=2.6.1 runtime=2.6.1 matches declared"
  assert_output_contains "summary: 4 ok, 0 fail, 0 skip"
}

# ---- T11c: declared-vs-runtime mismatch -> exit 1 --------------------------
@test "check-pin-sync: T11c declared-vs-runtime mismatch exits 1" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "" "1.18.32" "1.4.5" "2.6.1" "1.4.5")"
  export STUB_OPENCODE_VERSION=1.99.0

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 1
  assert_stderr_contains "fail: opencode dev runtime mismatch: declared from Dockerfile.dev ARG=2.6.1 runtime=1.99.0"
  assert_output_contains "summary: 3 ok, 1 fail, 0 skip"
}

# ---- T12: single bun mismatch ---------------------------------------------
@test "check-pin-sync: T12 single bun mismatch (Dockerfile.dev) -> exit 1 + fail line + summary: 3 ok, 1 fail, 0 skip" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "" "1.18.32" "1.4.5" "1.18.32" "1.99.0")"
  export STUB_OPENCODE_VERSION=1.18.32

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 1
  assert_stderr_contains "fail: bun — .mise.toml=1.4.5 Dockerfile.dev=1.99.0"
  assert_output_contains "summary: 3 ok, 1 fail, 0 skip"
}

# ---- T13: a duplicate opencode key in .mise.toml is not a source ----------
# The .mise.toml opencode key retired with ADR 17, so the duplicate-key INFRA
# ruling no longer covers it: the ARG still decides the verdict, and a tree
# carrying a stray duplicated key must not hard-fail the gate.
@test "check-pin-sync: T13 duplicate opencode key in .mise.toml is ignored (exit 0)" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "dup-opencode-mise" "1.18.32")"
  export STUB_OPENCODE_VERSION=1.18.32

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 0
  assert_output_contains "ok: opencode dev declared from Dockerfile.dev ARG=1.18.32 runtime=1.18.32 matches declared"
}

# ---- T14: duplicate OPENCODE_VERSION ARG (INFRA) --------------------------
@test "check-pin-sync: T14 duplicate OPENCODE_VERSION ARG in Dockerfile.dev -> exit 2 (INFRA)" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "dup-opencode-docker")"

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 2
  assert_stderr_contains "fail: source defective: Dockerfile.dev has duplicate ARG 'OPENCODE_VERSION'"
  assert_output_contains "summary: 0 ok, 0 fail (infra)"
}

# ---- T15: absent .mise.toml opencode key is never INFRA ------------------
@test "check-pin-sync: T15 missing opencode key in .mise.toml -> real verdict (exit 0 or 1), never exit 2" {
  # The .mise.toml opencode declaration retired (slice 1.2 / ADR 17), so its
  # absence must not fail the source check. The declared value lives in the
  # Dockerfile.dev build ARG; node/pnpm/bun stay required static pairs.
  local tree="$BATS_TEST_TMPDIR/pin-sync"
  mkdir -p "$tree/scripts"
  cp "$REPO_ROOT/scripts/check-pin-sync.sh" "$tree/scripts/check-pin-sync.sh"
  # P-04: the validator sources the shared in-container detector from its
  # own directory, so the copied fixture needs the helper too.
  cp "$REPO_ROOT/scripts/in-container.sh" "$tree/scripts/in-container.sh"
  copy_harness_config "$tree"
  cat > "$tree/.mise.toml" <<'EOF'
[tools]
node = "24.18.0"
pnpm = "10.33.0"
bun = "1.4.5"
EOF
  cat > "$tree/Dockerfile.dev" <<'EOF'
ARG NODE_VERSION=24.18.0
ARG PNPM_VERSION=10.33.0
ARG OPENCODE_VERSION=1.18.32
ARG BUN_VERSION=1.4.5
EOF

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  # A real verdict: exit 0 or 1 only -- never 2, never a missing-declared-value
  # report, never an (infra) summary.
  [ "$status" -eq 0 ] || [ "$status" -eq 1 ] || {
    echo "P3: expected exit 0 or 1 once the .mise.toml opencode key is gone, got exit $status" >&2
    echo "$stderr" >&2
    return 1
  }
  [[ "$stderr" != *"missing key 'opencode'"* ]] || {
    echo "P3: script reported a missing declared opencode value:" >&2
    echo "$stderr" >&2
    return 1
  }
  [[ "$output" != *"(infra)"* ]] || {
    echo "P3: script rendered an INFRA summary without the .mise.toml opencode key:" >&2
    echo "$output" >&2
    return 1
  }
  # The three static pairs still render a verdict.
  assert_output_contains "ok: node 24.18.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: bun 1.4.5 (parity @ Dockerfile.dev)"
}

# ---- T16: missing OPENCODE_VERSION ARG (INFRA) ----------------------------
@test "check-pin-sync: T16 missing OPENCODE_VERSION ARG in Dockerfile.dev -> exit 2 (INFRA)" {
  # Plant .mise.toml with all 4 keys + Dockerfile with only node/pnpm/bun ARGs
  local tree="$BATS_TEST_TMPDIR/pin-sync"
  mkdir -p "$tree/scripts"
  cp "$REPO_ROOT/scripts/check-pin-sync.sh" "$tree/scripts/check-pin-sync.sh"
  # P-04: the validator sources the shared in-container detector from its
  # own directory, so the copied fixture needs the helper too.
  cp "$REPO_ROOT/scripts/in-container.sh" "$tree/scripts/in-container.sh"
  copy_harness_config "$tree"
  cat > "$tree/.mise.toml" <<'EOF'
[tools]
node = "24.18.0"
pnpm = "10.33.0"
opencode = "1.18.32"
bun = "1.4.5"
EOF
  cat > "$tree/Dockerfile.dev" <<'EOF'
ARG NODE_VERSION=24.18.0
ARG PNPM_VERSION=10.33.0
ARG BUN_VERSION=1.4.5
EOF

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 2
  assert_stderr_contains "fail: source defective: Dockerfile.dev is missing ARG 'OPENCODE_VERSION'"
  assert_output_contains "summary: 0 ok, 0 fail (infra)"
}

# ---- T17: missing BUN_VERSION ARG (INFRA) ---------------------------------
@test "check-pin-sync: T17 missing BUN_VERSION ARG in Dockerfile.dev -> exit 2 (INFRA)" {
  # Plant .mise.toml with all 4 keys + Dockerfile with only node/pnpm/opencode ARGs
  local tree="$BATS_TEST_TMPDIR/pin-sync"
  mkdir -p "$tree/scripts"
  cp "$REPO_ROOT/scripts/check-pin-sync.sh" "$tree/scripts/check-pin-sync.sh"
  # P-04: the validator sources the shared in-container detector from its
  # own directory, so the copied fixture needs the helper too.
  cp "$REPO_ROOT/scripts/in-container.sh" "$tree/scripts/in-container.sh"
  copy_harness_config "$tree"
  cat > "$tree/.mise.toml" <<'EOF'
[tools]
node = "24.18.0"
pnpm = "10.33.0"
opencode = "1.18.32"
bun = "1.4.5"
EOF
  cat > "$tree/Dockerfile.dev" <<'EOF'
ARG NODE_VERSION=24.18.0
ARG PNPM_VERSION=10.33.0
ARG OPENCODE_VERSION=1.18.32
EOF

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 2
  assert_stderr_contains "fail: source defective: Dockerfile.dev is missing ARG 'BUN_VERSION'"
  assert_output_contains "summary: 0 ok, 0 fail (infra)"
}

# ---- T18: static pins drift (report-ALL); opencode pair differs silently ---
@test "check-pin-sync: T18 static pins drift (report-ALL) + differing opencode pair is not a fail -> exit 1 + three fail lines + summary: 0 ok, 3 fail, 1 skip" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.19.0" "10.34.0" "" "1.18.32" "1.4.5" "1.18.99" "1.99.0")"
  export STUB_OPENCODE_VERSION=""
  # Host context: an absent runtime is a counted skip here (P-04).
  plant_hostname "$BATS_TEST_TMPDIR/hostctx" "bare-host"

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 1
  assert_stderr_contains "fail: node — .mise.toml=24.18.0 Dockerfile.dev=24.19.0"
  assert_stderr_contains "fail: pnpm — .mise.toml=10.33.0 Dockerfile.dev=10.34.0"
  assert_stderr_contains "fail: bun — .mise.toml=1.4.5 Dockerfile.dev=1.99.0"
  # The .mise.toml opencode key (1.18.32) is NOT a source any more: the ARG
  # (1.18.99) owns the pin, and with the runtime stub answering nothing the
  # fourth verdict is a skip (S2), never a counted ok.
  assert_output_contains "skip: opencode dev declared from Dockerfile.dev ARG=1.18.99 (declared-vs-runtime assertion skipped: opencode --version unavailable on the host)"
  [[ "$stderr" != *"opencode —"* ]] || {
    echo "T18: cross-declaration opencode fail line still emitted:" >&2
    echo "$stderr" >&2
    return 1
  }
  assert_output_contains "summary: 0 ok, 3 fail, 1 skip"
}

# ---- S4: real .mise.toml structural integrity + ARG-owned OpenCode pin ----
@test "check-pin-sync: real .mise.toml structural integrity + OpenCode pin comes from the ARG (S4)" {
  # S4-style structural assertion -- the ONE case that reads the real repo file
  # (documented exception to the FAKE-mock invariant; mirrors check-tools.bats).
  assert_file_contains "$REPO_ROOT/.mise.toml" "[tools]"
  assert_file_contains "$REPO_ROOT/.mise.toml" 'node = "24.18.0"'
  assert_file_contains "$REPO_ROOT/.mise.toml" 'pnpm = "10.33.0"'
  assert_file_contains "$REPO_ROOT/.mise.toml" "derived from Dockerfile.dev ARGs"
  assert_file_contains "$REPO_ROOT/.mise.toml" 'bun = "1.4.5"'
  # Slice 1.2 retired the opencode pin: .mise.toml must NOT declare it - the
  # Dockerfile.dev OPENCODE_VERSION ARG owns it (ADR 17), so a reappearing key
  # would be a second, unaudited declaration.
  ! grep -qE '^opencode[[:space:]]*=' "$REPO_ROOT/.mise.toml" || {
    echo "S4: .mise.toml must not pin opencode (the Dockerfile.dev OPENCODE_VERSION ARG owns it)" >&2
    return 1
  }

  # ARG-owned pin: with no .mise.toml key the declared value comes from the
  # Dockerfile.dev ARG, asserted against the stub runtime. A wrong resolution
  # (empty declared value) exits 1 instead of asserting nothing.
  local tree="$BATS_TEST_TMPDIR/pin-sync-s4"
  mkdir -p "$tree/scripts"
  cp "$REPO_ROOT/scripts/check-pin-sync.sh" "$tree/scripts/check-pin-sync.sh"
  # P-04: the validator sources the shared in-container detector from its
  # own directory, so the copied fixture needs the helper too.
  cp "$REPO_ROOT/scripts/in-container.sh" "$tree/scripts/in-container.sh"
  copy_harness_config "$tree"
  cat > "$tree/.mise.toml" <<'EOF'
[tools]
node = "24.18.0"
pnpm = "10.33.0"
bun = "1.4.5"
EOF
  cat > "$tree/Dockerfile.dev" <<'EOF'
ARG NODE_VERSION=24.18.0
ARG PNPM_VERSION=10.33.0
ARG OPENCODE_VERSION=2.6.1
ARG BUN_VERSION=1.4.5
EOF
  export STUB_OPENCODE_VERSION=2.6.1

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 0
  assert_output_contains "ok: opencode dev declared from Dockerfile.dev ARG=2.6.1 runtime=2.6.1 matches declared"
  assert_output_contains "summary: 4 ok, 0 fail, 0 skip"
}

# ---- Task 1.3 (S1.1): declared-vs-runtime OpenCode assertion ---------------
# Campaign DIA-261119-vioa, retained by ADR 17. INVARIANT: three static
# toolchain pairs (.mise.toml vs Dockerfile.dev) stay static, while the
# OpenCode family's partner is the LIVE runtime (`opencode --version`) - a
# report that carries only the static comparison is a gate failure. The
# fixture tree models the one canonical service: all static pairs match (T1
# shape) while the `opencode` stub on PATH (STUB_OPENCODE_VERSION) reports a
# different version.

@test "check-pin-sync: declared vs runtime OpenCode mismatch fails the gate (task 1.3)" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "" "1.18.32" "1.4.5" "1.18.32" "1.4.5")"
  export STUB_OPENCODE_VERSION=1.99.0

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  [ "$status" -ne 0 ] || {
    echo "RED task 1.3: gate never compared declared vs runtime (declared 1.18.32, runtime 1.99.0) and exited 0" >&2
    return 1
  }
  # The failure report must name the runtime version it observed (a static
  # .mise.toml-vs-Dockerfile fail line would not carry it).
  assert_stderr_contains "1.99.0"
}

@test "check-pin-sync: matching declared-vs-runtime passes with three static pairs kept and a fourth runtime comparison (task 1.3)" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "" "1.18.32" "1.4.5" "1.18.32" "1.4.5")"
  export STUB_OPENCODE_VERSION=1.18.32

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 0
  # The three static toolchain pairs must survive (not a tautology).
  assert_output_contains "ok: node 24.18.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: pnpm 10.33.0 (parity @ Dockerfile.dev)"
  assert_output_contains "ok: bun 1.4.5 (parity @ Dockerfile.dev)"
  # Not shrunk to three pins: four comparisons must still be reported.
  local ok_lines
  ok_lines="$(printf '%s\n' "$output" | grep -c '^ok:' || true)"
  [ "$ok_lines" -ge 4 ] || {
    echo "gate shrank below four comparisons: $ok_lines ok line(s) in:" >&2
    echo "$output" >&2
    return 1
  }
  # INVARIANT (design D2): the fourth family's report must name the live
  # runtime comparison, not just the static .mise.toml-vs-Dockerfile wording -
  # a report without "runtime" means the static-only gate ran.
  assert_output_contains "runtime"
}

# ---- T19: no V1 skip branch survives: 2.x ARG + 1.x runtime fails ----------
# DIA-261119-cbjr deletes the V1 skip branch so the gate can never go
# vacuously green. The exact tree shape that used to skip (no .mise.toml
# opencode key, ARG 2.6.1) and a 1.18.33 runtime must now report a mismatch.
@test "check-pin-sync: T19 2.x ARG with a 1.x runtime fails, never skips" {
  local tree="$BATS_TEST_TMPDIR/pin-sync-v2-only"
  mkdir -p "$tree/scripts"
  cp "$REPO_ROOT/scripts/check-pin-sync.sh" "$tree/scripts/check-pin-sync.sh"
  # P-04: the validator sources the shared in-container detector from its
  # own directory, so the copied fixture needs the helper too.
  cp "$REPO_ROOT/scripts/in-container.sh" "$tree/scripts/in-container.sh"
  copy_harness_config "$tree"
  cat > "$tree/.mise.toml" <<'EOF'
[tools]
node = "24.18.0"
pnpm = "10.33.0"
bun = "1.4.5"
EOF
  cat > "$tree/Dockerfile.dev" <<'EOF'
ARG NODE_VERSION=24.18.0
ARG PNPM_VERSION=10.33.0
ARG OPENCODE_VERSION=2.6.1
ARG BUN_VERSION=1.4.5
EOF
  export STUB_OPENCODE_VERSION=1.18.33

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 1
  assert_stderr_contains "fail: opencode dev runtime mismatch: declared from Dockerfile.dev ARG=2.6.1 runtime=1.18.33"
  assert_output_contains "summary: 3 ok, 1 fail, 0 skip"
  [[ "$output$stderr" != *"skip: opencode"* ]] || {
    echo "T19: the deleted V1 skip branch is back:" >&2
    echo "$output" >&2
    echo "$stderr" >&2
    return 1
  }
}

# ---- T20: a stray .mise.toml opencode key cannot resurrect a V1 verdict ----
# Regression guard for the retired source: the ARG owns the pin, so the
# fixture's toolchain key (1.18.32) must not appear in the verdict - the
# mismatch is reported against the 2.6.1 ARG and the 1.18.33 runtime.
@test "check-pin-sync: T20 stray mise opencode key, ARG 2.6.1 -> mismatch still exits 1 on the ARG" {
  tree="$(setup_pin_sync_tree 1 1 "24.18.0" "10.33.0" "24.18.0" "10.33.0" "" "1.18.32" "1.4.5" "2.6.1" "1.4.5")"
  export STUB_OPENCODE_VERSION=1.18.33

  run --separate-stderr bash "$tree/scripts/check-pin-sync.sh"

  assert_status 1
  assert_stderr_contains "fail: opencode dev runtime mismatch: declared from Dockerfile.dev ARG=2.6.1 runtime=1.18.33"
  assert_output_contains "summary: 3 ok, 1 fail, 0 skip"
}
