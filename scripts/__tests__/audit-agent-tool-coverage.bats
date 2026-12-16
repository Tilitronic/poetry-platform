#!/usr/bin/env bats
# Meta-tests for scripts/audit-agent-tool-coverage.sh (change
# dia-066-tool-coverage-audit). The script audits OpenCode agent x tool
# permission coverage and surfaces tools NOT explicitly covered by permission
# rules — in the OpenCode v1 permission model, unlisted tools fall through to
# permissive default-allow.
#
# Exit-code contract under test (design.md Decision 2):
#   0  run completed, no HARD (write-capable) gaps found (WARNs do not fail)
#   1  HARD (write-capable) gap found OR malformed JSONC (config defect)
#   2  INFRA error (no opencode / no python3 / no census data / missing config
#      file / no permission structure in either schema generation)
#
# Severity tiering (Decision 6 resolved ruling):
#   HARD  unlisted write-capable tool missing from EVERY agent's effective
#         coverage (global ∪ per-agent merge). Exit 1.
#   WARN  all other unlisted default-allow tools. Exit 0.
#
# Isolation: each test builds a hermetic fixture tree under $BATS_TEST_TMPDIR.
# The census is stubbed either via AUDIT_TOOL_CENSUS_FILE (hermetic fixtures,
# no live `opencode` install) or via a fake `opencode` binary on PATH that
# answers only one CLI shape (`opencode debug agents` plural / `opencode debug
# agent <name>` singular). The real project config is never touched.

load test-helper

AUDIT_SCRIPT="$REPO_ROOT/scripts/audit-agent-tool-coverage.sh"

# ---------------------------------------------------------------------------
# Fixture helpers
# ---------------------------------------------------------------------------

# write_census <root> <tool...>: writes a hermetic census JSON with
# {"tools": {toolId: true, ...}} for each given tool.
write_census() {
  local root="$1"
  shift
  {
    echo '{'
    echo '  "tools": {'
    local first=1
    local tool
    for tool in "$@"; do
      if [ "$first" -eq 1 ]; then first=0; else echo ','; fi
      printf '    "%s": true' "$tool"
    done
    echo ''
    echo '  }'
    echo '}'
  } > "$root/census.json"
}

# run_audit <root> <config-name> [extra args...]: runs the auditor against a
# config in the fixture root with the hermetic census, capturing status+output.
run_audit() {
  local root="$1"
  local config="$2"
  shift 2
  AUDIT_TOOL_CENSUS_FILE="$root/census.json" run bash "$AUDIT_SCRIPT" "$root/$config" "$@"
}

# setup_tree <name>: creates a hermetic fixture root for one test.
setup_tree() {
  local tree="$BATS_TEST_TMPDIR/$1"
  mkdir -p "$tree"
  echo "$tree"
}

# ---------------------------------------------------------------------------
# T1 — script skeleton + args + exit-code contract (tests 1–3)
# ---------------------------------------------------------------------------

@test "audit-tool-coverage: no config file exits 2 with 'config file not found'" {
  run bash "$AUDIT_SCRIPT" /nonexistent-config.jsonc

  assert_status 2
  assert_output_contains "config file not found"
}

@test "audit-tool-coverage: no python3 exits 2 with 'python3 is required'" {
  local tree bindir
  tree="$(setup_tree no-python3)"
  write_census "$tree" read write
  printf '{ "agent": {} }\n' > "$tree/config.jsonc"
  # Minimal PATH: a shim dir containing ONLY bash (no python3, no opencode).
  # The INFRA gate fires after the config-exists gate.
  bindir="$BATS_TEST_TMPDIR/no-python3-bin"
  mkdir -p "$bindir"
  ln -sf /bin/bash "$bindir/bash"
  PATH="$bindir" run bash "$AUDIT_SCRIPT" "$tree/config.jsonc"

  assert_status 2
  assert_output_contains "python3 is required"
}

@test "audit-tool-coverage: no opencode (no census file) exits 2 with 'opencode binary not found'" {
  local tree
  tree="$(setup_tree no-opencode)"
  printf '{ "agent": {} }\n' > "$tree/config.jsonc"
  # PATH with python3 but WITHOUT the opencode binary dir. AUDIT_TOOL_CENSUS_FILE
  # is NOT set, so the opencode INFRA gate must fire.
  PATH="/usr/bin:/bin" run bash "$AUDIT_SCRIPT" "$tree/config.jsonc"

  assert_status 2
  assert_output_contains "opencode binary not found"
}

