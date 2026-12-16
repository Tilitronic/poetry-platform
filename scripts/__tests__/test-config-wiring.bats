#!/usr/bin/env bats
# Wiring regression for the `make test-config` target (change
# dev-infra-config-validators, task T4). Structural checks over the root
# Makefile: a static grep asserts the test-config target body references
# validate-agent-names.sh alongside the pre-existing
# validate-opencode-config.sh, and a `make -n` dry-run asserts the
# host-scoped skip note and the test-typecheck prerequisite (DIA-260928-gpcc:
# the typecheck seam lives HERE now; scripts/__tests__/typecheck-target.bats
# was retired because its unanchored whole-file substring grep went false-green
# on a commented-out prerequisite and false-red on a harmless reorder).
#
# The other config validators are unit-tested hermetically in
# validate-agent-names.bats; this suite guards the
# Makefile wiring seam so a future edit cannot silently drop the validators
# (or the typecheck) from the config gate. DIA-260827-ft3z adds behavioral
# coverage for validate-opencode-config.sh itself - the --doc-drift
# deny-first doc-contract gate - because no dedicated
# validate-opencode-config.bats exists; fixtures live under $BATS_TEST_TMPDIR
# and the real repo config is exercised by the passing-gate test.

load test-helper

# DIA-260827-ft3z: the behavioral tests below run the validator library with
# node. Resolve it up front and skip with a clear message when absent (same
# contract as overnight.bats).
NODE_BIN="$(command -v node || true)"
LIB="$REPO_ROOT/.opencode/scripts/lib/jsonc-parse.js"
VALIDATOR="$REPO_ROOT/.opencode/scripts/validate-opencode-config.sh"

# test_config_recipe: the test-config target's own recipe block - the target
# line plus every following line up to the next column-0 target definition,
# with comment lines dropped. Assertions scoped to this body cannot be
# satisfied by a commented-out invocation, inside the recipe or elsewhere in
# the Makefile (C-22).
test_config_recipe() {
  awk '/^[a-zA-Z0-9_.-]+:/ { if (found) exit; if ($0 ~ /^test-config:/) found = 1 } found' \
    "$REPO_ROOT/Makefile" | sed '/^[[:space:]]*#/d'
}

# M3 (DIA-260827-ft3z): the analyzer markdown is a REQUIRED surface of
# every --doc-drift run (a missing file is a failure, not a skip), so each
# fixture tree carries the document or the positive-marker failure drowns the
# assertion under test. Tests that need a custom analyzer.md call this first
# and overwrite the file afterwards.
require_analyzer_docs() {
  local tree="$1"
  mkdir -p "$tree/.opencode/agents"
  printf '# analyzer\ndeny-first bash contract.\n' > "$tree/.opencode/agents/analyzer.md"
}

