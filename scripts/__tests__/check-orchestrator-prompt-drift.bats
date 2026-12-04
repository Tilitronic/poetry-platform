#!/usr/bin/env bats
# DIA-097 approved item 3: unit tests for
# scripts/check-orchestrator-prompt-drift.sh (2026-08-13, implementation lane;
# marker-set extension 2026-08-13 by the ai-auditor Minor fix lane - 5 -> 8
# markers, +3 tests below; hoist to a single md source DIA-261126-q9r9 / ADR 16
# - the fixture writer now seeds orchestrator.md and the jsonc carries NO inline
# prompt, plus a new negative case for an inline prompt reappearing; the
# batch-approval marker was RETIRED with the boot gate, so the contract is now
# 8 markers).
# The script greps the hoisted orchestrator prompt
# (.opencode/oh-my-opencode-slim/orchestrator.md) for REQUIRED delegation-rule
# markers and fails the config gate when any marker is missing, when the prompt
# file is missing, or when an audited preset (mimo-balanced /
# openai-first-cost-balanced) carries an inline orchestrator.prompt - an inline
# copy silently overrides the md at runtime (OMO 3.0.7 precedence).
#
# Isolation strategy (validate-decision-variants.bats / validate-agent-names
# .bats conventions): every test builds a throwaway fixture tree under
# $BATS_TEST_TMPDIR and runs the checker against it via the SLIM_JSONC /
# ORCH_PROMPT_MD env overrides. The REAL config and prompt file are NEVER
# touched. Fixtures are fake prompts - with/without the required markers -
# proving the checker catches drift without depending on the live config.
#
# DIA-261203-j8zz extension (20 tests, A1-A5 below): the gate also audits the
# ROUTING layer, which the marker/preset contract above cannot see:
#   A1 routing completeness - every agent carrying orchestratorPrompt must
#      appear in the `## DELEGATION DIRECTORY` section of the hoisted prompt.
#   A2 routing-only shape - orchestratorPrompt is short routing text, never a
#      lane body (no `## ` header, at most 3 lines), and never preset-scoped
#      under presets.<preset>.<lane> (the researcher regression shape).
#   A3 body-less lanes - every listed lane resolves to a NON-EMPTY
#      OMO_PROMPTS_DIR/<lane>.md or AGENTS_DIR/<lane>.md, except the
#      designer / observer / code-navigator exemptions (no native body).
#   A3f dual-directory shadow - a listed lane may have a body file in AT MOST
#      ONE of the two body directories. Two non-blank copies existing at once
#      are a latent defect: the losing copy is dead prompt text that no other
#      check can see.
#   A4 FIXED_POINT contract - no FIXED_POINT in any orchestratorPrompt, and
#      the `## Dispatch payload contract` header appears exactly once across
#      orchestrator.md + orchestrator_append.md, whose copy carries
#      `FIXED_POINT:`.
#   A5 dead inline prompt - an agents.<lane>.prompt coexisting with a real
#      file-channel body is dead config. Which copy wins depends on the
#      channel: a native .opencode/agents/<lane>.md body WINS (inline key
#      INERT), while a lone .opencode/oh-my-opencode-slim/<lane>.md is
#      SHADOWED by the inline prompt. Either way the inline key is deleted.
# Cycle-2 hardening (same ticket): the four holes these tests close are a byte
# cap on routing text (A2e), whitespace-only body files (A3e), a FIXED_POINT:
# marker living only in HTML-commented or fenced dead text (A4e), and a
# preset-scoped inline prompt on a NON-orchestrator lane (A5c).
# Three env overrides keep these fixtures hermetic: ORCH_APPEND_MD,
# OMO_PROMPTS_DIR, AGENTS_DIR. Every routing test pins all three; none of them
# leans on the script's defaults. The defect-expecting cases are red on their
# own; the PASS cases carry a CONTROL run of the same defect first, so a
# pass-only assertion cannot be vacuously green before the behaviour exists.

load test-helper

REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/../.." && pwd)"
CHECKER="$REPO_ROOT/scripts/check-orchestrator-prompt-drift.sh"

# A prompt carrying ALL required markers (what a non-drifted orchestrator
# prompt must contain). Written with the exact marker spellings the checker
# greps for (pure-dispatch appears uppercase as PURE-DISPATCH in the real
# prompts; the checker matches it case-insensitively). The last three clauses
# mirror the DIA-097-added content locked by the ai-auditor Minor fix: the
# DIA-126a READ-SCOPE note, the EBDV (DIA-115) clause, and the 15/25 threshold
# text (READ-SCOPE / EBDV / 15% (primary) are the three new needles).
FULL_PROMPT="Orchestrator Operating Rules: you are delegation-only and FORBIDDEN from reading repo files. DIA-133: consult the model registry. PURE-DISPATCH RULE: every task() call is the sole tool call. The orchestrator has no bash tool by design. DIA-126a READ-SCOPE NOTE: read/glob allow-list expanded 2026-08-13. EBDV (DIA-115): evidence-backed decision variants. Self-rerun at >=15% (primary) / >=25% (safety-net). TODOWRITE DIA-260819-880v: use todowrite for >=3-step work."

