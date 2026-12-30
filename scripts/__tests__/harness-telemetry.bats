#!/usr/bin/env bats
# harness-telemetry.bats: contract tests for the standalone telemetry CLI
# scripts/harness-telemetry.mjs and the make telemetry target
# (campaign ticket DIA-261230-jk6q).
#
# Fixtures are synthetic OpenCode 2.6.1 opencode.db SQLite files built by
# fixtures/harness-telemetry/build_db.py (schema verified read-only against
# /home/dev/.local/share/opencode/opencode.db: session_v2 has parent_id, agent,
# model JSON, cost, tokens_{input,output,reasoning,cache_read,cache_write};
# session_part holds tool parts with state.status; session_message holds
# assistant token/cost metadata; job holds subagent dispatch rows). No live
# OpenCode data and no raw prompt text or secrets are used.
#
# Verified OpenCode 2.6.1 token semantics (live read-only inspection):
#   tokens.input EXCLUDES cache.read (input << cache_read in live rows);
#   tokens.output EXCLUDES reasoning (reasoning can exceed output).
#   So aggregation reports them separately and never double counts; USD cost
#   bills uncached_input at input rate, (output + reasoning) at output rate
#   (reasoning is billed as output), cache_read at cache_read rate and
#   cache_write at cache_write rate. No opencode.allowance metadata key was
#   present on live 2.6.1 message rows (only prose text mentions), so it is not
#   required by this contract.
#
# Output contract asserted below:
#   --json emits one JSON object with keys:
#     agents[]:   {agent, model, uncached_input, cache_write, cache_read,
#                  output, reasoning, cache_hit_rate, low_cache}
#     models[]:   {model, uncached_input, cache_write, cache_read, output,
#                  reasoning, cache_hit_rate, low_cache}
#     sessions[]: {session_id, agent, model, subagent_dispatches, tool_calls,
#                  tool_errors}
#     quota:      {plan: "go"|"go-plus"|"go-teams", plan_usd: number,
#                  estimated_cost_usd: number | "N/A",
#                  burn_percent: number | "N/A",
#                  plan_value_x: number | "N/A",
#                  model_usage: {model_id: {cost_usd, cap_usd, burn_percent}},
#                  model_caps: {model_id: usd}}
#     Per-model burn_percent = model cost USD / model monthly cap USD * 100.
#     quota.burn_percent is the highest per-model burn when every model has a
#     known cost and cap, else "N/A"; plan_value_x = total cost / plan price.
#   - cache_hit_rate = cache_read / (cache_read + cache_write + uncached_input)
#   - low_cache = total input (cache_read + cache_write + uncached_input) > 4096
#                 AND cache_hit_rate < 0.80
#   - Default scope is the 10 most recent root sessions (parent_id IS NULL)
#     plus their descendants. --limit N changes the root count. --session <id>
#     scopes to that session plus its descendants. --since filters root
#     sessions by time_created (Nh, Nd, or ISO timestamp).
#   - Cost: when recorded message/session cost metadata is > 0, use it. When
#     recorded cost is 0 or absent, compute USD from token counts with the
#     per-1M rate table:
#       cost = (uncached_input*in + (output+reasoning)*out
#               + cache_read*cache_read_rate + cache_write*cache_write_rate) / 1e6
#     Bundled default rates (models.dev opencode-go, verified 2026-12-30):
#       step-5=1/2.7/0.1/0, glm-5.3=1.4/4.4/0.26/0, deepseek-v4.1-flash=0.15/0.6/0.003/0,
#       hy4=0.834/2.501/0.042/0, glm-5.3-flash=0.15/0.5/0.03/0,
#       hy4-flash=0.07/0.281/0.003/0 (input/output/cache_read/cache_write).
#     When neither cost metadata nor a known model rate exists, emit "N/A".
#   - Plans and bundled default monthly caps (USD, verified live 2026-12-30):
#     go ($10/mo):      step-5=15, glm-5.3=200, deepseek-v4.1-flash=100,
#                       hy4=60, glm-5.3-flash=60, hy4-flash=100
#     go-plus ($40/mo): step-5=60, glm-5.3=400, deepseek-v4.1-flash=200,
#                       hy4=240, glm-5.3-flash=180, hy4-flash=200
#     go-teams ($20/mo): go caps + $5 per model (docs: every member gets
#                       their own limits, $5/month higher than Go per model):
#                       step-5=20, glm-5.3=205, deepseek-v4.1-flash=105,
#                       hy4=65, glm-5.3-flash=65, hy4-flash=105
#     --plan <go|go-plus|go-teams> selects plan (default go).
#   - --caps-json accepts an inline JSON object or file path and merges over
#     plan defaults; env HARNESS_TELEMETRY_CAPS accepts the same forms; flag
#     wins over env over defaults.
#   - --sync fetches models.dev api.json and the opencode.ai console Go page
#     using fetch (or HARNESS_TELEMETRY_FETCH_SHIM module default export when
#     set), writes cache JSON to --cache-file or default
#     ${XDG_CACHE_HOME:-$HOME/.cache}/opencode/go-pricing-cache.json:
#       {version:1, rates:{"opencode-go":{model:{input,output,cache_read,cache_write}},
#                          "opencode":{...}},
#        caps:{"go":{...}, "go-plus":{...}, "go-teams":{...}}}
#     Rate lookup prefers opencode-go then falls back to opencode then bundled;
#     incomplete rate candidates (missing fields, vs explicit zero) are skipped.
#     --sync validates rates and caps shape/plan/model coverage before atomic
#     cache replacement; fetch/parse failures keep the previous cache (or fall
#     back explicitly), while cache write failures report the real error and
#     exit nonzero. Reports read the cache file if present (and never fetch),
#     using cached rates and caps when available.
#   - Storage fallback: when opencode.db is absent/empty, legacy OpenCode JSON
#     under <data-dir>/storage/{session,message,part} is read instead.
#   - Human output shows the literal flag "LOW_CACHE <0.80" for flagged groups
#     and "N/A" when quota burn is unavailable.
#   - Missing --data-dir or an empty data dir exits 0 with an informative
#     message ("not found"/"does not exist" and "no sessions").
#   - The live allowance meter (opencode.ai/inference/go/v1/usage) is opt-in
#     via --allowance, requires OPENCODE_API_KEY, and must never print the key.
#     Normal reports never fetch it.
#   - Tests isolate HOME/XDG_CACHE_HOME and force the offline fetch shim.

load test-helper

TELEMETRY="$REPO_ROOT/scripts/harness-telemetry.mjs"
FIXTURE_BUILDER="$REPO_ROOT/scripts/__tests__/fixtures/harness-telemetry/build_db.py"
FIXTURE_DIR="$REPO_ROOT/scripts/__tests__/fixtures/harness-telemetry"
FETCH_SHIM="$FIXTURE_DIR/fetch_shim.mjs"