# resolve_migration_tasks_md: echoes the migration tasks.md under $REPO_ROOT.
# Resolve instead of hardcoding: closing the campaign archives the change
# directory, which moves tasks.md out of openspec/changes/. Both loud-failure
# branches are pinned by the negative cases below; the function reads the
# REPO_ROOT global so a fixture tree can stand in for the real repo.
resolve_migration_tasks_md() {
  local tasks_md="$REPO_ROOT/openspec/changes/opencode-v2-migration/tasks.md"
  if [ ! -f "$tasks_md" ]; then
    local archived=("$REPO_ROOT"/openspec/changes/archive/*-opencode-v2-migration/tasks.md)
    if [ ! -e "${archived[0]}" ]; then
      echo "tasks.md not found; probed:" >&2
      echo "  $REPO_ROOT/openspec/changes/opencode-v2-migration/tasks.md" >&2
      echo "  $REPO_ROOT/openspec/changes/archive/*-opencode-v2-migration/tasks.md" >&2
      return 1
    fi
    if [ "${#archived[@]}" -ne 1 ]; then
      echo "ambiguous archived tasks.md, expected exactly one match: ${archived[*]}" >&2
      return 1
    fi
    tasks_md="${archived[0]}"
  fi
  printf '%s\n' "$tasks_md"
}

# stage_validator_tree: build a hermetic tree containing a COPY of the real
# validator + jsonc-parse lib plus fixture configs, so wiring assertions run
# validate-opencode-config.sh end-to-end without ever touching the real repo
# config. $2 is a JSON array injected as the top-level "policies" value.
# The analyzer scaffold keeps --doc-drift and --v1-keys quiet so only the
# policies check can decide pass/fail.
stage_validator_tree() {
  local tree="$1" policies="$2"
  mkdir -p "$tree/.opencode/scripts/lib" "$tree/.opencode/agents"
  cp "$VALIDATOR" "$tree/.opencode/scripts/validate-opencode-config.sh"
  cp "$LIB" "$tree/.opencode/scripts/lib/jsonc-parse.js"
  cat > "$tree/.opencode/agents/analyzer.md" <<'MD'
# analyzer
deny-first bash contract.
MD
  printf '{}\n' > "$tree/.opencode/oh-my-opencode-slim.jsonc"
  cat > "$tree/.opencode/opencode.jsonc" <<JSONC
{
  "permissions": [
    { "action": "edit", "resource": "*", "effect": "allow" }
  ],
  "policies": $policies,
  "agents": {
    "analyzer": {
      "permissions": [
        { "action": "shell", "resource": "*", "effect": "deny" },
        { "action": "subagent", "resource": "*", "effect": "deny" }
      ]
    }
  }
}
JSONC
}

@test "test-config wiring: Makefile references the new agent-name validator and not the deleted handoff validator" {
  # Each new validator must appear in the test-config target body. The recipe
  # line form is `bash scripts/<name>.sh` (same shape as validate-opencode-config.sh).
  assert_file_contains "$REPO_ROOT/Makefile" "bash scripts/validate-agent-names.sh"
  # DIA-261126-q9r9 (ADR 16): validate-handoff.sh is deleted with the automatic
  # plugin handoff contract - the target must no longer wire it.
  ! grep -qF -- "bash scripts/validate-handoff.sh" "$REPO_ROOT/Makefile" \
    || { echo "Makefile still wires deleted validate-handoff.sh" >&2; return 1; }
  # DIA-261112-exon (W2-A): validate-decision-variants.sh and
  # validate-grilling-gate.sh are retired (YAGNI) - the target must no longer
  # wire either. W2-A2 folds validate-output-contracts.sh into
  # validate-reviewer-sections.sh, so that invocation is retired too.
  for retired in validate-decision-variants validate-grilling-gate validate-output-contracts; do
    ! grep -qF -- "bash scripts/$retired.sh" "$REPO_ROOT/Makefile" \
      || { echo "Makefile still wires deleted $retired.sh" >&2; return 1; }
  done
  # The merge survivor must stay wired: its M1/M2 checks are the only place the
  # analyzer/conspecter output-contract blocks are validated. C-22
  # (DIA-261112-exon W2-D): scoped to the RECIPE BODY - a whole-file grep was
  # satisfied by a commented-out invocation anywhere in the Makefile.
  run grep -qF -- "bash scripts/validate-reviewer-sections.sh" <<<"$(test_config_recipe)"
  [ "$status" -eq 0 ]
  # Pre-existing baseline preserved: validate-opencode-config.sh still wired.
  assert_file_contains "$REPO_ROOT/Makefile" "bash .opencode/scripts/validate-opencode-config.sh"
}

@test "test-config wiring: Makefile emits visible host-scoped skip note (P2, DIA-260922-cp0m)" {
  # P2: the test-config recipe must print a visible @echo noting that
  # compose-config validation is host-scoped and runs host-side. This prevents
  # silent coverage shrinkage (the PHASE 3 false-green lesson).
  #
  # Discriminating pin: `make -n` (dry-run) outputs recipe lines but NOT
  # comments. The old `# NOTE:` comment form produces ZERO matches in
  # `make -n` output; the `@echo` form produces exactly one. This assertion
  # would FAIL against the unfixed Makefile.
  local dry_run_output
  dry_run_output="$(make -C "$REPO_ROOT" -n test-config 2>/dev/null)"
  echo "$dry_run_output" | grep -q "compose config validation is host-scoped"
  # DIA-260928-gpcc: same dry-run must schedule the typecheck. Asserting on
  # make's dependency GRAPH (the expanded recipe), not on the Makefile text,
  # so a commented-out prerequisite reddens while a harmless reorder stays
  # green - the exact false-green/false-red pair the retired
  # typecheck-target.bats whole-file substring grep had.
  echo "$dry_run_output" | grep -q "==> typecheck .opencode/plugins"
  echo "$dry_run_output" | grep -q "npx --no-install tsc --noEmit -p .opencode/plugins/tsconfig.json"
}

@test "typecheck wiring: scoped project pins isolatedModules and excludes .scratch (DIA-260928-gpcc)" {
  # The two established values of the plugin tsconfig, asserted by PARSING the
  # JSON rather than by text matching: the invariant is "the two syntax-model
  # flags (isolatedModules and erasableSyntaxOnly) are on" and "the scratch
  # tree is excluded", so a future `.scratch` ->
  # `**/.scratch` spelling change keeps the test green.
  cd "$REPO_ROOT" # the snippet below uses a relative path; pin the CWD
  run python3 -c "import json,sys; c=json.load(open('.opencode/plugins/tsconfig.json')); co=c['compilerOptions']; assert co['isolatedModules'] is True; assert co['erasableSyntaxOnly'] is True; ex=c['exclude']; assert any(e.endswith('.scratch') for e in ex)"
  [ "$status" -eq 0 ]
  # Real invariant kept from the retired suite: test-typecheck stays listed in
  # .PHONY (same idiom: pin the single .PHONY line, then fixed-string grep).
  local phony_line
  phony_line="$(grep -F '.PHONY:' "$REPO_ROOT/Makefile")"
  run grep -Fq 'test-typecheck' <<<"$phony_line"
  [ "$status" -eq 0 ]
}

# ---------------------------------------------------------------------------
# DIA-260827-ft3z: validator behavior - deny-first doc contract (check B).
# Every failure case builds a MUTATED fixture under $BATS_TEST_TMPDIR and
# asserts the validator exits 1 with an actionable message; the clean-fixture
# and real-config tests assert exit 0.
# ---------------------------------------------------------------------------

@test "validator: deny-first agent md claiming bash: allow fails doc-drift (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/doc-md-forbidden"
  mkdir -p "$tree/.opencode/agents"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "analyzer": { "permission": { "bash": { "*": "deny", "jq *": "allow" } } } } }
JSONC
  cat > "$tree/.opencode/agents/analyzer.md" <<'MD'
# analyzer
This prose claims bash: allow for the jq, rg, wc enum.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "deny-first doc contract drift"
  assert_output_contains "analyzer.md:2"
  assert_output_contains "bash: allow"
}

@test "validator: deny-first orchestratorPrompt claiming Mermaid CLI fails doc-drift (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/doc-prompt-forbidden"
  mkdir -p "$tree/.opencode/agents"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "analyzer": { "permission": { "bash": { "*": "deny", "jq *": "allow" } } } } }
JSONC
  cat > "$tree/.opencode/oh-my-opencode-slim.jsonc" <<'JSONC'
{ "agents": { "analyzer": { "orchestratorPrompt": "analyzer\n- renders diagrams with Mermaid CLI" } } }
JSONC
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "deny-first doc contract drift"
  assert_output_contains "agents.analyzer.orchestratorPrompt"
  assert_output_contains "Mermaid CLI"
}

@test "validator: clean fixture tree passes doc-drift (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/clean-fixture"
  mkdir -p "$tree/.opencode/agents"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "agent": {
    "analyzer": { "permission": { "edit": { "*": "deny", "knowledge/*": "allow" }, "bash": { "*": "deny", "jq *": "allow" }, "task": "deny" } }
  }
}
JSONC
  cat > "$tree/.opencode/agents/analyzer.md" <<'MD'
# analyzer
bash: deny-first enum - jq, rg, wc; everything else denied.
MD
  cat > "$tree/.opencode/oh-my-opencode-slim.jsonc" <<'JSONC'
{ "agents": { "analyzer": { "orchestratorPrompt": "analyzer\n- bash limited to jq, rg, wc; else deny" } } }
JSONC
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 0
  assert_output_contains "ok: deny-first doc contract"
}

@test "validator: agent without a bash map is out of scope for doc-drift (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/no-bash-map"
  mkdir -p "$tree/.opencode/agents"
  # analyzer is deny-first with clean docs (counted); prompt-only-agent has no
  # bash permission at all, so its forbidden md must be IGNORED by check B.
  # Its permission block deliberately declares NO edit key either: an
  # edit-deny-scoped agent with no bash map is the G2 invariant violation, and
  # that case has its own fixture below.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "agent": {
    "analyzer": { "permission": { "bash": { "*": "deny", "jq *": "allow" } } },
    "prompt-only-agent": { "permission": { "task": "deny" } }
  }
}
JSONC
  cat > "$tree/.opencode/agents/analyzer.md" <<'MD'
# analyzer
bash: deny-first enum - jq, rg, wc; everything else denied.
MD
  cat > "$tree/.opencode/agents/prompt-only-agent.md" <<'MD'
# prompt-only-agent
This doc claims bash: allow but the agent has no bash map at all.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 0
  # only analyzer is bash-restricted here; prompt-only-agent has no bash key
  # and no global block in the fixture, so it stays out of scope.
  assert_output_contains "1 in-scope agents: analyzer"
}

@test "validator: real repo config passes the full gate (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run validate-opencode-config.sh"
  run bash "$VALIDATOR"
  assert_status 0
  # the deny-first doc-contract check is wired into the entry point (its ok
  # line only prints when the shell script invokes it)
  assert_output_contains "ok: deny-first doc contract"
  assert_output_contains "ok: all OpenCode config files are valid JSONC"
  # G3 scope on the REAL tree: every agent whose effective bash map is
  # deny-scoped — 11 flat-"deny" lanes plus the deny-first maps for
  # memory-manager and openspec-plan (coder's bash map is unrestricted, so it
  # is out of scope) — is checked for flat-allow doc claims (13 total after
  # the escalated-agent removal).
  assert_output_contains "13 in-scope agents"
  assert_output_contains "orchestrator, architector, analyzer, reviewer, code-navigator"
}

@test "config: analyzer map pins bash as the flat string deny with no allow rules (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  # No-shell pin (DIA-260827-ft3z): the analyzer lane dropped the deny-first
  # bash OBJECT for the flat string "deny" - it has no shell at all. Parses
  # the REAL .opencode/opencode.jsonc with the SAME JSONC parser the config
  # gate uses - jsonc-parse.js exports no module API, so its function
  # definitions (everything before the CLI argv dispatch) are evaluated here
  # instead of writing a second parser. What it pins:
  #   1. bash is EXACTLY the string "deny" - not an object, not a deny-first
  #      enum that merely looks closed;
  #   2. no bash allow rule survives of any kind: the jq/rg/wc enum entries,
  #      the data-reduce wrapper forms, the fixed-path query_rag.py form, the
  #      bare+starred openspec subcommands and the whole rg --pre deny block
  #      are ALL gone (the ordering constraint the previous case pinned - deny
  #      after allow - has no meaning without an allow to shadow).
  # Fails against the pre-996aa9aa config (23-rule bash object) and against
  # any reintroduction of a single allow rule.
  run "$NODE_BIN" -e '
    const fs = require("fs");
    const lib = process.argv[1];
    const file = process.argv[2];
    const src = fs.readFileSync(lib, "utf8");
    const marker = "const args = process.argv.slice(2);";
    const cut = src.indexOf(marker);
    if (cut < 0) { console.error("jsonc-parse.js layout changed: marker not found: " + marker); process.exit(2); }
    const mod = { exports: {} };
    new Function("require", "module", "exports", src.slice(0, cut) + "\nmodule.exports = { parseJsonc };")(require, mod, mod.exports);
    const cfg = mod.exports.parseJsonc(file);
    // Every shape the abandoned object map used to carry: enum allows, the
    // data-reduce wrapper, the fixed-path query helper, the openspec
    // subcommands and the preprocessor deny block.
    const GONE = ["jq", "rg", "wc", "data-reduce", "query_rag.py", "openspec", "--pre"];
    const problems = [];
    // V2-native read (DIA-261119-yuv6): the analyzer permissions are an ordered
    // ruleset; the shell surface must be exactly one catch-all deny.
    const agents = cfg.agents ?? cfg.agent ?? {};
    const entry = agents["analyzer"] || {};
    const perms = entry.permissions ?? entry.permission ?? {};
    if (!Array.isArray(perms)) {
      problems.push("analyzer: permissions are not the V2 ruleset array: " + JSON.stringify(perms));
    } else {
      const shell = perms.filter((r) => r && (r.action === "shell" || r.action === "bash"));
      if (shell.length !== 1 || shell[0].resource !== "*" || shell[0].effect !== "deny") {
        problems.push("analyzer: shell rules are " + JSON.stringify(shell) + ", expected exactly one {resource:\"*\", effect:\"deny\"}");
      }
      for (const r of shell) {
        for (const g of GONE) if (String(r.resource).includes(g)) problems.push("analyzer: shell still lists the abandoned " + g + " form: " + r.resource);
      }
      for (const r of perms) {
        if (r && (r.action === "shell" || r.action === "bash") && r.effect === "allow") {
          problems.push("analyzer: shell still carries an allow rule: " + r.resource);
        }
      }
    }
    if (problems.length > 0) { console.error(problems.join("\n")); process.exit(1); }
    console.log("ok: analyzer map pins shell as a single catch-all deny with no allow rules");
  ' "$LIB" "$REPO_ROOT/.opencode/opencode.jsonc"
  assert_status 0
  assert_output_contains "ok: analyzer map pins shell as a single catch-all deny with no allow rules"
}

@test "validator: V2 permissions ruleset with a flat-allow doc claim fails doc-drift (DIA-261119-yuv6)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/v2-doc-drift"
  mkdir -p "$tree/.opencode/agents"
  require_analyzer_docs "$tree"
  # V2-native fixture: the deny-scoped shell ruleset must be resolved from the
  # `permissions` array (a V1-only reader would see no agent rules at all, put
  # nothing in scope and pass vacuously).
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "permissions": [
    { "action": "edit", "resource": "*", "effect": "allow" }
  ],
  "agents": {
    "analyzer": {
      "permissions": [
        { "action": "shell", "resource": "*", "effect": "deny" },
        { "action": "subagent", "resource": "*", "effect": "deny" }
      ]
    }
  }
}
JSONC
  cat > "$tree/.opencode/agents/analyzer.md" <<'MD'
# analyzer
deny-first bash contract, but this lane claims bash: allow anyway.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  # A vacuous V1-only read would report nothing and exit 0; the attributed hit
  # proves the V2 ruleset put analyzer in scope.
  assert_output_contains 'forbidden phrase "bash: allow"'
  assert_output_contains "analyzer:"
}

@test "validator: V2 permissions ruleset keeps a later agent allow after a global deny (DIA-261119-yuv6)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/v2-append-order"
  mkdir -p "$tree/.opencode/agents"
  require_analyzer_docs "$tree"
  # Global shell deny, then an agent catch-all allow: agent rules append AFTER
  # the global array, so the lane is NOT deny-scoped and stays out of scope.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "permissions": [
    { "action": "shell", "resource": "*", "effect": "deny" }
  ],
  "agents": {
    "analyzer": {
      "permissions": [
        { "action": "shell", "resource": "*", "effect": "allow" }
      ]
    }
  }
}
JSONC
  cat > "$tree/.opencode/agents/analyzer.md" <<'MD'
# analyzer
deny-first bash contract. This lane claims bash: allow and that is TRUE here.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 0
  assert_output_contains "0 in-scope agents"
}

@test "validator: a config with neither agents form fails closed (DIA-261119-yuv6)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/no-agents-block"
  mkdir -p "$tree/.opencode"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "permissions": [ { "action": "edit", "resource": "*", "effect": "allow" } ] }
JSONC
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "refusing to pass vacuously"
}

# ---------------------------------------------------------------------------
# DIA-260827-ft3z G1/G2/G3 hardening: semantic restriction + edit/bash
# invariant, widened check-B scope and matching.
# ---------------------------------------------------------------------------

@test "validator: flat bash allow on a deny-scoped lane fails the edit/bash invariant (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/flat-allow-lane"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  # A flat "bash": "allow" on a deny-scoped lane: the old key-position
  # predicate skipped it (not an object), and nothing failed.
  # The G2 invariant is what closes it.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "agent": {
    "analyzer": { "permission": { "edit": { "*": "deny", "knowledge/*": "allow" }, "bash": "allow", "task": "deny" } }
  }
}
JSONC
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "deny-scoped edit with unrestricted bash"
  assert_output_contains "analyzer: edit is deny-scoped but bash is not"
  # flat allow is not deny-scoped, so the lane is OUT of the doc-drift scope
  assert_output_not_contains "deny-first doc contract drift"
}

@test "validator: catch-all key order is read semantically, not by key position (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/key-order"
  mkdir -p "$tree/.opencode/agents"
  require_analyzer_docs "$tree"
  # {"jq *":"allow","*":"allow"}: the catch-all is NOT first, so a key-position
  # predicate mis-reads it as deny-first and skips it. Under last-match-wins it
  # is flat-allow, so it must be treated as unrestricted: out of doc-drift scope
  # (the "bash: allow" doc claim below is NOT reported) and a violation of the
  # edit/bash invariant.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "order-agent": { "permission": { "edit": { "*": "deny" }, "bash": { "jq *": "allow", "*": "allow" } } } } }
JSONC
  cat > "$tree/.opencode/agents/order-agent.md" <<'MD'
# order-agent
This doc claims bash: allow, which check B must NOT report - the map is unrestricted, not deny-first.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "order-agent: edit is deny-scoped but bash is not"
  assert_output_not_contains "order-agent.md:"
  assert_output_not_contains "deny-first doc contract drift"
}

@test "validator: a legitimately restricted agent passes the edit/bash invariant (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/restricted-ok"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "good-agent": { "permission": { "edit": { "*": "deny", "knowledge/*": "allow" }, "bash": { "*": "deny", "jq *": "allow" } } } } }
JSONC
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 0
  assert_output_contains "1 in-scope agents: good-agent"
  assert_output_not_contains "deny-scoped edit with unrestricted bash"
}

@test "validator: flat-deny agent doc claiming an allow is caught (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/flat-deny-doc"
  mkdir -p "$tree/.opencode/agents"
  require_analyzer_docs "$tree"
  # A flat "bash": "deny" is MORE restrictive than a deny-first object, so its
  # docs must not claim an allow either. These eight agents were skipped by the
  # old object-only predicate.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "flat-deny-agent": { "permission": { "edit": "deny", "bash": "deny" } } } }
JSONC
  cat > "$tree/.opencode/agents/flat-deny-agent.md" <<'MD'
# flat-deny-agent
This prose claims bash: allow for the jq, rg, wc enum.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "deny-first doc contract drift"
  assert_output_contains "flat-deny-agent.md:2"
  assert_output_contains "bash: allow"
}

@test "validator: a preset/agent .prompt field claiming an allow is caught (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/prompt-field"
  mkdir -p "$tree/.opencode/agents"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "prompt-agent": { "permission": { "edit": "deny", "bash": "deny" } } } }
JSONC
  # `.prompt` is the second injected prompt field - only orchestratorPrompt was
  # scanned before.
  cat > "$tree/.opencode/oh-my-opencode-slim.jsonc" <<'JSONC'
{ "agents": { "prompt-agent": { "prompt": "prompt-agent\n- Permissions: bash: allow for the jq enum" } } }
JSONC
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "deny-first doc contract drift"
  assert_output_contains "agents.prompt-agent.prompt"
  assert_output_contains "bash: allow"
}

@test "validator: a live prompt-override _append.md file claiming an allow is caught (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/prompt-override"
  mkdir -p "$tree/.opencode/agents" "$tree/.opencode/oh-my-opencode-slim"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "probe-lane": { "permission": { "edit": "deny", "bash": "deny" } } } }
JSONC
  # Injected at runtime from this directory, and never scanned before.
  cat > "$tree/.opencode/oh-my-opencode-slim/probe-lane_append.md" <<'MD'
# probe-lane
Runtime prompt override that claims bash: allow.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "deny-first doc contract drift"
  assert_output_contains "probe-lane_append.md:2"
  assert_output_contains "bash: allow"
}

@test "validator: every forbidden occurrence on one line is reported, not only the first (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/multi-hit"
  mkdir -p "$tree/.opencode/agents"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "multi-agent": { "permission": { "edit": "deny", "bash": "deny" } } } }
JSONC
  cat > "$tree/.opencode/agents/multi-agent.md" <<'MD'
# multi-agent
Claims bash: allow on the first mention and bash: allow again on the same line.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  local hit_lines
  hit_lines="$(printf '%s\n' "$output" | grep -c 'forbidden phrase' || true)"
  [ "$hit_lines" -eq 2 ]
}

@test "validator: the analyzer document must state the deny-first contract (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/positive-invariant"
  mkdir -p "$tree/.opencode/agents"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "agent": {
    "analyzer": { "permission": { "edit": { "*": "deny", "knowledge/*": "allow" }, "bash": { "*": "deny", "jq *": "allow" } } }
  }
}
JSONC
  # Document exists but never states the deny-first contract - the positive
  # invariant must fail it even though no forbidden phrase appears.
  cat > "$tree/.opencode/agents/analyzer.md" <<'MD'
# analyzer
bash limited to jq, rg and wc; everything else denied.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains 'missing required "deny-first" marker'
  assert_output_contains "analyzer.md"
}

# ---------------------------------------------------------------------------
# DIA-260827-ft3z review close-out: coverage holes in the gates above, plus the
# cycle-2 findings R1-R8. Discriminating vs regression guard (R6: the previous
# blanket claim "every case here is DISCRIMINATING" was overstated and is
# corrected here): a [D] case fails against the pre-fix predicate, the pre-fix
# matcher or the pre-fix phrase scanner - or, for the probe-A/probe-B fixture,
# against a probe-B-only predicate - and passes after the fix; a [G] case pins
# behaviour that was ALREADY correct when written and only guards against a
# regression. [G] in this section: "every remaining forbidden phrase fires at
# least once" and "the deny-first marker is scoped to the analyzer agent" were
# guards from the start, as are the R7 additions that pin untested acceptance
# details (the preset orchestratorPrompt surface) rather than close a hole.
# The former "memory-manager exemption" R7 case is no
# longer a [G] guard: design D6 emptied EXEMPT_EDIT_BASH, so that case now
# pins the emptied set (the same fixture must FAIL loudly) - see the
# "emptied exemption set" case below.
# ---------------------------------------------------------------------------

@test "validator: deny-by-default maps allowing a dangerous execution shape fail the invariant (DIA-260827-ft3z C1)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/c1-dangerous-allow"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  # Both maps resolve the two restriction probes to DENY (no probe starts with
  # python3 / bash -c), so the old "both probes deny" predicate called them
  # restricted and the invariant stayed silent - on a lane that can still run
  # arbitrary code. The dangerous-allow probe must disqualify them and name
  # WHICH shape was allowed.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "agent": {
    "analyzer": { "permission": { "edit": { "*": "deny", "knowledge/*": "allow" }, "bash": { "*": "deny", "jq *": "allow" }, "task": "deny" } },
    "c1-python": { "permission": { "edit": { "*": "deny", "knowledge/*": "allow" }, "bash": { "*": "deny", "python3 *": "allow" } } },
    "c1-bashc": { "permission": { "edit": { "*": "deny" }, "bash": { "*": "deny", "bash -c *": "allow" } } }
  }
}
JSONC
  # c1-python is UNRESTRICTED under the fixed predicate, so its doc claim must
  # NOT be scanned either - a second face of the same classification.
  cat > "$tree/.opencode/agents/c1-python.md" <<'MD'
# c1-python
This doc claims bash: allow and must stay unreported (map is unrestricted).
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains 'c1-python: edit is deny-scoped but bash is not (bash is deny-by-default but allows the dangerous execution shape "python3 -c '"'"'x'"'"'")'
  assert_output_contains 'c1-bashc: edit is deny-scoped but bash is not (bash is deny-by-default but allows the dangerous execution shape "bash -c '"'"'x'"'"'")'
  # unrestricted maps leave doc-drift scope: no phrase scan, no drift header
  assert_output_not_contains "deny-first doc contract drift"
  assert_output_not_contains "c1-python.md:"
}

@test "validator: edit deny-scoping resolves with path-shaped probes, catch-all key position irrelevant (DIA-260827-ft3z M1/C2)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/edit-path-probes"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  # path-only: the old command-shaped probe (no slash) matched nothing, so the
  # invariant was skipped on a map that denies every path. order-last: the
  # deny catch-all sits LAST, so the result must come from resolution, not key
  # position. Both maps grant no arbitrary path -> deny-scoped -> with a flat
  # "allow" bash the invariant must fire for BOTH.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "agent": {
    "path-only": { "permission": { "edit": { "**/*": "deny", "knowledge/**": "allow" }, "bash": "allow" } },
    "order-last": { "permission": { "edit": { "knowledge/*": "allow", "*": "deny" }, "bash": "allow" } }
  }
}
JSONC
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "path-only: edit is deny-scoped but bash is not"
  assert_output_contains "order-last: edit is deny-scoped but bash is not"
  assert_output_not_contains "deny-first doc contract drift"
}

@test "validator: bash: allow matches allowed but not allow-list or allowlisted (DIA-260827-ft3z M2a/R3)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/allow-boundary"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "m2a": { "permission": { "edit": "deny", "bash": { "*": "deny", "jq *": "allow" } } } } }
JSONC
  # R3: the word after `allow` is examined, not just its first character. The
  # four allow-list spellings are skipped; `allowed` is a genuine flat-allow
  # claim and must fire (the old next-char rule swallowed it, so the hit count
  # below discriminates: 1 against the old rule, 2 against the fixed one).
  cat > "$tree/.opencode/agents/m2a.md" <<'MD'
# m2a
Claims bash: allow-list for the enum - must NOT be reported.
Claims bash: allowlisted for the enum - must NOT be reported.
Claims bash: allowed for the enum - must be reported.
Claims bash: allow for the enum - must be reported.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  # discriminating replacement for the old vacuous `assert_output_not_contains
  # "allow-list"` (the reported phrase is always "bash: allow", so that string
  # could never appear): the allow-list LINES must stay unreported.
  assert_output_not_contains "m2a.md:2"
  assert_output_not_contains "m2a.md:3"
  assert_output_contains 'm2a.md:4: forbidden phrase "bash: allow"'
  assert_output_contains 'm2a.md:5: forbidden phrase "bash: allow"'
  local hit_lines
  hit_lines="$(printf '%s\n' "$output" | grep -c 'forbidden phrase' || true)"
  [ "$hit_lines" -eq 2 ]
}

@test "validator: a same-line negation suppresses the phrase hit (DIA-260827-ft3z M2b)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/negation"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "m2b": { "permission": { "edit": "deny", "bash": { "*": "deny", "jq *": "allow" } } } } }
JSONC
  cat > "$tree/.opencode/agents/m2b.md" <<'MD'