# A full-marker prompt minus ONE marker's clause (each drifty test below spells
# its variant out explicitly - the removed clause is exactly the needle the
# checker must miss, so gap-count assertions stay accurate). READ-SCOPE /
# EBDV / 15% (primary) are the three markers added by the ai-auditor Minor fix.
DRIFTY_NO_DIA133="Orchestrator Operating Rules: you are delegation-only and FORBIDDEN from reading repo files. PURE-DISPATCH RULE: every task() call is the sole tool call. The orchestrator has no bash tool by design. DIA-126a READ-SCOPE NOTE: read/glob allow-list expanded 2026-08-13. EBDV (DIA-115): evidence-backed decision variants. Self-rerun at >=15% (primary) / >=25% (safety-net). TODOWRITE DIA-260819-880v: use todowrite for >=3-step work."
DRIFTY_NO_DELEGATION="Orchestrator Operating Rules: DIA-133: consult the model registry. PURE-DISPATCH RULE: every task() call is the sole tool call. The orchestrator has no bash tool by design. DIA-126a READ-SCOPE NOTE: read/glob allow-list expanded 2026-08-13. EBDV (DIA-115): evidence-backed decision variants. Self-rerun at >=15% (primary) / >=25% (safety-net). TODOWRITE DIA-260819-880v: use todowrite for >=3-step work."
DRIFTY_NO_BASH="Orchestrator Operating Rules: you are delegation-only and FORBIDDEN from reading repo files. DIA-133: consult the model registry. PURE-DISPATCH RULE: every task() call is the sole tool call. DIA-126a READ-SCOPE NOTE: read/glob allow-list expanded 2026-08-13. EBDV (DIA-115): evidence-backed decision variants. Self-rerun at >=15% (primary) / >=25% (safety-net). TODOWRITE DIA-260819-880v: use todowrite for >=3-step work."
DRIFTY_NO_READSCOPE="Orchestrator Operating Rules: you are delegation-only and FORBIDDEN from reading repo files. DIA-133: consult the model registry. PURE-DISPATCH RULE: every task() call is the sole tool call. The orchestrator has no bash tool by design. EBDV (DIA-115): evidence-backed decision variants. Self-rerun at >=15% (primary) / >=25% (safety-net). TODOWRITE DIA-260819-880v: use todowrite for >=3-step work."
DRIFTY_NO_EBDV="Orchestrator Operating Rules: you are delegation-only and FORBIDDEN from reading repo files. DIA-133: consult the model registry. PURE-DISPATCH RULE: every task() call is the sole tool call. The orchestrator has no bash tool by design. DIA-126a READ-SCOPE NOTE: read/glob allow-list expanded 2026-08-13. Self-rerun at >=15% (primary) / >=25% (safety-net). TODOWRITE DIA-260819-880v: use todowrite for >=3-step work."
DRIFTY_NO_THRESHOLD="Orchestrator Operating Rules: you are delegation-only and FORBIDDEN from reading repo files. DIA-133: consult the model registry. PURE-DISPATCH RULE: every task() call is the sole tool call. The orchestrator has no bash tool by design. DIA-126a READ-SCOPE NOTE: read/glob allow-list expanded 2026-08-13. EBDV (DIA-115): evidence-backed decision variants. TODOWRITE DIA-260819-880v: use todowrite for >=3-step work."
DRIFTY_NO_TODOWRITE="Orchestrator Operating Rules: you are delegation-only and FORBIDDEN from reading repo files. DIA-133: consult the model registry. PURE-DISPATCH RULE: every task() call is the sole tool call. The orchestrator has no bash tool by design. DIA-126a READ-SCOPE NOTE: read/glob allow-list expanded 2026-08-13. EBDV (DIA-115): evidence-backed decision variants. Self-rerun at >=15% (primary) / >=25% (safety-net)."

# fixture_dir: echoes a fresh throwaway tree (created on demand).
fixture_dir() {
  local dir="$BATS_TEST_TMPDIR/fixture"
  mkdir -p "$dir"
  echo "$dir"
}

# write_prompt <dir> [prompt]: seeds the hoisted prompt file (the single source
# the checker audits). Defaults to FULL_PROMPT.
write_prompt() {
  local dir="$1" text="${2:-$FULL_PROMPT}"
  printf '%s\n' "$text" > "$dir/orchestrator.md"
}