@test "audit-tool-coverage: census file set skips the opencode requirement" {
  local tree
  tree="$(setup_tree census-skips-opencode)"
  write_census "$tree" read
  # One real agent so the audit is not the vacuous zero-agent case (that has
  # its own test below): the point here is that the census seam removes the
  # live `opencode` requirement.
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "agents": {
    "lane-a": { "permissions": [ { "action": "read", "resource": "*", "effect": "allow" } ] }
  }
}
JSONC

  # PATH with no opencode binary at all; AUDIT_TOOL_CENSUS_FILE is set so the
  # INFRA gate is skipped and the audit runs to completion.
  run env PATH="/bin:/usr/bin" AUDIT_TOOL_CENSUS_FILE="$tree/census.json" bash "$AUDIT_SCRIPT" "$tree/config.jsonc"

  assert_status 0
  assert_output_contains "1 agents audited, 0 gaps, 0 warnings"
}

@test "audit-tool-coverage: F-03 empty agents set exits 1 instead of a vacuous pass" {
  local tree
  tree="$(setup_tree empty-agents)"
  write_census "$tree" read
  # A global ruleset with NO agent block: nothing was audited per agent, so a
  # green "0 agents audited, 0 gaps" line would be the silent pass F-03 closes.
  printf '{ "permissions": [ { "action": "shell", "resource": "*", "effect": "allow" } ] }\n' > "$tree/config.jsonc"

  run env PATH="/bin:/usr/bin" AUDIT_TOOL_CENSUS_FILE="$tree/census.json" bash "$AUDIT_SCRIPT" "$tree/config.jsonc"

  assert_status 1
  assert_output_contains "0 enabled agents audited"
  assert_output_contains "refusing to pass vacuously"
}