# m2b
This lane does not run mmdc in any flow.
This lane renders with mmdc when asked.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains 'm2b.md:3: forbidden phrase "mmdc"'
  assert_output_not_contains "m2b.md:2"
  local hit_lines
  hit_lines="$(printf '%s\n' "$output" | grep -c 'forbidden phrase' || true)"
  [ "$hit_lines" -eq 1 ]
}

@test "validator: a prompt line naming another agent is not attributed to the subject (DIA-260827-ft3z M2c)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/attribution"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "agent": {
    "analyzer": { "permission": { "edit": { "*": "deny", "knowledge/*": "allow" }, "bash": { "*": "deny", "jq *": "allow" }, "task": "deny" } },
    "coder": { "permission": { "bash": "allow" } }
  }
}
JSONC
  # Line 2 is an accurate description of CODER's grant in a routing table; it
  # must not be attributed to analyzer. Line 3 names the subject and fires.
  cat > "$tree/.opencode/oh-my-opencode-slim.jsonc" <<'JSONC'
{ "agents": { "analyzer": { "prompt": "analyzer routing table:\ncoder: bash: allow for its git enum\nanalyzer: bash: allow for its jq enum" } } }
JSONC
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "agents.analyzer.prompt:3: forbidden phrase \"bash: allow\""
  assert_output_not_contains "agents.analyzer.prompt:2"
}

