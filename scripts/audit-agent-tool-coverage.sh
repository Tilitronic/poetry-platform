#!/usr/bin/env bash
# Audits OpenCode agent x tool permission coverage and surfaces tools NOT
# explicitly covered by permission rules.
#
# WHY this gate exists (DIA-066): in the OpenCode v1 permission model, unlisted
# tools fall through to the global permission block -> permissive default-allow.
# A write-capable tool that is unlisted from every agent's effective coverage
# (global rules UNION agent rules) is a silent write-exposure hole: it ships
# the moment a plugin registers a new tool. This script is the deterministic
# pre-runtime cross-reference gate that catches that drift.
#
# Hybrid enumeration (design.md Decision 1):
#   - Static JSONC parse (python3) of the config's global + per-agent
#     permission blocks -> file:line source locations.
#   - Runtime census (dual-shape, DIA-261119-tnx5): `opencode debug agents`
#     (opencode 2.x JSON agent records) is probed first; when it is
#     unavailable (opencode 1.x) the probe falls back to one `opencode debug
#     agent <first-alphabetical-agent>` invocation (resolved tools map).
#     Both shapes normalise to {"tools": {...}}, the tool universe a static
#     list cannot see (plugin/MCP-registered tools). The AUDIT_TOOL_CENSUS_FILE
#     env override stubs the census for hermetic tests. When neither shape
#     yields data the audit exits 2 (INFRA), never a silent pass.
#
# Effective coverage semantics (Decision 3): a tool is "covered" for agent X
# iff it appears in agent X's permission block OR the global permission block.
# Gaps = census universe - effective coverage.
# Agents flagged `"disabled": true` in the V2 `agents` block are not live
# agents, so they are skipped entirely: no rows, and not counted in the
# "N agents audited" summary. V1 `agent` entries ignore `disabled` (V1 spelled
# the switch `disable`) and are always audited.
#
# Severity tiering (Decision 6 — resolved ruling): gaps split into:
#   HARD (exit 1): unlisted WRITE-CAPABLE tool (canonical list below) missing
#                  from every agent's effective coverage.
#   WARN (exit 0): all other unlisted default-allow tools.
#
# Exit codes (Decision 2):
#   0  run completed, no HARD (write-capable) gaps found (WARNs do not fail)
#   1  HARD (write-capable) gap found OR malformed JSONC (config defect) OR
#      the reviewer network invariant failed (DIA-260929-yanz / DIA-261216-lird:
#      reviewer must have no network tool and the OMO reviewer preset mcps must
#      be empty)
#   2  INFRA error (no `opencode`, no `python3`, no default model, v2 schema
#      detected, missing config file)
#
# Stream contract (matches scripts/validate-agent-names.sh):
#   FAIL:/WARN:  -> stderr
#   ok:          -> stdout
#   final summary -> stdout: "N agents audited, M gaps, K warnings"
#
# Env overrides (hermetic test seams):
#   AUDIT_TOOL_CENSUS_FILE      path to JSON {"tools": {toolId: enabled}}
#                               (stubs the runtime census — tests never need a
#                               live `opencode` install)
#   AUDIT_WRITE_CAPABLE_TOOLS   space-delimited override of the canonical
#                               write-capable tool list (tests)
set -euo pipefail

CONFIG_FILE="${1:-.opencode/opencode.jsonc}"

# ---------------------------------------------------------------------------
# INFRA gates (exit 2). Decision 2: exit 2 = "the validator's own environment
# is broken — cannot run the check at all".
# ---------------------------------------------------------------------------
if [ ! -f "$CONFIG_FILE" ]; then
  echo "error: config file not found: $CONFIG_FILE" >&2
  exit 2
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "error: python3 is required to parse JSONC configs." >&2
  exit 2
fi

# The runtime census is only needed when AUDIT_TOOL_CENSUS_FILE is NOT set
# (hermetic test mode skips the live opencode requirement entirely).
if [ -z "${AUDIT_TOOL_CENSUS_FILE:-}" ]; then
  if ! command -v opencode >/dev/null 2>&1; then
    echo "error: opencode binary not found in PATH; install opencode or set AUDIT_TOOL_CENSUS_FILE" >&2
    exit 2
  fi
fi

# Canonical write-capable tool list (Decision 6) is owned by crossref.py below
# (AUDIT_WRITE_CAPABLE_TOOLS env override is read there directly) — the Python
# copy is the single source of truth; no bash-level duplicate.

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