setup() {
  DATA_DIR="$BATS_TEST_TMPDIR/data"
  SPEC="$BATS_TEST_TMPDIR/spec.json"
  JSON_OUT="$BATS_TEST_TMPDIR/out.json"
  mkdir -p "$DATA_DIR" "$BATS_TEST_TMPDIR/home"
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/xdg-cache"
  export XDG_DATA_HOME="$BATS_TEST_TMPDIR/xdg-data"
  unset OPENCODE_API_KEY HARNESS_TELEMETRY_CAPS HARNESS_TELEMETRY_FETCH_SHIM
  export HARNESS_TELEMETRY_FETCH_SHIM="$FETCH_SHIM"
}

build_fixture() {
  python3 "$FIXTURE_BUILDER" "$DATA_DIR" "$SPEC"
}

json_expect() {
  local file="$1" expr="$2"
  JSON_FILE="$file" JSON_EXPR="$expr" node -e '
const fs = require("fs");
const assert = require("assert");
const d = JSON.parse(fs.readFileSync(process.env.JSON_FILE, "utf8"));
const approx = (a, b, t = 0.01) => typeof a === "number" && Math.abs(a - b) <= t;
const fn = new Function("d", "assert", "approx", process.env.JSON_EXPR + "\nreturn true;");
assert.ok(fn(d, assert, approx), "JSON contract assertion failed");
'
}

run_cli() {
  run node "$TELEMETRY" "$@"
}

# ---------------------------------------------------------------------------
# 1. Per-agent and per-model token aggregation
# ---------------------------------------------------------------------------

@test "tokens: aggregates uncached_input, cache_write, cache_read, output, reasoning and cache_hit_rate per agent and model" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_root_orch",
      "agent": "orchestrator",
      "model": "deepseek-v4.1-flash",
      "tokens": {"input": 1000, "output": 100, "reasoning": 20, "cache_read": 3000, "cache_write": 500}
    },
    {
      "id": "ses_child_coder",
      "parent_id": "ses_root_orch",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "tokens": {"input": 200, "output": 50, "reasoning": 10, "cache_read": 400, "cache_write": 100}
    },
    {
      "id": "ses_root_reviewer",
      "agent": "reviewer",
      "model": "glm-5.3",
      "tokens": {"input": 500, "output": 200, "reasoning": 0, "cache_read": 500, "cache_write": 0}
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    const m = d.models.find(x => x.model === "deepseek-v4.1-flash");
    assert.ok(m, "missing deepseek model group");
    assert.strictEqual(m.uncached_input, 1200);
    assert.strictEqual(m.cache_write, 600);
    assert.strictEqual(m.cache_read, 3400);
    assert.strictEqual(m.output, 150);
    assert.strictEqual(m.reasoning, 30);
    assert.ok(approx(m.cache_hit_rate, 3400 / 5200), "model cache_hit_rate mismatch");
    const a = d.agents.find(x => x.agent === "orchestrator");
    assert.ok(a, "missing orchestrator agent group");
    assert.strictEqual(a.uncached_input, 1000);
    assert.strictEqual(a.cache_write, 500);
    assert.strictEqual(a.cache_read, 3000);
    assert.strictEqual(a.output, 100);
    assert.strictEqual(a.reasoning, 20);
    assert.ok(approx(a.cache_hit_rate, 3000 / 4500), "agent cache_hit_rate mismatch");
    const c = d.agents.find(x => x.agent === "coder");
    assert.ok(c, "missing coder agent group");
    assert.strictEqual(c.uncached_input, 200);
    assert.strictEqual(c.cache_read, 400);
    assert.strictEqual(c.cache_write, 100);
    assert.ok(approx(c.cache_hit_rate, 400 / 700));
    const r = d.models.find(x => x.model === "glm-5.3");
    assert.ok(r, "missing glm-5.3 model group");
    assert.ok(approx(r.cache_hit_rate, 0.5));
    true;
  '
}

# ---------------------------------------------------------------------------
# 2. LOW_CACHE flag thresholds
# ---------------------------------------------------------------------------

@test "low_cache: flags group with input > 4096 and hit rate < 0.80 in text and JSON" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_low",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "tokens": {"input": 4000, "output": 100, "cache_read": 1000, "cache_write": 0}
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR"
  assert_status 0
  assert_output_contains "LOW_CACHE <0.80"
  run_cli --data-dir "$DATA_DIR" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    const a = d.agents.find(x => x.agent === "coder");
    assert.ok(a);
    assert.strictEqual(a.low_cache, true);
    assert.ok(approx(a.cache_hit_rate, 0.2));
    const m = d.models.find(x => x.model === "deepseek-v4.1-flash");
    assert.ok(m);
    assert.strictEqual(m.low_cache, true);
    true;
  '
}

@test "low_cache: not flagged when total input is <= 4096 even if hit rate is low" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_small",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "tokens": {"input": 1000, "cache_read": 1000, "cache_write": 0}
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR"
  assert_status 0
  assert_output_not_contains "LOW_CACHE <0.80"
  run_cli --data-dir "$DATA_DIR" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    const a = d.agents.find(x => x.agent === "coder");
    assert.ok(a);
    assert.strictEqual(a.low_cache, false);
    true;
  '
}

@test "low_cache: boundary total input exactly 4096 is not flagged" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_boundary",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "tokens": {"input": 3048, "cache_read": 1048, "cache_write": 0}
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR"
  assert_status 0
  assert_output_not_contains "LOW_CACHE <0.80"
  run_cli --data-dir "$DATA_DIR" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    const a = d.agents.find(x => x.agent === "coder");
    assert.ok(a);
    assert.strictEqual(a.low_cache, false);
    true;
  '
}

@test "low_cache: not flagged when hit rate is >= 0.80 above the token threshold" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_high_cache",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "tokens": {"input": 1000, "cache_read": 5000, "cache_write": 0}
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR"
  assert_status 0
  assert_output_not_contains "LOW_CACHE <0.80"
  run_cli --data-dir "$DATA_DIR" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    const a = d.agents.find(x => x.agent === "coder");
    assert.ok(a);
    assert.strictEqual(a.low_cache, false);
    true;
  '
}

# ---------------------------------------------------------------------------
# 3. Per-session subagent dispatch, tool-call and tool-error counts
# ---------------------------------------------------------------------------