# write_config <file> [inline_preset] [inline_prompt]:
# writes a minimal JSONC config with the 2 audited presets and NO inline
# orchestrator.prompt - the hoisted md is the single source post-ADR-16.
# Passing inline_preset re-adds an inline prompt to that one preset, which is
# exactly the silent-override hazard the checker must reject.
write_config() {
  local file="$1" inline_name="${2:-}" inline_prompt="${3:-}"
  local names=(mimo-balanced openai-first-cost-balanced)
  local name
  {
    printf '{\n  "presets": {\n'
    for name in "${names[@]}"; do
      printf '    "%s": {\n      "orchestrator": {\n        "model": "test/model",\n' "$name"
      if [ "$name" = "$inline_name" ]; then
        printf '        "prompt": "%s"\n' "$inline_prompt"
      else
        printf '        "variant": "high"\n'
      fi
      printf '      }\n    }'
      [ "$name" = "openai-first-cost-balanced" ] || printf ','
      printf '\n'
    done
    printf '  }\n}\n'
  } > "$file"
}

# ---------------------------------------------------------------------------
# Routing-layer fixtures (DIA-261203-j8zz)
# ---------------------------------------------------------------------------

# A well-formed orchestrator_append.md: the `## Dispatch payload contract`
# header exactly ONCE and the FIXED_POINT marker the reviewer envelope needs.
APPEND_OK='## Dispatch payload contract (DIA-261021-cs3v)

Put FIXED_POINT: <ref> on its own line in the prompt, exactly once.'

# routing_fixture: fixture root plus the two body directories. They exist even
# when empty so a MISSING directory can never be confused with a body-less
# lane.
routing_fixture() {
  local dir
  dir="$(fixture_dir)"
  mkdir -p "$dir/prompts" "$dir/agents"
  echo "$dir"
}

# write_dir_prompt <dir> <lane>...: FULL_PROMPT (all 8 markers) followed by a
# DELEGATION DIRECTORY section listing the given lanes. The line shape mirrors
# the real .opencode/oh-my-opencode-slim/orchestrator.md exactly:
# `- <lane>: <description>`, section header `## DELEGATION DIRECTORY`.
write_dir_prompt() {
  local dir="$1" lane
  shift
  {
    printf '%s\n\n' "$FULL_PROMPT"
    printf '## DELEGATION DIRECTORY\n\n'
    for lane in "$@"; do
      printf -- '- %s: fixture lane description\n' "$lane"
    done
  } > "$dir/orchestrator.md"
}

# write_append <dir> [text]: seeds ORCH_APPEND_MD (defaults to APPEND_OK).
write_append() {
  local dir="$1" text="${2:-$APPEND_OK}"
  printf '%s\n' "$text" > "$dir/orchestrator_append.md"
}

# write_body <dir> <prompts|agents> <lane> [text]: a non-empty lane body file.
write_body() {
  local dir="$1" sub="$2" lane="$3" text="${4:-Fixture body for the $lane lane.}"
  printf '%s\n' "$text" > "$dir/$sub/$lane.md"
}

# write_config_agents <file> [agents-json]: the 2 audited presets with NO
# inline orchestrator.prompt, plus an `agents` block spliced verbatim (may be
# omitted entirely - the pre-existing fixtures have no agents key either).
write_config_agents() {
  local file="$1" agents_json="${2:-}"
  {
    printf '{\n'
    [ -z "$agents_json" ] || printf '  "agents": %s,\n' "$agents_json"
    printf '  "presets": {\n'
    printf '    "mimo-balanced": { "orchestrator": { "model": "test/model" } },\n'
    printf '    "openai-first-cost-balanced": { "orchestrator": { "model": "test/model" } }\n'
    printf '  }\n}\n'
  } > "$file"
}

# run_checker <dir> [config]: run the checker against the fixture tree with
# EVERY override pinned, so no routing test reads the real .opencode tree.
run_checker() {
  local dir="$1" config="${2:-$1/slim.jsonc}"
  SLIM_JSONC="$config" \
    ORCH_PROMPT_MD="$dir/orchestrator.md" \
    ORCH_APPEND_MD="$dir/orchestrator_append.md" \
    OMO_PROMPTS_DIR="$dir/prompts" \
    AGENTS_DIR="$dir/agents" \
    run bash "$CHECKER"
}

@test "check-orchestrator-prompt-drift: prompt with all markers and no inline preset prompt PASSES" {
  dir="$(fixture_dir)"
  write_prompt "$dir"
  write_config "$dir/ok.jsonc"

  SLIM_JSONC="$dir/ok.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" run bash "$CHECKER"

  assert_status 0
  assert_output_contains "2 preset(s) checked, 8 markers each, 0 gaps"
  assert_output_contains "no inline prompt"
  assert_output_not_contains "FAIL"
}