# ---------------------------------------------------------------------------
# T1/T2: static JSONC parse (python3) -> emit machine-readable coverage JSON.
# Python exit codes:
#   0  parse ok, output JSON on stdout
#   1  malformed JSONC (HARD — config defect)
#   2  no permission structure found in either generation (INFRA: cannot audit)
# Both schema generations are read (DIA-261119-yuv6): V2 `agents` + ordered
# `permissions` rulesets first, the deprecated V1 `agent` + `permission` maps as
# the fallback. Coverage is the set of ACTION/tool names the ruleset mentions;
# a configured catch-all allow rule keeps the legacy blanket-WARN path so a
# "everything is allowed anyway" config cannot masquerade as full coverage.
# ---------------------------------------------------------------------------
cat > "$workdir/parse.py" <<'PYEOF'
import json
import sys


def strip_jsonc(src):
    """Char-level JSONC comment/trailing-comma stripper (mirrors
    validate-opencode-config.sh). Comments are removed only outside string
    literals; URLs (https://...) survive because '/' inside a string never
    enters comment-scanning."""
    out = []
    i = 0
    n = len(src)
    in_string = None
    while i < n:
        c = src[i]
        nxt = src[i + 1] if i + 1 < n else ""
        if in_string:
            out.append(c)
            if c == "\\":
                i += 1
                if i < n:
                    out.append(src[i])
            elif c == in_string:
                in_string = None
            i += 1
            continue
        if c in "\"'":
            in_string = c
            out.append(c)
            i += 1
            continue
        if c == "/" and nxt == "/":
            while i < n and src[i] != "\n":
                i += 1
            continue
        if c == "/" and nxt == "*":
            i += 2
            while i + 1 < n and not (src[i] == "*" and src[i + 1] == "/"):
                i += 1
            i += 2
            continue
        if c == ",":
            j = i + 1
            while j < n and src[j].isspace():
                j += 1
            if j < n and src[j] in "}]":
                i += 1
                continue
        out.append(c)
        i += 1
    return "".join(out)


def find_line(src, target, start=0):
    """Return the 1-based line of the first occurrence of target in src at or
    after index start, else -1. Used for file:line reporting of the agent
    block that owns a gap."""
    idx = src.find(target, start)
    if idx < 0:
        return -1
    return src.count("\n", 0, idx) + 1


def coverage(perm):
    """Normalise a V1 permission value or a V2 ruleset to (tools, blanket, value).

    tools   - the action/tool names this source mentions. Presence is what the
              cross-reference counts as "covered", regardless of the verdict
              (a deliberate deny is coverage: somebody addressed the tool).
    blanket - a catch-all grant that makes per-tool coverage meaningless: the
              V1 flat string form (container profile) or the V2 spelling
              {action: "*", resource: "*", effect: "allow"}. Reported as its
              own WARN path instead of pretending every tool is covered.
    value   - the blanket verdict, for the WARN line.
    """
    if isinstance(perm, str):
        return [], True, perm
    if isinstance(perm, dict):
        return sorted(perm.keys()), False, None
    if isinstance(perm, list):
        tools = set()
        blanket = False
        value = None
        for rule in perm:
            if not isinstance(rule, dict):
                continue
            action = rule.get("action")
            if not action:
                continue
            tools.add(str(action))
            if action == "*" and rule.get("resource") == "*":
                blanket = True
                value = rule.get("effect")
        return sorted(tools), blanket, value
    return [], False, None


