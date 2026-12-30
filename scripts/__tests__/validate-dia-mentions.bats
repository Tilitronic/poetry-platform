#!/usr/bin/env bats
# Meta-tests for scripts/validate-dia-mentions.sh (DIA-234). The gate allows a
# file:token MULTISET of grandfathered bare references and fails when the
# observed multiset exceeds it (DIA-261112-exon W2-D C-04).
#
# Isolation: the validator derives its root from its own location, so each test
# copies it into $BATS_TEST_TMPDIR/<tree>/scripts/ and writes the fixture
# AGENTS.md one level above - the real AGENTS.md is never touched.

load test-helper

DIA_SCRIPT="$REPO_ROOT/scripts/validate-dia-mentions.sh"

# setup_tree <name>: hermetic fixture root with the validator in scripts/.
setup_tree() {
  local tree="$BATS_TEST_TMPDIR/$1"
  mkdir -p "$tree/scripts"
  cp "$DIA_SCRIPT" "$tree/scripts/validate-dia-mentions.sh"
  copy_harness_config "$tree"
  echo "$tree"
}

@test "validate-dia-mentions: a tree whose references all carry slugs exits 0" {
  local tree
  tree="$(setup_tree clean)"
  printf '# Fixture\n\nSee DIA-001 %s for context.\n' "'slugged'" > "$tree/AGENTS.md"

  run bash "$tree/scripts/validate-dia-mentions.sh"

  assert_status 0
  assert_output_contains "ok: all DIA references in AGENTS.md include slugs"
}

@test "validate-dia-mentions: one planted bare reference exits 1" {
  local tree
  tree="$(setup_tree planted)"
  printf '# Fixture\n\nSee DIA-999999 for details.\n' > "$tree/AGENTS.md"

  run bash "$tree/scripts/validate-dia-mentions.sh"

  assert_status 1
  assert_output_contains "bare 'DIA-999999'"
  assert_output_contains "new: AGENTS.md:DIA-999999 has no allowance left"
}
