#!/usr/bin/env bats
# Meta-tests for .opencode/scripts/validate-skills.sh (DIA-037, change
# test-skills-gate). The script validates the YAML frontmatter of every
# .opencode/skills/*/SKILL.md.
#
# Exit-code contract under test:
#   0  all skills pass HARD checks (SOFT warnings may print to stderr)
#   1  at least one HARD check failed (collect-all, never fail-fast)
#   2  infrastructure failure (python3 unavailable / skills root missing)
#
# Isolation: each test builds a temp fixture tree mirroring
# .opencode/skills/<name>/SKILL.md under $BATS_TEST_TMPDIR and runs the script
# against it via the SKILLS_ROOT env override - the real .opencode/skills/ is
# never touched (T5 smoke-tests the real tree separately).

load test-helper

SKILLS_SCRIPT="$REPO_ROOT/.opencode/scripts/validate-skills.sh"

setup() {
  FIXTURES="$BATS_TEST_TMPDIR/skills"
  mkdir -p "$FIXTURES"
  GLOBAL_FIXTURES="$BATS_TEST_TMPDIR/global-skills"
  mkdir -p "$GLOBAL_FIXTURES"
  # DIA-052 (T1): the validator now also consults the global skills tree
  # (GLOBAL_SKILLS_ROOT, default $HOME/.config/opencode/skills). Point it at
  # an empty per-test temp dir so the pre-existing tests stay hermetic - the
  # real global tree is never read, and an empty global root skips dup checks.
  export GLOBAL_SKILLS_ROOT="$GLOBAL_FIXTURES"
  # DIA-086 (task 4.2): validate-skills.sh hard-requires the two Socratic
  # interview skills to pass its M4 checks (FIRST-QUESTION anchor, the exact
  # hypothesis question after it, and an example '?'-ending question). Plant
  # M4-compliant fixtures for both so every test tree mirrors the real
  # .opencode/skills/ tree. Without them the M4 "missing skill file" FAILs
  # flip every exit-0 expectation to exit 1 - the drift this suite suffered
  # when the M4 checks landed without fixture updates.
  write_m4_skill "openspec-propose"
  write_m4_skill "domain-grilling"
  # Resolve absolute interpreters up front: the python3-unavailable test
  # rewrites PATH and needs an absolute bash to still invoke the script.
  BASH_BIN="$(command -v bash)"
}

# write_skill <dirname> <file-content>: writes a SKILL.md into the project
# fixture root. <file-content> is passed through printf %s so no interpolation
# occurs.
write_skill() {
  local dir="$FIXTURES/$1"
  mkdir -p "$dir"
  printf '%s\n' "$2" > "$dir/SKILL.md"
}

# write_global_skill <dirname> <file-content>: writes a SKILL.md into the
# global fixture root (DIA-052 dup-detection fixture matrix).
write_global_skill() {
  local dir="$GLOBAL_FIXTURES/$1"
  mkdir -p "$dir"
  printf '%s\n' "$2" > "$dir/SKILL.md"
}

# valid_skill <dirname>: writes a fully conforming SKILL.md whose body starts
# with the "Use when" activation phrase and declares a license.
valid_skill() {
  local name="$1"
  write_skill "$name" "---
name: $name
description: A fully conforming skill. Use when testing the validator.
license: MIT
---

Use when running the validation suite.
"
}

# write_m4_skill <name>: writes an M4-compliant SKILL.md for one of the two
# Socratic-interview skills that validate-skills.sh hard-requires (DIA-086
# change dia-086-m1-m5-agent-contracts-eval-lite, task 4.2): the
# `<!-- FIRST-QUESTION -->` anchor must appear before the exact hypothesis
# question, followed by at least one explicit '?'-ending example question.
# The fixture mirrors the real skills' shape (flat frontmatter, declared
# license, activation-phrase body) so the M4 checks PASS and emit no warnings.
write_m4_skill() {
  local name="$1"
  write_skill "$name" "---
name: $name
description: M4 fixture copy of the $name Socratic skill. Use when testing the validator.
license: MIT
---

Use when testing the validator.
<!-- FIRST-QUESTION -->
What is the primary hypothesis this feature/design validates, and how will you know if it is falsified?
Example: what is the most important thing to verify first?
"
}

@test "validate-skills: valid SKILL.md exits 0 with no warnings" {
  valid_skill "good-skill"

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_contains "ok:"
  # C1: the summary line's exact counts/format are an implementation detail -
  # assert the stable words (passed/failed/warnings) so a cosmetic summary
  # change doesn't break the test. The zero-warning claim is covered by the
  # not-contains "warn:" assertion below.
  assert_output_contains "passed"
  assert_output_contains "failed"
  assert_output_contains "warnings"
  assert_output_not_contains "FAIL:"
  assert_output_not_contains "warn:"
}