def main():
    path = sys.argv[1]
    with open(path) as f:
        src = f.read()
    stripped = strip_jsonc(src)
    data = json.loads(stripped)  # raises -> malformed JSONC (exit 1)

    # Agents block: V2 `agents` first, then the deprecated V1 `agent`. The
    # winning key is retained (`agents_key`): the disabled-agent skip below is
    # V2-only, so the filter must know which generation it read.
    agents_key = "agents"
    agents_block = data.get("agents")
    if not isinstance(agents_block, dict):
        agents_key = "agent"
        agents_block = data.get("agent")
    if not isinstance(agents_block, dict):
        agents_block = {}

    # Global permission source: V2 `permissions` ruleset first, then the
    # deprecated V1 `permission` map/scalar.
    global_perm = data.get("permissions")
    global_key = '"permissions"'
    if not isinstance(global_perm, (dict, list, str)):
        global_perm = data.get("permission")
        global_key = '"permission"'

    # Fail closed: a config naming NEITHER schema form (a renamed key, an empty
    # read) would audit as "0 agents, 0 gaps" - the silent pass this gate
    # exists to prevent. A PRESENT but empty agents block is a deliberate
    # statement, not drift, so presence (not truthiness) is what is checked.
    if "agents" not in data and "agent" not in data and not isinstance(global_perm, (dict, list, str)):
        print("error: no permission structure found (neither permissions/permission nor agents/agent)", file=sys.stderr)
        sys.exit(2)

    out = {
        "global": None,
        "agents": [],
        "first_alphabetical": None,
    }

    tools, blanket, value = coverage(global_perm)
    if blanket:
        # Scalar / catch-all grant (container profile): separate exposure mode.
        out["global"] = {
            "blanket": True,
            "value": value,
            "line": find_line(stripped, global_key),
        }
    elif tools:
        out["global"] = {
            "tools": tools,
            "line": find_line(stripped, global_key),
            "blanket": False,
        }
    # missing global permission -> no global rules (treated as empty dict)

    # Skip agents carrying a literal `"disabled": true` (V2 only - V1 spelled
    # the switch `disable`, so a V1 `disabled` key was inert and that entry was
    # a LIVE agent): the runtime drops disabled V2 agents from the live list
    # (see .opencode/scripts/lib/jsonc-parse.js), so their permissions are not an
    # exposure surface. Fail closed - the skip keys on that VALUE only, never on
    # an absent permission block, so a live agent that lost its rules is still
    # audited (and still FAILs).
    agent_names = [
        name
        for name in sorted(agents_block.keys())
        if not (
            agents_key == "agents"
            and isinstance(agents_block[name], dict)
            and agents_block[name].get("disabled") is True
        )
    ]
    for name in agent_names:
        entry = agents_block[name]
        if not isinstance(entry, dict):
            entry = {}
        perm = entry.get("permissions")
        perm_key = '"permissions"'
        if not isinstance(perm, (dict, list, str)):
            perm = entry.get("permission")
            perm_key = '"permission"'
        block = {"name": name}
        # locate this agent's permission key line: search for the agent key
        # first, then the first permission key after it. All lookups use the
        # comment-stripped `stripped` so indices stay in one coordinate space
        # (raw `src` includes comment lines that would skew the start index).
        agent_idx = stripped.find('"%s"' % name)
        agent_key_line = find_line(stripped, '"%s"' % name)
        perm_line = find_line(stripped, perm_key, agent_idx)
        tools, blanket, value = coverage(perm)
        if blanket:
            block["blanket"] = True
            block["value"] = value
            block["line"] = perm_line if perm_line > 0 else agent_key_line
        else:
            # no permission block -> no agent rules (effective = global only)
            block["tools"] = tools
            block["line"] = perm_line if perm_line > 0 else agent_key_line
            block["blanket"] = False
        out["agents"].append(block)

    out["first_alphabetical"] = agent_names[0] if agent_names else None
    print(json.dumps(out))


if __name__ == "__main__":
    main()
PYEOF

set +e
python3 "$workdir/parse.py" "$CONFIG_FILE" > "$workdir/coverage.json" 2> "$workdir/parse.err"
parse_rc=$?
set -e
if [ "$parse_rc" -ne 0 ]; then
  if [ "$parse_rc" -eq 2 ]; then
    cat "$workdir/parse.err" >&2
    exit 2
  fi
  echo "FAIL: cannot parse JSONC $CONFIG_FILE: $(tr '\n' ' ' < "$workdir/parse.err" | cut -c1-200)" >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# T3: runtime census. AUDIT_TOOL_CENSUS_FILE (hermetic test mode) or the
# dual-shape live probe: `opencode debug agents` first (opencode 2.x), then
# `opencode debug agent <first-alphabetical-agent>` (opencode 1.x).
# ---------------------------------------------------------------------------
cat > "$workdir/normalize-census.py" <<'PYEOF'
import json
import sys

# Normalise either CLI census shape to the internal {"tools": {...}} form the
# cross-reference consumes, so the checks below stay shape-agnostic:
#   V1 `opencode debug agent <name>`  -> resolved tools map (identity).
#   V2 `opencode debug agents`        -> JSON agent records; per-agent
#     capability is derived from the ordered permissions entries
#     (action/resource/effect): an action counts for that agent unless the
#     matching rule denies it. The tool universe is the union over agents.
try:
    data = json.load(open(sys.argv[1]))