@test "check-orchestrator-prompt-drift: missing DIA-133 marker FAILS with 1 gap" {
  dir="$(fixture_dir)"
  write_prompt "$dir" "$DRIFTY_NO_DIA133"
  write_config "$dir/drift.jsonc"

  SLIM_JSONC="$dir/drift.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" run bash "$CHECKER"

  assert_status 1
  assert_output_contains "FAIL: orchestrator prompt: missing required marker 'DIA-133'"
  assert_output_contains "1 marker gap(s)"
}

@test "check-orchestrator-prompt-drift: missing delegation-only marker FAILS with 1 gap" {
  dir="$(fixture_dir)"
  write_prompt "$dir" "$DRIFTY_NO_DELEGATION"
  write_config "$dir/drift.jsonc"

  SLIM_JSONC="$dir/drift.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" run bash "$CHECKER"

  assert_status 1
  assert_output_contains "FAIL: orchestrator prompt: missing required marker 'delegation-only'"
  assert_output_contains "1 marker gap(s)"
}

@test "check-orchestrator-prompt-drift: missing no-bash-tool marker FAILS (phrase with spaces)" {
  dir="$(fixture_dir)"
  write_prompt "$dir" "$DRIFTY_NO_BASH"
  write_config "$dir/drift.jsonc"

  SLIM_JSONC="$dir/drift.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" run bash "$CHECKER"

  assert_status 1
  assert_output_contains "FAIL: orchestrator prompt: missing required marker 'no bash tool'"
}

@test "check-orchestrator-prompt-drift: missing READ-SCOPE (DIA-126a note) FAILS with 1 gap" {
  dir="$(fixture_dir)"
  write_prompt "$dir" "$DRIFTY_NO_READSCOPE"
  write_config "$dir/drift.jsonc"

  SLIM_JSONC="$dir/drift.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" run bash "$CHECKER"

  assert_status 1
  assert_output_contains "FAIL: orchestrator prompt: missing required marker 'READ-SCOPE'"
  assert_output_contains "1 marker gap(s)"
}

@test "check-orchestrator-prompt-drift: missing EBDV (DIA-115 clause) FAILS with 1 gap" {
  dir="$(fixture_dir)"
  write_prompt "$dir" "$DRIFTY_NO_EBDV"
  write_config "$dir/drift.jsonc"

  SLIM_JSONC="$dir/drift.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" run bash "$CHECKER"

  assert_status 1
  assert_output_contains "FAIL: orchestrator prompt: missing required marker 'EBDV'"
  assert_output_contains "1 marker gap(s)"
}

@test "check-orchestrator-prompt-drift: missing threshold text (15% primary) FAILS with 1 gap" {
  dir="$(fixture_dir)"
  write_prompt "$dir" "$DRIFTY_NO_THRESHOLD"
  write_config "$dir/drift.jsonc"

  SLIM_JSONC="$dir/drift.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" run bash "$CHECKER"

  assert_status 1
  assert_output_contains "FAIL: orchestrator prompt: missing required marker '15% (primary)'"
  assert_output_contains "1 marker gap(s)"
}

@test "check-orchestrator-prompt-drift: missing TODOWRITE (DIA-260819-880v) FAILS with 1 gap" {
  dir="$(fixture_dir)"
  write_prompt "$dir" "$DRIFTY_NO_TODOWRITE"
  write_config "$dir/drift.jsonc"

  SLIM_JSONC="$dir/drift.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" run bash "$CHECKER"

  assert_status 1
  assert_output_contains "FAIL: orchestrator prompt: missing required marker 'TODOWRITE DIA-260819-880v'"
  assert_output_contains "1 marker gap(s)"
}

@test "check-orchestrator-prompt-drift: pure-dispatch matched case-insensitively (lowercase in prompt PASSES)" {
  dir="$(fixture_dir)"
  write_prompt "$dir" "${FULL_PROMPT/PURE-DISPATCH/pure-dispatch}"
  write_config "$dir/ok.jsonc"

  SLIM_JSONC="$dir/ok.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" run bash "$CHECKER"

  assert_status 0
  assert_output_not_contains "FAIL"
}

@test "check-orchestrator-prompt-drift: inline orchestrator.prompt reappearing in a preset FAILS (silent override)" {
  dir="$(fixture_dir)"
  write_prompt "$dir"
  write_config "$dir/inline.jsonc" openai-first-cost-balanced "$FULL_PROMPT"

  SLIM_JSONC="$dir/inline.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" run bash "$CHECKER"

  assert_status 1
  assert_output_contains "FAIL: openai-first-cost-balanced: inline orchestrator.prompt present"
  assert_output_contains "silently overrides"
  assert_output_not_contains "FAIL: mimo-balanced"
}

@test "check-orchestrator-prompt-drift: missing prompt file FAILS (prompt gone entirely)" {
  dir="$(fixture_dir)"
  write_config "$dir/ok.jsonc"

  SLIM_JSONC="$dir/ok.jsonc" ORCH_PROMPT_MD="$dir/nope.md" run bash "$CHECKER"

  assert_status 1
  assert_output_contains "FAIL: orchestrator prompt missing entirely"
}