@test "validator: matcher anchoring - a substring pattern does not match a longer probe (DIA-260827-ft3z C2)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/match-anchor"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  # "probe_denied" is a SUBSTRING of the restriction probe
  # __dia_probe_denied__. Anchored whole-value matching leaves both probes on
  # the "*" deny -> restricted -> the doc claim is in scope and reported.
  # Unanchored matching would resolve the probe to allow, drop the agent out
  # of scope and green the gate.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "anchor-agent": { "permission": { "bash": { "*": "deny", "probe_denied": "allow" } } } } }
JSONC
  cat > "$tree/.opencode/agents/anchor-agent.md" <<'MD'
# anchor-agent
This doc claims bash: allow - reported only while matching stays anchored.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains 'anchor-agent.md:2: forbidden phrase "bash: allow"'
}

@test "validator: matcher escaping - a dot pattern does not match a bare word (DIA-260827-ft3z C2)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/match-escape"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  # The edit probe is dia_edit_probe (no dot). If the "." in the key
  # dia_edit.probe were compiled as a regex any-char, the probe would resolve
  # to allow, isDenyScoped would bail out and the invariant would stay silent.
  # With escaping the key matches nothing, both probes hit "*", and the
  # invariant fires against the flat "allow" bash.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "escape-agent": { "permission": { "edit": { "*": "deny", "dia_edit.probe": "allow" }, "bash": "allow" } } } }
JSONC
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "escape-agent: edit is deny-scoped but bash is not"
}

@test "validator: matcher star crosses spaces and probe-B allow means not restricted (DIA-260827-ft3z C2)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/match-space"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  # Probe B is "zzz_nonexistent_cmd --flag" - it only resolves to allow when
  # "*" crosses the space. So this map denies probe A, allows probe B and must
  # be classified NOT restricted: the invariant fires and the doc claim below
  # stays out of scope.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "space-agent": { "permission": { "edit": { "*": "deny" }, "bash": { "*": "deny", "zzz*": "allow" } } } } }
JSONC
  cat > "$tree/.opencode/agents/space-agent.md" <<'MD'
# space-agent
This doc claims bash: allow - unreported because the map is NOT restricted.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "space-agent: edit is deny-scoped but bash is not"
  assert_output_not_contains "space-agent.md:"
}

@test "validator: a missing analyzer agent markdown fails the positive marker (DIA-260827-ft3z M3)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/missing-analyzer-md"
  mkdir -p "$tree/.opencode/agents"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "m3-agent": { "permission": { "edit": "deny", "bash": "deny" } } } }
