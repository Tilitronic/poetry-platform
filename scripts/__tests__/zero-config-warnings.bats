#!/usr/bin/env bats
# Regression tests for campaign ticket DIA-261231-dls1: zero-warning
# config/skills/model-registry gates.
#
# These tests are intentionally RED against the current tree:
#   1. audit-agent-tool-coverage.sh on the live .opencode/opencode.jsonc must
#      report 0 gaps and 0 warnings with the full 25-tool census universe;
#   2. validate-skills.sh on the live tree must emit no warn: line;
#   3. an unset GLOBAL_SKILLS_ROOT with no default global tree must NOT warn,
#      while an EXPLICITLY set missing GLOBAL_SKILLS_ROOT still must warn;
#   4. validate-model-ids.sh on the live tree must emit no warn: line;
#   5. model-registry entries marked documentation_only: true are quiet;
#      unmarked absent entries still warn.
#
# Isolation: live-tree checks are read-only. Fixture checks build hermetic
# trees under $BATS_TEST_TMPDIR and point the scripts at them via their
# existing env seams (SKILLS_ROOT / GLOBAL_SKILLS_ROOT / MODEL_IDS_ROOT /
# AUDIT_TOOL_CENSUS_FILE). No production or config files are edited.

load test-helper

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
AUDIT_SCRIPT="$REPO_ROOT/scripts/audit-agent-tool-coverage.sh"
SKILLS_SCRIPT="$REPO_ROOT/.opencode/scripts/validate-skills.sh"
MODEL_VALIDATOR="$REPO_ROOT/scripts/validate-model-ids.sh"

# write_census_25 <file>: the exact 25-tool census universe the zero-warning
# audit gate is defined against.
write_census_25() {
  local file="$1"
  cat > "$file" <<'JSON'
{
  "tools": {
    "*": true,
    "ast_grep_search": true,
    "codesearch": true,
    "context7_*": true,
    "edit": true,
    "external_directory": true,
    "fetch-source": true,
    "gh_grep_*": true,
    "glob": true,
    "grep": true,
    "interview_submit_state": true,
    "list": true,
    "lsp": true,
    "marketplace_inspect": true,
    "marketplace_manage": true,
    "question": true,
    "read": true,
    "shell": true,
    "skill": true,
    "subagent": true,
    "task_cancel": true,
    "task_reply": true,
    "task_report": true,
    "task_status": true,
    "todowrite": true
  }
}
JSON
}

# write_valid_skill <root> <name> <body>: minimal valid skill fixture with
# frontmatter name+description+license and the supplied body.
write_valid_skill() {
  local root="$1" name="$2" body="$3"
  mkdir -p "$root/$name"
  printf '%s\n' "---
name: $name
description: Minimal fixture skill. Use when testing.
license: MIT
---

$body
" > "$root/$name/SKILL.md"
}

# write_m4_skill <root> <name>: M4-compliant Socratic-interview fixture that
# validate-skills.sh hard-requires (openspec-propose, domain-grilling).
write_m4_skill() {
  local root="$1" name="$2"
  write_valid_skill "$root" "$name" "Use when testing.
<!-- FIRST-QUESTION -->
What is the primary hypothesis this feature/design validates, and how will you know if it is falsified?
Example: what is the most important thing to verify first?"
}

# install_fake_opencode <fakebin>: fake opencode CLI serving a canned catalog
# containing the valid fixture model ID.
install_fake_opencode() {
  local dir="$1"
  mkdir -p "$dir"
  cat > "$dir/opencode" <<'FAKE'
#!/usr/bin/env bash
[ "${1:-}" = "models" ] || exit 1
cat <<'CATALOG'
opencode-go/deepseek-v4.1-flash
CATALOG
FAKE
  chmod +x "$dir/opencode"
}

# write_model_fixture <tree>: minimal config root accepted by MODEL_IDS_ROOT
# whose dispatch-actuating model IDs are all valid catalog entries.
write_model_fixture() {
  local tree="$1"
  mkdir -p "$tree/.opencode"
  cat > "$tree/.opencode/oh-my-opencode-slim.jsonc" <<'JSONC'
{
  "presets": {
    "fixture": {
      "architector": {
        "model": [ "opencode-go/deepseek-v4.1-flash" ]
      }
    }
  },
  "council": {
    "presets": {
      "default": {
        "deepseek": { "model": "opencode-go/deepseek-v4.1-flash" }
      }
    }
  }
}
JSONC
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "agent": { "coder": { "model": "opencode-go/deepseek-v4.1-flash" } }
}
JSONC
}

@test "zero-warnings: live opencode.jsonc audit reports 11 agents, 0 gaps, 0 warnings" {
  local census="$BATS_TEST_TMPDIR/census.json"
  write_census_25 "$census"

  run env AUDIT_TOOL_CENSUS_FILE="$census" bash "$AUDIT_SCRIPT" "$REPO_ROOT/.opencode/opencode.jsonc"

  assert_status 0
  assert_output_not_contains "WARN:"
  assert_output_not_contains "FAIL:"
  assert_output_contains "11 agents audited, 0 gaps, 0 warnings"
}