@test "audit-tool-coverage: F-05 a V1 action name is not write-capable in the V2 audit" {
  local tree
  tree="$(setup_tree v1-action-name)"
  # WRITE_CAPABLE is V2-only now: a stray `bash` action in a V2 ruleset is a
  # leftover V1 key (the --v1-keys gate fails it), not a write-capable tool the
  # audit should tier as HARD.
  write_census "$tree" bash read
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "agents": {
    "lane-a": { "permissions": [ { "action": "read", "resource": "*", "effect": "allow" } ] }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 0
  assert_output_contains "agent=lane-a tool=bash default=allow severity=WARN"
  assert_output_not_contains "severity=HARD"
}

# ---------------------------------------------------------------------------
# T2 — static JSONC parse (tests 4–6)
# ---------------------------------------------------------------------------

@test "audit-tool-coverage: valid v1 config parses and lists agents (exit 0)" {
  local tree
  tree="$(setup_tree valid-v1)"
  write_census "$tree" read write edit
  cat > "$tree/config.jsonc" <<'JSONC'
{
  // fixture JSONC (comment allowed)
  "permission": {
    "edit": "allow"
  },
  "agent": {
    "alpha": {
      "permission": {
        "write": "deny",
        "edit": "deny"
      }
    },
    "beta": {
      "permission": {
        "write": "deny"
      }
    }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 0
  assert_output_contains "ok: agent=alpha"
  assert_output_contains "ok: agent=beta"
  assert_output_contains "2 agents audited, 0 gaps"
}

@test "audit-tool-coverage: config with no permission structure in either generation exits 2" {
  local tree
  tree="$(setup_tree no-permission-structure)"
  write_census "$tree" read write
  # Fail closed (DIA-261119-yuv6): after a schema rename an empty read would
  # audit as "0 agents, 0 gaps" - the silent pass this gate exists to prevent.
  printf '{ "presets": {} }\n' > "$tree/config.jsonc"

  run_audit "$tree" config.jsonc

  assert_status 2
  assert_output_contains "no permission structure found"
}

@test "audit-tool-coverage: blanket-form config WARNs and skips enumeration" {
  local tree
  tree="$(setup_tree blanket-form)"
  write_census "$tree" read write edit
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "agent": {
    "alpha": {
      "permission": "allow"
    }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 0
  assert_output_contains "WARN:"
  assert_output_contains "blanket permission=allow"
  assert_output_contains "1 agents audited, 0 gaps, 1 warnings"
}

# ---------------------------------------------------------------------------
# T3 — runtime census + dual-shape CLI probe (tests 7-10)
# ---------------------------------------------------------------------------

@test "audit-tool-coverage: AUDIT_TOOL_CENSUS_FILE loads the tool universe" {
  local tree
  tree="$(setup_tree census-file)"
  write_census "$tree" read write edit
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "agent": {
    "alpha": {
      "permission": {
        "write": "deny",
        "edit": "deny"
      }
    }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 0
  # read is unlisted everywhere but is not write-capable -> WARN only
  assert_output_contains "tool=read"
  assert_output_contains "severity=WARN"
  assert_output_contains "1 agents audited, 0 gaps"
}

@test "audit-tool-coverage: neither census CLI shape yields data -> exits 2" {
  local tree
  tree="$(setup_tree debug-failure)"
  printf '{ "agent": { "alpha": {} } }\n' > "$tree/config.jsonc"
  # PATH has opencode? No — we force the runtime census path by NOT setting
  # AUDIT_TOOL_CENSUS_FILE and pointing opencode at a failing fake: the fake
  # fails BOTH shapes (`debug agents` plural and `debug agent <name>`
  # singular), so neither probe can yield census data.
  local bindir="$BATS_TEST_TMPDIR/fakebin"
  mkdir -p "$bindir"
  cat > "$bindir/opencode" <<'FAKE'
#!/usr/bin/env bash
echo "no default model resolvable" >&2
exit 1
FAKE
  chmod +x "$bindir/opencode"

  PATH="$bindir:$PATH" run bash "$AUDIT_SCRIPT" "$tree/config.jsonc"

  assert_status 2
  assert_output_contains "no census data from opencode debug agents or opencode debug agent"
  assert_output_contains "no default model resolvable"
}

@test "audit-tool-coverage: V2 plural 'debug agents' shape drives the census" {
  local tree bindir
  tree="$(setup_tree v2-plural)"
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "agent": {
    "alpha": {
      "permission": {
        "write": "deny",
        "edit": "deny"
      }
    }
  }
}
JSONC
  bindir="$BATS_TEST_TMPDIR/plural-bin"
  mkdir -p "$bindir"
  # Plural-only fake (opencode 2.x shape): `debug agents` answers with agent
  # records whose permissions entries carry action/resource/effect; the
  # singular form is unknown here, so the audit can only succeed via the
  # plural probe. `read` exists ONLY in this plural payload (the config never
  # lists it), so the tool=read WARN proves the plural records really fed the
  # cross-reference rather than being ignored.
  cat > "$bindir/opencode" <<'FAKE'
#!/usr/bin/env bash
if [ "${1:-}" = "debug" ] && [ "${2:-}" = "agents" ]; then
  cat <<'JSON'
[
  {
    "id": "alpha",
    "description": "fixture agent",
    "mode": "primary",
    "hidden": false,
    "color": "#000000",
    "permissions": [
      { "action": "read", "resource": "*", "effect": "allow" },
      { "action": "write", "resource": "*", "effect": "deny" },
      { "action": "edit", "resource": "*", "effect": "allow" }
    ]
  }
]
JSON
  exit 0
fi
echo 'Unknown subcommand "agent"' >&2
exit 1
FAKE
  chmod +x "$bindir/opencode"

  PATH="$bindir:$PATH" run bash "$AUDIT_SCRIPT" "$tree/config.jsonc"

  assert_status 0
  assert_output_contains "WARN:"
  assert_output_contains "tool=read"
  assert_output_contains "severity=WARN"
  assert_output_contains "ok: agent=alpha"
  assert_output_contains "1 agents audited, 0 gaps, 1 warnings"
}

@test "audit-tool-coverage: singular-only CLI (V1 shape) passes via fallback" {
  local tree bindir
  tree="$(setup_tree singular-only)"
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "agent": {
    "alpha": {
      "permission": {
        "write": "deny",
        "edit": "deny"
      }
    }
  }
}
JSONC
  bindir="$BATS_TEST_TMPDIR/singular-bin"
  mkdir -p "$bindir"
  # Singular-only fake (opencode 1.x shape): the plural probe fails, only
  # `debug agent <name>` answers, with the V1 resolved tools map. The audit
  # must still pass through the fallback.
  cat > "$bindir/opencode" <<'FAKE'
#!/usr/bin/env bash
if [ "${1:-}" = "debug" ] && [ "${2:-}" = "agent" ] && [ -n "${3:-}" ]; then
  cat <<'JSON'
{
  "name": "alpha",
  "mode": "primary",
  "tools": { "read": true, "write": true, "edit": true }
}
JSON
  exit 0
fi
echo 'Unknown subcommand "agents"' >&2
exit 1
FAKE
  chmod +x "$bindir/opencode"

  PATH="$bindir:$PATH" run bash "$AUDIT_SCRIPT" "$tree/config.jsonc"

  assert_status 0
  assert_output_contains "ok: agent=alpha"
  assert_output_contains "1 agents audited, 0 gaps, 1 warnings"
}

# ---------------------------------------------------------------------------
# T4 — cross-reference + gap detection (tests 9–11)
# ---------------------------------------------------------------------------

@test "audit-tool-coverage: no gaps -> exit 0 + ok lines + '0 gaps'" {
  local tree
  tree="$(setup_tree no-gaps)"
  write_census "$tree" read write edit
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "permission": {
    "edit": "allow"
  },
  "agent": {
    "alpha": {
      "permission": {
        "write": "deny",
        "edit": "deny",
        "read": "deny"
      }
    }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 0
  assert_output_contains "ok: agent=alpha"
  assert_output_contains "0 gaps"
  assert_output_not_contains "FAIL:"
  assert_output_not_contains "WARN:"
}

@test "audit-tool-coverage: malformed census file exits 2 (crossref INFRA propagates)" {
  local tree
  tree="$(setup_tree malformed-census)"
  printf '{ this is : not json }\n' > "$tree/census.json"
  printf '{ "agent": { "alpha": {} } }\n' > "$tree/config.jsonc"

  run_audit "$tree" config.jsonc

  # Decision 2 contract: a non-empty malformed census is an INFRA error —
  # crossref.py exits 2 and the wrapper must propagate it verbatim (P1 review
  # fix), NOT collapse it onto the exit-1 config-defect path.
  assert_status 2
  assert_output_contains "cannot parse tool census"
}

@test "audit-tool-coverage: write-capable gap (subagent unlisted everywhere) exits 1 + FAIL severity=HARD" {
  local tree
  tree="$(setup_tree hard-gap)"
  write_census "$tree" read subagent edit
  # No global rules; alpha denies edit but leaves `subagent` unlisted. subagent
  # is write-capable (V2 name of the retired `task`) AND missing from every
  # agent's effective coverage -> HARD.
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "agent": {
    "alpha": {
      "permission": {
        "edit": "deny"
      }
    }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 1
  assert_output_contains "FAIL:"
  assert_output_contains "agent=alpha"
  assert_output_contains "tool=subagent"
  assert_output_contains "severity=HARD"
}

@test "audit-tool-coverage: effective coverage merge (tool covered globally is not a gap)" {
  local tree
  tree="$(setup_tree effective-merge)"
  write_census "$tree" read write edit
  # `write` is NOT in alpha's block but IS in the global block -> covered via
  # the global ∪ per-agent merge -> no gap at all.
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "permission": {
    "write": "deny"
  },
  "agent": {
    "alpha": {
      "permission": {
        "edit": "deny"
      }
    }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 0
  assert_output_contains "ok: agent=alpha"
  assert_output_not_contains "tool=write"
  assert_output_not_contains "FAIL:"
}

@test "audit-tool-coverage: WARN-only gap (read unlisted) exits 0 + severity=WARN + warnings incremented" {
  local tree
  tree="$(setup_tree warn-only)"
  write_census "$tree" read write edit
  # read is unlisted and NOT write-capable -> WARN (exit 0), never FAIL.
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "agent": {
    "alpha": {
      "permission": {
        "write": "deny",
        "edit": "deny"
      }
    }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 0
  assert_output_contains "WARN:"
  assert_output_contains "tool=read"
  assert_output_contains "severity=WARN"
  assert_output_contains "1 agents audited, 0 gaps, 1 warnings"
  assert_output_not_contains "FAIL:"
}

# ---------------------------------------------------------------------------
# T5 — blanket-form + v2 detection (tests 12–13)
# ---------------------------------------------------------------------------

@test "audit-tool-coverage: blanket-form config exit 0 + blanket WARN + '0 gaps, 1 warnings'" {
  local tree
  tree="$(setup_tree blanket-exit0)"
  write_census "$tree" read write edit
  # Global blanket form (docker profile shape): WARN only, no per-tool flood.
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "permission": "allow"
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 0
  assert_output_contains "WARN:"
  assert_output_contains "blanket permission=allow"
  assert_output_contains "0 agents audited, 0 gaps, 1 warnings"
}

@test "audit-tool-coverage: v2 permissions ruleset is audited (no INFRA refusal)" {
  local tree
  tree="$(setup_tree v2-ruleset)"
  write_census "$tree" read subagent edit
  # V2 native shape (DIA-261119-yuv6): ordered `permissions` arrays. The audit
  # must read them instead of refusing with an INFRA exit 2 - otherwise the
  # real config would be unauditable the day it flipped to V2.
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "permissions": [
    { "action": "edit", "resource": "*", "effect": "deny" }
  ],
  "agents": {
    "lane-a": {
      "permissions": [
        { "action": "read", "resource": "*", "effect": "allow" }
      ]
    }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 1
  # `subagent` is write-capable and named by nobody -> HARD gap; `edit` is named
  # globally, so it is covered.
  assert_output_contains "agent=lane-a tool=subagent default=allow severity=HARD"
  assert_output_not_contains "tool=edit default=allow"
  assert_output_contains "1 agents audited, 1 gaps"
}

@test "audit-tool-coverage: v2 catch-all allow keeps the blanket WARN path" {
  local tree
  tree="$(setup_tree v2-blanket)"
  write_census "$tree" read write edit
  # The V2 spelling of the V1 flat blanket: a configured `* * allow` rule makes
  # per-tool coverage meaningless, so it must WARN instead of claiming every
  # tool is covered.
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "permissions": [
    { "action": "*", "resource": "*", "effect": "allow" }
  ]
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 0
  assert_output_contains "blanket permission=allow"
  assert_output_contains "0 agents audited, 0 gaps, 1 warnings"
}

# ---------------------------------------------------------------------------
# T5b - disabled agents (W4-B0 Variant A, tightened by W4-G)
# ---------------------------------------------------------------------------

@test "audit: disabled agents are skipped, enabled agents with the same gap still fail" {
  local tree
  tree="$(setup_tree disabled-agents)"
  write_census "$tree" read subagent
  # The skip keys on the literal `"disabled": true` VALUE only (fail closed):
  # `parked` is not a live agent and yields no rows, while `live` (permissions
  # present) and `bare` (NO permissions key at all) are both still audited -
  # `read` WARNs, and `subagent` is write-capable and named by nobody, so it
  # FAILs. A skip keyed on the absence of a permission block would hide `bare`.
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "agents": {
    "live": {
      "permissions": [ { "action": "edit", "resource": "*", "effect": "allow" } ]
    },
    "parked": {
      "disabled": true
    },
    "bare": {}
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 1
  assert_output_contains "agent=live tool=read default=allow severity=WARN"
  assert_output_contains "agent=live tool=subagent default=allow severity=HARD"
  assert_output_contains "agent=bare tool=subagent default=allow severity=HARD"
  assert_output_not_contains "agent=parked"
  assert_output_contains "2 agents audited, 2 gaps, 2 warnings"
}

@test "audit-tool-coverage: only a literal boolean true disables an agent (predicate table)" {
  local tree entry label
  tree="$(setup_tree predicate-table)"
  write_census "$tree" read
  # Fail-closed predicate table: every spelling below must leave the agent
  # AUDITED (a WARN row for the uncovered `read`), because none of them is the
  # literal boolean V2 switch. `disable` is the inert V1 spelling.
  while IFS=$'\t' read -r label entry; do
    printf '{\n  "agents": {\n    "lane-a": %s\n  }\n}\n' "$entry" > "$tree/config.jsonc"

    run_audit "$tree" config.jsonc

    [ "$status" -eq 0 ] || {
      echo "label=$label expected status 0, got $status" >&2
      echo "$output" >&2
      return 1
    }
    assert_output_contains "agent=lane-a tool=read default=allow severity=WARN"
    assert_output_contains "1 agents audited, 0 gaps, 1 warnings"
  done <<'TABLE'
string-true	{ "disabled": "true" }
null	{ "disabled": null }
false	{ "disabled": false }
numeric-one	{ "disabled": 1 }
v1-spelling	{ "disable": true }
TABLE
}

@test "audit-tool-coverage: V1 'agent' entries ignore disabled:true and stay audited" {
  local tree
  tree="$(setup_tree v1-disabled-key)"
  write_census "$tree" read subagent
  # V1 spelled the kill switch `disable`, so a `disabled` key inside the V1
  # `agent` block was inert: that entry was a LIVE agent. Only the V2 `agents`
  # block honours the flag, so this lane must still be audited and still HARD.
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "agent": {
    "legacy": {
      "disabled": true,
      "permission": { "read": "deny" }
    }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 1
  assert_output_contains "agent=legacy tool=subagent default=allow severity=HARD"
  assert_output_contains "1 agents audited, 1 gaps"
  assert_output_not_contains "tool=read default=allow"
}

@test "audit-tool-coverage: all agents disabled -> exit 1 with the enabled-agent message" {
  local tree
  tree="$(setup_tree all-disabled)"
  write_census "$tree" read
  # A correctly read block that filters down to zero live entries is not the
  # "no agent block was read" case, so the diagnostic must say what happened.
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "permissions": [ { "action": "shell", "resource": "*", "effect": "allow" } ],
  "agents": {
    "parked-a": { "disabled": true },
    "parked-b": { "disabled": true }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 1
  assert_output_contains "0 enabled agents audited"
  assert_output_contains "refusing to pass vacuously"
}

# ---------------------------------------------------------------------------
# T6 — Makefile wiring + integration (test 14)
# ---------------------------------------------------------------------------

@test "audit-tool-coverage: real config audited via make test-config exit 0" {
  # The Makefile wires the auditor into test-config for
  # .opencode/opencode.jsonc (legacy tools/opencode-docker/config/opencode.json
  # retired DIA-260824-8k62).
  # Hermeticity: the census mirrors the REAL runtime tool universe. The config
  # is V2-native since DIA-261119-yuv6, so the universe is the V2 action-name
  # set (edit/shell/subagent - NOT the retired write/bash/task spellings: a
  # phantom `write` entry would fabricate HARD gaps the runtime cannot have).
  # Write-capable coverage runs through edit/shell/subagent/webfetch/
  # ast_grep_replace/envsitter_*, which the fleet covers globally or per-agent.
  local tree
  tree="$(setup_tree make-integration)"
  write_census "$tree" \
    read glob grep edit ast_grep_replace shell webfetch subagent \
    envsitter_set envsitter_delete envsitter_format envsitter_reorder \
    envsitter_unset envsitter_add envsitter_copy list lsp skill

  # Run the audit recipe line the Makefile adds, not the full test-config
  # target (which needs node+opencode and is covered by the project's own CI).
  # This asserts the wiring contract: the config audits clean with zero HARD
  # write-capable gaps.
  AUDIT_TOOL_CENSUS_FILE="$tree/census.json" run bash "$AUDIT_SCRIPT" "$REPO_ROOT/.opencode/opencode.jsonc"
  assert_status 0
  assert_output_contains "agents audited, 0 gaps"
}

# ---------------------------------------------------------------------------
# DIA-261216-lird / DIA-260929-yanz: reviewer network invariant
# ---------------------------------------------------------------------------

@test "audit-tool-coverage: reviewer allowing websearch fails the network invariant (exit 1)" {
  local tree
  tree="$(setup_tree reviewer-network-allow)"
  write_census "$tree" read websearch
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "agents": {
    "reviewer": {
      "permissions": [
        { "action": "edit", "resource": "*", "effect": "deny" },
        { "action": "webfetch", "resource": "*", "effect": "deny" },
        { "action": "read", "resource": "*", "effect": "allow" },
        { "action": "websearch", "resource": "*", "effect": "allow" }
      ]
    }
  }
}
JSONC
  cat > "$tree/oh-my-opencode-slim.jsonc" <<'JSONC'
{
  "presets": {
    "mimo-balanced": {
      "reviewer": {
        "model": ["opencode-go/step-5"],
        "skills": [],
        "mcps": []
      }
    }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 1
  assert_output_contains "reviewer network invariant"
  assert_output_contains "websearch"
}

@test "audit-tool-coverage: reviewer preset mcps non-empty fails the network invariant (exit 1)" {
  local tree
  tree="$(setup_tree reviewer-mcps-drift)"
  write_census "$tree" read
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "agents": {
    "reviewer": {
      "permissions": [
        { "action": "webfetch", "resource": "*", "effect": "deny" },
        { "action": "websearch", "resource": "*", "effect": "deny" },
        { "action": "fetch-source", "resource": "*", "effect": "deny" },
        { "action": "context7_*", "resource": "*", "effect": "deny" },
        { "action": "gh_grep_*", "resource": "*", "effect": "deny" },
        { "action": "read", "resource": "*", "effect": "allow" }
      ]
    }
  }
}
JSONC
  cat > "$tree/oh-my-opencode-slim.jsonc" <<'JSONC'
{
  "presets": {
    "mimo-balanced": {
      "reviewer": {
        "model": ["opencode-go/step-5"],
        "mcps": ["websearch"]
      }
    }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 1
  assert_output_contains "reviewer network invariant"
  assert_output_contains "reviewer.mcps must be []"
}

@test "audit-tool-coverage: denied reviewer network surface + empty mcps passes the invariant" {
  local tree
  tree="$(setup_tree reviewer-network-clean)"
  write_census "$tree" read
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "agents": {
    "reviewer": {
      "permissions": [
        { "action": "webfetch", "resource": "*", "effect": "deny" },
        { "action": "websearch", "resource": "*", "effect": "deny" },
        { "action": "fetch-source", "resource": "*", "effect": "deny" },
        { "action": "context7_*", "resource": "*", "effect": "deny" },
        { "action": "gh_grep_*", "resource": "*", "effect": "deny" },
        { "action": "read", "resource": "*", "effect": "allow" }
      ]
    }
  }
}
JSONC
  cat > "$tree/oh-my-opencode-slim.jsonc" <<'JSONC'
{
  "presets": {
    "mimo-balanced": {
      "reviewer": {
        "model": ["opencode-go/step-5"],
        "skills": [],
        "mcps": []
      }
    }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 0
  assert_output_contains "ok: reviewer network invariant"
}

@test "audit-tool-coverage: root policies allow re-granting network tools fails the reviewer invariant (exit 1)" {
  local tree
  tree="$(setup_tree reviewer-policies-bypass)"
  write_census "$tree" read websearch
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "policies": [
    { "action": "tool.use", "resource": "websearch:*", "effect": "allow" }
  ],
  "agents": {
    "reviewer": {
      "permissions": [
        { "action": "webfetch", "resource": "*", "effect": "deny" },
        { "action": "websearch", "resource": "*", "effect": "deny" },
        { "action": "fetch-source", "resource": "*", "effect": "deny" },
        { "action": "context7_*", "resource": "*", "effect": "deny" },
        { "action": "gh_grep_*", "resource": "*", "effect": "deny" },
        { "action": "read", "resource": "*", "effect": "allow" }
      ]
    }
  }
}
JSONC
  cat > "$tree/oh-my-opencode-slim.jsonc" <<'JSONC'
{
  "presets": {
    "mimo-balanced": {
      "reviewer": {
        "model": ["opencode-go/step-5"],
        "skills": [],
        "mcps": []
      }
    }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 1
  assert_output_contains "reviewer network invariant"
  assert_output_contains "root policies"
  assert_output_contains "websearch"
}

@test "audit-tool-coverage: missing OMO config fails the reviewer invariant loudly (exit 1)" {
  local tree
  tree="$(setup_tree reviewer-slim-missing)"
  write_census "$tree" read
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "agents": {
    "reviewer": {
      "permissions": [
        { "action": "webfetch", "resource": "*", "effect": "deny" },
        { "action": "websearch", "resource": "*", "effect": "deny" },
        { "action": "fetch-source", "resource": "*", "effect": "deny" },
        { "action": "context7_*", "resource": "*", "effect": "deny" },
        { "action": "gh_grep_*", "resource": "*", "effect": "deny" },
        { "action": "read", "resource": "*", "effect": "allow" }
      ]
    }
  }
}
JSONC

  run_audit "$tree" config.jsonc

  assert_status 1
  assert_output_contains "reviewer network invariant"
  assert_output_contains "OMO config missing"
}