@test "check-orchestrator-prompt-drift: preset absent from config FAILS" {
  dir="$(fixture_dir)"
  write_prompt "$dir"
  cat > "$dir/nopreset.jsonc" <<JSONC
{
  "presets": {
    "mimo-balanced": {
      "orchestrator": {}
    }
  }
}
JSONC

  SLIM_JSONC="$dir/nopreset.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" run bash "$CHECKER"

  assert_status 1
  assert_output_contains "FAIL: openai-first-cost-balanced: preset missing from config"
}

@test "check-orchestrator-prompt-drift: JSONC comments and trailing commas are tolerated" {
  dir="$(fixture_dir)"
  write_prompt "$dir"
  # The real config is JSONC (comments + trailing commas inside blocks). The
  # checker must not choke on them - the char-level stripper removes both.
  cat > "$dir/commenty.jsonc" <<JSONC
{
  // a comment before presets
  "presets": {
    "mimo-balanced": {
      "orchestrator": {
        "model": "test/model",
      },
    },
    "openai-first-cost-balanced": {
      /* block comment */
      "orchestrator": {
        "model": "test/model",
      },
    },
  },
}
JSONC

  SLIM_JSONC="$dir/commenty.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" run bash "$CHECKER"

  assert_status 0
  assert_output_contains "2 preset(s) checked, 8 markers each, 0 gaps"
}

@test "check-orchestrator-prompt-drift: invalid JSONC exits 1 (config defect, not INFRA)" {
  dir="$(fixture_dir)"
  write_prompt "$dir"
  echo '{ "presets": { broken' > "$dir/broken.jsonc"

  SLIM_JSONC="$dir/broken.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" run bash "$CHECKER"

  assert_status 1
  assert_output_contains "JSONC parse failed"
}

@test "check-orchestrator-prompt-drift: missing config file exits 2 (INFRA)" {
  dir="$(fixture_dir)"
  write_prompt "$dir"

  SLIM_JSONC="$BATS_TEST_TMPDIR/nonexistent.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" run bash "$CHECKER"

  assert_status 2
  assert_output_contains "not found"
}

@test "check-orchestrator-prompt-drift: PRESETS override scopes the preset check" {
  dir="$(fixture_dir)"
  write_prompt "$dir"
  # Only mimo-balanced present in the fixture config: scoping the audit to it
  # must not report the absent openai-first-cost-balanced preset.
  cat > "$dir/one.jsonc" <<JSONC
{
  "presets": {
    "mimo-balanced": {
      "orchestrator": {
        "model": "test/model"
      }
    }
  }
}
JSONC

  SLIM_JSONC="$dir/one.jsonc" ORCH_PROMPT_MD="$dir/orchestrator.md" PRESETS="mimo-balanced" run bash "$CHECKER"

  assert_status 0
  assert_output_contains "1 preset(s) checked"
  assert_output_not_contains "FAIL"
}

@test "check-orchestrator-prompt-drift: Makefile wiring - test-config references the checker" {
  # Same seam-guard shape as validate-decision-variants.bats: a future edit
  # cannot silently drop the checker from the config gate. Recipe line form is
  # `bash scripts/check-orchestrator-prompt-drift.sh`.
  assert_file_contains "$REPO_ROOT/Makefile" "bash scripts/check-orchestrator-prompt-drift.sh"
}

# ---------------------------------------------------------------------------
# A1 - routing completeness
# ---------------------------------------------------------------------------

@test "check-orchestrator-prompt-drift: routing A1a orchestratorPrompt lane listed in DELEGATION DIRECTORY PASSES" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder reviewer
  write_append "$dir"
  write_body "$dir" prompts coder
  write_body "$dir" prompts reviewer

  # Control: the same tree with an ORPHAN lane must be caught first, so this
  # pass assertion cannot be vacuously green before A1 exists.
  write_config_agents "$dir/slim.jsonc" '{
    "ghost": { "orchestratorPrompt": "Route text for a lane with no directory entry." }
  }'
  run_checker "$dir"
  assert_status 1

  write_config_agents "$dir/slim.jsonc" '{
    "coder": { "orchestratorPrompt": "Route bounded implementation to the coder lane.\nNo config work without the ai-specialist gate." }
  }'
  run_checker "$dir"

  assert_status 0
  assert_output_not_contains "FAIL"
  # Hard constraint for the implementer: new routing statistics may only be
  # APPENDED to the existing summary tokens, never replace them.
  assert_output_contains "2 preset(s) checked, 8 markers each, 0 gaps"
  assert_output_contains "no inline prompt"
}

