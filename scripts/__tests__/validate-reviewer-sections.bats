#!/usr/bin/env bats
# DIA-261216-tcp2 (Wave A): contract-separation coverage for
# scripts/validate-reviewer-sections.sh.
#
# The validator derives ROOT from its own script path, so every test stages a
# hermetic tree under $BATS_TEST_TMPDIR with a COPY of the production script
# under <tree>/scripts/ plus fixture config/agent/knowledge files. The real
# repo config and knowledge artifacts are never touched.
#
# Contract encoded:
#   - analyst.md is the single agent markdown carrying both output-contract
#     blocks (ANALYZER-OUTPUT-CONTRACT and CONSPECTER-OUTPUT-CONTRACT) and
#     both mode markers (ROLE: analyze and ROLE: conspect)
#   - every knowledge/ana*/*-report.md must carry ANALYZER-OUTPUT-CONTRACT and
#     must NOT carry CONSPECTER-OUTPUT-CONTRACT
#   - every knowledge/res*/*-conspect.md must carry CONSPECTER-OUTPUT-CONTRACT
#     and must NOT carry ANALYZER-OUTPUT-CONTRACT
#
# Exit status contract: valid staged tree -> 0; missing marker/contamination
# -> 1 (HARD failure).

load test-helper

SCRIPT="$REPO_ROOT/scripts/validate-reviewer-sections.sh"

write_reviewer_md() {
  local tree="$1"
  mkdir -p "$tree/.opencode/oh-my-opencode-slim"
  cat > "$tree/.opencode/oh-my-opencode-slim/reviewer.md" <<'MD'
# Reviewer

## Spec
Fixture spec section.

## Falsification
Claims are recorded as [FALSIFICATION-N] and must state exactly 3 claims.

## Summary
Fixture summary.
MD
}

write_analyst_md() {
  local tree="$1"
  mkdir -p "$tree/.opencode/agents"
  cat > "$tree/.opencode/agents/analyst.md" <<'MD'
# Analyst

ROLE: analyze
Analysis mode.

ROLE: conspect
Conspect mode.

<!-- ANALYZER-OUTPUT-CONTRACT
schema-version: 1.0
agent: analyzer
claim-type: finding
evidence-source: knowledge/ana-260101-aaaa-sample-report/ana-260101-aaaa-sample-report-report.md
confidence: High
shelf-registration: memory-shelf.yaml (shelf.analyses), delegated to memory-manager
-->

<!-- CONSPECTER-OUTPUT-CONTRACT
schema-version: 1.0
agent: conspecter
phase-a-source-count: 0
phase-a-failures: 0
shelf-registration: memory-shelf.yaml (shelf.conspects), delegated to memory-manager
-->
MD
}

write_valid_artifacts() {
  local tree="$1"
  mkdir -p "$tree/knowledge/ana-260101-aaaa-sample-report"
  cat > "$tree/knowledge/ana-260101-aaaa-sample-report/ana-260101-aaaa-sample-report-report.md" <<'MD'
# Sample analysis report

<!-- ANALYZER-OUTPUT-CONTRACT
schema-version: 1.0
agent: analyzer
claim-type: finding
evidence-source: fixture
confidence: High
shelf-registration: memory-shelf.yaml (shelf.analyses), delegated to memory-manager
-->
MD
  mkdir -p "$tree/knowledge/res-260101-bbbb-sample"
  cat > "$tree/knowledge/res-260101-bbbb-sample/res-260101-bbbb-sample-conspect.md" <<'MD'
# Sample conspect

<!-- CONSPECTER-OUTPUT-CONTRACT
schema-version: 1.0
agent: conspecter
phase-a-source-count: 0
phase-a-failures: 0
shelf-registration: memory-shelf.yaml (shelf.conspects), delegated to memory-manager
-->
MD
}

stage_valid_tree() {
  local tree="$BATS_TEST_TMPDIR/tree"
  mkdir -p "$tree/scripts"
  cp "$SCRIPT" "$tree/scripts/validate-reviewer-sections.sh"
  write_reviewer_md "$tree"
  write_analyst_md "$tree"
  write_valid_artifacts "$tree"
  echo "$tree"
}

@test "validate-reviewer-sections: valid analyst fixture passes" {
  local tree
  tree="$(stage_valid_tree)"
  run bash "$tree/scripts/validate-reviewer-sections.sh"
  assert_status 0
  assert_output_not_contains "FAIL:"
  assert_output_contains "0 failed"
}

@test "validate-reviewer-sections: analyst.md missing a mode marker fails" {
  local tree
  tree="$(stage_valid_tree)"
  # Drop the conspect mode marker only; contracts and artifacts stay valid.
  sed -i.bak '/^ROLE: conspect$/d' "$tree/.opencode/agents/analyst.md"
  run bash "$tree/scripts/validate-reviewer-sections.sh"
  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "ROLE: conspect"
}

@test "validate-reviewer-sections: ana report contaminated with CONSPECTER marker fails" {
  local tree
  tree="$(stage_valid_tree)"
  local report="$tree/knowledge/ana-260101-aaaa-sample-report/ana-260101-aaaa-sample-report-report.md"
  printf '\n<!-- CONSPECTER-OUTPUT-CONTRACT -->\n' >> "$report"
  run bash "$tree/scripts/validate-reviewer-sections.sh"
  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "CONSPECTER-OUTPUT-CONTRACT"
}

@test "validate-reviewer-sections: res conspect contaminated with ANALYZER marker fails" {
  local tree
  tree="$(stage_valid_tree)"
  local conspect="$tree/knowledge/res-260101-bbbb-sample/res-260101-bbbb-sample-conspect.md"
  printf '\n<!-- ANALYZER-OUTPUT-CONTRACT -->\n' >> "$conspect"
  run bash "$tree/scripts/validate-reviewer-sections.sh"
  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "ANALYZER-OUTPUT-CONTRACT"
}