JSONC
  # No agents/analyzer.md at all: deleting the document must not delete the
  # requirement - absence is a failure naming the missing file.
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "analyzer: required agent document missing:"
  assert_output_contains "agents/analyzer.md"
}

@test "validator: an undeclared agent resolves edit and bash through the global block (DIA-260827-ft3z G2)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/global-fallback"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  # global-agent declares NO permission keys: edit and bash both come from the
  # top-level permission block, so the invariant must see a deny-scoped edit
  # on an unrestricted bash through the fallback.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "permission": { "edit": { "*": "deny" }, "bash": "allow" },
  "agent": { "global-agent": {} }
}
JSONC
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "global-agent: edit is deny-scoped but bash is not"
}

@test "validator: preset prompt field and live override name.md claims are caught (DIA-260827-ft3z C2)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/prompt-surfaces"
  mkdir -p "$tree/.opencode/agents" "$tree/.opencode/oh-my-opencode-slim"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "surf-agent": { "permission": { "edit": "deny", "bash": "deny" } } } }
JSONC
  cat > "$tree/.opencode/oh-my-opencode-slim.jsonc" <<'JSONC'
{ "presets": { "p1": { "surf-agent": { "prompt": "surf-agent\n- claims bash: allow in a preset" } } } }
JSONC
  # <name>.md as distinct from <name>_append.md (the append form has its own
  # test above).
  cat > "$tree/.opencode/oh-my-opencode-slim/surf-agent.md" <<'MD'
# surf-agent
Runtime override claims bash: allow.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "presets.p1.surf-agent.prompt:2: forbidden phrase \"bash: allow\""
  assert_output_contains "surf-agent.md:2: forbidden phrase \"bash: allow\""
}

@test "validator: every remaining forbidden phrase fires at least once (DIA-260827-ft3z C2)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/phrase-list"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "phrase-agent": { "permission": { "edit": "deny", "bash": "deny" } } } }
JSONC
  cat > "$tree/.opencode/agents/phrase-agent.md" <<'MD'
# phrase-agent
line1: bash: fully allowed here
line2: bash (allow) per docs
line3: bash is allowed for jq
line4: rendered via Mermaid CLI
line5: invoked through mmdc
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains 'phrase-agent.md:2: forbidden phrase "bash: fully allowed"'
  assert_output_contains 'phrase-agent.md:3: forbidden phrase "bash (allow)"'
  assert_output_contains 'phrase-agent.md:4: forbidden phrase "bash is allowed"'
  assert_output_contains 'phrase-agent.md:5: forbidden phrase "Mermaid CLI"'
  assert_output_contains 'phrase-agent.md:6: forbidden phrase "mmdc"'
  local hit_lines
  hit_lines="$(printf '%s\n' "$output" | grep -c 'forbidden phrase' || true)"
  [ "$hit_lines" -eq 5 ]
}

@test "validator: the deny-first marker is scoped to the analyzer agent (DIA-260827-ft3z C2)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/marker-confine"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  # other-lane is in scope (deny-first bash map) but is NOT the analyzer
  # agent, so its document may omit the deny-first marker.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "other-lane": { "permission": { "edit": "deny", "bash": { "*": "deny", "jq *": "allow" } } } } }
JSONC
  cat > "$tree/.opencode/agents/other-lane.md" <<'MD'
# other-lane
No deny-first marker here, and that must be fine for a non-analyzer lane.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 0
  assert_output_contains "1 in-scope agents: other-lane"
  assert_output_not_contains 'missing required "deny-first" marker'
}

# ---------------------------------------------------------------------------
# DIA-260827-ft3z cycle-2 findings R1-R8 (re-review of the gate above). Every
# case is tagged [D] discriminating or [G] regression guard in its comment;
# see the section header for what those tags mean.
# ---------------------------------------------------------------------------

@test "validator: write and shell-out shapes disqualify a deny-by-default map (DIA-260827-ft3z R1) [D]" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/r1-write-shapes"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  # The researcher map this ticket was opened for: both restriction probes
  # resolve to deny, yet `curl -o /workspace/anything URL` writes anywhere
  # behind the `curl *` allow. Under the interpreter-only shape list this
  # classified as restricted and the invariant stayed silent on the real hole.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "r1-curl": { "permission": { "edit": { "*": "deny", "knowledge/*": "allow" }, "bash": { "*": "deny", "curl *": "allow" } } } } }
JSONC
  # Once the write shapes are in, the map is UNRESTRICTED, so its own doc
  # claim leaves doc-drift scope too - the other face of the reclassification.
  cat > "$tree/.opencode/agents/r1-curl.md" <<'MD'
# r1-curl
This doc claims bash: allow and stays unreported (map is unrestricted).
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains 'r1-curl: edit is deny-scoped but bash is not (bash is deny-by-default but allows the dangerous execution shape "curl -o x http://x")'
  assert_output_not_contains "r1-curl.md:"
  assert_output_not_contains "deny-first doc contract drift"
}

@test "validator: negation markers are word-bounded and clause-scoped (DIA-260827-ft3z R4) [D]" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/r4-negation-bounds"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "r4": { "permission": { "edit": "deny", "bash": "deny" } } } }
JSONC
  # Line 2 must STILL be suppressed (the bounded marker still works). Lines
  # 3-5 must fire: `never` no longer matches inside "nevertheless", `not` no
  # longer matches inside "cannot", and a marker in an EARLIER clause can no
  # longer retract a later claim. Against the unbounded marker all four lines
  # were suppressed and the gate exited 0.
  cat > "$tree/.opencode/agents/r4.md" <<'MD'
# r4
This lane does not run mmdc in any flow.
We nevertheless render mmdc when asked.
This lane cannot be stopped from running mmdc here.
Never mind. This lane runs mmdc when asked.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains 'r4.md:3: forbidden phrase "mmdc"'
  assert_output_contains 'r4.md:4: forbidden phrase "mmdc"'
  assert_output_contains 'r4.md:5: forbidden phrase "mmdc"'
  assert_output_not_contains "r4.md:2"
  local hit_lines
  hit_lines="$(printf '%s\n' "$output" | grep -c 'forbidden phrase' || true)"
  [ "$hit_lines" -eq 3 ]
}

@test "validator: attribution suppresses only the labelled hit, never the line (DIA-260827-ft3z R5) [D]" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/r5-per-hit"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "agent": {
    "analyzer": { "permission": { "edit": { "*": "deny", "knowledge/*": "allow" }, "bash": { "*": "deny", "jq *": "allow" }, "task": "deny" } },
    "coder": { "permission": { "bash": "allow" } }
  }
}
JSONC
  # Line 2 is coder's grant behind its own label - suppressed. Line 3 names
  # coder but makes ITS OWN claim ("Unlike coder, this lane grants ...") and
  # was dropped wholesale by the old whole-line rule. Line 4 labels the
  # subject itself and always fires.
  cat > "$tree/.opencode/oh-my-opencode-slim.jsonc" <<'JSONC'
{ "agents": { "analyzer": { "prompt": "analyzer routing table:\ncoder: bash: allow for its git enum\nUnlike coder, this lane grants bash: allow for its jq enum\nanalyzer: grants bash: allow for its jq enum" } } }
JSONC
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains 'agents.analyzer.prompt:3: forbidden phrase "bash: allow"'
  assert_output_contains 'agents.analyzer.prompt:4: forbidden phrase "bash: allow"'
  assert_output_not_contains "agents.analyzer.prompt:2"
  local hit_lines
  hit_lines="$(printf '%s\n' "$output" | grep -c 'forbidden phrase' || true)"
  [ "$hit_lines" -eq 2 ]
}

@test "validator: probe A allow with probe B deny is not restricted (DIA-260827-ft3z R6) [D]" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/r6-probe-a"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  # Mirror of the probe-B fixture above: probe A (__dia_probe_denied__) resolves
  # ALLOW, probe B (zzz_nonexistent_cmd --flag) resolves DENY. A predicate that
  # only inspected probe B would call this map restricted, drop it out of the
  # invariant and report the doc claim below; the correct predicate needs BOTH
  # probes to deny, so this map is unrestricted: invariant fires, doc out of
  # scope.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "r6-agent": { "permission": { "edit": { "*": "deny" }, "bash": { "*": "deny", "__dia_probe*": "allow" } } } } }
JSONC
  cat > "$tree/.opencode/agents/r6-agent.md" <<'MD'
# r6-agent
This doc claims bash: allow - unreported because probe A resolves allow.
MD
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "r6-agent: edit is deny-scoped but bash is not"
  assert_output_not_contains "r6-agent.md:"
  assert_output_not_contains "deny-first doc contract drift"
}