@test "zero-warnings: live validate-skills.sh emits no warn lines" {
  run env -u GLOBAL_SKILLS_ROOT bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_not_contains "warn:"
  assert_output_contains "0 failed"
}

@test "zero-warnings: skills validator stays quiet when GLOBAL_SKILLS_ROOT is unset and default is absent" {
  local fixtures="$BATS_TEST_TMPDIR/skills"
  local home="$BATS_TEST_TMPDIR/home"
  mkdir -p "$fixtures" "$home"
  write_valid_skill "$fixtures" "fixture-skill" "Use when testing."
  write_m4_skill "$fixtures" "openspec-propose"
  write_m4_skill "$fixtures" "domain-grilling"

  # Default global tree under HOME does not exist and GLOBAL_SKILLS_ROOT is
  # unset: absence is the normal environment, so no warning is emitted.
  run env -u GLOBAL_SKILLS_ROOT -u XDG_CONFIG_HOME HOME="$home" SKILLS_ROOT="$fixtures" bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_not_contains "warn: global skills directory not found"
  assert_output_contains "0 failed"

  # An explicitly configured missing path is a real misconfiguration and
  # keeps the warn line (exit still 0).
  run env -u XDG_CONFIG_HOME HOME="$home" SKILLS_ROOT="$fixtures" GLOBAL_SKILLS_ROOT="$BATS_TEST_TMPDIR/missing-global" bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_contains "warn: global skills directory not found"
}

@test "zero-warnings: live validate-model-ids.sh emits no warn lines" {
  run bash "$MODEL_VALIDATOR"

  assert_status 0
  assert_output_not_contains "warn:"
  if ! command -v opencode >/dev/null 2>&1 && [[ "$output" == *"SKIPPED: opencode models unavailable"* ]]; then
    skip "opencode CLI unavailable outside dev container"
  fi
  assert_output_contains "0 failed"
}

@test "zero-warnings: model registry entry marked documentation_only does not warn" {
  local tree="$BATS_TEST_TMPDIR/registry-marked"
  local fakebin="$BATS_TEST_TMPDIR/fakebin"
  install_fake_opencode "$fakebin"
  write_model_fixture "$tree"
  mkdir -p "$tree/knowledge"
  cat > "$tree/knowledge/model-registry.yaml" <<'YAML'
schema_version: "1.0"
models:
  - model_id: "old-marked-model"
    documentation_only: true
YAML

  run env PATH="$fakebin:$PATH" MODEL_IDS_ROOT="$tree" bash "$MODEL_VALIDATOR"

  assert_status 0
  assert_output_not_contains "warn:"
  assert_output_not_contains "old-marked-model"
}

@test "zero-warnings: unmarked absent registry entry still warns, marked entry stays quiet" {
  local tree="$BATS_TEST_TMPDIR/registry-mixed"
  local fakebin="$BATS_TEST_TMPDIR/fakebin"
  install_fake_opencode "$fakebin"
  write_model_fixture "$tree"
  mkdir -p "$tree/knowledge"
  cat > "$tree/knowledge/model-registry.yaml" <<'YAML'
schema_version: "1.0"
models:
  - model_id: "old-marked-model"
    documentation_only: true
  - model_id: "old-unmarked-model"
YAML

  run env PATH="$fakebin:$PATH" MODEL_IDS_ROOT="$tree" bash "$MODEL_VALIDATOR"

  assert_status 0
  assert_output_not_contains "old-marked-model"
  [ "$(printf '%s\n' "$output" | grep -c 'warn:.*old-unmarked-model')" -ge 1 ] || {
    echo "expected a warn: line mentioning old-unmarked-model" >&2
    echo "--- output ---" >&2
    echo "$output" >&2
    return 1
  }
}

@test "zero-warnings: documentation_only detection is field-order independent and nested-list safe" {
  local tree="$BATS_TEST_TMPDIR/registry-field-order"
  local fakebin="$BATS_TEST_TMPDIR/fakebin"
  install_fake_opencode "$fakebin"
  write_model_fixture "$tree"
  mkdir -p "$tree/knowledge"
  cat > "$tree/knowledge/model-registry.yaml" <<'YAML'
schema_version: "1.0"
models:
  - documentation_only: true
    model_id: "flag-before-id"
  - model_id: "nested-lane-list"
    documentation_only: true
    lane:
      - coder
      - reviewer
  - model_id: "unmarked-with-block-list"
    lane:
      - coder
YAML

  run env PATH="$fakebin:$PATH" MODEL_IDS_ROOT="$tree" bash "$MODEL_VALIDATOR"

  assert_status 0
  assert_output_not_contains "flag-before-id"
  assert_output_not_contains "nested-lane-list"
  [ "$(printf '%s\n' "$output" | grep -c 'warn:.*unmarked-with-block-list')" -ge 1 ] || {
    echo "expected a warn: line mentioning unmarked-with-block-list" >&2
    echo "--- output ---" >&2
    echo "$output" >&2
    return 1
  }
}