except (json.JSONDecodeError, OSError):
    sys.exit(1)

if isinstance(data, dict) and isinstance(data.get("tools"), dict):
    tools = data["tools"]
elif isinstance(data, list) or (isinstance(data, dict) and "id" in data):
    records = data if isinstance(data, list) else [data]
    tools = {}
    for record in records:
        if not isinstance(record, dict):
            continue
        capability = {
            entry.get("action")
            for entry in record.get("permissions") or []
            if isinstance(entry, dict)
            and entry.get("action")
            and entry.get("effect") != "deny"
        }
        for action in capability:
            tools[action] = True
else:
    sys.exit(1)

print(json.dumps({"tools": tools}))
PYEOF

# census_from <raw-file>: normalise raw CLI output into census.json and fail
# when it carries no tool data (an available but uninformative CLI must not
# become a silent pass).
census_from() {
  python3 "$workdir/normalize-census.py" "$1" > "$workdir/census.json" 2>/dev/null || return 1
  python3 -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1])).get("tools") else 1)' "$workdir/census.json"
}

if [ -n "${AUDIT_TOOL_CENSUS_FILE:-}" ]; then
  if [ ! -e "$AUDIT_TOOL_CENSUS_FILE" ]; then
    echo "error: AUDIT_TOOL_CENSUS_FILE not found: $AUDIT_TOOL_CENSUS_FILE" >&2
    exit 2
  fi
  cp "$AUDIT_TOOL_CENSUS_FILE" "$workdir/census.json"
else
  FIRST_AGENT="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["first_alphabetical"] or "")' "$workdir/coverage.json")"
  if [ -z "$FIRST_AGENT" ]; then
    # No agents block. If the global block is blanket-form (container profile),
    # the blanket WARN still fires (T5) — run crossref with an empty census so
    # the exposure is reported. Otherwise there is nothing to cross-reference.
    if python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); g=d.get("global") or {}; sys.exit(0 if g.get("blanket") else 1)' "$workdir/coverage.json"; then
      printf '{"tools": {}}\n' > "$workdir/census.json"
    else
      # F-03 (DIA-261119-yuv6): no agents AND no global ruleset is the vacuous
      # pass this gate exists to prevent (a renamed/emptied agent block would
      # otherwise report "0 agents audited, 0 gaps" and exit 0). After the
      # disabled-agent filter a block can also be read correctly with zero live
      # entries left, so the message names that case too.
      echo "FAIL: $CONFIG_FILE: 0 enabled agents audited - no live agent entries remain (no agent block was read, or every entry is disabled), refusing to pass vacuously" >&2
      exit 1
    fi
  else
    census_ready=0
    if opencode debug agents > "$workdir/census.raw" 2> "$workdir/probe-plural.err" \
       && census_from "$workdir/census.raw"; then
      census_ready=1
    elif opencode debug agent "$FIRST_AGENT" > "$workdir/census.raw" 2> "$workdir/probe-singular.err" \
         && census_from "$workdir/census.raw"; then
      census_ready=1
    fi
    if [ "$census_ready" -ne 1 ]; then
      echo "error: no census data from opencode debug agents or opencode debug agent" >&2
      cat "$workdir/probe-plural.err" "$workdir/probe-singular.err" >&2
      exit 2
    fi
  fi
fi

# ---------------------------------------------------------------------------
# T4/T5: cross-reference + gap detection (python3 reads coverage + census).
# Emits the stream-contract report lines; exit status 0/1.
# ---------------------------------------------------------------------------
cat > "$workdir/crossref.py" <<'PYEOF'
import json
import os
import sys

CONFIG_FILE = sys.argv[1]
COVERAGE = json.load(open(sys.argv[2]))
try:
    CENSUS = json.load(open(sys.argv[3]))
except json.JSONDecodeError:
    # Empty census file (e.g. AUDIT_TOOL_CENSUS_FILE=/dev/null in the T1
    # verification path) means an empty tool universe — nothing to audit.
    # A non-empty but malformed census is an INFRA error (cannot run the
    # cross-reference at all).
    if open(sys.argv[3]).read().strip() == "":
        CENSUS = {"tools": {}}
    else:
        print(f"error: cannot parse tool census {sys.argv[3]}", file=sys.stderr)
        sys.exit(2)
