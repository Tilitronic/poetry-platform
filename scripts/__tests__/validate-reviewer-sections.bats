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
#   - knowledge artifacts with a datetime ID at or after 261216 must carry
#     their mode's contract marker block; legacy artifacts before the cutoff
#     (datetime ID < 261216 or legacy non-datetime ID) that omit both blocks
#     are grandfathered with a non-fatal warning
#   - cross-contamination (carrying the wrong contract marker block) is a HARD
#     failure for every artifact regardless of ID age
#
# Exit status contract: valid staged tree -> 0; missing required marker /
# contamination on a post-cutoff artifact -> 1 (HARD failure); legacy
# pre-cutoff missing both markers -> 0 with a warn line.

load test-helper

SCRIPT="$REPO_ROOT/scripts/validate-reviewer-sections.sh"

write_reviewer_md() {
  local tree="$1"
  mkdir -p "$tree/.opencode/oh-my-opencode-slim"
  cat > "$tree/.opencode/oh-my-opencode-slim/reviewer.md" <<'MD'
# Reviewer

ROLE: review
ROLE: audit
MODE_ERROR: stop immediately on missing, dual, or unknown ROLE marker.
Every report states ACTIVE_MODE: review or ACTIVE_MODE: audit.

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

@test "validate-reviewer-sections: post-cutoff ana report missing both contract blocks hard fails" {
  local tree
  tree="$(stage_valid_tree)"
  mkdir -p "$tree/knowledge/ana-261216-zzzz-sample"
  cat > "$tree/knowledge/ana-261216-zzzz-sample/ana-261216-zzzz-sample-report.md" <<'MD'
# Post-cutoff analysis report

No contract marker block here.
MD
  run bash "$tree/scripts/validate-reviewer-sections.sh"
  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "ana-261216-zzzz-sample-report.md"
}

@test "validate-reviewer-sections: post-cutoff res conspect missing both contract blocks hard fails" {
  local tree
  tree="$(stage_valid_tree)"
  mkdir -p "$tree/knowledge/res-261216-zzzz-sample"
  cat > "$tree/knowledge/res-261216-zzzz-sample/res-261216-zzzz-sample-conspect.md" <<'MD'
# Post-cutoff conspect

No contract marker block here.
MD
  run bash "$tree/scripts/validate-reviewer-sections.sh"
  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "res-261216-zzzz-sample-conspect.md"
}

@test "validate-reviewer-sections: pre-cutoff datetime artifacts missing both blocks warn and pass" {
  local tree
  tree="$(stage_valid_tree)"
  mkdir -p "$tree/knowledge/ana-261215-cccc-legacy"
  cat > "$tree/knowledge/ana-261215-cccc-legacy/ana-261215-cccc-legacy-report.md" <<'MD'
# Legacy analysis report

No contract marker block here.
MD
  mkdir -p "$tree/knowledge/res-261215-dddd-legacy"
  cat > "$tree/knowledge/res-261215-dddd-legacy/res-261215-dddd-legacy-conspect.md" <<'MD'
# Legacy conspect

No contract marker block here.
MD
  run bash "$tree/scripts/validate-reviewer-sections.sh"
  assert_status 0
  assert_output_contains "warn:"
  assert_output_contains "ana-261215-cccc-legacy-report.md"
  assert_output_contains "res-261215-dddd-legacy-conspect.md"
  assert_output_not_contains "FAIL:"
  assert_output_contains "0 failed"
}

@test "validate-reviewer-sections: legacy non-datetime artifacts missing both blocks warn and pass" {
  local tree
  tree="$(stage_valid_tree)"
  mkdir -p "$tree/knowledge/ana007-legacy-sample"
  cat > "$tree/knowledge/ana007-legacy-sample/ana007-legacy-sample-report.md" <<'MD'
# Legacy non-datetime analysis report

No contract marker block here.
MD
  mkdir -p "$tree/knowledge/res002-legacy-sample"
  cat > "$tree/knowledge/res002-legacy-sample/res002-legacy-sample-conspect.md" <<'MD'
# Legacy non-datetime conspect

No contract marker block here.
MD
  run bash "$tree/scripts/validate-reviewer-sections.sh"
  assert_status 0
  assert_output_contains "warn:"
  assert_output_contains "ana007-legacy-sample-report.md"
  assert_output_contains "res002-legacy-sample-conspect.md"
  assert_output_not_contains "FAIL:"
  assert_output_contains "0 failed"
}

@test "validate-reviewer-sections: legacy pre-cutoff ana report with only wrong marker hard fails" {
  local tree
  tree="$(stage_valid_tree)"
  mkdir -p "$tree/knowledge/ana-261215-eeee-contam"
  cat > "$tree/knowledge/ana-261215-eeee-contam/ana-261215-eeee-contam-report.md" <<'MD'
# Legacy analysis report with wrong marker only

<!-- CONSPECTER-OUTPUT-CONTRACT
schema-version: 1.0
agent: conspecter
-->
MD
  run bash "$tree/scripts/validate-reviewer-sections.sh"
  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "CONSPECTER-OUTPUT-CONTRACT"
  assert_output_contains "ana-261215-eeee-contam-report.md"
}

@test "validate-reviewer-sections: post-cutoff res conspect with only wrong marker hard fails" {
  local tree
  tree="$(stage_valid_tree)"
  mkdir -p "$tree/knowledge/res-261216-ffff-contam"
  cat > "$tree/knowledge/res-261216-ffff-contam/res-261216-ffff-contam-conspect.md" <<'MD'
# Post-cutoff conspect with wrong marker only

<!-- ANALYZER-OUTPUT-CONTRACT
schema-version: 1.0
agent: analyzer
-->
MD
  run bash "$tree/scripts/validate-reviewer-sections.sh"
  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "ANALYZER-OUTPUT-CONTRACT"
  assert_output_contains "res-261216-ffff-contam-conspect.md"
}

@test "validate-reviewer-sections: reviewer.md missing ROLE: audit fails the two-mode contract" {
  local tree
  tree="$(stage_valid_tree)"
  sed -i.bak '/^ROLE: audit$/d' "$tree/.opencode/oh-my-opencode-slim/reviewer.md"
  run bash "$tree/scripts/validate-reviewer-sections.sh"
  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "ROLE: audit"
}

@test "validate-reviewer-sections: reviewer.md missing MODE_ERROR fails the two-mode contract" {
  local tree
  tree="$(stage_valid_tree)"
  sed -i.bak '/MODE_ERROR/d' "$tree/.opencode/oh-my-opencode-slim/reviewer.md"
  run bash "$tree/scripts/validate-reviewer-sections.sh"
  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "MODE_ERROR"
}

@test "validate-reviewer-sections: reviewer.md missing ACTIVE_MODE fails the two-mode contract" {
  local tree
  tree="$(stage_valid_tree)"
  sed -i.bak '/ACTIVE_MODE/d' "$tree/.opencode/oh-my-opencode-slim/reviewer.md"
  run bash "$tree/scripts/validate-reviewer-sections.sh"
  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "ACTIVE_MODE"
}