@test "sessions: reports subagent dispatches, tool calls and tool errors per session" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_root_a",
      "agent": "orchestrator",
      "model": "deepseek-v4.1-flash",
      "tools": [
        {"name": "subagent", "status": "completed"},
        {"name": "subagent", "status": "completed"},
        {"name": "read", "status": "completed"},
        {"name": "edit", "status": "error"}
      ]
    },
    {
      "id": "ses_child_a1",
      "parent_id": "ses_root_a",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "tools": [{"name": "read", "status": "completed"}]
    },
    {
      "id": "ses_child_a2",
      "parent_id": "ses_root_a",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "tools": [
        {"name": "shell", "status": "error"},
        {"name": "read", "status": "completed"}
      ]
    },
    {
      "id": "ses_root_b",
      "agent": "reviewer",
      "model": "glm-5.3",
      "tools": []
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    const byId = id => d.sessions.find(s => s.session_id === id);
    const a = byId("ses_root_a");
    assert.ok(a, "missing ses_root_a");
    assert.strictEqual(a.subagent_dispatches, 2);
    assert.strictEqual(a.tool_calls, 4);
    assert.strictEqual(a.tool_errors, 1);
    const c1 = byId("ses_child_a1");
    assert.ok(c1, "missing ses_child_a1");
    assert.strictEqual(c1.subagent_dispatches, 0);
    assert.strictEqual(c1.tool_calls, 1);
    assert.strictEqual(c1.tool_errors, 0);
    const c2 = byId("ses_child_a2");
    assert.ok(c2, "missing ses_child_a2");
    assert.strictEqual(c2.subagent_dispatches, 0);
    assert.strictEqual(c2.tool_calls, 2);
    assert.strictEqual(c2.tool_errors, 1);
    const b = byId("ses_root_b");
    assert.ok(b, "missing ses_root_b");
    assert.strictEqual(b.subagent_dispatches, 0);
    assert.strictEqual(b.tool_calls, 0);
    assert.strictEqual(b.tool_errors, 0);
    true;
  '
}

# ---------------------------------------------------------------------------
# 4. Quota burn, cap table defaults and overrides
# ---------------------------------------------------------------------------

@test "quota: defaults expose the Go cap table and compute burn percent from cost metadata" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_cost",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "cost": 2.5,
      "tokens": {"input": 100, "output": 10, "cache_read": 0, "cache_write": 0}
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.quota.plan, "go");
    assert.strictEqual(d.quota.plan_usd, 10);
    assert.ok(approx(d.quota.estimated_cost_usd, 2.5, 0.0001));
    assert.ok(
      approx(d.quota.burn_percent, 2.5, 0.01),
      "expected deepseek 2.5 / cap 100 = 2.5%"
    );
    assert.ok(approx(d.quota.plan_value_x, 0.25, 0.0001), "2.5 / plan 10 = 0.25x");
    const usage = d.quota.model_usage["deepseek-v4.1-flash"];
    assert.ok(approx(usage.cost_usd, 2.5, 0.0001));
    assert.strictEqual(usage.cap_usd, 100);
    assert.ok(approx(usage.burn_percent, 2.5, 0.01));
    const c = d.quota.model_caps;
    assert.strictEqual(c["step-5"], 15);
    assert.strictEqual(c["glm-5.3"], 200);
    assert.strictEqual(c["deepseek-v4.1-flash"], 100);
    assert.strictEqual(c["hy4"], 60);
    assert.strictEqual(c["glm-5.3-flash"], 60);
    assert.strictEqual(c["hy4-flash"], 100);
    true;
  '
}

@test "quota: --caps-json accepts inline JSON object and merges over defaults" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_cost",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "cost": 1.0,
      "tokens": {"input": 100, "output": 10}
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR" --json --caps-json '{"deepseek-v4.1-flash":50}'
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.quota.model_caps["deepseek-v4.1-flash"], 50);
    assert.strictEqual(d.quota.model_caps["step-5"], 15);
    assert.ok(approx(d.quota.burn_percent, 2.0, 0.01));
    assert.ok(
      approx(d.quota.model_usage["deepseek-v4.1-flash"].burn_percent, 2.0, 0.01)
    );
    assert.ok(approx(d.quota.plan_value_x, 0.1, 0.001));
    true;
  '
}

@test "quota: --caps-json accepts a file path" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_cost",
      "agent": "reviewer",
      "model": "glm-5.3",
      "cost": 1.0,
      "tokens": {"input": 100, "output": 10}
    }
  ]
}
JSON
  printf '{"glm-5.3": 123}\n' > "$BATS_TEST_TMPDIR/caps.json"
  build_fixture
  run_cli --data-dir "$DATA_DIR" --json --caps-json "$BATS_TEST_TMPDIR/caps.json"
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.quota.model_caps["glm-5.3"], 123);
    assert.strictEqual(d.quota.model_caps["deepseek-v4.1-flash"], 100);
    true;
  '
}

@test "quota: HARNESS_TELEMETRY_CAPS env override works and --caps-json wins over env" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_cost",
      "agent": "coder",
      "model": "hy4",
      "cost": 1.0,
      "tokens": {"input": 100, "output": 10}
    }
  ]
}
JSON
  build_fixture
  run env HARNESS_TELEMETRY_CAPS='{"hy4":42}' node "$TELEMETRY" --data-dir "$DATA_DIR" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.quota.model_caps["hy4"], 42);
    assert.strictEqual(d.quota.model_caps["step-5"], 15);
    true;
  '
  run env HARNESS_TELEMETRY_CAPS='{"hy4":42}' node "$TELEMETRY" --data-dir "$DATA_DIR" --json --caps-json '{"hy4":77}'
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.quota.model_caps["hy4"], 77);
    true;
  '
}

@test "quota: reports N/A when cost metadata is absent and model is not in caps table" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_unknown",
      "agent": "coder",
      "model": "unknown-model-xyz",
      "cost": 0,
      "tokens": {"input": 5000, "output": 100, "cache_read": 1000}
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.quota.estimated_cost_usd, "N/A");
    assert.strictEqual(d.quota.burn_percent, "N/A");
    true;
  '
  run_cli --data-dir "$DATA_DIR"
  assert_status 0
  assert_output_contains "N/A"
}

@test "quota: computes USD cost from token counts when recorded cost is 0 or absent" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_nocost",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "cost": 0,
      "message_cost": null,
      "tokens": {
        "input": 1000000,
        "output": 500000,
        "reasoning": 500000,
        "cache_read": 2000000,
        "cache_write": 0
      }
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    // deepseek defaults: input 0.15, output 0.6, cache_read 0.003 per 1M.
    // output and reasoning are separate fields, both billed at output rate;
    // input is uncached input (cache_read billed separately, no double count).
    const expected = 1.0 * 0.15 + (0.5 + 0.5) * 0.6 + 2.0 * 0.003;
    assert.ok(approx(d.quota.estimated_cost_usd, expected, 0.000001),
      "expected " + expected + " got " + d.quota.estimated_cost_usd);
    assert.ok(approx(d.quota.burn_percent, (expected / 100) * 100, 0.001));
    assert.ok(approx(d.quota.plan_value_x, expected / 10, 0.000001));
    true;
  '
  run_cli --data-dir "$DATA_DIR" --json --caps-json '{"deepseek-v4.1-flash":50}'
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    const expected = 1.0 * 0.15 + 1.0 * 0.6 + 2.0 * 0.003;
    assert.ok(approx(d.quota.estimated_cost_usd, expected, 0.000001));
    assert.ok(approx(d.quota.burn_percent, (expected / 50) * 100, 0.001));
    true;
  '
}

