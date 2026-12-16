#!/usr/bin/env bash
#
# test-builtin-containment.sh — DIA-260831-h3i4 builtin containment gate.
#
# Asserts the native-agent / direct-coder-binding containment holds:
#   P1. agent.build / agent.plan / agent.scout are disabled:true in
#       .opencode/opencode.jsonc (explore/general disables retained).
#   P2. No tdd-cycle / test-package command blocks remain in opencode.jsonc
#       (F2: direct agent:coder bindings removed); arch-check /
#       code-ownership (architector, read-only) retained.
#   P2b. frontier.md carries no agent binding (falls back to the invoking
#       orchestrator; read-only, no ticket-gate bypass).
#   P3. ticket-gate.ts whitelist is ONLY the literal `scripts/tickets new`
#       invocation (F3: no natural-language substrings, no bookkeeping pair).
#   N1. No bare "meta-task" / "[meta-task]" entry remains in the whitelist
#       array (marker alone must NOT authorize engineering work).
#   N2. The orchestrator task allow-list admits no build/plan/scout lane.
#
# N3 (AGENTS.md §9 lists build/plan/scout) is deliberately NOT here: it is a
# duplicate of scripts/validate-agent-names.sh invariant 2, which parses the
# §9 Internal-name column (DIA-261112-exon W2-A2).
#
# Run: bash scripts/test-builtin-containment.sh
# Wired into `make test-config` (DIA-260831-h3i4) — must exit 0.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# BUILTIN_CONTAINMENT_CONFIG is the hermetic-test seam (F-06); the live gate
# always reads the project config.
OPENCODE="${BUILTIN_CONTAINMENT_CONFIG:-$ROOT/.opencode/opencode.jsonc}"
GATE="$ROOT/.opencode/plugins/lib/ticket-gate.ts"

fail=0
pass() { echo "PASS: $1"; }
fail_check() { echo "FAIL: $1"; fail=1; }

# --- P1/P2/N2 via python3 JSONC parse (comment-aware, string-safe) ---
if ! command -v python3 >/dev/null 2>&1; then
  echo "FAIL: python3 is required." >&2
  exit 2
fi

PY_OUT="$(python3 - "$OPENCODE" <<'PYEOF'
import json, sys

def strip_jsonc(src):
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
        if c == ",":
            j = i+1
            while j < n and src[j].isspace(): j += 1
            if j < n and src[j] in "}]":
                i += 1
                continue
        out.append(c)
        i += 1
    return "".join(out)

cfg = json.loads(strip_jsonc(open(sys.argv[1]).read()))
# Native V2 `agents` ONLY (DIA-261119-yuv6 F-08): the V1 `agent` spelling is
# rejected, never dual-read. Containment must be proven on the shape the runtime
# actually honours - a V1 block is dead config that only LOOKS like a disable
# (the V1 key was `disable`, so `disabled: true` was silently ignored).
if "agent" in cfg:
    print("FAIL: V1 root key 'agent' in %s - native V2 key is 'agents'" % sys.argv[1], file=sys.stderr)
    sys.exit(1)
agents = cfg.get("agents")
if not isinstance(agents, dict) or not agents:
    print("FAIL: no native V2 'agents' block in %s" % sys.argv[1], file=sys.stderr)
    sys.exit(1)
for name in ("build", "plan", "scout", "explore", "general"):
    print("disabled:%s:%s" % (name, (agents.get(name) or {}).get("disabled") is True))
# Orchestrator subagent allow-list: the V2 `permissions` ruleset (action
# subagent) resolved by last-match. No V1 `permission.task` fallback (F-08): a
# V1 map would not be honoured by the runtime and must not satisfy containment.
orchestrator = agents.get("orchestrator") or {}
ruleset = orchestrator.get("permissions")
if not isinstance(ruleset, list):
    print("FAIL: agents.orchestrator.permissions is not the native V2 ruleset in %s" % sys.argv[1], file=sys.stderr)
    sys.exit(1)


def resolve(target):
    effect = None
    for rule in ruleset:
        if not isinstance(rule, dict) or rule.get("action") not in ("subagent", "*"):
            continue
        if rule.get("resource") in (target, "*"):
            effect = rule.get("effect")
    return effect


