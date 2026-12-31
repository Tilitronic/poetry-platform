#!/usr/bin/env bats
# Contract tests for scripts/check-harness-portability.sh.
# Campaign ticket DIA-261230-2tlq (RED lane).
#
# The portability gate flags forbidden hardcoded project literals in portable
# scripts under scripts/ while ignoring test/doc/generated trees, the root
# manifest, and the gate itself. Fixtures run under PORTABILITY_ROOT so the
# real repo tree is never modified.

load test-helper

REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/../.." && pwd)"
PORTABILITY="$REPO_ROOT/scripts/check-harness-portability.sh"

@test "portability: refactored repo passes from an arbitrary cwd" {
  run bash -c 'cd "$1" && exec bash "$2"' _ "$BATS_TEST_TMPDIR" "$PORTABILITY"
  assert_status 0
}

@test "portability: each forbidden literal in scripts/ fails with file:line and literal" {
  local literals=(
    "poetry-platform"
    "poetry-dev"
    "apps/"
    "packages/"
    "docs/dev-infra-audit/tickets"
  )
  local i=0 literal root
  for literal in "${literals[@]}"; do
    i=$((i + 1))
    root="$BATS_TEST_TMPDIR/root-$i"
    mkdir -p "$root/scripts"
    cat > "$root/scripts/sample.sh" <<EOF
#!/usr/bin/env bash
echo "$literal"
EOF
    run env PORTABILITY_ROOT="$root" bash "$PORTABILITY"
    if [ "$status" -ne 1 ]; then
      echo "expected exit 1 for literal '$literal', got $status" >&2
      echo "$output" >&2
      return 1
    fi
    assert_output_contains "scripts/sample.sh:2"
    assert_output_contains "$literal"
  done
}

@test "portability: ignored trees and root manifest do not fail the scan" {
  local root="$BATS_TEST_TMPDIR/ignored"
  mkdir -p "$root/scripts" "$root/docs" "$root/knowledge" "$root/apps" "$root/packages" "$root/scripts/__tests__"
  printf '#!/usr/bin/env bash\n# poetry-platform poetry-dev apps/ packages/ docs/dev-infra-audit/tickets\n' \
    > "$root/docs/sample.sh"
  printf '#!/usr/bin/env bash\n# poetry-platform poetry-dev apps/ packages/ docs/dev-infra-audit/tickets\n' \
    > "$root/knowledge/sample.sh"
  printf '#!/usr/bin/env bash\n# poetry-platform poetry-dev apps/ packages/ docs/dev-infra-audit/tickets\n' \
    > "$root/apps/sample.sh"
  printf '#!/usr/bin/env bash\n# poetry-platform poetry-dev apps/ packages/ docs/dev-infra-audit/tickets\n' \
    > "$root/packages/sample.sh"
  printf '#!/usr/bin/env bats\n# poetry-platform poetry-dev apps/ packages/ docs/dev-infra-audit/tickets\n' \
    > "$root/scripts/__tests__/sample.bats"
  cat > "$root/.harness.yaml" <<'YAML'
schema_version: 1
project:
  name: poetry-platform
  container:
    name: poetry-dev
YAML
  printf '#!/usr/bin/env bash\necho portable\n' > "$root/scripts/clean.sh"

  run env PORTABILITY_ROOT="$root" bash "$PORTABILITY"
  assert_status 0
}

@test "portability: plugin tree flags docs/dev-infra-audit/tickets with file:line" {
  local root="$BATS_TEST_TMPDIR/plugin-literal-dir"
  mkdir -p "$root/.opencode/plugins"
  cat > "$root/.opencode/plugins/sample.ts" <<'EOF'
// sample plugin fixture
export const ticketsDir = "docs/dev-infra-audit/tickets"
EOF

  run env PORTABILITY_ROOT="$root" bash "$PORTABILITY"
  assert_status 1
  assert_output_contains ".opencode/plugins/sample.ts:2"
  assert_output_contains "docs/dev-infra-audit/tickets"
}