@test "tokens: input excludes cache.read and output excludes reasoning (no double counting)" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_semantics",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "tokens": {
        "input": 123,
        "cache_read": 4567,
        "cache_write": 89,
        "output": 11,
        "reasoning": 999
      }
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    const m = d.models.find(x => x.model === "deepseek-v4.1-flash");
    assert.ok(m);
    assert.strictEqual(m.uncached_input, 123);
    assert.strictEqual(m.cache_read, 4567);
    assert.strictEqual(m.cache_write, 89);
    assert.strictEqual(m.output, 11);
    assert.strictEqual(m.reasoning, 999);
    assert.ok(approx(m.cache_hit_rate, 4567 / (4567 + 89 + 123)));
    true;
  '
}

@test "plan: --plan selects go-plus and go-teams cap tables and plan prices" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_plan",
      "agent": "reviewer",
      "model": "step-5",
      "cost": 4.0,
      "tokens": {"input": 100, "output": 10}
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR" --json --plan go-plus
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.quota.plan, "go-plus");
    assert.strictEqual(d.quota.plan_usd, 40);
    assert.ok(approx(d.quota.estimated_cost_usd, 4.0));
    assert.ok(approx(d.quota.burn_percent, (4.0 / 60) * 100, 0.01));
    assert.ok(approx(d.quota.plan_value_x, 0.1, 0.001));
    const c = d.quota.model_caps;
    assert.strictEqual(c["step-5"], 60);
    assert.strictEqual(c["glm-5.3"], 400);
    assert.strictEqual(c["deepseek-v4.1-flash"], 200);
    assert.strictEqual(c["hy4"], 240);
    assert.strictEqual(c["glm-5.3-flash"], 180);
    assert.strictEqual(c["hy4-flash"], 200);
    true;
  '
  run_cli --data-dir "$DATA_DIR" --json --plan go-teams
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.quota.plan, "go-teams");
    assert.strictEqual(d.quota.plan_usd, 20);
    assert.ok(approx(d.quota.burn_percent, (4.0 / 20) * 100, 0.01));
    assert.ok(approx(d.quota.plan_value_x, 0.2, 0.001));
    const c = d.quota.model_caps;
    assert.strictEqual(c["step-5"], 20);
    assert.strictEqual(c["glm-5.3"], 205);
    assert.strictEqual(c["deepseek-v4.1-flash"], 105);
    assert.strictEqual(c["hy4"], 65);
    assert.strictEqual(c["glm-5.3-flash"], 65);
    assert.strictEqual(c["hy4-flash"], 105);
    true;
  '
  run_cli --data-dir "$DATA_DIR" --json --plan go
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.quota.plan, "go");
    assert.strictEqual(d.quota.plan_usd, 10);
    assert.strictEqual(d.quota.model_caps["step-5"], 15);
    true;
  '
}

# ---------------------------------------------------------------------------
# 4b. Sync: cached rates/caps, offline fallback, secrets
# ---------------------------------------------------------------------------

@test "sync: --sync fetches mocked models.dev rates and console caps into default cache path" {
  cache_root="$BATS_TEST_TMPDIR/cache"
  shim_log="$BATS_TEST_TMPDIR/shim.log"
  run env XDG_CACHE_HOME="$cache_root" SHIM_LOG="$shim_log" \
    HARNESS_TELEMETRY_FETCH_SHIM="$FETCH_SHIM" \
    node "$TELEMETRY" --sync
  assert_status 0
  cache_file="$cache_root/opencode/go-pricing-cache.json"
  assert_file_exists "$cache_file"
  grep -q "models.dev/api.json" "$shim_log"
  grep -q "opencode.ai/console/go" "$shim_log"
  json_expect "$cache_file" '
    assert.strictEqual(d.version, 1);
    assert.ok(approx(d.rates["opencode-go"]["step-5"].input, 1.1, 0.0001));
    assert.ok(approx(d.rates["opencode-go"]["step-5"].output, 2.2, 0.0001));
    assert.ok(approx(d.rates["opencode-go"]["step-5"].cache_read, 0.11, 0.0001));
    assert.ok(approx(d.rates["opencode-go"]["step-5"].cache_write, 0.22, 0.0001));
    assert.ok(approx(d.rates["opencode"]["opencode-only-model"].input, 0.2, 0.0001));
    assert.ok(approx(d.rates["opencode"]["opencode-only-model"].cache_write, 0.02, 0.0001));
    assert.strictEqual(d.caps.go["step-5"], 17);
    assert.strictEqual(d.caps.go["glm-5.3"], 210);
    assert.strictEqual(d.caps.go["deepseek-v4.1-flash"], 110);
    assert.strictEqual(d.caps.go["hy4"], 70);
    assert.strictEqual(d.caps.go["glm-5.3-flash"], 66);
    assert.strictEqual(d.caps.go["hy4-flash"], 105);
    assert.strictEqual(d.caps["go-plus"]["step-5"], 65);
    assert.strictEqual(d.caps["go-plus"]["glm-5.3"], 410);
    assert.strictEqual(d.caps["go-plus"]["deepseek-v4.1-flash"], 220);
    assert.strictEqual(d.caps["go-plus"]["hy4"], 250);
    assert.strictEqual(d.caps["go-plus"]["glm-5.3-flash"], 186);
    assert.strictEqual(d.caps["go-plus"]["hy4-flash"], 205);
    assert.strictEqual(d.caps["go-teams"]["step-5"], 22);
    assert.strictEqual(d.caps["go-teams"]["glm-5.3"], 215);
    // Plan price banners ($10/mo, $40/mo) are not model caps.
    assert.ok(!("go" in d.caps.go));
    assert.ok(!("plan" in d.caps.go));
    assert.ok(!Object.values(d.caps.go).includes(10));
    assert.ok(Object.values(d.caps.go).every((v) => typeof v === "number"));
    true;
  '
}