WRITE_CAPABLE = set(
    os.environ.get("AUDIT_WRITE_CAPABLE_TOOLS",
                   # V2 action names only (DIA-261119-yuv6 F-05): the V1
                   # spellings write/bash/task are no longer tool names - they
                   # are leftover V1 keys, and the --v1-keys config gate rejects
                   # them. Listing them here would tier a dead spelling as a
                   # live write-capable tool.
                   "edit ast_grep_replace shell webfetch subagent "
                   "envsitter_set envsitter_delete envsitter_format "
                   "envsitter_reorder envsitter_unset envsitter_add "
                   "envsitter_copy").split()
)

# T3: tool universe = union of census tool IDs where enabled=true.
tools_map = CENSUS.get("tools", CENSUS) if isinstance(CENSUS, dict) else {}
universe = sorted(tid for tid, enabled in tools_map.items() if enabled is not False)

global_tools = set()
global_blanket = False
global_line = -1
if COVERAGE.get("global"):
    g = COVERAGE["global"]
    if g.get("blanket"):
        global_blanket = True
        global_line = g.get("line", -1)
    else:
        global_tools = set(g.get("tools", []))
        global_line = g.get("line", -1)

# Decision 6 severity tiering (resolved ruling): a write-capable tool is HARD
# only when it is missing from EVERY agent's effective coverage — i.e. nobody
# in the config has addressed it at all (default-allow everywhere). Tools
# covered by at least one agent (or globally) are deliberate, so agents that
# still miss them get WARN, never HARD. This is what keeps `make test-config`
# green despite ~440 non-write-capable unlisted default-allow tools.
union_coverage = set(global_tools)
for agent in COVERAGE["agents"]:
    if not agent.get("blanket"):
        union_coverage |= set(agent.get("tools", []))
universally_uncovered = set(universe) - union_coverage

hard_gaps = 0
warnings = 0
agents_audited = 0

for agent in COVERAGE["agents"]:
    name = agent["name"]
    line = agent.get("line", -1)
    if agent.get("blanket"):
        # T5: blanket form — WARN with unlisted-by-name count, no per-tool
        # enumeration against the blanket.
        warnings += 1
        print(f"WARN: {CONFIG_FILE}:{line} blanket permission={agent.get('value', '?')} — {len(universe)} tools unlisted-by-name", file=sys.stderr)
        agents_audited += 1
        continue
    covered = global_tools | set(agent.get("tools", []))
    agent_hard = 0
    for tool in universe:
        if tool in covered:
            continue
        if tool in WRITE_CAPABLE and tool in universally_uncovered:
            hard_gaps += 1
            agent_hard += 1
            print(f"FAIL: {CONFIG_FILE}:{line} agent={name} tool={tool} default=allow severity=HARD", file=sys.stderr)
        else:
            warnings += 1
            print(f"WARN: {CONFIG_FILE}:{line} agent={name} tool={tool} default=allow severity=WARN", file=sys.stderr)
    if agent_hard == 0:
        n_covered = len([t for t in universe if t in covered])
        print(f"ok: agent={name} {n_covered} tools covered, 0 hard gaps")
    agents_audited += 1

# Global blanket form (docker profile): separate exposure mode, WARN only.
if global_blanket:
    warnings += 1
    print(f"WARN: {CONFIG_FILE}:{global_line} blanket permission={COVERAGE['global'].get('value', '?')} — {len(universe)} tools unlisted-by-name", file=sys.stderr)

print(f"{agents_audited} agents audited, {hard_gaps} gaps, {warnings} warnings")

# F-03 (DIA-261119-yuv6): zero agents audited is a FAIL, not a silent pass - a
# config whose agent block was renamed/emptied would otherwise report
# "0 agents audited, 0 gaps" and look green. The one deliberate exception is the
# global blanket form (container profile): it reports its own exposure WARN, so
# the run is not vacuous even with no per-agent rows.
if agents_audited == 0 and not global_blanket:
    print(
        f"FAIL: {CONFIG_FILE}: 0 enabled agents audited - no live agent entries remain "
        "(no agent block was read, or every entry is disabled), refusing to pass vacuously",
        file=sys.stderr,
    )
    sys.exit(1)
sys.exit(1 if hard_gaps > 0 else 0)
PYEOF