@test "portability: plugin tree flags poetry-platform with file:line" {
  local root="$BATS_TEST_TMPDIR/plugin-literal-name"
  mkdir -p "$root/.opencode/plugins"
  cat > "$root/.opencode/plugins/sample.ts" <<'EOF'
// sample plugin fixture
export const projectName = "poetry-platform"
EOF

  run env PORTABILITY_ROOT="$root" bash "$PORTABILITY"
  assert_status 1
  assert_output_contains ".opencode/plugins/sample.ts:2"
  assert_output_contains "poetry-platform"
}

@test "portability: plugin tests, scratch dir and marked fallback region are excluded" {
  local root="$BATS_TEST_TMPDIR/plugin-exclusions"
  mkdir -p "$root/.opencode/plugins/__tests__" "$root/.opencode/plugins/lib/.scratch"
  cat > "$root/.opencode/plugins/__tests__/fixture.test.ts" <<'EOF'
export const a = "poetry-platform"
export const b = "docs/dev-infra-audit/tickets"
EOF
  cat > "$root/.opencode/plugins/lib/.scratch/probe.ts" <<'EOF'
export const a = "poetry-platform"
export const b = "docs/dev-infra-audit/tickets"
EOF
  cat > "$root/.opencode/plugins/lib/harness.ts" <<'EOF'
// HARNESS-FALLBACK-DEFAULTS-BEGIN
export const fallbackProject = "poetry-platform"
export const fallbackTicketsDir = "docs/dev-infra-audit/tickets"
// HARNESS-FALLBACK-DEFAULTS-END
export const runtime = "harness"
EOF

  run env PORTABILITY_ROOT="$root" bash "$PORTABILITY"
  assert_status 0
}

@test "portability: literal outside the marked fallback region in harness.ts fails" {
  local root="$BATS_TEST_TMPDIR/plugin-marked-outside"
  mkdir -p "$root/.opencode/plugins/lib"
  cat > "$root/.opencode/plugins/lib/harness.ts" <<'EOF'
// HARNESS-FALLBACK-DEFAULTS-BEGIN
export const fallbackTicketsDir = "docs/dev-infra-audit/tickets"
// HARNESS-FALLBACK-DEFAULTS-END
export const leaked = "docs/dev-infra-audit/tickets"
EOF

  run env PORTABILITY_ROOT="$root" bash "$PORTABILITY"
  assert_status 1
  assert_output_contains ".opencode/plugins/lib/harness.ts:4"
  assert_output_contains "docs/dev-infra-audit/tickets"
}

@test "portability: review-bundle fallback literal inside marked region is allowed" {
  local root="$BATS_TEST_TMPDIR/review-bundle-inside"
  mkdir -p "$root/scripts"
  cat > "$root/scripts/review-bundle.mjs" <<'EOF'
// HARNESS-FALLBACK-DEFAULTS-BEGIN
export const fallbackTicketsDir = "docs/dev-infra-audit/tickets"
// HARNESS-FALLBACK-DEFAULTS-END
export const ok = "portable"
EOF

  run env PORTABILITY_ROOT="$root" bash "$PORTABILITY"
  assert_status 0
}

@test "portability: review-bundle literal outside marked region fails with file:line" {
  local root="$BATS_TEST_TMPDIR/review-bundle-outside"
  mkdir -p "$root/scripts"
  cat > "$root/scripts/review-bundle.mjs" <<'EOF'
// HARNESS-FALLBACK-DEFAULTS-BEGIN
export const fallbackTicketsDir = "docs/dev-infra-audit/tickets"
// HARNESS-FALLBACK-DEFAULTS-END
export const leaked = "docs/dev-infra-audit/tickets"
EOF

  run env PORTABILITY_ROOT="$root" bash "$PORTABILITY"
  assert_status 1
  assert_output_contains "scripts/review-bundle.mjs:4"
  assert_output_contains "docs/dev-infra-audit/tickets"
}