@test "sync: --cache-file stores cache; report uses cached rates/caps without refetching" {
  cache_file="$BATS_TEST_TMPDIR/custom-cache.json"
  shim_log="$BATS_TEST_TMPDIR/shim.log"
  run env SHIM_LOG="$shim_log" HARNESS_TELEMETRY_FETCH_SHIM="$FETCH_SHIM" \
    node "$TELEMETRY" --sync --cache-file "$cache_file"
  assert_status 0
  assert_file_exists "$cache_file"
  before_lines="$(wc -l < "$shim_log" | tr -d ' ')"
  [ "$before_lines" -ge 2 ]

  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_cached",
      "agent": "coder",
      "model": "step-5",
      "cost": 0,
      "message_cost": null,
      "tokens": {
        "input": 1000000,
        "output": 500000,
        "reasoning": 0,
        "cache_read": 1000000,
        "cache_write": 1000000
      }
    }
  ]
}
JSON
  build_fixture
  run env SHIM_LOG="$shim_log" HARNESS_TELEMETRY_FETCH_SHIM="$FETCH_SHIM" \
    node "$TELEMETRY" --data-dir "$DATA_DIR" --cache-file "$cache_file" --json
  assert_status 0
  after_lines="$(wc -l < "$shim_log" | tr -d ' ')"
  [ "$after_lines" -eq "$before_lines" ]
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    // fixture rates for step-5: input 1.1, output 2.2, cache_read 0.11,
    // cache_write 0.22; 1M input + 0.5M output + 1M read + 1M write = $2.53.
    assert.strictEqual(d.quota.model_caps["step-5"], 17);
    assert.ok(approx(d.quota.estimated_cost_usd, 2.53, 0.0001));
    assert.ok(approx(d.quota.burn_percent, (2.53 / 17) * 100, 0.01));
    assert.ok(approx(d.quota.plan_value_x, 0.253, 0.001));
    true;
  '

  run env SHIM_LOG="$shim_log" HARNESS_TELEMETRY_FETCH_SHIM="$FETCH_SHIM" \
    node "$TELEMETRY" --data-dir "$DATA_DIR" --cache-file "$cache_file" --plan go-plus --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.quota.plan, "go-plus");
    assert.strictEqual(d.quota.model_caps["step-5"], 65);
    true;
  '
}

@test "sync: report falls back to opencode provider rates for models absent from opencode-go" {
  cache_file="$BATS_TEST_TMPDIR/custom-cache.json"
  run env SHIM_LOG="$BATS_TEST_TMPDIR/shim.log" HARNESS_TELEMETRY_FETCH_SHIM="$FETCH_SHIM" \
    node "$TELEMETRY" --sync --cache-file "$cache_file"
  assert_status 0
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_opencode_only",
      "agent": "coder",
      "model": "opencode-only-model",
      "cost": 0,
      "message_cost": null,
      "tokens": {
        "input": 1000000,
        "output": 1000000,
        "reasoning": 0,
        "cache_read": 1000000,
        "cache_write": 1000000
      }
    }
  ]
}
JSON
  build_fixture
  run env SHIM_LOG="$BATS_TEST_TMPDIR/shim.log" HARNESS_TELEMETRY_FETCH_SHIM="$FETCH_SHIM" \
    node "$TELEMETRY" --data-dir "$DATA_DIR" --cache-file "$cache_file" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    // opencode provider rates: 0.2 + 0.8 + 0.01 + 0.02 = $1.03.
    assert.ok(approx(d.quota.estimated_cost_usd, 1.03, 0.0001));
    // No cap for opencode-only-model: quota burn is unavailable, while the
    // subscription-price ratio is labeled separately as plan_value_x.
    assert.strictEqual(d.quota.burn_percent, "N/A");
    assert.strictEqual(d.quota.model_usage["opencode-only-model"].burn_percent, "N/A");
    assert.ok(approx(d.quota.plan_value_x, 0.103, 0.001));
    true;
  '
}

@test "sync: --sync offline failure exits 0 with fallback; reports use bundled defaults" {
  cache_file="$BATS_TEST_TMPDIR/offline-cache.json"
  run env SHIM_MODE=fail HARNESS_TELEMETRY_FETCH_SHIM="$FETCH_SHIM" \
    node "$TELEMETRY" --sync --cache-file "$cache_file"
  assert_status 0
  printf '%s' "$output" | grep -qiE "offline|fallback" || {
    echo "expected offline/fallback message, got: $output" >&2
    return 1
  }
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_offline",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "cost": 0,
      "message_cost": null,
      "tokens": {
        "input": 1000000,
        "output": 500000,
        "reasoning": 500000,
        "cache_read": 2000000,
        "cache_write": 0
      }
    }
  ]
}
JSON
  build_fixture
  run node "$TELEMETRY" --data-dir "$DATA_DIR" \
    --cache-file "$BATS_TEST_TMPDIR/missing-cache.json" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.ok(approx(d.quota.estimated_cost_usd, 0.756, 0.000001));
    assert.strictEqual(d.quota.model_caps["step-5"], 15);
    true;
  '
}

@test "sync: corrupt cache file falls back to bundled defaults" {
  cache_file="$BATS_TEST_TMPDIR/corrupt-cache.json"
  printf 'not valid json\n' > "$cache_file"
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_corrupt",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "cost": 0,
      "message_cost": null,
      "tokens": {"input": 1000000, "output": 0, "reasoning": 0, "cache_read": 0, "cache_write": 0}
    }
  ]
}
JSON
  build_fixture
  run node "$TELEMETRY" --data-dir "$DATA_DIR" --cache-file "$cache_file" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.ok(approx(d.quota.estimated_cost_usd, 0.15, 0.000001));
    true;
  '
}

@test "sync: invalid console parse retains previous cache and reports fallback" {
  cache_file="$BATS_TEST_TMPDIR/keep-cache.json"
  run env SHIM_LOG="$BATS_TEST_TMPDIR/shim.log" \
    node "$TELEMETRY" --sync --cache-file "$cache_file"
  assert_status 0
  assert_file_exists "$cache_file"
  before="$(cat "$cache_file")"
  bad_html="$BATS_TEST_TMPDIR/bad-console.html"
  printf '<html><body><p>$10 per month</p><p>$40 per month</p></body></html>\n' > "$bad_html"
  run env SHIM_CONSOLE_HTML="$bad_html" SHIM_LOG="$BATS_TEST_TMPDIR/shim.log" \
    node "$TELEMETRY" --sync --cache-file "$cache_file"
  assert_status 0
  printf '%s' "$output" | grep -qiE "parse|fallback|retaining" || {
    echo "expected parse/fallback message, got: $output" >&2
    return 1
  }
  after="$(cat "$cache_file")"
  [ "$after" = "$before" ] || {
    echo "cache file changed despite invalid parse" >&2
    return 1
  }
}

@test "sync: cache write failure reports real error and exits nonzero" {
  blocked="$BATS_TEST_TMPDIR/blocked-parent"
  printf 'not a directory\n' > "$blocked"
  run node "$TELEMETRY" --sync --cache-file "$blocked/opencode/go-pricing-cache.json"
  [ "$status" -ne 0 ] || {
    echo "expected nonzero exit for cache write failure, output: $output" >&2
    return 1
  }
  assert_output_contains "Cache write failed"
}