@test "validate-skills: broken YAML inside delimiters exits 1 and names the file" {
  # C3: this fixture exercises the PyYAML path only - `[unclosed` is a YAML
  # ScannerError (unclosed flow sequence). The fallback subset parser would
  # treat `[unclosed` as a plain scalar value, so this test is PyYAML-only by
  # construction and is skipped implicitly on hosts without PyYAML (where the
  # fallback path is covered by the flat-parser fixtures instead).
  write_skill "broken-yaml" '---
name: broken-yaml
description: [unclosed
---

Use when testing.
'

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "YAML parse error"
  assert_output_contains "broken-yaml/SKILL.md"
}

@test "validate-skills: missing closing delimiter (truncated frontmatter) exits 1" {
  write_skill "truncated" '---
name: truncated
'

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "truncated frontmatter"
  assert_output_contains "truncated/SKILL.md"
}

@test "validate-skills: no frontmatter at all exits 1" {
  write_skill "nofm" 'Just body text, no frontmatter delimiters anywhere.
'

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "no frontmatter found"
  assert_output_contains "nofm/SKILL.md"
}

@test "validate-skills: missing name exits 1 and names the field" {
  write_skill "noname" '---
description: Has a description. Use when testing.
license: MIT
---

Use when testing.
'

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "missing or empty: name"
  assert_output_contains "noname/SKILL.md"
}

@test "validate-skills: empty name exits 1" {
  write_skill "emptyname" '---
name: ""
description: Has a description. Use when testing.
license: MIT
---

Use when testing.
'

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "missing or empty: name"
}

@test "validate-skills: missing description exits 1 and names the field" {
  write_skill "nodesc" '---
name: nodesc
license: MIT
---

Use when testing.
'

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "missing or empty: description"
  assert_output_contains "nodesc/SKILL.md"
}

@test "validate-skills: name/directory mismatch exits 1 with both values" {
  write_skill "correct-name" '---
name: wrong-name
description: Has a description. Use when testing.
license: MIT
---

Use when testing.
'

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "name mismatch"
  assert_output_contains "expected 'correct-name', got 'wrong-name'"
}

@test "validate-skills: missing activation phrase exits 0 with a stderr warning" {
  write_skill "noactivation" '---
name: noactivation
description: Has a description. Use when testing.
license: MIT
---

This skill explains itself differently.
'

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_contains "no activation phrase found"
  # C1: stable-word assertion - the exact "N passed, 0 failed, 1 warnings"
  # summary string is an implementation detail.
  assert_output_contains "passed"
  assert_output_contains "warnings"
}

@test "validate-skills: missing license exits 0 with a stderr warning" {
  write_skill "nolicense" '---
name: nolicense
description: Has a description. Use when testing.
---

Use when testing.
'

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_contains "no license declared"
  # C1: stable-word assertion - the exact "N passed, 0 failed, 1 warnings"
  # summary string is an implementation detail.
  assert_output_contains "passed"
  assert_output_contains "warnings"
}

@test "validate-skills: multiple HARD failures in one file are all collected" {
  # Empty frontmatter (two delimiters, nothing between): PyYAML yields None,
  # which the validator treats as an empty mapping -> both name and description
  # are missing and BOTH errors must be reported (collect-all within a file).
  write_skill "emptyfm" '---
---
'

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "missing or empty: name"
  assert_output_contains "missing or empty: description"
  # C1: stable-word assertion - the "1 failed" count is an implementation
  # detail; collect-all within the file is proven by the two errors above.
  assert_output_contains "failed"
}

@test "validate-skills: multiple broken skills across the tree are all collected" {
  write_skill "broken-a" '---
description: Missing its name. Use when testing.
license: MIT
---

Use when testing.
'
  write_skill "broken-b" '---
name: broken-b
license: MIT
---

Use when testing.
'

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "broken-a/SKILL.md"
  assert_output_contains "broken-b/SKILL.md"
  # C1: stable-word assertion - the "2 failed" count is an implementation
  # detail; collect-all across the tree is proven by the two per-file errors.
  assert_output_contains "failed"
}

@test "validate-skills: non-mapping YAML root (bare scalar) exits 1" {
  write_skill "scalar" '---
just a bare scalar
---

Use when testing.
'

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "not a YAML mapping"
  assert_output_contains "scalar/SKILL.md"
}

@test "validate-skills: skill directory without SKILL.md exits 1" {
  mkdir -p "$FIXTURES/empty-dir"

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "no SKILL.md found"
  assert_output_contains "empty-dir"
}

@test "validate-skills: exits 2 when python3 is unavailable" {
  # Rebuild PATH dropping every directory that holds a python3 binary (on this
  # host /usr/bin and /bin both carry one) while keeping everything else so
  # bash and bats still resolve. The script must exit 2 BEFORE any skill is
  # processed.
  local new_path="" p
  IFS=: read -ra parts <<< "$PATH"
  for p in "${parts[@]}"; do
    if [ -n "$p" ] && [ ! -x "$p/python3" ]; then
      new_path="$new_path:$p"
    fi
  done
  new_path="${new_path#:}"

  PATH="$new_path" run "$BASH_BIN" "$SKILLS_SCRIPT"

  assert_status 2
  assert_output_contains "python3 is required"
}

@test "validate-skills: exits 2 when the skills directory is missing" {
  SKILLS_ROOT="$FIXTURES/does-not-exist" run bash "$SKILLS_SCRIPT"

  assert_status 2
  assert_output_contains "skills directory not found"
}

@test "validate-skills: summary line aggregates multiple skills with warnings" {
  valid_skill "alpha"
  write_skill "beta" '---
name: beta
description: Beta skill. Use when testing.
---

Use when testing.
'

  SKILLS_ROOT="$FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 0
  # C1: stable-word assertions - the exact "N passed, M failed, K warnings"
  # summary string is an implementation detail.
  assert_output_contains "passed"
  assert_output_contains "failed"
  assert_output_contains "warnings"
}

# --- DIA-052 (T1): cross-location duplicate detection fixture matrix --------
# Each test builds isolated project + global fixture trees under
# $BATS_TEST_TMPDIR and sets SKILLS_ROOT + GLOBAL_SKILLS_ROOT explicitly so the
# real .opencode/skills/ and ~/.config/opencode/skills/ are never touched.

@test "validate-skills: clean tree with no duplicates exits 0 without dup warnings" {
  # Distinct names across the two roots: no byte-exact match, no same-named
  # global to diff against -> no dup findings at all.
  valid_skill "proj-only-a"
  valid_skill "proj-only-b"
  write_global_skill "global-only" '---
name: global-only
description: A global skill with no project counterpart. Use when testing the validator.
license: MIT
---

Use when running the validation suite.
'

  SKILLS_ROOT="$FIXTURES" GLOBAL_SKILLS_ROOT="$GLOBAL_FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_contains "passed"
  assert_output_not_contains "FAIL:"
  assert_output_not_contains "near-duplicate skill"
  assert_output_not_contains "duplicate skill"
}

@test "validate-skills: byte-exact duplicate exits 1 and names the pair" {
  # Identical SKILL.md content in both roots -> same sha256 -> HARD finding.
  local content
  content='---
name: dup-skill
description: A duplicated skill. Use when testing the validator.
license: MIT
---

Use when running the validation suite.
'
  write_skill "dup-skill" "$content"
  write_global_skill "dup-skill" "$content"

  SKILLS_ROOT="$FIXTURES" GLOBAL_SKILLS_ROOT="$GLOBAL_FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "FAIL: duplicate skill 'dup-skill'"
  assert_output_contains "byte-exact match with global"
  assert_output_contains "failed"
}

@test "validate-skills: near-duplicate exits 0 with a stderr warning" {
  # Same dirname in both roots but the project copy differs by one comment
  # line -> NOT byte-exact; diff -r reports a difference -> SOFT warning only.
  write_skill "near-skill" '---
name: near-skill
description: A near-duplicate skill. Use when testing the validator.
license: MIT
---

Use when running the validation suite.
'
  write_global_skill "near-skill" '---
name: near-skill
description: A near-duplicate skill. Use when testing the validator.
license: MIT
---

Use when running the validation suite.
# global-only comment line makes the trees differ
'

  SKILLS_ROOT="$FIXTURES" GLOBAL_SKILLS_ROOT="$GLOBAL_FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_contains "warn: near-duplicate skill 'near-skill'"
  assert_output_contains "differs from global"
  assert_output_not_contains "FAIL:"
}

@test "validate-skills: empty project skills dir fails M4 and exits 1" {
  # M4 (DIA-086 task 4.2) made an empty project tree a HARD failure: the two
  # Socratic-interview skills are required, so a "missing skill file" FAIL is
  # emitted for each before the summary. Dup detection is still skipped (the
  # project side has no skill dirs to hash). This documents the post-M4
  # contract for the previously-exit-0 empty-tree scenario.
  local empty_proj="$FIXTURES/empty-proj"
  mkdir -p "$empty_proj"
  write_global_skill "global-only" '---
name: global-only
description: A global skill with no project counterpart. Use when testing the validator.
license: MIT
---

Use when running the validation suite.
'

  SKILLS_ROOT="$empty_proj" GLOBAL_SKILLS_ROOT="$GLOBAL_FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "M4: missing skill file"
  assert_output_contains "openspec-propose/SKILL.md"
  assert_output_contains "domain-grilling/SKILL.md"
  assert_output_contains "2 failed"
  assert_output_not_contains "duplicate skill"
  assert_output_not_contains "near-duplicate skill"
}

@test "validate-skills: missing global skills dir warns and skips dup tier (exit 0)" {
  # Contract change 2026-08-12 (DIA-071): the global skills tree is OPTIONAL -
  # environments without one (poetry-dev image) get a warn + skipped
  # duplicate-detection tier, not an INFRA exit. Frontmatter validation (the
  # DIA-037 core purpose) is unaffected by the missing tree.
  valid_skill "good-skill"

  SKILLS_ROOT="$FIXTURES" GLOBAL_SKILLS_ROOT="$FIXTURES/does-not-exist" run bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_contains "warn: global skills directory not found"
  assert_output_contains "duplicate-detection tier skipped"
  assert_output_not_contains "FAIL:"
}

# --- DIA-260831-j5k6 slice 2 GREEN (compat tier, all four classes) ---------
# Slice 1 pinned the preset + bash contract (tests above, now passing). Slice
# 2 extends the tier to commands, agents, and required binaries and pins the
# full matrix: valid declarations exit 0, empty lists valid, empty entries
# hard-fail, one invalid fixture per class, multi-failure collect-all, the
# patch-version floor, the inline-`[]` form, and malformed-manifest failure.
#
# Hermetic seams: COMPAT_PRESETS_FILE ({"presets": {name: ...}}),
# COMPAT_CONFIG_FILE ({"commands": {name: ...}, "agent": {name: ...}} - the
# native V2 root key; the V1 `command` spelling is rejected, DIA-261119-yuv6 F-07), and
# COMPAT_COMMANDS_DIR (a dir of <name>.md files completing the command
# registry). Defaults are the real configs; fixtures below always override
# all three so the real tree is never read.

# write_compat_manifests: fixed fixture manifests - one preset, one inline
# config command, one command file, one agent. Everything else dangles.
write_compat_manifests() {
  cat > "$BATS_TEST_TMPDIR/compat-presets.json" <<'EOF'
{"presets": {"fixture-preset-a": {}, "fixture-preset-b": {}}}
EOF
  cat > "$BATS_TEST_TMPDIR/compat-config.json" <<'EOF'
{"commands": {"fixture-cmd-a": {}}, "agent": {"fixture-agent-a": {}}}
EOF
  mkdir -p "$BATS_TEST_TMPDIR/compat-commands"
  printf '# fixture file command\n' > "$BATS_TEST_TMPDIR/compat-commands/fixture-file-cmd.md"
}

# write_stub_binary <name>: a no-op executable on a per-test stubbin dir.
# Absolute shebang (never /usr/bin/env): stubbin sits first on PATH in the
# binary tests, so an env shebang could re-resolve an interpreter from here.
write_stub_binary() {
  local stubbin="$BATS_TEST_TMPDIR/stubbin"
  mkdir -p "$stubbin"
  printf '#!%s\nexit 0\n' "$BASH_BIN" > "$stubbin/$1"
  chmod +x "$stubbin/$1"
}

@test "compat: valid declarations across all four classes exit 0" {
  write_compat_manifests
  write_stub_binary "fixture-tool-a"
  write_skill "compat-valid" '---
name: compat-valid
description: Skill declaring valid compat. Use when testing compat.
license: MIT
presets:
  - fixture-preset-a
commands:
  - fixture-cmd-a
  - fixture-file-cmd
agents:
  - fixture-agent-a
requires_binaries:
  - fixture-tool-a
requires_bash: "4.0"
---

Use when testing compat.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" PATH="$BATS_TEST_TMPDIR/stubbin:$PATH" run bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_not_contains "FAIL:"
}

@test "compat: empty declaration lists are valid" {
  write_compat_manifests
  write_skill "compat-empty" '---
name: compat-empty
description: Skill with empty compat lists. Use when testing compat.
license: MIT
presets:
commands:
agents:
requires_binaries:
---

Use when testing compat.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_not_contains "FAIL:"
}

@test "compat: inline empty list presets [] is a valid empty optional list" {
  write_compat_manifests
  write_skill "compat-inline-empty" '---
name: compat-inline-empty
description: Skill with inline empty presets. Use when testing compat.
license: MIT
presets: []
---

Use when testing compat.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_not_contains "FAIL:"
}

@test "compat: unknown command exits 1 with a deterministic FAIL" {
  write_compat_manifests
  write_skill "cmd-user" '---
name: cmd-user
description: Skill declaring commands. Use when testing compat.
license: MIT
commands:
  - fixture-cmd-a
  - __dangling_cmd_zzz__
---

Use when testing compat.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "cmd-user"
  assert_output_contains "command"
  assert_output_contains "commands"
  assert_output_contains "__dangling_cmd_zzz__"
}

@test "body command reference: known backticked command passes" {
  write_compat_manifests
  write_skill "body-command-user" '---
name: body-command-user
description: Skill using a known slash command. Use when testing command references.
license: MIT
---

Prefer the `/fixture-file-cmd` command.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_not_contains "FAIL:"
}

@test "body command reference: known plain slash command passes" {
  write_compat_manifests
  write_skill "plain-body-command-user" '---
name: plain-body-command-user
description: Skill naming a plain slash command. Use when testing command references.
license: MIT
---

Prefer /fixture-file-cmd as the OpenCode slash command.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_not_contains "FAIL:"
}

@test "body command reference: unknown backticked command fails clearly" {
  write_compat_manifests
  write_skill "body-command-user" '---
name: body-command-user
description: Skill using an unknown slash command. Use when testing command references.
license: MIT
---

Prefer the `/__dangling_body_cmd_zzz__` command.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "body-command-user"
  assert_output_contains "__dangling_body_cmd_zzz__"
}

@test "body command reference: unknown plain slash command warns, does not fail (DIA-261021-t8bh expectation change)" {
  write_compat_manifests
  write_skill "plain-body-command-user" '---
name: plain-body-command-user
description: Skill naming an unknown plain slash command. Use when testing command references.
license: MIT
---

Prefer /__dangling_plain_cmd_zzz__ as the OpenCode slash command.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  # DIA-261021-t8bh expectation change (was: exit 1 + FAIL): plain-text
  # (non-backticked) slash references moved from the HARD FAIL class to the
  # WARN class - prose is indistinguishable from a filesystem path without
  # backticks, so an unknown plain slash token is reported but must never
  # change the exit status. Backticked unknown commands stay HARD (see the
  # "unknown backticked command fails clearly" test above).
  assert_status 0
  assert_output_contains "__dangling_plain_cmd_zzz__"
  assert_output_contains "warn:"
  assert_output_not_contains "FAIL:"
}

@test "body command reference: filesystem paths are not treated as commands" {
  write_compat_manifests
  write_skill "body-path-user" '---
name: body-path-user
description: Skill mentioning a filesystem path. Use when testing command references.
license: MIT
---

See /tmp/path for the temporary artifact.
Use <planningHome.changesDir>/archive as the target.
ADRs live in .sdd/<module>/architecture.md.
The rename notation is FROM:/TO:.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_not_contains "FAIL:"
}

@test "compat: unknown agent exits 1 with a deterministic FAIL" {
  write_compat_manifests
  write_skill "agent-user" '---
name: agent-user
description: Skill declaring agents. Use when testing compat.
license: MIT
agents:
  - fixture-agent-a
  - __dangling_agent_zzz__
---

Use when testing compat.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "agent-user"
  assert_output_contains "agent"
  assert_output_contains "agents"
  assert_output_contains "__dangling_agent_zzz__"
}

@test "compat: missing required binary exits 1 with a deterministic FAIL" {
  write_compat_manifests
  write_skill "bin-needer" '---
name: bin-needer
description: Skill requiring binaries. Use when testing compat.
license: MIT
requires_binaries:
  - __missing_bin_zzz__
---

Use when testing compat.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "bin-needer"
  assert_output_contains "binary"
  assert_output_contains "requires_binaries"
  assert_output_contains "__missing_bin_zzz__"
}

@test "compat: empty entries are hard failures" {
  write_compat_manifests
  write_skill "empty-entry" '---
name: empty-entry
description: Skill with empty compat entries. Use when testing compat.
license: MIT
presets:
  - ""
commands:
  - ""
---

Use when testing compat.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "empty entry"
  assert_output_contains "presets"
  assert_output_contains "commands"
}

@test "compat: multiple unresolved declarations are all collected" {
  write_compat_manifests
  write_skill "multi-bad" '---
name: multi-bad
description: Skill with many bad declarations. Use when testing compat.
license: MIT
presets:
  - __dangling_preset_zzz__
commands:
  - __dangling_cmd_zzz__
agents:
  - __dangling_agent_zzz__
requires_binaries:
  - __missing_bin_zzz__
requires_bash: "99.0"
---

Use when testing compat.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "__dangling_preset_zzz__"
  assert_output_contains "__dangling_cmd_zzz__"
  assert_output_contains "__dangling_agent_zzz__"
  assert_output_contains "__missing_bin_zzz__"
  assert_output_contains "99.0"
  assert_output_contains "failed"
}

@test "compat: higher patch on equal major.minor does not satisfy requires_bash" {
  # Stubbed PATH: fake `bash` reports 5.1.0 exactly (same stub pattern as the
  # impossible-bash test). Demanding 5.1.999 must FAIL - the floor compares
  # the full major.minor.patch tuple, not just major.minor.
  local stubbin="$BATS_TEST_TMPDIR/stubbin"
  mkdir -p "$stubbin"
  cat > "$stubbin/bash" <<EOF
#!$BASH_BIN
if [ "\${1:-}" = "--version" ]; then
  echo "GNU bash, version 5.1.0(1)-release (x86_64-pc-linux-gnu)"
  exit 0
fi
exec "$BASH_BIN" "\$@"
EOF
  chmod +x "$stubbin/bash"
  write_skill "patch-needer" '---
name: patch-needer
description: Skill requiring a newer bash patch. Use when testing compat.
license: MIT
requires_bash: "5.1.999"
---

Use when testing compat.
'

  SKILLS_ROOT="$FIXTURES" PATH="$stubbin:$PATH" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "patch-needer"
  assert_output_contains "bash"
  assert_output_contains "5.1.999"
}

@test "compat: unterminated block comment in preset manifest fails validation" {
  # The manifest is truncated inside a /* comment: accepting it would validate
  # against silently-dropped content, so the snapshot must reject it (exit 1,
  # not infra exit 2).
  printf '{"presets": {"fixture-preset-a": {}} /* never closed' > "$BATS_TEST_TMPDIR/compat-presets.json"
  write_skill "preset-user" '---
name: preset-user
description: Skill declaring presets. Use when testing compat.
license: MIT
presets:
  - fixture-preset-a
---

Use when testing compat.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "compat manifest"
}

# Slice 1 contract (presets + requires_bash, still pinned): each entry of
# `presets:` resolves against the preset manifest (absent entry = per-entry
# hard FAIL naming skill/class/declaration, exit 1); `requires_bash:`
# resolves `bash` via PATH against `bash --version` (unsatisfiable minimum =
# hard FAIL naming skill/class/version, exit 1). Both fixtures below are
# otherwise fully form-valid so the compat FAIL is the only finding.

@test "compat: dangling preset declaration exits 1 with a deterministic FAIL" {
  # Fixed preset array: only fixture-preset-a/b exist. The skill declares one
  # valid entry plus one dangling entry.
  cat > "$BATS_TEST_TMPDIR/compat-presets.json" <<'EOF'
{"presets": {"fixture-preset-a": {}, "fixture-preset-b": {}}}
EOF
  write_skill "preset-user" '---
name: preset-user
description: Skill declaring presets. Use when testing compat.
license: MIT
presets:
  - fixture-preset-a
  - __dangling_preset_zzz__
---

Use when testing compat.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "preset-user"
  assert_output_contains "preset"
  assert_output_contains "__dangling_preset_zzz__"
}

@test "compat: impossible bash requirement exits 1 with a deterministic FAIL" {
  # Stubbed PATH: a fake `bash` reporting a FIXED old version proves
  # PATH-based resolution; every other invocation execs the real bash (via
  # BASH_BIN captured in setup) so the validator itself still runs. The skill
  # demands bash 99, which no fixture runtime can satisfy.
  local stubbin="$BATS_TEST_TMPDIR/stubbin"
  mkdir -p "$stubbin"
  # Absolute shebang (never /usr/bin/env bash): with stubbin first on PATH,
  # an env shebang would re-resolve `bash` to this stub and recurse until
  # E2BIG. BASH_BIN (absolute, captured in setup) is the real interpreter.
  cat > "$stubbin/bash" <<EOF
#!$BASH_BIN
# RED fixture: fixed bash version for compat tests; all other argv exec real bash.
if [ "\${1:-}" = "--version" ]; then
  echo "GNU bash, version 5.1.0(1)-release (x86_64-pc-linux-gnu)"
  exit 0
fi
exec "$BASH_BIN" "\$@"
EOF
  chmod +x "$stubbin/bash"
  write_skill "bash-needer" '---
name: bash-needer
description: Skill requiring a new bash. Use when testing compat.
license: MIT
requires_bash: "99.0"
---

Use when testing compat.
'

  SKILLS_ROOT="$FIXTURES" PATH="$stubbin:$PATH" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "bash-needer"
  assert_output_contains "bash"
  assert_output_contains "99.0"
}

@test "validate-skills: multiple byte-exact duplicates are all reported (collect-all)" {
  # Two distinct duplicate pairs in one run: both must be reported (never
  # fail-fast) with one FAIL line per pair.
  local content_a content_b
  content_a='---
name: dup-a
description: First duplicated skill. Use when testing the validator.
license: MIT
---

Use when running the validation suite.
'
  content_b='---
name: dup-b
description: Second duplicated skill. Use when testing the validator.
license: MIT
---

Use when running the validation suite.
'
  write_skill "dup-a" "$content_a"
  write_global_skill "dup-a" "$content_a"
  write_skill "dup-b" "$content_b"
  write_global_skill "dup-b" "$content_b"

  SKILLS_ROOT="$FIXTURES" GLOBAL_SKILLS_ROOT="$GLOBAL_FIXTURES" run bash "$SKILLS_SCRIPT"

  assert_status 1
  assert_output_contains "FAIL: duplicate skill 'dup-a'"
  assert_output_contains "FAIL: duplicate skill 'dup-b'"
  assert_output_contains "failed"
}

# --- DIA-260926-ch1d: SIGPIPE regression test for bash-version detection ---
# Guards the FAILURE 2 fix: under 'set -euo pipefail' the old pipe-to-head
# form `bash --version 2>/dev/null | head -n 1` can fail with exit 141 (SIGPIPE)
# when bash --version writes output in multiple write() calls and head -n 1
# closes the pipe early. The fix extracts the first line in-shell via
# parameter expansion, avoiding the pipe entirely.
#
# The fake bash writes --version line 1, then waits (read-then-close
# handshake, bounded by a 1s hang-guard) until the pipe reader is gone
# before writing line 2 - so the SIGPIPE outcome no longer depends on the
# reader being scheduled within a sleep window (DIA-260927-w3og OBS-2).
# Python's SIGPIPE is reset to SIG_DFL so the process dies with exit 141
# instead of raising BrokenPipeError.
#
# DIA-260927-w3og (RO-1): the original three-part test could NOT fail when
# the production fix was reverted, for three independent reasons: PART 1 ran
# the pipe-to-head pattern inside the TEST (never the production script),
# PART 2 re-implemented the fixed in-shell extraction inside the TEST (never
# the production script), and PART 3 did run the real script but with a
# fixture that declared no `requires_bash:` - and the script only consults
# its bash-version probe when a skill declares that floor, so a reverted
# probe still ended in exit 0. Reshaped to two parts:
#   PART 1 fixture self-check - the stub must still reproduce exit 141
#     through the pipe-to-head pattern; if it stops, the production
#     assertion below would pass vacuously (a reverted fix no longer
#     detectable), so the test fails loudly here instead.
#   PART 2 production guard - the REAL script with the stub on PATH and a
#     fixture that DECLARES requires_bash, the only consumer of the probe.
#     Reverted fix => probe dies with SIGPIPE inside the pipe => version
#     unknown => FAIL "bash version unknown" => script exit 1 =>
#     assert_status 0 below genuinely fails.
@test "validate-skills: SIGPIPE on bash --version pipe does not break version detection" {
  # Guard: the fake bash stub requires python3 for deterministic SIGPIPE
  # (os.write + poll-based reader-close handshake + signal.SIG_DFL). Skip
  # cleanly if unavailable.
  if ! command -v python3 >/dev/null 2>&1; then
    skip "python3 required for SIGPIPE stub"
  fi

  local stubbin="$BATS_TEST_TMPDIR/stubbin"
  mkdir -p "$stubbin"

  # Python script: writes --version line 1 immediately, then applies a
  # read-then-close handshake before line 2: it waits (bounded) until the
  # pipe reader is gone - reported as POLLERR/POLLHUP on the write end - and
  # only then writes line 2. If the reader already closed (head -n 1), that
  # write raises SIGPIPE and the process dies with 141 (SIG_DFL, never a
  # caught BrokenPipeError); if the reader is still attached (the production
  # capture path), line 2 lands normally. No timing window exists: line 2 is
  # never written while the reader may still be open, so the self-check
  # cannot false-fail on a slow reader (DIA-260927-w3og OBS-2). The 1s bound
  # is a hang-guard only - head closes within milliseconds of reading line 1.
  #
  # The non-version fallback uses $BASH_BIN (absolute, from setup()) for
  # execvp to avoid recursive PATH resolution through the stub itself.
  cat > "$stubbin/fake-bash.py" << PYEOF
import sys, signal, os, time, select
signal.signal(signal.SIGPIPE, signal.SIG_DFL)

def wait_reader_close(fd, timeout_s):
    poller = select.poll()
    poller.register(fd, 0)
    deadline = time.monotonic() + timeout_s
    while True:
        remaining_ms = int((deadline - time.monotonic()) * 1000)
        if remaining_ms <= 0:
            return False
        if remaining_ms > 100:
            remaining_ms = 100
        for _fd, events in poller.poll(remaining_ms):
            if events & (select.POLLERR | select.POLLHUP | select.POLLNVAL):
                return True

if len(sys.argv) > 1 and sys.argv[1] == "--version":
    os.write(1, b"GNU bash, version 5.1.0(1)-release (x86_64-pc-linux-gnu)\\n")
    wait_reader_close(1, 1.0)
    os.write(1, b"Copyright (C) 2020 Free Software Foundation, Inc.\\n")
    sys.exit(0)
os.execvp("$BASH_BIN", ["$BASH_BIN"] + sys.argv[1:])
PYEOF
  chmod +x "$stubbin/fake-bash.py"

  # Wrapper: absolute shebang (never /usr/bin/env bash) to avoid recursive
  # stub resolution when stubbin is first on PATH.
  cat > "$stubbin/bash" << EOF
#!$BASH_BIN
exec python3 "$stubbin/fake-bash.py" "\$@"
EOF
  chmod +x "$stubbin/bash"

  # PART 1 (fixture self-check): the pipe-to-head pattern MUST fail with this
  # stub (exit 141). This proves the fixture still reproduces the host
  # failure mode; it asserts nothing about the production script. If this
  # ever stops being true the fixture is broken and PART 2 would pass even
  # with the fix reverted, so the test fails here instead of going green.
  #
  # Option hygiene: toggle ONLY pipefail, only around the pipeline, and keep
  # the pipeline in a `||` list. errexit is never touched - bats runs tests
  # with errexit ON and detects assert_* failures through it. The original
  # test's `set +euo pipefail` switched errexit OFF for everything after it,
  # so assertion failures printed their messages and the test still reported
  # ok (DIA-260927-w3og).
  #
  # pipefail is captured before and restored to exactly that state afterwards
  # (DIA-260927-w3og OBS-3): a future harness that runs this suite with
  # pipefail ON must not be silently switched off by this block.
  local pre_fix_rc=0
  local pipefail_was_on=0
  if [[ -o pipefail ]]; then pipefail_was_on=1; fi
  set -o pipefail
  "$stubbin/bash" --version 2>/dev/null | head -n 1 >/dev/null || pre_fix_rc=$?
  if [ "$pipefail_was_on" -eq 1 ]; then
    set -o pipefail
  else
    set +o pipefail
  fi
  [ "$pre_fix_rc" -eq 141 ]

  # PART 2 (production guard): run the REAL validate-skills.sh with the stub
  # on PATH and a fixture that DECLARES requires_bash - the only code path
  # that consumes the script's `bash --version` probe (validate-skills.sh
  # emits FAIL "... bash version unknown" when detection comes back empty).
  # With the fix present the probe captures the full multi-line output in
  # shell and extracts line 1 by parameter expansion, resolves 5.1.0, the
  # 4.0 floor passes, and the script exits 0. With the fix reverted the pipe
  # to `head -n 1` dies with SIGPIPE (141) under the script's own
  # 'set -euo pipefail', the version stays unknown, this declaration FAILs,
  # and the script exits 1 - which every assertion below detects.
  write_skill "sigpipe-ok" '---
name: sigpipe-ok
description: Skill declaring a bash floor so the version probe is consumed. Use when testing.
license: MIT
requires_bash: "4.0"
---

Use when testing.
'

  SKILLS_ROOT="$FIXTURES" PATH="$stubbin:$PATH" run bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_contains "ok:"
  assert_output_contains "passed"
  assert_output_not_contains "FAIL:"
  assert_output_not_contains "bash version unknown"
}

# --- DIA-260926-ch1d: locale regression test for bash-version detection -----
# Validates the fix in commit 64d40b49: the bash --version probe uses
# `LC_ALL=C bash --version` so the English word "version" in the regex matches
# even when the host locale emits a localized word (e.g. Fedora uk_UA emits
# "versiya" instead of "version").
#
# The fake bash emits a NON-ENGLISH version line when LC_ALL != C, and the
# English line when LC_ALL == C. The production script's `LC_ALL=C` override
# forces C locale so the regex matches. Without the override the regex fails
# and the script reports "bash version unknown".
#
# ASCII-only source (DIA-079): the Ukrainian word is emitted via printf byte
# escapes, never as raw UTF-8 literals in the .bats source.
@test "validate-skills: locale-independent bash version detection (DIA-260926-ch1d)" {
  local stubbin="$BATS_TEST_TMPDIR/stubbin"
  mkdir -p "$stubbin"

  # Fake bash: emits a NON-ENGLISH version line when the ambient locale is not
  # C (simulating Fedora uk_UA: "bash --version" => "...versiya 5.3.9(1)"),
  # and the English line when LC_ALL=C. The production script's `LC_ALL=C bash
  # --version` probe forces C locale so the regex matches regardless of the
  # host locale.
  cat > "$stubbin/bash" << EOF
#!$BASH_BIN
if [ "\${1:-}" = "--version" ]; then
  if [ "\$LC_ALL" = "C" ]; then
    echo "GNU bash, version 5.3.9(1)-release (x86_64-redhat-linux-gnu)"
  else
    # Non-English: Ukrainian "versiya" (UTF-8) instead of "version".
    # Byte-escaped to stay ASCII-only in the .bats source (DIA-079).
    printf 'GNU bash, \xd0\xb2\xd0\xb5\xd1\x80\xd1\x81\xd1\x96\xd1\x8f 5.3.9(1)-release (x86_64-redhat-linux-gnu)\n'
  fi
  exit 0
fi
exec "$BASH_BIN" "\$@"
EOF
  chmod +x "$stubbin/bash"

  write_skill "locale-ok" '---
name: locale-ok
description: Skill for locale regression test. Use when testing.
license: MIT
requires_bash: "4.0"
---

Use when testing.
'

  # Run with a non-C locale. The production script overrides with LC_ALL=C
  # inside the bash --version probe, so the fake bash sees LC_ALL=C and emits
  # the English line. Without LC_ALL=C, the fake bash would emit the Ukrainian
  # line and the regex would fail (the pre-fix regression scenario).
  SKILLS_ROOT="$FIXTURES" LC_ALL=en_US.UTF-8 PATH="$stubbin:$PATH" run bash "$SKILLS_SCRIPT"

  assert_status 0
  assert_output_not_contains "bash version unknown"
  assert_output_not_contains "FAIL:"
  assert_output_contains "ok:"
  assert_output_contains "passed"
}

# --- DIA-261021-t8bh: body command-reference validator precision ------------
# Pins the post-fix contract for the body slash-reference scanner:
#   a) fenced code blocks are NEVER scanned (both classes), including fences
#      indented with leading spaces;
#   b) backticked references are the HARD class: validate the FIRST
#      whitespace-delimited token of the span if it starts with a slash;
#      unknown command => FAIL, exit 1;
#   c) plain-text (non-backticked) slash references are the WARN class -
#      reported, never changing the exit status;
#   d) at-sign references are the WARN class, never a hard failure;
#   e) the command manifest is unioned with the documented OpenCode
#      built-in + ponytail allow-list.

@test "body command reference: backticked reference inside a column-0 fenced block is ignored (DIA-261021-t8bh)" {
  write_compat_manifests
  write_skill "fence-user" '---
name: fence-user
description: Skill with a column-0 fenced code block. Use when testing fences.
license: MIT
---

Use when testing fences.

```
Prefer the `/__dangling_fence_cmd_zzz__` command.
```
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  # Pre-fix RED: the backticked grep scans the whole body (no fence
  # exclusion) so the in-fence reference FAILed with exit 1.
  assert_status 0
  assert_output_not_contains "FAIL:"
  assert_output_not_contains "__dangling_fence_cmd_zzz__"
}

@test "body command reference: reference inside an indented fenced block is ignored (DIA-261021-t8bh)" {
  write_compat_manifests
  write_skill "indent-fence-user" '---
name: indent-fence-user
description: Skill with an indented fenced code block. Use when testing fences.
license: MIT
---

Use when testing fences.

  ```
  Prefer the `/__dangling_indented_cmd_zzz__` command.
  ```
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  # Pre-fix RED: the fence anchor /^```/ does not tolerate leading
  # whitespace AND the backticked grep scans the whole body, so the
  # in-fence reference FAILed with exit 1.
  assert_status 0
  assert_output_not_contains "FAIL:"
  assert_output_not_contains "__dangling_indented_cmd_zzz__"
}

@test "body command reference: multi-token inline code with unknown FIRST token fails (DIA-261021-t8bh)" {
  write_compat_manifests
  write_skill "multi-token-user" '---
name: multi-token-user
description: Skill with a multi-token inline code span. Use when testing command references.
license: MIT
---

Use when testing command references.

Prefer `/__dangling_multi_cmd_zzz__ <arg>` to run it.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  # Pre-fix RED: the backticked grep only matches single-token spans
  # (`/name`) and the plain path strips inline code first, so the multi-token
  # span was silently skipped (exit 0). Post-fix the FIRST token is validated
  # and must FAIL naming the command.
  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "__dangling_multi_cmd_zzz__"
}

@test "body command reference: backticked built-in command /init passes via allow-list (DIA-261021-t8bh)" {
  write_compat_manifests
  write_skill "builtin-user" '---
name: builtin-user
description: Skill referencing an OpenCode built-in command. Use when testing command references.
license: MIT
---

Use when testing command references.

Start with `/init` to bootstrap the workspace.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  # Pre-fix RED: /init is not in the fixture manifest, so the validator
  # FAILed with exit 1. Post-fix it resolves through the documented
  # built-in allow-list.
  assert_status 0
  assert_output_not_contains "FAIL:"
}

@test "body command reference: plain prose single-segment path is not a hard failure (DIA-261021-t8bh)" {
  write_compat_manifests
  write_skill "prose-path-user" '---
name: prose-path-user
description: Skill mentioning a plain single-segment path. Use when testing command references.
license: MIT
---

Use when testing command references.

See /workspace for details.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  # Pre-fix RED: the plain-text scanner matched /workspace as a command
  # reference and FAILed with exit 1. Post-fix plain-text slash references
  # are the WARN class - reported at most, never changing the exit status.
  assert_status 0
  assert_output_not_contains "FAIL:"
}

@test "body command reference: at-sign reference is WARN class, never a hard failure (DIA-261021-t8bh)" {
  write_compat_manifests
  write_skill "at-sign-user" '---
name: at-sign-user
description: Skill using an at-sign command reference. Use when testing command references.
license: MIT
---

Use when testing command references.

Use @__dangling_at_cmd_zzz__ instead.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  # Pre-fix RED: at-sign references were not reported at all (the scanner
  # only looked for slash-prefixed tokens), so the WARN assertion below
  # fails today. Post-fix they surface as WARN - at-sign file references
  # are legitimate command syntax and must never hard-fail.
  assert_status 0
  assert_output_contains "warn:"
  assert_output_contains "__dangling_at_cmd_zzz__"
  assert_output_not_contains "FAIL:"
}

# --- DIA-261021-51pm: cycle-2 regressions of the command-reference validator -
# The cycle-1 fix (bd9f8f79) introduced three regressions the re-review found;
# pins the corrected contract on top of the DIA-261021-t8bh tests above:
#   R1 backticked MULTI-SEGMENT paths (absolute workspace paths in inline
#      code) must not be HARD failures - a path-shaped first token (further
#      slash, dot, "..", ".") is at most WARN;
#   R2 WARN noise: scoped npm specs (npx @scope/cli) must not warn, and the
#      plain-text scan must only candidate a token NOT followed by "/" (so
#      multi-segment prose paths are never warned);
#   R3 tilde (~~~) fences and 4+ backtick fences are fences too - their
#      contents are never scanned by either class.
# The bare at-sign WARN test above (DIA-261021-t8bh) stays as-is: a bare
# at-sign token with no following slash remains WARN-only after the fix.

@test "body command reference: backticked multi-segment path is WARN, not FAIL (DIA-261021-51pm)" {
  write_compat_manifests
  write_skill "path-span-user" '---
name: path-span-user
description: Skill with an inline-code absolute path. Use when testing command references.
license: MIT
---

Use when testing command references.

Prefer `/workspace/.opencode/skills/book-rag` for RAG queries.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  # R1 RED: the HARD class took the first token of ANY backticked span
  # starting with a slash, so the multi-segment workspace path FAILed with
  # exit 1. Post-fix a path-shaped first token is never a HARD failure.
  assert_status 0
  assert_output_not_contains "FAIL:"
}

@test "body command reference: scoped package at-sign reference is not warned (DIA-261021-51pm)" {
  write_compat_manifests
  write_skill "scoped-pkg-user" '---
name: scoped-pkg-user
description: Skill naming a scoped npm package. Use when testing command references.
license: MIT
---

Use when testing command references.

Install with `npx @__scope_zzz__/cli` in a terminal.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  # R2 RED: the at-sign scan matched @__scope_zzz__ inside the inline-code
  # span (the trailing /cli is outside the grep match), so a warn line
  # named the scope. Post-fix an at-sign token FOLLOWED by "/" is a scoped
  # package spec, not a command reference - never warned.
  assert_status 0
  assert_output_not_contains "FAIL:"
  assert_output_not_contains "@__scope_zzz__"
}

@test "body command reference: multi-segment plain-text path is not warned (DIA-261021-51pm)" {
  write_compat_manifests
  write_skill "prose-multiseg-user" '---
name: prose-multiseg-user
description: Skill mentioning a multi-segment prose path. Use when testing command references.
license: MIT
---

Use when testing command references.

See /__tmp_zzz__/__file_zzz__ for details.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  # R2 RED: the plain-text scan had no not-followed-by-/ guard, so the first
  # segment /__tmp_zzz__ of the multi-segment path was warned. Post-fix only
  # a token NOT followed by "/" is a candidate - multi-segment paths are
  # never warned.
  assert_status 0
  assert_output_not_contains "FAIL:"
  assert_output_not_contains "__tmp_zzz__"
}

@test "body command reference: tilde fence contents are ignored (DIA-261021-51pm)" {
  write_compat_manifests
  write_skill "tilde-fence-user" '---
name: tilde-fence-user
description: Skill with a tilde fenced code block. Use when testing fences.
license: MIT
---

Use when testing fences.

~~~
Prefer the `/__dangling_tilde_cmd_zzz__` command.
~~~
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  # R3 RED: the fence anchor only matched backtick fences, so the tilde
  # fence was transparent and its inline-code command FAILed with exit 1.
  # Post-fix three-or-more-tilde fences are fences - contents never scanned.
  assert_status 0
  assert_output_not_contains "FAIL:"
  assert_output_not_contains "__dangling_tilde_cmd_zzz__"
}

@test "body command reference: four-backtick fence contents are ignored (DIA-261021-51pm)" {
  write_compat_manifests
  write_skill "quad-fence-user" '---
name: quad-fence-user
description: Skill with a four-backtick fenced block. Use when testing fences.
license: MIT
---

Use when testing fences.

````
This block nests a plain fence:
```
Prefer the `/__dangling_quad_cmd_zzz__` command.
```
````
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  # R3 RED: the anchor toggled on the 4-backtick opener but the INNER
  # triple-backtick line toggled it off again, so the fenced content was
  # scanned and FAILed with exit 1. Post-fix 4+-backtick fences enclose
  # their content (nested triple-backtick lines included) - never scanned.
  assert_status 0
  assert_output_not_contains "FAIL:"
  assert_output_not_contains "__dangling_quad_cmd_zzz__"
}

# --- DIA-261021-51pm item 5: unterminated fence diagnostic (re-review O-4) ---
# The fence stripper is a single awk pass; when EOF is reached while still
# inside a fence the remainder of the body is dropped WITHOUT a diagnostic -
# a malformed skill silently disables body command-reference checking for it.
# Required contract: exactly one warn line naming the skill and file, exit
# status unchanged (a warn is never fatal).

@test "body command reference: unterminated fence emits a warn and does not scan the remainder (DIA-261021-51pm)" {
  write_compat_manifests
  # Fixture dir deliberately avoids the substring "unterminated" so the
  # assert_output_contains "unterminated" below can only match the
  # diagnostic line itself, never this file's own ok:/warn: path output.
  write_skill "open-fence-user" '---
name: open-fence-user
description: Skill whose body opens a fence that never closes. Use when testing fences.
license: MIT
---

Use when testing fences.

```
Run the `/__dangling_unterminated_cmd_zzz__` command.
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  # O-4 RED: the awk stripper drops the post-opener remainder silently, so
  # no "unterminated" diagnostic exists today. Not-FAIL + exit 0 pass only
  # BECAUSE of the silent drop - the assertions together pin warn-only
  # visibility of the truncation (remainder still never scanned).
  assert_status 0
  assert_output_contains "unterminated"
  assert_output_contains "warn:"
  assert_output_not_contains "FAIL:"
  assert_output_not_contains "__dangling_unterminated_cmd_zzz__"
}

@test "body command reference: properly closed fence emits no unterminated warn (DIA-261021-51pm)" {
  write_compat_manifests
  write_skill "closed-fence-user" '---
name: closed-fence-user
description: Skill whose fenced code block is properly closed. Use when testing fences.
license: MIT
---

Use when testing fences.

```
Run the `/__dangling_closed_cmd_zzz__` command.
```
'

  SKILLS_ROOT="$FIXTURES" COMPAT_PRESETS_FILE="$BATS_TEST_TMPDIR/compat-presets.json" COMPAT_CONFIG_FILE="$BATS_TEST_TMPDIR/compat-config.json" COMPAT_COMMANDS_DIR="$BATS_TEST_TMPDIR/compat-commands" run bash "$SKILLS_SCRIPT"

  # Positive control: a properly closed fence must stay silent - the
  # unterminated diagnostic may only fire on genuine EOF-in-fence.
  assert_status 0
  assert_output_not_contains "FAIL:"
  assert_output_not_contains "unterminated"
}