set +e
python3 "$workdir/crossref.py" "$CONFIG_FILE" "$workdir/coverage.json" "$workdir/census.json"
xref_rc=$?
set -e
if [ "$xref_rc" -eq 2 ]; then exit 2; fi
if [ "$xref_rc" -ne 0 ]; then exit 1; fi

# ---------------------------------------------------------------------------
# DIA-261216-lird / DIA-260929-yanz invariant: the reviewer lane (including
# its ROLE: audit mode) is repo-truth only. Its effective permissions must
# deny every network surface (webfetch, websearch, fetch-source, context7_*,
# gh_grep_*) including any root policies allow applied after agent rules, and
# the OMO config's reviewer preset seat must declare mcps: []. Fails exit 1
# if a policy or preset could re-grant network/MCP access to reviewer.
# Runs only when the audited config defines a reviewer agent (hermetic
# fixtures without reviewer stay unchanged); when reviewer exists, a missing
# OMO config fails loudly (cannot verify the preset seat).
# ---------------------------------------------------------------------------
CONFIG_DIR="$(cd "$(dirname "$CONFIG_FILE")" && pwd)"
if [ "$(basename "$CONFIG_DIR")" = ".opencode" ]; then
  # Live layout: <repo-root>/.opencode/opencode.jsonc -> resolve the sibling
  # OMO config from the repo root instead of trusting a nested fallback.
  DEFAULT_SLIM_CONFIG="$(dirname "$CONFIG_DIR")/.opencode/oh-my-opencode-slim.jsonc"
else
  DEFAULT_SLIM_CONFIG="$CONFIG_DIR/oh-my-opencode-slim.jsonc"
fi
SLIM_CONFIG="${OMO_SLIM_CONFIG:-$DEFAULT_SLIM_CONFIG}"
set +e
python3 - "$CONFIG_FILE" "$SLIM_CONFIG" <<'PYEOF'
import json
import os
import sys


def strip_jsonc(src):
    """Char-level JSONC comment/trailing-comma stripper (string-aware)."""
    out = []
    i = 0
    n = len(src)
    in_string = None
    while i < n:
        c = src[i]
        nxt = src[i + 1] if i + 1 < n else ""
        if in_string:
            out.append(c)
            if c == "\\":
                i += 1
                if i < n:
                    out.append(src[i])
            elif c == in_string:
                in_string = None
            i += 1
            continue
        if c in "\"'":
            in_string = c
            out.append(c)
            i += 1
            continue
        if c == "/" and nxt == "/":
            while i < n and src[i] != "\n":
                i += 1
            continue
        if c == "/" and nxt == "*":
            i += 2
            while i + 1 < n and not (src[i] == "*" and src[i + 1] == "/"):
                i += 1
            i += 2
            continue
        if c == ",":
            j = i + 1
            while j < n and src[j].isspace():
                j += 1
            if j < n and src[j] in "}]":
                i += 1
                continue
        out.append(c)
        i += 1
    return "".join(out)


def wildcard_matcher(pattern, value):
    import re

    escaped = []
    for ch in str(pattern):
        if ch.isalnum() or ch in "_-":
            escaped.append(ch)
        elif ch == "*":
            escaped.append(".*")
        elif ch == "?":
            escaped.append(".")
        else:
            escaped.append("\\" + ch)
    return re.fullmatch("".join(escaped), str(value)) is not None


def normalise_rules(perms):
    if isinstance(perms, list):
        return [r for r in perms if isinstance(r, dict)]
    if isinstance(perms, dict):
        return [
            {"action": k, "resource": "*", "effect": v}
            for k, v in perms.items()
        ]
    return []


def effective_effect(rules, tool):
    effect = "allow"
    for rule in rules:
        if wildcard_matcher(rule.get("action", ""), tool) and wildcard_matcher(
            rule.get("resource", ""), "*"
        ):
            effect = rule.get("effect", effect)
    return effect