@test "sync: incomplete rate candidate is skipped in favor of fallback and explicit zero is preserved" {
  cache_file="$BATS_TEST_TMPDIR/rate-fallback-cache.json"
  api_file="$BATS_TEST_TMPDIR/models-api.json"
  cat > "$api_file" <<'JSON'
{
  "opencode-go": {
    "models": {
      "step-5": {"cost": {"input": 1.1, "output": 2.2, "cache_read": 0.11}},
      "glm-5.3": {"cost": {"input": 2, "output": 4, "cache_read": 1, "cache_write": 0}}
    }
  },
  "opencode": {
    "models": {
      "step-5": {"cost": {"input": 3, "output": 4, "cache_read": 1, "cache_write": 0}},
      "glm-5.3": {"cost": {"input": 99, "output": 99, "cache_read": 99, "cache_write": 99}}
    }
  }
}
JSON
  run env SHIM_MODEL_API="$api_file" SHIM_LOG="$BATS_TEST_TMPDIR/shim.log" \
    node "$TELEMETRY" --sync --cache-file "$cache_file"
  assert_status 0
  json_expect "$cache_file" '
    const step5 = d.rates["opencode-go"]["step-5"];
    assert.ok(!("cache_write" in step5), "missing field must not be stored as zero");
    assert.ok(approx(step5.input, 1.1, 0.0001));
    assert.strictEqual(d.rates["opencode-go"]["glm-5.3"].cache_write, 0);
    true;
  '
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_fallback",
      "agent": "coder",
      "model": "step-5",
      "cost": 0,
      "message_cost": null,
      "tokens": {"input": 1000000, "output": 0, "reasoning": 0, "cache_read": 0, "cache_write": 0}
    },
    {
      "id": "ses_zero",
      "agent": "reviewer",
      "model": "glm-5.3",
      "cost": 0,
      "message_cost": null,
      "tokens": {"input": 0, "output": 0, "reasoning": 0, "cache_read": 0, "cache_write": 1000000}
    }
  ]
}
JSON
  build_fixture
  run node "$TELEMETRY" --data-dir "$DATA_DIR" --cache-file "$cache_file" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    // step-5 falls back to complete opencode rate (input $3/1M).
    assert.ok(approx(d.quota.model_usage["step-5"].cost_usd, 3.0, 0.0001));
    // glm-5.3 opencode-go has explicit zero cache_write; do not skip to 99.
    assert.ok(approx(d.quota.model_usage["glm-5.3"].cost_usd, 0, 0.000001));
    assert.ok(approx(d.quota.estimated_cost_usd, 3.0, 0.0001));
    true;
  '
}

@test "sync: incomplete rates with no complete fallback emit N/A cost" {
  cache_file="$BATS_TEST_TMPDIR/incomplete-cache.json"
  api_file="$BATS_TEST_TMPDIR/models-api-partial.json"
  cat > "$api_file" <<'JSON'
{
  "opencode-go": {
    "models": {
      "unknown-partial-model": {"cost": {"input": 1.5}}
    }
  }
}
JSON
  run env SHIM_MODEL_API="$api_file" SHIM_LOG="$BATS_TEST_TMPDIR/shim.log" \
    node "$TELEMETRY" --sync --cache-file "$cache_file"
  assert_status 0
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_partial",
      "agent": "coder",
      "model": "unknown-partial-model",
      "cost": 0,
      "message_cost": null,
      "tokens": {"input": 1000, "output": 100, "cache_read": 0, "cache_write": 0}
    }
  ]
}
JSON
  build_fixture
  run node "$TELEMETRY" --data-dir "$DATA_DIR" --cache-file "$cache_file" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.quota.estimated_cost_usd, "N/A");
    assert.strictEqual(d.quota.burn_percent, "N/A");
    assert.strictEqual(d.quota.model_usage["unknown-partial-model"].burn_percent, "N/A");
    true;
  '
}

@test "sync: default cache path falls back to HOME/.cache when XDG_CACHE_HOME is unset" {
  home_only="$BATS_TEST_TMPDIR/home-only"
  mkdir -p "$home_only"
  run env -u XDG_CACHE_HOME HOME="$home_only" SHIM_LOG="$BATS_TEST_TMPDIR/shim.log" \
    HARNESS_TELEMETRY_FETCH_SHIM="$FETCH_SHIM" \
    node "$TELEMETRY" --sync
  assert_status 0
  assert_file_exists "$home_only/.cache/opencode/go-pricing-cache.json"
}

@test "quota: message cost metadata is used when session cost is zero" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_msg_cost",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "cost": 0,
      "message_cost": 3.25,
      "tokens": {"input": 1000, "output": 100, "cache_read": 2000, "cache_write": 0}
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.ok(approx(d.quota.estimated_cost_usd, 3.25, 0.0001));
    assert.ok(approx(d.quota.burn_percent, 3.25, 0.01));
    assert.ok(approx(d.quota.model_usage["deepseek-v4.1-flash"].burn_percent, 3.25, 0.01));
    true;
  '
}

@test "secrets: OPENCODE_API_KEY is never printed and never stored in the cache" {
  secret="placeholder-not-a-real-key-0000"
  cache_file="$BATS_TEST_TMPDIR/secret-cache.json"
  shim_log="$BATS_TEST_TMPDIR/shim.log"
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_secret",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "cost": 0,
      "message_cost": null,
      "tokens": {"input": 1000, "output": 100, "cache_read": 2000, "cache_write": 0}
    }
  ]
}
JSON
  build_fixture
  run env OPENCODE_API_KEY="$secret" SHIM_LOG="$shim_log" \
    HARNESS_TELEMETRY_FETCH_SHIM="$FETCH_SHIM" \
    node "$TELEMETRY" --data-dir "$DATA_DIR" --cache-file "$cache_file" --json
  assert_status 0
  assert_output_not_contains "$secret"
  run env OPENCODE_API_KEY="$secret" SHIM_LOG="$shim_log" \
    HARNESS_TELEMETRY_FETCH_SHIM="$FETCH_SHIM" \
    node "$TELEMETRY" --data-dir "$DATA_DIR" --cache-file "$cache_file"
  assert_status 0
  assert_output_not_contains "$secret"
  run env OPENCODE_API_KEY="$secret" SHIM_LOG="$shim_log" \
    HARNESS_TELEMETRY_FETCH_SHIM="$FETCH_SHIM" \
    node "$TELEMETRY" --sync --cache-file "$cache_file"
  assert_status 0
  assert_output_not_contains "$secret"
  run grep -F "$secret" "$cache_file"
  assert_status 1
}

@test "allowance: no live usage request is made without OPENCODE_API_KEY" {
  shim_log="$BATS_TEST_TMPDIR/shim.log"
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_allowance",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "tokens": {"input": 100, "output": 10}
    }
  ]
}
JSON
  build_fixture
  run env SHIM_LOG="$shim_log" HARNESS_TELEMETRY_FETCH_SHIM="$FETCH_SHIM" \
    node "$TELEMETRY" --data-dir "$DATA_DIR" --json --allowance
  assert_status 0
  ! grep -q "/inference/go/v1/usage" "$shim_log" 2>/dev/null
}