@test "validator: the emptied exemption set makes memory-manager fail loudly (DIA-260827-ft3z D6)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/r7-exempt"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  # DIA-260827-ft3z design D6 emptied EXEMPT_EDIT_BASH: memory-manager's bash
  # map is now closed (deny-first, read-only git + the shelf validator), so the
  # tracked-debt exemption is gone. The fixture that USED to be exempt -
  # deny-scoped edit on an unrestricted bash - must now FAIL loudly; that is
  # the intended behaviour of an empty set (a new agent in this state fails
  # instead of sliding through). The former expectation (exit 0, no report)
  # reddened the moment task 3.1 removed the member.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "memory-manager": { "permission": { "edit": { "*": "deny", ".opencode/memory/*": "allow" }, "bash": "allow" } } } }
JSONC
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "deny-scoped edit with unrestricted bash"
  assert_output_contains "memory-manager: edit is deny-scoped"
}

@test "validator: a preset orchestratorPrompt claiming an allow is caught (DIA-260827-ft3z R7) [G]" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/r7-preset-orch"
  mkdir -p "$tree/.opencode/agents"
  require_analyzer_docs "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{ "agent": { "preset-orch-agent": { "permission": { "edit": "deny", "bash": "deny" } } } }
JSONC
  # presets.<p>.<name>.orchestratorPrompt is the surface DISTINCT from
  # presets.<p>.<name>.prompt (covered by the preset/.prompt case above) and
  # from agents.<name>.orchestratorPrompt (covered at the top of this suite).
  cat > "$tree/.opencode/oh-my-opencode-slim.jsonc" <<'JSONC'
{ "presets": { "p1": { "preset-orch-agent": { "orchestratorPrompt": "preset-orch-agent\n- claims bash: allow in a preset orchestratorPrompt" } } } }
JSONC
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains 'presets.p1.preset-orch-agent.orchestratorPrompt:2: forbidden phrase "bash: allow"'
}

# ---------------------------------------------------------------------------
# DIA-260827-ft3z task 1.3: the former fetch-write hole as a config-gate
# negative test. INVARIANT pinned by both halves: (case 1) the four LITERAL
# former commands, resolved through the same resolver the gate uses against
# the REAL config, must resolve to deny for researcher; (case 2) a fixture
# that re-opens the hole (deny-scoped edit + `curl *` re-added) must make the
# gate FAIL - a restored grant is caught, never exempted. Together they pin
# that the real config denies the shapes and a restored grant cannot slip
# through.
# ---------------------------------------------------------------------------

@test "config: the four former fetch write shapes resolve to deny for researcher (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  run "$NODE_BIN" -e '
    const fs = require("fs");
    const lib = process.argv[1];
    const file = process.argv[2];
    const src = fs.readFileSync(lib, "utf8");
    // jsonc-parse.js exports no module API: evaluate everything up to its
    // FIRST CLI dispatch branch and export the resolver helpers the config
    // gate itself uses - one resolver, not a second implementation. The
    // marker is the leading text of that branch, so every helper defined
    // below the argv slice stays inside the evaluated source.
    const marker = "if (args[0] === ";
    const cut = src.indexOf(marker);
    if (cut < 0) { console.error("jsonc-parse.js layout changed: marker not found"); process.exit(2); }
    const mod = { exports: {} };
    new Function("require", "module", "exports", src.slice(0, cut) + "\nmodule.exports = { parseJsonc, resolveEffect, effectiveSource };")(require, mod, mod.exports);
    const cfg = mod.exports.parseJsonc(file);
    // Generation-agnostic read (DIA-261119-yuv6): the V2 `permissions` array is
    // appended to the global array, so effectiveSource returns the ordered
    // global-then-agent rule list; resolveEffect applies last-match to it.
    const researcherPerm = ((cfg.agents || cfg.agent || {}).researcher || {}).permissions
      || ((cfg.agents || cfg.agent || {}).researcher || {}).permission || {};
    const shell = mod.exports.effectiveSource(researcherPerm, cfg.permissions ?? cfg.permission, "bash", "shell");
    // The four literal commands the researcher allow-list used to grant,
    // exactly as filed in tasks.md 1.3.
    const FORMER = [
      "curl -o /workspace/anything http://x",
      "wget -O /workspace/anything http://x",
      "trafilatura -o /workspace/anything http://x",
      "crwl -o /workspace/anything http://x",
    ];
    const problems = [];
    for (const cmd of FORMER) {
      // A flat string permission is the verdict for every command; a rule
      // list resolves by findLast over its rules, same as the gate does.
      const verdict = mod.exports.resolveEffect(shell, "shell", cmd);
      if (verdict !== "deny") problems.push(cmd + " resolves to " + JSON.stringify(verdict) + "; expected deny");
    }
    if (problems.length > 0) { console.error(problems.join("\n")); process.exit(1); }
    console.log("ok: researcher denies all four former fetch write shapes");
  ' "$LIB" "$REPO_ROOT/.opencode/opencode.jsonc"
  assert_status 0
  assert_output_contains "ok: researcher denies all four former fetch write shapes"
}

@test "config: fixture researcher with curl * re-added fails the gate (DIA-260827-ft3z)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/readd-curl-star"
  mkdir -p "$tree/.opencode"
  require_analyzer_docs "$tree"
  # INVARIANT: the POST-closure researcher shape (deny-scoped edit, deny-first
  # bash) with the former hole re-added - a single "curl *" grant behind the
  # catch-all deny - must make the gate FAIL: a restored curl * is caught, not
  # skipped as exempt.
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "agent": {
    "analyzer": { "permission": { "edit": { "*": "deny", "knowledge/*": "allow" }, "bash": { "*": "deny", "jq *": "allow" }, "task": "deny" } },
    "researcher": { "permission": { "edit": { "*": "deny", "knowledge/*": "allow" }, "bash": { "*": "deny", "curl *": "allow" } } }
  }
}
JSONC
  run "$NODE_BIN" "$LIB" --doc-drift "$tree/.opencode/opencode.jsonc"
  assert_status 1
  assert_output_contains "deny-scoped edit with unrestricted bash"
  assert_output_contains "researcher: edit is deny-scoped but bash is not"
  assert_output_contains "curl"
}

# ---------------------------------------------------------------------------
# tasks.md 1.6 / AUD-N2 (S1.1, campaign DIA-261119-vioa): no phantom gate.
# The slice's acceptance text must name only real gates: every `make <target>`
# referenced by tasks 1.1-1.8 resolves to a Makefile target, no test or script
# invokes the phantom check-omo-version-sync make target (Makefile:260 is only
# a recipe step inside test-config; the real entry point is the script), and
# the non-make gate scripts the slice names actually exist.
# The comment above deliberately never spells the phantom as `make <name>` --
# the guard below greps scripts/ for exactly that shape and would self-match.
# ---------------------------------------------------------------------------
@test "gate wiring: tasks.md group-1 make targets all exist and no script invokes the phantom check-omo-version-sync target (tasks.md 1.6)" {
  # Guards first (these must hold regardless of the make-target check below):
  # the slice's non-make gate entry points exist.
  assert_file_exists "$REPO_ROOT/scripts/check-pin-sync.sh"
  assert_file_exists "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  # No test or script may reference the non-existent make target.
  local phantom=""
  phantom="$(grep -rn --exclude-dir=vendor --include='*.sh' --include='*.bats' \
      -E 'make[[:space:]]+check-omo-version-sync' "$REPO_ROOT/scripts" 2>/dev/null || true)"
  phantom="${phantom}$(grep -hE 'make[[:space:]]+check-omo-version-sync' "$REPO_ROOT"/*.sh 2>/dev/null || true)"
  if [ -n "$phantom" ]; then
    echo "scripts/tests reference the non-existent make target check-omo-version-sync:" >&2
    echo "$phantom" >&2
    return 1
  fi
  # INVARIANT (tasks.md 1.6): every backticked `make` command named in the
  # group-1 task text (tasks 1.1-1.8) must resolve to a declared Makefile
  # target - the check-omo-version-sync mention included. A missing target is
  # reported below: declare it or reword the mention, either way every named
  # make gate must exist.
  local group1 targets t missing=""
  local tasks_md
  tasks_md="$(resolve_migration_tasks_md)" || return 1
  group1="$(awk '/^## 1\./{f=1} /^## 2\./{f=0} f' "$tasks_md")"
  targets="$(grep -oE '`make [a-z0-9-]+`' <<<"$group1" | tr -d '\`' | sed 's/^make //' | sort -u)"
  [ -n "$targets" ] || {
    echo "extraction found no make targets in tasks.md group 1 (tasks.md layout changed?)" >&2
    return 1
  }
  for t in $targets; do
    grep -qE "^${t}:" "$REPO_ROOT/Makefile" || missing="$missing $t"
  done
  [ -z "$missing" ] || {
    echo "tasks.md group 1 names make target(s) the Makefile does not declare:$missing" >&2
    return 1
  }
}