@test "check-orchestrator-prompt-drift: routing A1b orchestratorPrompt lane missing from DELEGATION DIRECTORY FAILS" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder reviewer
  write_append "$dir"
  write_body "$dir" prompts coder
  write_body "$dir" prompts reviewer
  write_config_agents "$dir/slim.jsonc" '{
    "ghost": { "orchestratorPrompt": "Route text for a lane with no directory entry." }
  }'

  run_checker "$dir"

  assert_status 1
  # Wording is the implementer's choice; the contract is a FAIL naming the
  # orphan lane (asserted as two substrings, not one exact line).
  assert_output_contains "FAIL"
  assert_output_contains "ghost"
}

# ---------------------------------------------------------------------------
# A2 - routing-only shape (short routing text, never a lane body)
# ---------------------------------------------------------------------------

@test "check-orchestrator-prompt-drift: routing A2a orchestratorPrompt carrying a markdown header FAILS" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder
  write_append "$dir"
  write_body "$dir" prompts coder
  write_config_agents "$dir/slim.jsonc" '{
    "coder": { "orchestratorPrompt": "Route to the coder lane.\n## Role\nYou own bounded implementation." }
  }'

  run_checker "$dir"

  assert_status 1
  assert_output_contains "FAIL"
}

@test "check-orchestrator-prompt-drift: routing A2b orchestratorPrompt longer than 3 lines FAILS" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder
  write_append "$dir"
  write_body "$dir" prompts coder
  write_config_agents "$dir/slim.jsonc" '{
    "coder": { "orchestratorPrompt": "Route line one.\nRoute line two.\nRoute line three.\nRoute line four." }
  }'

  run_checker "$dir"

  assert_status 1
  assert_output_contains "FAIL"
}

@test "check-orchestrator-prompt-drift: routing A2c 2-line routing blurb PASSES" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder
  write_append "$dir"
  write_body "$dir" prompts coder

  # Control: a >3-line prompt must be rejected first (see A2b), so the pass
  # assertion below is not vacuously green.
  write_config_agents "$dir/slim.jsonc" '{
    "coder": { "orchestratorPrompt": "Route line one.\nRoute line two.\nRoute line three.\nRoute line four." }
  }'
  run_checker "$dir"
  assert_status 1

  write_config_agents "$dir/slim.jsonc" '{
    "coder": { "orchestratorPrompt": "Route bounded implementation to the coder lane.\nNo config work without the ai-specialist gate." }
  }'
  run_checker "$dir"

  assert_status 0
  assert_output_not_contains "FAIL"
}

@test "check-orchestrator-prompt-drift: routing A2d preset-scoped orchestratorPrompt FAILS" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder
  write_append "$dir"
  write_body "$dir" prompts coder
  # Exactly how the researcher entry regressed: the routing text lives under
  # presets.<preset>.<lane> instead of the agents.<lane> block.
  cat > "$dir/slim.jsonc" <<'JSONC'
{
  "presets": {
    "mimo-balanced": {
      "orchestrator": { "model": "test/model" },
      "researcher": { "orchestratorPrompt": "Route research to the researcher lane." }
    },
    "openai-first-cost-balanced": {
      "orchestrator": { "model": "test/model" }
    }
  }
}
JSONC

  run_checker "$dir"

  assert_status 1
  assert_output_contains "FAIL"
}

@test "check-orchestrator-prompt-drift: routing A2e 3-line multi-KB orchestratorPrompt FAILS (byte cap)" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder
  write_append "$dir"
  write_body "$dir" prompts coder

  # Line count alone does not bound context cost: 3 lines of ~2 KB each is a
  # mini-body that A2b's 3-line allowance waves through today.
  sentence="Route bounded implementation to the coder lane without restating the lane body. "
  chunk=""
  for _ in {1..25}; do chunk+="$sentence"; done
  agents_json="$(printf '{\n    "coder": { "orchestratorPrompt": "%s\\n%s\\n%s" }\n  }' \
    "$chunk" "$chunk" "$chunk")"
  write_config_agents "$dir/slim.jsonc" "$agents_json"

  run_checker "$dir"

  assert_status 1
  assert_output_contains "FAIL"
}

# ---------------------------------------------------------------------------
# A3 - no body-less lane without exemption
# ---------------------------------------------------------------------------

@test "check-orchestrator-prompt-drift: routing A3a listed lane with no body file FAILS" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder reviewer architector
  write_append "$dir"
  write_body "$dir" prompts coder
  write_body "$dir" prompts reviewer
  write_config_agents "$dir/slim.jsonc"

  run_checker "$dir"

  # The assertion that would have caught architector and openspec-plan running
  # on the generic fallback sentence.
  assert_status 1
  assert_output_contains "FAIL"
  assert_output_contains "architector"
}