@test "allowance: normal reports with OPENCODE_API_KEY make no usage request; --allowance opts in" {
  secret="placeholder-not-a-real-key-0000"
  shim_log="$BATS_TEST_TMPDIR/shim.log"
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_allowance",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "tokens": {"input": 100, "output": 10}
    }
  ]
}
JSON
  build_fixture
  run env OPENCODE_API_KEY="$secret" SHIM_LOG="$shim_log" \
    node "$TELEMETRY" --data-dir "$DATA_DIR" --json
  assert_status 0
  assert_output_not_contains "$secret"
  ! grep -q "/inference/go/v1/usage" "$shim_log" 2>/dev/null

  run env OPENCODE_API_KEY="$secret" SHIM_LOG="$shim_log" \
    node "$TELEMETRY" --data-dir "$DATA_DIR" --json --allowance
  assert_status 0
  assert_output_not_contains "$secret"
  grep -q "/inference/go/v1/usage" "$shim_log"
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.ok(d.allowance, "missing allowance block");
    assert.strictEqual(d.allowance.monthly.percent, 42);
    true;
  '
}

# ---------------------------------------------------------------------------
# 5. CLI flags and empty/missing data handling
# ---------------------------------------------------------------------------

@test "flags: default limit selects the 10 most recent root sessions" {
  {
    echo '{"sessions": ['
    for i in $(seq 1 12); do
      sep=","
      [ "$i" -eq 12 ] && sep=""
      n=$(printf '%02d' "$i")
      cat <<JSON
    {"id": "ses_r$n", "agent": "coder", "model": "deepseek-v4.1-flash",
     "tokens": {"input": 10, "output": 1},
     "time_created": $((1700000000000 + i * 1000)),
     "time_updated": $((1700000000000 + i * 1000))}$sep
JSON
    done
    echo ']}'
  } > "$SPEC"
  build_fixture
  run_cli --data-dir "$DATA_DIR" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.sessions.length, 10);
    const ids = d.sessions.map(s => s.session_id).sort();
    const expected = ["ses_r03","ses_r04","ses_r05","ses_r06","ses_r07","ses_r08","ses_r09","ses_r10","ses_r11","ses_r12"];
    assert.deepStrictEqual(ids, expected);
    true;
  '
}

@test "flags: --limit N caps the number of most recent root sessions" {
  {
    echo '{"sessions": ['
    for i in $(seq 1 12); do
      sep=","
      [ "$i" -eq 12 ] && sep=""
      n=$(printf '%02d' "$i")
      cat <<JSON
    {"id": "ses_r$n", "agent": "coder", "model": "deepseek-v4.1-flash",
     "tokens": {"input": 10, "output": 1},
     "time_created": $((1700000000000 + i * 1000)),
     "time_updated": $((1700000000000 + i * 1000))}$sep
JSON
    done
    echo ']}'
  } > "$SPEC"
  build_fixture
  run_cli --data-dir "$DATA_DIR" --json --limit 3
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.sessions.length, 3);
    const ids = d.sessions.map(s => s.session_id).sort();
    assert.deepStrictEqual(ids, ["ses_r10","ses_r11","ses_r12"]);
    true;
  '
}

@test "flags: --limit bounds DB work and excludes malformed unselected message rows" {
  {
    echo '{"sessions": ['
    for i in $(seq 1 12); do
      sep=","
      [ "$i" -eq 12 ] && sep=""
      n=$(printf '%02d' "$i")
      cat <<JSON
    {"id": "ses_r$n", "agent": "coder", "model": "deepseek-v4.1-flash",
     "tokens": {"input": 10, "output": 1},
     "time_created": $((1700000000000 + i * 1000)),
     "time_updated": $((1700000000000 + i * 1000))}$sep
JSON
    done
    echo ']}'
  } > "$SPEC"
  build_fixture
  python3 - "$DATA_DIR/opencode.db" <<'PY'
import sqlite3, sys
con = sqlite3.connect(sys.argv[1])
con.execute(
    "UPDATE session_message SET data = 'not valid json' WHERE session_id = 'ses_r01'"
)
con.commit()
con.close()
PY
  run_cli --data-dir "$DATA_DIR" --json --limit 3
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.sessions.length, 3);
    const ids = d.sessions.map(s => s.session_id).sort();
    assert.deepStrictEqual(ids, ["ses_r10","ses_r11","ses_r12"]);
    true;
  '
}

@test "storage: storage-only JSON data dir reports tokens, tools, subagents and cost" {
  storage_data="$BATS_TEST_TMPDIR/storage-data"
  mkdir -p "$storage_data"
  cp -R "$FIXTURE_DIR/storage" "$storage_data/storage"
  [ ! -e "$storage_data/opencode.db" ] || {
    echo "storage fixture unexpectedly has opencode.db" >&2
    return 1
  }
  run_cli --data-dir "$storage_data" --json
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.strictEqual(d.sessions.length, 3);
    const m = d.models.find(x => x.model === "deepseek-v4.1-flash");
    assert.ok(m, "missing deepseek model group");
    assert.strictEqual(m.uncached_input, 1200);
    assert.strictEqual(m.cache_write, 600);
    assert.strictEqual(m.cache_read, 3400);
    assert.strictEqual(m.output, 150);
    assert.strictEqual(m.reasoning, 30);
    const byId = id => d.sessions.find(s => s.session_id === id);
    const root = byId("ses_storage_root");
    assert.ok(root);
    assert.strictEqual(root.subagent_dispatches, 1);
    assert.strictEqual(root.tool_calls, 2);
    assert.strictEqual(root.tool_errors, 1);
    const child = byId("ses_storage_child");
    assert.ok(child);
    assert.strictEqual(child.tool_calls, 1);
    assert.ok(approx(d.quota.estimated_cost_usd, 0.0020082, 0.0000001));
    assert.ok(approx(d.quota.burn_percent, 0.000855, 0.000001));
    true;
  '

  run_cli --data-dir "$storage_data" --json --session ses_storage_root
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    const ids = d.sessions.map(s => s.session_id).sort();
    assert.deepStrictEqual(ids, ["ses_storage_child", "ses_storage_root"]);
    assert.ok(!d.models.find(x => x.model === "glm-5.3"));
    const m = d.models.find(x => x.model === "deepseek-v4.1-flash");
    assert.ok(m);
    assert.strictEqual(m.uncached_input, 1200);
    true;
  '
}

@test "runtime: node --json emits clean stdout and empty stderr" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_node_clean",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "tokens": {"input": 1000, "output": 100, "cache_read": 2000, "cache_write": 0}
    }
  ]
}
JSON
  build_fixture
  stderr_file="$BATS_TEST_TMPDIR/node-stderr.txt"
  run bash -c 'node "$1" --data-dir "$2" --json > "$3" 2> "$4"' _ \
    "$TELEMETRY" "$DATA_DIR" "$JSON_OUT" "$stderr_file"
  assert_status 0
  [ ! -s "$stderr_file" ] || {
    echo "expected empty stderr under node, got: $(cat "$stderr_file")" >&2
    return 1
  }
  json_expect "$JSON_OUT" '
    const m = d.models.find(x => x.model === "deepseek-v4.1-flash");
    assert.ok(m);
    assert.strictEqual(m.uncached_input, 1000);
    assert.strictEqual(m.cache_read, 2000);
    true;
  '
}