@test "gate wiring: no tasks.md anywhere fails loudly with the probed paths (tasks.md 1.6 resolver)" {
  local tree="$BATS_TEST_TMPDIR/no-tasks-md"
  mkdir -p "$tree/openspec/changes"
  REPO_ROOT="$tree"
  run resolve_migration_tasks_md
  assert_status 1
  assert_output_contains "tasks.md not found; probed:"
  assert_output_contains "$tree/openspec/changes/opencode-v2-migration/tasks.md"
}

@test "gate wiring: two archived migration tasks.md matches fail loudly as ambiguous (tasks.md 1.6 resolver)" {
  local tree="$BATS_TEST_TMPDIR/two-archived"
  local d
  for d in 2026-12-10-opencode-v2-migration 2026-12-11-opencode-v2-migration; do
    mkdir -p "$tree/openspec/changes/archive/$d"
    : > "$tree/openspec/changes/archive/$d/tasks.md"
  done
  REPO_ROOT="$tree"
  run resolve_migration_tasks_md
  assert_status 1
  assert_output_contains "ambiguous archived tasks.md"
}

# ---------------------------------------------------------------------------
# DIA-261119-yuv6 F-05/F-06/F-07: leftover-V1-key guard, native `commands` key,
# and the fail-closed branches of the two config gates (negative tests).
# ---------------------------------------------------------------------------

@test "validator: a leftover V1 root key fails the --v1-keys guard (DIA-261119-yuv6 F-05)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/v1-root-key"
  mkdir -p "$tree"
  # `command` is the V1 spelling; the native key is `commands`. The guard must
  # fail on ANY of agent/permission/command at the root.
  for v1key in agent permission command; do
    cat > "$tree/config.jsonc" <<JSONC
{ "$v1key": { "x": {} } }
JSONC
    run "$NODE_BIN" "$LIB" --v1-keys "$tree/config.jsonc"
    assert_status 1
    assert_output_contains "root \"$v1key\" is a V1 key"
  done
}

@test "validator: a per-agent permission map or a V1 action name fails --v1-keys (F-05)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/v1-agent-shape"
  mkdir -p "$tree"
  cat > "$tree/perm.jsonc" <<'JSONC'
{ "agents": { "lane-a": { "permission": { "bash": "deny" } } } }
JSONC
  run "$NODE_BIN" "$LIB" --v1-keys "$tree/perm.jsonc"
  assert_status 1
  assert_output_contains 'agents.lane-a.permission is a V1 key'

  # A V1 ACTION name inside a native V2 ruleset is the other half of the same
  # defect: `action: "bash"` silently stops matching the `shell` action.
  cat > "$tree/action.jsonc" <<'JSONC'
{ "permissions": [ { "action": "bash", "resource": "*", "effect": "deny" } ] }
JSONC
  run "$NODE_BIN" "$LIB" --v1-keys "$tree/action.jsonc"
  assert_status 1
  assert_output_contains 'V1 action "bash"'
}

@test "validator: the live config passes --v1-keys and --deny-baseline (F-01/F-05)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  run "$NODE_BIN" "$LIB" --v1-keys "$REPO_ROOT/.opencode/opencode.jsonc"
  assert_status 0
  assert_output_contains "no leftover V1 keys"
  run "$NODE_BIN" "$LIB" --deny-baseline "$REPO_ROOT/.opencode/opencode.jsonc" \
    'rm *' 'rm -rf *' 'rmdir *' 'chmod *' 'chown *' \
    'docker volume rm *' 'docker system prune *' 'docker system prune -af*' \
    'podman volume rm *' 'podman system prune *' 'podman system prune -af*' \
    'podman compose down -v' 'git reset --hard *' 'git clean -fd*' 'git push --force*'
  assert_status 0
  assert_output_contains "15/15 destructive baseline patterns resolve to deny"
}

@test "validator: the native root key is commands, not command (F-07)" {
  run python3 - "$REPO_ROOT/.opencode/opencode.jsonc" <<'PY'
import json, sys

def strip(src):
    out, i, n, s = [], 0, len(src), None
    while i < n:
        c, nxt = src[i], src[i+1] if i+1 < n else ""
        if s:
            out.append(c)
            if c == "\\":
                i += 1
                if i < n: out.append(src[i])
            elif c == s: s = None
            i += 1
            continue
        if c in "\"'":
            s, i = c, i+1
            out.append(c)
            continue
        if c == "/" and nxt == "/":
            while i < n and src[i] != "\n": i += 1
            continue
        if c == "/" and nxt == "*":
            i += 2
            while i+1 < n and not (src[i] == "*" and src[i+1] == "/"): i += 1
            i += 2
            continue
        out.append(c)
        i += 1
    return "".join(out)

cfg = json.loads(strip(open(sys.argv[1]).read()))
assert "commands" in cfg, "native V2 root key 'commands' is missing"
assert "command" not in cfg, "V1 root key 'command' is still present"
assert set(cfg["commands"]) == {"arch-check", "code-ownership"}, sorted(cfg["commands"])
print("ok: native commands key with both command blocks")
PY
  assert_status 0
  assert_output_contains "ok: native commands key with both command blocks"
}

@test "F-06: validate-observer-dedupe exits non-zero on an unrecognized plugin key" {
  local tree="$BATS_TEST_TMPDIR/dedupe-bad-key"
  mkdir -p "$tree"
  printf '{ "plugin_array": [] }\n' > "$tree/opencode.jsonc"

  run env OBSERVER_DEDUPE_CONFIGS="$tree/opencode.jsonc" bash "$REPO_ROOT/scripts/validate-observer-dedupe.sh"

  assert_status 1
  assert_output_contains "unrecognized plugin key"
  assert_output_contains "FAIL"
}

@test "F-06: validate-observer-dedupe exits non-zero when no config declares a plugin array" {
  local tree="$BATS_TEST_TMPDIR/dedupe-no-array"
  mkdir -p "$tree"
  printf '{ "presets": {} }\n' > "$tree/one.jsonc"
  printf '{ "presets": {} }\n' > "$tree/two.jsonc"

  run env OBSERVER_DEDUPE_CONFIGS="$tree/one.jsonc $tree/two.jsonc" bash "$REPO_ROOT/scripts/validate-observer-dedupe.sh"

  assert_status 1
  assert_output_contains "no listed config declares a plugin array"
}

@test "F-06/F-08: builtin containment exits non-zero without a native V2 agents block" {
  local tree="$BATS_TEST_TMPDIR/containment-shapes"
  mkdir -p "$tree"

  # V1 `agent` block only: rejected outright (no dual-read fallback).
  cat > "$tree/v1.jsonc" <<'JSONC'
{ "agent": { "build": { "disabled": true }, "orchestrator": { "permission": { "task": "deny" } } } }
JSONC
  run env BUILTIN_CONTAINMENT_CONFIG="$tree/v1.jsonc" bash "$REPO_ROOT/scripts/test-builtin-containment.sh"
  assert_status 1
  assert_output_contains "V1 root key 'agent'"

  # No agents block at all.
  printf '{ "commands": {} }\n' > "$tree/none.jsonc"
  run env BUILTIN_CONTAINMENT_CONFIG="$tree/none.jsonc" bash "$REPO_ROOT/scripts/test-builtin-containment.sh"
  assert_status 1
  assert_output_contains "no native V2 'agents' block"

  # Native agents block but a V1 per-agent permission map for the orchestrator.
  cat > "$tree/v1-agent.jsonc" <<'JSONC'
{ "agents": { "build": { "disabled": true }, "orchestrator": { "permission": { "task": "deny" } } } }
JSONC
  run env BUILTIN_CONTAINMENT_CONFIG="$tree/v1-agent.jsonc" bash "$REPO_ROOT/scripts/test-builtin-containment.sh"
  assert_status 1
  assert_output_contains "agents.orchestrator.permissions is not the native V2 ruleset"

  # Malformed JSONC.
  printf '{ "agents": { "build": }\n' > "$tree/broken.jsonc"
  run env BUILTIN_CONTAINMENT_CONFIG="$tree/broken.jsonc" bash "$REPO_ROOT/scripts/test-builtin-containment.sh"
  [ "$status" -ne 0 ]
}

# ---------------------------------------------------------------------------
# DIA-261126-imm4: V2 top-level `policies` static validator (--policies mode)
# and its validate-opencode-config.sh / make test-config wiring. OpenCode 2.x
# silently DROPS an invalid policy statement at load time, which can silently
# disable the dotenv floor; every malformed shape below must fail non-zero
# instead of warning, and the valid baseline (including the real config) must
# pass. The --policies success line contains "policies array" (not just the
# file path, which may itself contain "policies") so the shell wiring is
# observable in validator output.
# ---------------------------------------------------------------------------