@test "check-orchestrator-prompt-drift: routing A3b listed lane PASSES once AGENTS_DIR body exists" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder reviewer architector
  write_append "$dir"
  write_body "$dir" prompts coder
  write_body "$dir" prompts reviewer
  write_config_agents "$dir/slim.jsonc"

  # Control: body-less first (A3a), so the pass assertion is not vacuous.
  run_checker "$dir"
  assert_status 1
  assert_output_contains "architector"

  write_body "$dir" agents architector
  run_checker "$dir"

  assert_status 0
  assert_output_not_contains "FAIL"
}

@test "check-orchestrator-prompt-drift: routing A3c designer/observer/code-navigator exemption honoured" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder reviewer designer observer code-navigator architector
  write_append "$dir"
  write_body "$dir" prompts coder
  write_body "$dir" prompts reviewer
  write_config_agents "$dir/slim.jsonc"

  # Control: architector (NOT exempt) is body-less here, which must still fail
  # - proving body resolution is live while the exempt lanes below pass.
  run_checker "$dir"
  assert_status 1
  assert_output_contains "architector"

  write_body "$dir" agents architector
  run_checker "$dir"

  # designer / observer / code-navigator have no body anywhere and must NOT
  # fail.
  assert_status 0
  assert_output_not_contains "FAIL"
}

@test "check-orchestrator-prompt-drift: routing A3d EMPTY body file FAILS (body-less lane)" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder reviewer
  write_append "$dir"
  write_body "$dir" prompts coder
  : > "$dir/prompts/reviewer.md"
  write_config_agents "$dir/slim.jsonc"

  run_checker "$dir"

  assert_status 1
  assert_output_contains "FAIL"
  assert_output_contains "reviewer"
}

@test "check-orchestrator-prompt-drift: routing A3e whitespace-only body file FAILS (body-less lane)" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder reviewer
  write_append "$dir"
  write_body "$dir" prompts coder
  # A single newline is > 0 bytes, so A3d's zero-byte guard treats it as a body
  # while the lane still runs on the generic fallback sentence. Non-empty is
  # not the same as non-blank.
  printf '\n' > "$dir/agents/reviewer.md"
  write_config_agents "$dir/slim.jsonc"

  run_checker "$dir"

  assert_status 1
  assert_output_contains "FAIL"
  assert_output_contains "reviewer"
}

# ---------------------------------------------------------------------------
# A3f - one body directory per lane (dual-directory shadow)
# ---------------------------------------------------------------------------

@test "check-orchestrator-prompt-drift: routing A3f body in BOTH directories FAILS (dead shadow copy)" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder reviewer
  write_append "$dir"
  write_body "$dir" prompts coder
  write_body "$dir" agents coder
  write_body "$dir" prompts reviewer
  write_config_agents "$dir/slim.jsonc"

  # Both coder copies are non-blank, so the A3 body check passes and no other
  # check fires: only the dual-directory guard can catch this tree. Under
  # OMO 3.0.7 the native agents/coder.md wins per-field, so prompts/coder.md
  # would silently never run.
  run_checker "$dir"

  assert_status 1
  assert_output_contains "FAIL"
  assert_output_contains "coder"
  assert_output_contains "prompts/coder.md"
  assert_output_contains "agents/coder.md"
}

# ---------------------------------------------------------------------------
# A4 - FIXED_POINT contract uniqueness
# ---------------------------------------------------------------------------

@test "check-orchestrator-prompt-drift: routing A4a FIXED_POINT inside an orchestratorPrompt FAILS" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder
  write_append "$dir"
  write_body "$dir" prompts coder
  write_config_agents "$dir/slim.jsonc" '{
    "coder": { "orchestratorPrompt": "Route to coder.\nFIXED_POINT: <ref> goes in the dispatch prompt." }
  }'

  run_checker "$dir"

  assert_status 1
  assert_output_contains "FAIL"
}

@test "check-orchestrator-prompt-drift: routing A4b missing Dispatch payload contract header FAILS" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder
  # Marker present, section header gone.
  write_append "$dir" 'Put FIXED_POINT: <ref> on its own line in the dispatch prompt.'
  write_body "$dir" prompts coder
  write_config_agents "$dir/slim.jsonc" '{
    "coder": { "orchestratorPrompt": "Route bounded implementation to the coder lane." }
  }'

  run_checker "$dir"

  assert_status 1
  assert_output_contains "FAIL"
}

@test "check-orchestrator-prompt-drift: routing A4c Dispatch payload contract header twice across both files FAILS" {
  dir="$(routing_fixture)"
  {
    printf '%s\n\n' "$FULL_PROMPT"
    printf '## Dispatch payload contract (duplicate pointer)\n\n'
    printf '## DELEGATION DIRECTORY\n\n- coder: fixture lane description\n'
  } > "$dir/orchestrator.md"
  write_append "$dir"
  write_body "$dir" prompts coder
  write_config_agents "$dir/slim.jsonc" '{
    "coder": { "orchestratorPrompt": "Route bounded implementation to the coder lane." }
  }'

  run_checker "$dir"

  assert_status 1
  assert_output_contains "FAIL"
}