@test "runtime: bun invocation uses bun:sqlite and emits clean stdout and empty stderr" {
  command -v bun >/dev/null 2>&1 || skip "bun not installed"
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_bun",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "tokens": {"input": 1000, "output": 100, "cache_read": 2000, "cache_write": 0}
    }
  ]
}
JSON
  build_fixture
  stderr_file="$BATS_TEST_TMPDIR/bun-stderr.txt"
  run bash -c 'bun "$1" --data-dir "$2" --json > "$3" 2> "$4"' _ \
    "$TELEMETRY" "$DATA_DIR" "$JSON_OUT" "$stderr_file"
  assert_status 0
  [ ! -s "$stderr_file" ] || {
    echo "expected empty stderr under bun, got: $(cat "$stderr_file")" >&2
    return 1
  }
  json_expect "$JSON_OUT" '
    const m = d.models.find(x => x.model === "deepseek-v4.1-flash");
    assert.ok(m);
    assert.strictEqual(m.uncached_input, 1000);
    assert.strictEqual(m.cache_read, 2000);
    true;
  '
  # Confirm the Bun branch actually imports bun:sqlite, not node:sqlite.
  run grep -n "import('bun:sqlite')" "$TELEMETRY"
  assert_status 0
}

@test "flags: --session scopes to that session plus its descendants" {
  cat > "$SPEC" <<'JSON'
{
  "sessions": [
    {
      "id": "ses_keep_root",
      "agent": "orchestrator",
      "model": "deepseek-v4.1-flash",
      "tokens": {"input": 100, "output": 10}
    },
    {
      "id": "ses_keep_child",
      "parent_id": "ses_keep_root",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "tokens": {"input": 200, "output": 20}
    },
    {
      "id": "ses_other_root",
      "agent": "reviewer",
      "model": "glm-5.3",
      "tokens": {"input": 9999, "output": 99}
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR" --json --session ses_keep_root
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    const ids = d.sessions.map(s => s.session_id).sort();
    assert.deepStrictEqual(ids, ["ses_keep_child", "ses_keep_root"]);
    const m = d.models.find(x => x.model === "deepseek-v4.1-flash");
    assert.ok(m);
    assert.strictEqual(m.uncached_input, 300);
    const other = d.models.find(x => x.model === "glm-5.3");
    assert.ok(!other, "unrelated root session must be excluded");
    true;
  '
}

@test "flags: --since supports hour, day and ISO cutoffs on session time_created" {
  now_ms=$(node -e 'console.log(Date.now())')
  recent_ms=$((now_ms - 30 * 60 * 1000))
  old_ms=$((now_ms - 5 * 24 * 60 * 60 * 1000))
  iso_cutoff=$(node -e "console.log(new Date($now_ms - 3 * 24 * 60 * 60 * 1000).toISOString())")
  cat > "$SPEC" <<JSON
{
  "sessions": [
    {
      "id": "ses_old",
      "agent": "coder",
      "model": "deepseek-v4.1-flash",
      "tokens": {"input": 100, "output": 10},
      "time_created": $old_ms,
      "time_updated": $old_ms
    },
    {
      "id": "ses_recent",
      "agent": "orc",
      "model": "deepseek-v4.1-flash",
      "tokens": {"input": 200, "output": 20},
      "time_created": $recent_ms,
      "time_updated": $recent_ms
    }
  ]
}
JSON
  build_fixture
  run_cli --data-dir "$DATA_DIR" --json --since 1h
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.deepStrictEqual(d.sessions.map(s => s.session_id), ["ses_recent"]);
    true;
  '
  run_cli --data-dir "$DATA_DIR" --json --since 2d
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.deepStrictEqual(d.sessions.map(s => s.session_id), ["ses_recent"]);
    true;
  '
  run_cli --data-dir "$DATA_DIR" --json --since 10d
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    const ids = d.sessions.map(s => s.session_id).sort();
    assert.deepStrictEqual(ids, ["ses_old", "ses_recent"]);
    true;
  '
  run_cli --data-dir "$DATA_DIR" --json --since "$iso_cutoff"
  assert_status 0
  printf '%s' "$output" > "$JSON_OUT"
  json_expect "$JSON_OUT" '
    assert.deepStrictEqual(d.sessions.map(s => s.session_id), ["ses_recent"]);
    true;
  '
}

@test "flags: missing --data-dir exits 0 with an informative message" {
  missing="$BATS_TEST_TMPDIR/definitely-missing"
  run_cli --data-dir "$missing"
  assert_status 0
  printf '%s' "$output" | grep -qiE "not found|does not exist" || {
    echo "expected informative not-found message, got: $output" >&2
    return 1
  }
}

@test "flags: data dir with no sessions exits 0 with an informative message" {
  mkdir -p "$BATS_TEST_TMPDIR/empty-dir"
  run_cli --data-dir "$BATS_TEST_TMPDIR/empty-dir"
  assert_status 0
  printf '%s' "$output" | grep -qi "no sessions" || {
    echo "expected no-sessions message for empty dir, got: $output" >&2
    return 1
  }
  echo '{"sessions": []}' > "$SPEC"
  build_fixture
  run_cli --data-dir "$DATA_DIR"
  assert_status 0
  printf '%s' "$output" | grep -qi "no sessions" || {
    echo "expected no-sessions message for empty db, got: $output" >&2
    return 1
  }
}

# ---------------------------------------------------------------------------
# 6. Portability: no project-specific identifiers
# ---------------------------------------------------------------------------

@test "portability: harness-telemetry.mjs contains zero poetry-platform identifiers" {
  assert_file_exists "$TELEMETRY"
  run grep -qi "poetry-platform" "$TELEMETRY"
  assert_status 1
}

# ---------------------------------------------------------------------------
# 7. Makefile telemetry target
# ---------------------------------------------------------------------------

@test "makefile: telemetry target is phony and runs the CLI with TELEMETRY_ARGS" {
  run make -n -C "$REPO_ROOT" telemetry TELEMETRY_ARGS="--json --limit 2"
  assert_status 0
  assert_output_contains "scripts/harness-telemetry.mjs"
  assert_output_contains "--json --limit 2"
  run grep -E '^\.PHONY:.*[[:space:]]telemetry([[:space:]]|$)' "$REPO_ROOT/Makefile"
  assert_status 0
}

@test "makefile: telemetry-sync target is phony and runs the CLI with --sync and TELEMETRY_ARGS" {
  run make -n -C "$REPO_ROOT" telemetry-sync TELEMETRY_ARGS="--plan go-plus"
  assert_status 0
  assert_output_contains "scripts/harness-telemetry.mjs"
  assert_output_contains "--sync"
  assert_output_contains "--plan go-plus"
  run grep -E '^\.PHONY:.*[[:space:]]telemetry-sync([[:space:]]|$)' "$REPO_ROOT/Makefile"
  assert_status 0
}