def main():
    config_path, slim_path = sys.argv[1], sys.argv[2]
    with open(config_path, encoding="utf-8") as fh:
        data = json.loads(strip_jsonc(fh.read()))
    agents = data.get("agents")
    if not isinstance(agents, dict):
        agents = data.get("agent")
    if not isinstance(agents, dict) or not isinstance(agents.get("reviewer"), dict):
        return 0

    global_rules = normalise_rules(
        data.get("permissions")
        if isinstance(data.get("permissions"), (list, dict))
        else data.get("permission")
    )
    reviewer_entry = agents["reviewer"]
    agent_rules = normalise_rules(
        reviewer_entry.get("permissions")
        if isinstance(reviewer_entry.get("permissions"), (list, dict))
        else reviewer_entry.get("permission")
    )
    effective_rules = global_rules + agent_rules
    bad = 0
    network_probes = (
        "webfetch",
        "websearch",
        "fetch-source",
        "context7_probe",
        "context7_docs",
        "gh_grep_probe",
    )
    for probe in network_probes:
        effect = effective_effect(effective_rules, probe)
        if effect != "deny":
            print(
                f"FAIL: reviewer network invariant: tool={probe} effective={effect} "
                "(must be deny; repo-truth-only review/audit lane, DIA-260929-yanz / DIA-261216-lird)",
                file=sys.stderr,
            )
            bad = 1
    for rule in effective_rules:
        action = str(rule.get("action", ""))
        is_network = action in ("webfetch", "websearch", "fetch-source") or action.startswith(
            ("context7_", "gh_grep_")
        )
        if rule.get("effect") == "allow" and is_network and effective_effect(effective_rules, action) != "deny":
            print(
                f"FAIL: reviewer network invariant: allow rule for network action '{action}' "
                "resolves allow (DIA-260929-yanz / DIA-261216-lird)",
                file=sys.stderr,
            )
            bad = 1

    # Root policies apply AFTER agent rules, so a policy allow can re-grant a
    # network tool that the reviewer's own map denied. Any allow targeting a
    # network action/MCP is a bypass.
    policies = data.get("policies")
    if isinstance(policies, list):
        for idx, policy in enumerate(policies):
            if not isinstance(policy, dict) or policy.get("effect") != "allow":
                continue
            policy_action = str(policy.get("action", ""))
            resource = str(policy.get("resource", ""))
            could_regrant = False
            if policy_action == "websearch.use":
                could_regrant = True
            elif policy_action == "tool.use":
                tool_pattern, sep, _ = resource.partition(":")
                if sep and any(
                    wildcard_matcher(tool_pattern, probe) for probe in network_probes
                ):
                    could_regrant = True
            elif policy_action == "mcp.use":
                mcp_pattern, sep, _ = resource.partition(":")
                if not sep:
                    mcp_pattern = resource
                if any(
                    wildcard_matcher(mcp_pattern, name)
                    for name in ("websearch", "context7", "gh_grep")
                ):
                    could_regrant = True
            if could_regrant:
                print(
                    f"FAIL: reviewer network invariant: root policies[{idx}] allow "
                    f"({policy_action}:{resource}) could re-grant network access after agent rules "
                    "(DIA-260929-yanz / DIA-261216-lird)",
                    file=sys.stderr,
                )
                bad = 1

    if not os.path.isfile(slim_path):
        print(
            f"FAIL: reviewer network invariant: OMO config missing at {slim_path} "
            "(resolved from repo root); cannot verify reviewer preset mcps "
            "(DIA-260929-yanz / DIA-261216-lird)",
            file=sys.stderr,
        )
        bad = 1
    else:
        with open(slim_path, encoding="utf-8") as fh:
            slim = json.loads(strip_jsonc(fh.read()))
        presets = slim.get("presets") or {}
        if isinstance(presets, dict):
            for preset_name, preset_block in presets.items():
                if not isinstance(preset_block, dict):
                    continue
                reviewer_seat = preset_block.get("reviewer")
                if not isinstance(reviewer_seat, dict):
                    continue
                mcps = reviewer_seat.get("mcps")
                if not isinstance(mcps, list) or len(mcps) != 0:
                    print(
                        f"FAIL: reviewer network invariant: preset '{preset_name}' reviewer.mcps "
                        f"must be [] (found {mcps!r}); MCP/network access re-added to reviewer "
                        "(DIA-260929-yanz / DIA-261216-lird)",
                        file=sys.stderr,
                    )
                    bad = 1

    if bad:
        return 1
    print("ok: reviewer network invariant: no network tool + reviewer preset mcps empty")
    return 0


if __name__ == "__main__":
    sys.exit(main())
PYEOF
inv_rc=$?
set -e
if [ "$inv_rc" -eq 2 ]; then exit 2; fi
if [ "$inv_rc" -ne 0 ]; then exit 1; fi
exit 0