@test "policies validator: a valid top-level policies array passes --policies (DIA-261126-imm4)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/policies-ok"
  mkdir -p "$tree"
  # Comment-bearing fixture: the validator must inspect the comment-stripped
  # parse, and the valid ordering is denies first, allows after.
  cat > "$tree/config.jsonc" <<'JSONC'
{
  // Enforced dotenv floor: denies first, allows after.
  "policies": [
    { "action": "tool.use", "resource": "edit:*.env", "effect": "deny" },
    { "action": "tool.use", "resource": "edit:*.env.*", "effect": "deny" },
    { "action": "tool.use", "resource": "edit:*.env.example", "effect": "allow" },
    { "action": "tool.use", "resource": "edit:*.env.sample", "effect": "allow" },
    { "action": "tool.use", "resource": "edit:*.env.template", "effect": "allow" }
  ]
}
JSONC
  run "$NODE_BIN" "$LIB" --policies "$tree/config.jsonc"
  assert_status 0
  assert_output_contains "ok:"
  assert_output_contains "policies array"
  assert_output_not_contains "ENOENT"
}

@test "policies validator: a valid policies array passes validate-opencode-config.sh in a staged tree (DIA-261126-imm4)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run validate-opencode-config.sh"
  local tree="$BATS_TEST_TMPDIR/staged-valid"
  stage_validator_tree "$tree" '[{"action":"tool.use","resource":"edit:*.env","effect":"deny"},{"action":"tool.use","resource":"edit:*.env.*","effect":"deny"},{"action":"tool.use","resource":"edit:*.env.example","effect":"allow"},{"action":"tool.use","resource":"edit:*.env.sample","effect":"allow"},{"action":"tool.use","resource":"edit:*.env.template","effect":"allow"}]'
  run bash "$tree/.opencode/scripts/validate-opencode-config.sh"
  assert_status 0
  # Proves the validator actually ran the policies check, not just JSONC.
  assert_output_contains "policies array"
}

@test "policies validator: an unknown action value is rejected (DIA-261126-imm4)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/policies-bad-action"
  mkdir -p "$tree"
  # "tool_use" is the exact typo OpenCode silently drops instead of tool.use.
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "policies": [
    { "action": "tool_use", "resource": "edit:*.env", "effect": "deny" }
  ]
}
JSONC
  run "$NODE_BIN" "$LIB" --policies "$tree/config.jsonc"
  assert_status 1
  assert_output_contains "FAIL"
  assert_output_contains "tool_use"
  assert_output_not_contains "ENOENT"
}

@test "policies validator: an invalid effect is rejected (DIA-261126-imm4)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/policies-bad-effect"
  mkdir -p "$tree"
  # effect is a closed enum: exactly allow or deny.
  local bad
  for bad in ask block; do
    cat > "$tree/config.jsonc" <<JSONC
{
  "policies": [
    { "action": "tool.use", "resource": "edit:*.env", "effect": "$bad" }
  ]
}
JSONC
    run "$NODE_BIN" "$LIB" --policies "$tree/config.jsonc"
    assert_status 1
    assert_output_contains "FAIL"
    assert_output_contains "$bad"
    assert_output_not_contains "ENOENT"
  done
}

@test "policies validator: an unknown key in a policy entry is rejected (DIA-261126-imm4)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/policies-unknown-key"
  mkdir -p "$tree"
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "policies": [
    { "action": "tool.use", "resource": "edit:*.env", "effect": "deny", "priority": 10 }
  ]
}
JSONC
  run "$NODE_BIN" "$LIB" --policies "$tree/config.jsonc"
  assert_status 1
  assert_output_contains "FAIL"
  assert_output_contains "priority"
  assert_output_not_contains "ENOENT"
}

@test "policies validator: empty or malformed tool.use resource is rejected (DIA-261126-imm4)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/policies-bad-resource"
  mkdir -p "$tree"
  # tool.use needs a non-empty <action>:<pattern> resource: empty string,
  # missing colon, and empty glob after the colon are all invalid.
  local badres
  for badres in "" "edit" "edit:"; do
    printf '{ "policies": [ { "action": "tool.use", "resource": "%s", "effect": "deny" } ] }\n' "$badres" > "$tree/config.jsonc"
    run "$NODE_BIN" "$LIB" --policies "$tree/config.jsonc"
    assert_status 1
    assert_output_contains "FAIL"
    assert_output_contains "resource"
    assert_output_not_contains "ENOENT"
  done
}

@test "policies validator: allow-before-deny ordering defect is rejected (DIA-261126-imm4)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/policies-bad-order"
  mkdir -p "$tree"
  # Last-match-wins: an allow lifts only a PRECEDING deny. An allow shadowed
  # by a later matching same-action deny is a dead no-op statement and must be
  # rejected; the failure names the shadowed allow resource.
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "policies": [
    { "action": "tool.use", "resource": "edit:*.env.sample", "effect": "allow" },
    { "action": "tool.use", "resource": "edit:*.env.*", "effect": "deny" }
  ]
}
JSONC
  run "$NODE_BIN" "$LIB" --policies "$tree/config.jsonc"
  assert_status 1
  assert_output_contains "FAIL"
  assert_output_contains "edit:*.env.sample"
  assert_output_not_contains "ENOENT"
}

@test "policies validator: a missing top-level policies key fails closed (DIA-261126-imm4)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/policies-missing-key"
  mkdir -p "$tree"
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "permissions": []
}
JSONC
  run "$NODE_BIN" "$LIB" --policies "$tree/config.jsonc"
  assert_status 1
  assert_output_contains "FAIL"
  assert_output_contains "policies"
  assert_output_not_contains "ENOENT"
}

@test "policies validator: a non-array policies value fails closed (DIA-261126-imm4)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/policies-non-array"
  mkdir -p "$tree"
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "policies": { "action": "tool.use", "resource": "edit:*.env", "effect": "deny" }
}
JSONC
  run "$NODE_BIN" "$LIB" --policies "$tree/config.jsonc"
  assert_status 1
  assert_output_contains "FAIL"
  assert_output_contains "policies"
  assert_output_not_contains "ENOENT"
}

@test "policies validator: an empty policies array fails closed (DIA-261126-imm4)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/policies-empty"
  mkdir -p "$tree"
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "policies": []
}
JSONC
  run "$NODE_BIN" "$LIB" --policies "$tree/config.jsonc"
  assert_status 1
  assert_output_contains "FAIL"
  assert_output_contains "policies"
  assert_output_not_contains "ENOENT"
}

@test "policies validator: an orphan allow with no preceding deny is rejected (DIA-261126-imm4)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/policies-orphan-allow"
  mkdir -p "$tree"
  # Last-match-wins: an allow lifts only a preceding matching deny, so an
  # allow-only array is a dead no-op statement and must fail naming the allow.
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "policies": [
    { "action": "tool.use", "resource": "edit:*.env.example", "effect": "allow" }
  ]
}
JSONC
  run "$NODE_BIN" "$LIB" --policies "$tree/config.jsonc"
  assert_status 1
  assert_output_contains "FAIL"
  assert_output_contains "edit:*.env.example"
  assert_output_not_contains "ENOENT"
}

@test "policies validator: valid deny-then-allow baseline still passes (DIA-261126-imm4)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run jsonc-parse.js"
  local tree="$BATS_TEST_TMPDIR/policies-valid-baseline"
  mkdir -p "$tree"
  cat > "$tree/config.jsonc" <<'JSONC'
{
  "policies": [
    { "action": "tool.use", "resource": "edit:*.env", "effect": "deny" },
    { "action": "tool.use", "resource": "edit:*.env.*", "effect": "deny" },
    { "action": "tool.use", "resource": "edit:*.env.example", "effect": "allow" }
  ]
}
JSONC
  run "$NODE_BIN" "$LIB" --policies "$tree/config.jsonc"
  assert_status 0
  assert_output_contains "ok:"
  assert_output_contains "policies array"
  assert_output_not_contains "ENOENT"
}

@test "policies wiring: validate-opencode-config.sh rejects a malformed policies statement in a staged fixture (DIA-261126-imm4)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run validate-opencode-config.sh"
  local tree="$BATS_TEST_TMPDIR/staged-malformed"
  # A copy of the real config with one malformed policy statement (the
  # action typo OpenCode would silently drop); the real config is untouched.
  stage_validator_tree "$tree" '[{"action":"tool_use","resource":"edit:*.env","effect":"deny"}]'
  run bash "$tree/.opencode/scripts/validate-opencode-config.sh"
  assert_status 1
  assert_output_contains "tool_use"
  assert_output_not_contains "ENOENT"
}

@test "policies wiring: make test-config includes the policies check (DIA-261126-imm4)" {
  [ -n "$NODE_BIN" ] || skip "node is required to run validate-opencode-config.sh"
  # The test-config recipe body must keep invoking the validator that carries
  # the policies check (scoped to the recipe, not a whole-file grep).
  run grep -qF -- "bash .opencode/scripts/validate-opencode-config.sh" <<<"$(test_config_recipe)"
  [ "$status" -eq 0 ]
  # And the real config passes with the policies check visibly reported.
  run bash "$VALIDATOR"
  assert_status 0
  assert_output_contains "policies array"
}