admits = [t for t in ("build", "plan", "scout") if resolve(t) == "allow"]
print("admits-native:%s" % (",".join(admits) if admits else "none"))
# Native V2 root key is `commands` (DIA-261119-yuv6 F-07); the V1 spelling is
# reported so the shell check below fails instead of silently reading {}.
cmds = cfg.get("commands") or {}
print("v1-root-command:%s" % ("command" in cfg))
print("has-tdd-cycle:%s" % ("tdd-cycle" in cmds))
print("has-test-package:%s" % ("test-package" in cmds))
print("has-arch-check:%s" % ("arch-check" in cmds))
print("has-code-ownership:%s" % ("code-ownership" in cmds))
PYEOF
)"
echo "$PY_OUT" | while IFS= read -r line; do echo "  info: $line"; done

for name in build plan scout explore general; do
  if echo "$PY_OUT" | grep -Fq "disabled:$name:True"; then
    pass "P1 agent.$name disabled:true"
  else
    fail_check "P1 agent.$name NOT disabled:true"
  fi
done

if echo "$PY_OUT" | grep -Fq "admits-native:none"; then
  pass "N2 orchestrator task allow-list admits no build/plan/scout"
else
  fail_check "N2 orchestrator task allow-list admits a native lane"
fi

if echo "$PY_OUT" | grep -Fq "v1-root-command:False"; then
  pass "P2 root command key is the native V2 'commands'"
else
  fail_check "P2 root key is the V1 'command' (native V2 key is 'commands')"
fi

if echo "$PY_OUT" | grep -Fq "has-tdd-cycle:False"; then
  pass "P2 tdd-cycle command block removed from opencode.jsonc"
else
  fail_check "P2 tdd-cycle command block still present in opencode.jsonc"
fi

if echo "$PY_OUT" | grep -Fq "has-test-package:False"; then
  pass "P2 test-package command block removed from opencode.jsonc"
else
  fail_check "P2 test-package command block still present in opencode.jsonc"
fi

if echo "$PY_OUT" | grep -Fq "has-arch-check:True" && echo "$PY_OUT" | grep -Fq "has-code-ownership:True"; then
  pass "P2 arch-check / code-ownership commands retained"
else
  fail_check "P2 arch-check / code-ownership commands missing"
fi

# --- P2b: frontier.md carries no agent binding ---
for cmd in frontier; do
  if grep -Eq "^agent:" "$ROOT/.opencode/commands/$cmd.md"; then
    fail_check "P2b $cmd.md still carries an agent binding"
  else
    pass "P2b $cmd.md has no agent binding (invoking-agent fallback)"
  fi
done

# --- P3/N1: whitelist declaration line only (not comments below it) ---
WLIT="$(grep -F 'META_TASK_WHITELIST = ' "$GATE" | head -1)"
if grep -Fq '"scripts/tickets new"' <<<"$WLIT"; then
  pass "P3 whitelist holds the literal 'scripts/tickets new' invocation"
else
  fail_check "P3 whitelist missing 'scripts/tickets new'"
fi

# F3: exactly one whitelisted signal - no natural-language substrings, no
# bookkeeping pair in the array. The bookkeeping + closed-ticket pair is
# accepted by the meta-task carve-out itself (fieldHasShape at
# lib/ticket-gate.ts:260-263, called from isMetaTaskBypass at 279-287), never
# by a whitelist entry.
if [ "$(grep -oE '"[^"]+"' <<<"$WLIT" | wc -l)" -eq 1 ]; then
  pass "P3 whitelist holds exactly one signal"
else
  fail_check "P3 whitelist holds more than one signal"
fi

if grep -Fq '"meta-task"' <<<"$WLIT" || grep -Fq '"[meta-task]"' <<<"$WLIT"; then
  fail_check "N1 bare meta-task marker still in whitelist array"
else
  pass "N1 no bare meta-task marker in whitelist array"
fi

# --- N3 (AGENTS.md §9 rows: build/plan/scout) is NOT checked here ---
# The §9 lockstep for those three names is owned by scripts/validate-agent-names.sh
# invariant 2 ("every S2∪S3-declared name appears in §9"): build/plan/scout are
# `agent` keys in .opencode/opencode.jsonc (S2), so dropping any §9 row hard-fails
# that validator - on the PARSED Internal-name column, not on whole-file backtick
# text. Duplicating it here (DIA-261112-exon W2-A2 dedup) added no coverage.

if [ "$fail" -ne 0 ]; then
  echo "FAIL: builtin containment gate failed." >&2
  exit 1
fi
echo "ok: builtin containment holds (DIA-260831-h3i4)"