@test "check-orchestrator-prompt-drift: routing A4d header once in append file with FIXED_POINT PASSES" {
  dir="$(routing_fixture)"
  {
    printf '%s\n\n' "$FULL_PROMPT"
    printf '## Dispatch payload contract (duplicate pointer)\n\n'
    printf '## DELEGATION DIRECTORY\n\n- coder: fixture lane description\n'
  } > "$dir/orchestrator.md"
  write_append "$dir"
  write_body "$dir" prompts coder
  write_config_agents "$dir/slim.jsonc" '{
    "coder": { "orchestratorPrompt": "Route bounded implementation to the coder lane." }
  }'

  # Control: the duplicated header must be rejected first (A4c).
  run_checker "$dir"
  assert_status 1

  write_dir_prompt "$dir" coder
  run_checker "$dir"

  assert_status 0
  assert_output_not_contains "FAIL"
}

@test "check-orchestrator-prompt-drift: routing A4e FIXED_POINT only in HTML comment or fenced block FAILS" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder
  write_body "$dir" prompts coder
  # IMPLEMENTER NOTE (pinned contract): the real orchestrator_append.md carries
  # FIXED_POINT: in PROSE (the GATE-ENFORCED reviewer bullet and the
  # ORCHESTRATOR DISCIPLINE bullet) as well as in its copy-paste templates. The
  # check must therefore strip HTML comments AND fenced code blocks first, then
  # require at least one FIXED_POINT: to SURVIVE. The real file keeps three
  # survivors under that strip (two are prose bullets), so it still passes;
  # this fixture fails because its prose has none. Header count stays exactly 1
  # here, isolating this from the duplicate-header defect covered by A4c.
  cat > "$dir/orchestrator_append.md" <<'MD'
## Dispatch payload contract (DIA-261021-cs3v)

<!-- Retired guidance, kept for archaeology: FIXED_POINT: <ref> -->

```
FIXED_POINT: <ref>
```
MD
  write_config_agents "$dir/slim.jsonc" '{
    "coder": { "orchestratorPrompt": "Route bounded implementation to the coder lane." }
  }'

  run_checker "$dir"

  assert_status 1
  assert_output_contains "FAIL"
}

# ---------------------------------------------------------------------------
# A5 - dead inline prompt (one channel always loses the copy)
# ---------------------------------------------------------------------------

@test "check-orchestrator-prompt-drift: routing A5a inline prompt shadowing a real body file FAILS" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder reviewer
  write_append "$dir"
  write_body "$dir" prompts coder
  write_body "$dir" prompts reviewer
  write_config_agents "$dir/slim.jsonc" '{
    "coder": { "prompt": "Inline lane body copy that is dead config." }
  }'

  run_checker "$dir"

  assert_status 1
  assert_output_contains "FAIL"
  assert_output_contains "coder"
}

@test "check-orchestrator-prompt-drift: routing A5b inline prompt with NO body file anywhere PASSES" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder ai-specialist
  write_append "$dir"
  write_body "$dir" prompts coder
  write_body "$dir" prompts ai-specialist
  write_config_agents "$dir/slim.jsonc" '{
    "ai-specialist": { "prompt": "Legitimate inline-only lane body." }
  }'

  # Control: with a real body present the inline key is dead config (A5a).
  run_checker "$dir"
  assert_status 1

  # Now the lane is inline-only: no body anywhere and not in the directory.
  write_dir_prompt "$dir" coder
  rm "$dir/prompts/ai-specialist.md"
  run_checker "$dir"

  assert_status 0
  assert_output_not_contains "FAIL"
}

@test "check-orchestrator-prompt-drift: routing A5c preset-scoped inline prompt on non-orchestrator lane FAILS" {
  dir="$(routing_fixture)"
  write_dir_prompt "$dir" coder
  write_append "$dir"
  write_body "$dir" prompts coder
  # A5 only sees agents.<lane>.prompt and the pre-existing preset guard only
  # sees presets.<name>.orchestrator.prompt - a preset-scoped LANE prompt is
  # invisible to both, yet inline still wins over the body file at runtime.
  cat > "$dir/slim.jsonc" <<'JSONC'
{
  "presets": {
    "mimo-balanced": {
      "orchestrator": { "model": "test/model" },
      "coder": { "prompt": "Inline lane body copy that is dead config." }
    },
    "openai-first-cost-balanced": {
      "orchestrator": { "model": "test/model" }
    }
  }
}
JSONC

  run_checker "$dir"

  assert_status 1
  assert_output_contains "FAIL"
  assert_output_contains "coder"
}
