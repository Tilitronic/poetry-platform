#!/usr/bin/env bash
# Mechanical orchestrator-prompt drift checker (DIA-097). Reads the SINGLE
# hoisted orchestrator prompt (.opencode/oh-my-opencode-slim/orchestrator.md,
# DIA-261126-q9r9 / ADR 16) for REQUIRED delegation-rule markers and fails the
# config gate when any marker is missing. It also fails when either audited
# preset (mimo-balanced / openai-first-cost-balanced) reappears in
# .opencode/oh-my-opencode-slim.jsonc carrying an INLINE orchestrator.prompt:
# OMO 3.0.7 resolves inlinePrompt ?? filePrompt, so an inline copy silently
# overrides the md file and the marker check above would guard the wrong text.
# Runs from `make test-config`; SLIM_JSONC / ORCH_PROMPT_MD env overrides keep it
# hermetically testable against fixture trees (same pattern as
# validate-agent-names.sh's AGENTS_ROOT).
#
# ROUTING-LAYER AUDIT (DIA-261203-j8zz). The marker check above guards the
# delegation RULES; it cannot see the routing layer, where a lane body can sit
# in agents.<lane>.orchestratorPrompt (routing text is what the ORCHESTRATOR
# needs; a lane body is what the LANE needs), a routed lane can have no body
# file at all (silent generic fallback), and the FIXED_POINT contract can fork
# into a second block. The gate additionally fails when:
#   A1 routing completeness - a lane carrying agents.<lane>.orchestratorPrompt
#      is absent from the `## DELEGATION DIRECTORY` section of the prompt.
#   A2 routing-only shape - an orchestratorPrompt carries a markdown `#` header,
#      exceeds 3 lines, exceeds the routing byte cap (ROUTING_MAX_BYTES = 1200:
#      the longest live routing string is ~140 B, and line count alone does not
#      bound context cost - three ~2 KB lines cost as much as the full body this
#      gate exists to keep out), or lives preset-scoped under presets.<p>.<lane>
#      (preset switching then silently drops it).
#   A3 body-less lanes - a lane listed in DELEGATION DIRECTORY has no
#      non-blank <lane>.md in OMO_PROMPTS_DIR or AGENTS_DIR (a whitespace-only
#      body is not a body); designer / observer / code-navigator are exempt
#      (OMO ships their bodies).
#   A3f one body directory per lane - a listed lane has a body file in AT MOST
#      ONE of the two body directories. Two non-blank copies co-exist as a
#      latent defect: whichever channel wins, the losing copy is dead prompt
#      text that every other check still sees as live.
#   A4 one FIXED_POINT contract - no orchestratorPrompt mentions FIXED_POINT,
#      and `## Dispatch payload contract` appears exactly once across
#      orchestrator.md + orchestrator_append.md, whose copy carries a
#      FIXED_POINT: marker that SURVIVES stripping HTML comments and fenced
#      code blocks (a marker only in dead text gates nothing). The real file
#      keeps its markers in prose bullets and has zero fenced blocks.
#   A5 dead inline prompt - agents.<lane>.prompt, or a preset-scoped
#      presets.<p>.<lane>.prompt on a non-orchestrator lane, coexists with a
#      real body file. One copy is always dead, but which one depends on the
#      channel: a native .opencode/agents/<lane>.md body WINS and leaves the
#      inline key INERT, while a lone .opencode/oh-my-opencode-slim/<lane>.md
#      is SHADOWED by the inline prompt (OMO resolvePrompt). Delete the inline
#      key - it can never be the copy that runs.
# Every routing input has its own override, defaulting to the live tree:
#   ORCH_APPEND_MD    default .opencode/oh-my-opencode-slim/orchestrator_append.md
#   OMO_PROMPTS_DIR   default .opencode/oh-my-opencode-slim
#   AGENTS_DIR        default .opencode/agents
# An absent `agents` key, an absent DELEGATION DIRECTORY section, and no
# resolvable body directory all mean "nothing to check" - never a defect, so
# older minimal fixture trees keep passing.
#
# WHY this gate exists: the orchestrator prompt is the only enforcement
# surface for the delegation-only operating rules (DIA-082/083/091/093/097).
# When a rule lands in AGENTS.md/NEXT-RUN.md but is never mirrored into the
# prompt, the orchestrator silently loses the guidance at runtime - "no test
# fails, but delegation behavior regresses" (DIA-045 drift class). This script
# makes that drift mechanically visible.
#
# Required markers (DIA-097 lane scope, current as of 2026-12-04; marker set
# EXTENDED 2026-08-13 by a historical Minor fix lane to also lock the DIA-097-added
# content - the DIA-126a read-scope note and the EBDV (DIA-115) clause - so
# future drift of THOSE phrases fails the gate too):
#   delegation-only   role boundary: orchestrator delegates, never executes
#   DIA-133           registry pointer: consult model-registry.yaml before
#                     a quota-metered dispatch (quota-guard policy)
#   pure-dispatch     PURE-DISPATCH rule A1: task() is the sole tool call
#                     (matched case-insensitively - the prompts write
#                     PURE-DISPATCH)
#   no bash tool      bash-delegation pattern: orchestrator has no bash by
#                     design (DIA-091/093)
#   READ-SCOPE        DIA-126a read-scope note: read/glob allow-list expanded
#                     2026-08-13; see the .opencode/opencode.jsonc orchestrator
#                     permission block for the authoritative list
#   EBDV              DIA-115 evidence-backed decision variants clause: >=2
#                     genuine options each carrying evidence, abort/status-quo
#                     always included, recommendation + chosen record
#   todowrite-        todowrite discipline (DIA-260819-880v): todowrite for
#   discipline        >=3-step work, one in_progress, mid-stream updates,
#                     terminal-state gate
#
# The marker set is a FIXED contract, not configurable per run - a future
# rule that must live in every orchestrator prompt is appended to MARKERS
# here (and to the prompt file) so the gate catches it. PRESETS override exists
# only so the preset-lockstep check can be scoped by bats fixtures.
#
# Stream contract (mirrors validate-agent-names.sh): `FAIL:`/`warn:` to
# stderr, `ok:` to stdout, final summary line to stdout.
#
# Exit codes: 0 prompt carries every marker and no preset carries an inline
# copy, 1 a marker is missing / the prompt file is missing / a preset is absent
# / an inline prompt reappeared, 2 INFRA (config file missing / python3
# unavailable).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SLIM_JSONC="${SLIM_JSONC:-$ROOT/.opencode/oh-my-opencode-slim.jsonc}"
# Single source of truth for the orchestrator prompt (ADR 16 hoist).
ORCH_PROMPT_MD="${ORCH_PROMPT_MD:-$ROOT/.opencode/oh-my-opencode-slim/orchestrator.md}"
# Routing-layer inputs (DIA-261203-j8zz): the dispatch-payload contract file,
# the OMO prompt-override dir (lane bodies resolved by filename), and the
# native agent-body dir. Defaults are the live tree; a fixture can pin all
# three to stay hermetic.
ORCH_APPEND_MD="${ORCH_APPEND_MD:-$ROOT/.opencode/oh-my-opencode-slim/orchestrator_append.md}"
OMO_PROMPTS_DIR="${OMO_PROMPTS_DIR:-$ROOT/.opencode/oh-my-opencode-slim}"
AGENTS_DIR="${AGENTS_DIR:-$ROOT/.opencode/agents}"
# The presets that used to carry inline orchestrator prompts (DIA-097).
# Inventory truth (DIA-260929-5c6m, then DIA-261119-yuv6): the config carries
# exactly ONE preset, mimo-balanced - the openai-only preset was retired with
# the opencode-go-only provider invariant. The preset must still exist AND must
# not carry an inline prompt.
PRESETS="${PRESETS:-mimo-balanced}"

# Fixed required-marker contract (see header). Matched as fixed strings;
# pure-dispatch additionally case-insensitive (PURE-DISPATCH in the prompts).
# DIA-261126-q9r9 (ADR 16): the batch-approval marker was dropped in the same
# commit that deleted the boot gate and replaced it with the manual
# /make-handoff + /read-handoff pair - a marker for a retired mechanism would
# otherwise force dead text back into the prompt.
# DIA-261119-ui01 (2026-12-04): the threshold-15-25 marker was dropped with the
# 15%/25% auto-handoff policy - handoffs are manual on V2, so a marker for a
# retired trigger would likewise force dead text back into the prompt.
MARKERS=(delegation-only DIA-133 pure-dispatch no-bash-tool \
  read-scope-note ebdv-clause todowrite-discipline)
# The MARKERS tokens stay hyphenated/whitespace-safe; the needles below spell
# out the exact prompt phrases they match (verified present in the orchestrator
# prompt as of 2026-09-17 - including the DIA-097 additions the historical
# Minor fix locked: the DIA-126a READ-SCOPE note and the EBDV (DIA-115) clause).
NO_BASH_MARKER="no bash tool"
READ_SCOPE_NOTE_MARKER="READ-SCOPE"
EBDV_CLAUSE_MARKER="EBDV"
TODOWRITE_MARKER="TODOWRITE DIA-260819-880v"

if [ ! -f "$SLIM_JSONC" ]; then
  echo "FAIL: oh-my-opencode-slim.jsonc not found: $SLIM_JSONC (run from the repo root or set SLIM_JSONC)" >&2
  exit 2
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "error: python3 is required to parse JSONC configs." >&2
  exit 2
fi

# A missing prompt file is a CONFIG defect (the prompt is simply gone at
# runtime), so it exits 1 like a marker gap - not 2 (INFRA).
if [ ! -f "$ORCH_PROMPT_MD" ]; then
  echo "FAIL: orchestrator prompt missing entirely: $ORCH_PROMPT_MD (set ORCH_PROMPT_MD)" >&2
  exit 1
fi

preset_count=0
for _preset in $PRESETS; do preset_count=$((preset_count + 1)); done

# Preset lockstep: every audited preset must still exist, and NONE may carry an
# inline orchestrator.prompt (the silent-override hazard this gate exists for).
# python3 JSONC parser is the same char-level comment/trailing-comma stripper as
# validate-opencode-config.sh; it only READS the config now - the prompt text
# comes from the md file.
if ! SLIM_PRESETS="$PRESETS" python3 - "$SLIM_JSONC" "$ORCH_PROMPT_MD" <<'PYEOF'
import json
import os
import sys


def strip_jsonc(src):
    """Char-level JSONC comment/trailing-comma stripper (string-aware).

    Comments (// and /* */) are removed only when outside string literals, and
    trailing commas before } or ] are dropped - mirroring the node tokenizer in
    .opencode/scripts/validate-opencode-config.sh. URLs (https://...) survive
    because the '/' inside a string never enters comment-scanning.
    """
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


try:
    with open(sys.argv[1], encoding="utf-8") as f:
        data = json.loads(strip_jsonc(f.read()))
except Exception as exc:
    print(f"JSONC parse failed: {exc}", file=sys.stderr)
    sys.exit(1)

prompt_md = sys.argv[2]
presets = data.get("presets") or {}
bad = 0
for name in os.environ["SLIM_PRESETS"].split():
    block = presets.get(name)
    if not isinstance(block, dict):
        print(f"FAIL: {name}: preset missing from config", file=sys.stderr)
        bad += 1
        continue
    orch = block.get("orchestrator")
    if isinstance(orch, dict) and "prompt" in orch:
        print(
            f"FAIL: {name}: inline orchestrator.prompt present - it silently "
            f"overrides {prompt_md} (delete the key; edit the md file)",
            file=sys.stderr,
        )
        bad += 1

sys.exit(1 if bad else 0)
PYEOF
then
  echo "FAIL: check-orchestrator-prompt-drift: $preset_count preset(s) checked, preset/inline-prompt defect(s) found" >&2
  exit 1
fi

prompt="$(cat "$ORCH_PROMPT_MD")"
missing=0
for marker in "${MARKERS[@]}"; do
  needle="$marker"
  case "$marker" in
    no-bash-tool)          needle="$NO_BASH_MARKER" ;;
    read-scope-note)       needle="$READ_SCOPE_NOTE_MARKER" ;;
    ebdv-clause)           needle="$EBDV_CLAUSE_MARKER" ;;
    todowrite-discipline)  needle="$TODOWRITE_MARKER" ;;
  esac
  if [ "$marker" = "pure-dispatch" ]; then
    # PURE-DISPATCH (uppercase) in the prompt; match case-insensitively.
    if ! printf '%s' "$prompt" | grep -qiF -- "$needle"; then
      echo "FAIL: orchestrator prompt: missing required marker '$needle'" >&2
      missing=$((missing + 1))
    fi
  else
    if ! printf '%s' "$prompt" | grep -qF -- "$needle"; then
      echo "FAIL: orchestrator prompt: missing required marker '$needle'" >&2
      missing=$((missing + 1))
    fi
  fi
done

if [ "$missing" -gt 0 ]; then
  echo "FAIL: check-orchestrator-prompt-drift: $preset_count preset(s) checked, $missing marker gap(s)" >&2
  exit 1
fi

# ---- Routing-layer audit (DIA-261203-j8zz) ---------------------------------
# Emits only the statistics line on success; every defect goes to stderr as a
# `FAIL:` line. Exit 1 is a config defect (same class as a marker gap).
routing_stats=""
if ! routing_stats="$(python3 - "$SLIM_JSONC" "$ORCH_PROMPT_MD" "$ORCH_APPEND_MD" \
  "$OMO_PROMPTS_DIR" "$AGENTS_DIR" <<'PYROUT'
import json
import os
import re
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


def read_text(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return fh.read()
    except OSError:
        return None


# Routing text cap (A2e). Three lines is not enough of a bound: a 3-line prompt
# can still carry a full lane body. The longest live routing string is ~140 B,
# so 1200 B leaves ~8x headroom while keeping the per-session routing cost
# negligible.
ROUTING_MAX_BYTES = 1200

# Dead-text stripper for the FIXED_POINT marker check (A4e): HTML comments and
# fenced code blocks do not gate anything at dispatch time, so a marker that
# lives only there must not satisfy the contract. Deliberately does NOT strip
# indented templates - the real append file carries its templates as 4-space
# indented blocks and its live prose markers as bullets.
HTML_COMMENT_RE = re.compile(r"<!--.*?-->", re.S)
FENCED_BLOCK_RE = re.compile(r"```.*?```", re.S)


def strip_dead_text(text):
    return FENCED_BLOCK_RE.sub("", HTML_COMMENT_RE.sub("", text))


config_path, prompt_path, append_path, prompts_dir, agents_dir = sys.argv[1:6]

try:
    with open(config_path, encoding="utf-8") as fh:
        data = json.loads(strip_jsonc(fh.read()))
except Exception as exc:
    print(f"FAIL: routing: JSONC parse failed: {exc}", file=sys.stderr)
    sys.exit(1)

bad = 0

# A lane's body lives in a file, never in routing text. A body counts only when
# the file exists AND is non-empty (an emptied body silently falls back).
body_dirs = [d for d in (prompts_dir, agents_dir) if d and os.path.isdir(d)]


def body_paths(lane):
    """Non-blank body files for the lane, one path per body directory."""
    found = []
    for directory in body_dirs:
        path = os.path.join(directory, lane + ".md")
        try:
            with open(path, encoding="utf-8", errors="replace") as fh:
                # Non-blank, not merely non-empty: a lone newline still leaves
                # the lane on the generic fallback sentence (A3e).
                if fh.read().strip():
                    found.append(path)
        except OSError:
            continue
    return found


def has_body(lane):
    return bool(body_paths(lane))


def prompt_of(entry):
    if isinstance(entry, dict):
        return entry.get("orchestratorPrompt")
    return None


agents = data.get("agents") or {}
presets = data.get("presets") or {}
routing_lanes = {
    lane: prompt_of(entry)
    for lane, entry in agents.items()
    if isinstance(prompt_of(entry), str) and prompt_of(entry)
}

# DELEGATION DIRECTORY lanes: `- <lane>: <description>` lines between the
# section header and the next `## ` heading.
prompt_text = read_text(prompt_path) or ""
directory = []
in_section = False
for line in prompt_text.splitlines():
    if line.strip() == "## DELEGATION DIRECTORY":
        in_section = True
        continue
    if not in_section:
        continue
    if line.startswith("## "):
        break
    match = re.match(r"^-\s+([A-Za-z0-9_.-]+)\s*:", line)
    if match:
        directory.append(match.group(1))

# A1: every lane that carries routing text is reachable through the directory.
for lane in routing_lanes:
    if lane not in directory:
        print(
            f"FAIL: routing: '{lane}' carries an orchestratorPrompt but is not "
            f"listed in the DELEGATION DIRECTORY of {prompt_path}",
            file=sys.stderr,
        )
        bad += 1

# A2: routing text is 1-3 lines, header-free, byte-capped, and never
# preset-scoped.
for lane, text in routing_lanes.items():
    lines = text.rstrip("\n").split("\n")
    if len(lines) > 3:
        print(
            f"FAIL: routing: '{lane}'.orchestratorPrompt is {len(lines)} lines - "
            f"routing text is at most 3; the lane body belongs in a body file",
            file=sys.stderr,
        )
        bad += 1
    size = len(text.encode("utf-8"))
    if size > ROUTING_MAX_BYTES:
        print(
            f"FAIL: routing: '{lane}'.orchestratorPrompt is {size} bytes - the "
            f"routing cap is {ROUTING_MAX_BYTES}; a multi-KB prompt is a "
            f"mini-body, not routing text",
            file=sys.stderr,
        )
        bad += 1
    if any(line.lstrip().startswith("#") for line in lines):
        print(
            f"FAIL: routing: '{lane}'.orchestratorPrompt carries a markdown "
            f"header - routing text only; the lane body belongs in a body file",
            file=sys.stderr,
        )
        bad += 1

for preset_name, block in presets.items():
    if not isinstance(block, dict):
        continue
    for lane, entry in block.items():
        if isinstance(prompt_of(entry), str) and prompt_of(entry):
            print(
                f"FAIL: routing: preset-scoped orchestratorPrompt at "
                f"presets.{preset_name}.{lane} - hoist it to agents.{lane} "
                f"(preset switching silently drops it)",
                file=sys.stderr,
            )
            bad += 1

# A3: a routed lane with no body file runs on the generic fallback sentence.
EXEMPT = {"designer", "observer", "code-navigator"}
if directory and body_dirs:
    for lane in directory:
        if lane in EXEMPT:
            continue
        if not has_body(lane):
            print(
                f"FAIL: routing: '{lane}' is in the DELEGATION DIRECTORY but has "
                f"no non-empty body file in {prompts_dir} or {agents_dir}",
                file=sys.stderr,
            )
            bad += 1

# A3f: a lane body in BOTH directories is a latent dead copy. The native
# `.opencode/agents/<lane>.md` channel wins per-field under OMO 3.0.7, so the
# OMO file silently stops running while passing every other check here.
if directory and body_dirs:
    for lane in directory:
        if lane in EXEMPT:
            continue
        paths = body_paths(lane)
        if len(paths) > 1:
            print(
                f"FAIL: routing: '{lane}' has a body file in BOTH {paths[0]} and "
                f"{paths[1]} - the second copy is silently shadowed; keep the "
                f"body in exactly one directory",
                file=sys.stderr,
            )
            bad += 1

# A4: one FIXED_POINT contract, in one place, and no copy in routing text.
for lane, text in routing_lanes.items():
    if "FIXED_POINT" in text:
        print(
            f"FAIL: routing: '{lane}'.orchestratorPrompt mentions FIXED_POINT - "
            f"the contract lives only in {append_path}",
            file=sys.stderr,
        )
        bad += 1

header = "## Dispatch payload contract"
header_count = 0
for path in (prompt_path, append_path):
    text = read_text(path)
    if text is not None:
        header_count += text.count(header)
append_text = read_text(append_path) or ""
if header_count != 1:
    print(
        f"FAIL: routing: expected exactly one '{header}' header across "
        f"{prompt_path} + {append_path}, found {header_count}",
        file=sys.stderr,
    )
    bad += 1
if "FIXED_POINT:" not in strip_dead_text(append_text):
    print(
        f"FAIL: routing: no FIXED_POINT: marker survives in {append_path} after "
        f"stripping HTML comments and fenced blocks - dead text gates nothing",
        file=sys.stderr,
    )
    bad += 1

# A5: an inline prompt beside a real body is always dead config, but which copy
# wins depends on the channel. Probe-verified (ai-specialist): a native
# `.opencode/agents/<lane>.md` body WINS, so the inline agents.prompt is INERT.
# With only `.opencode/oh-my-opencode-slim/<lane>.md`, OMO's resolvePrompt lets
# the inline prompt SHADOW the file, so the file is the dead copy. Either way
# the inline key must go. That includes a preset-scoped lane prompt: routing it
# per preset hides it from the top-level scan while still overriding the body.
for lane, entry in agents.items():
    if isinstance(entry, dict) and "prompt" in entry and has_body(lane):
        print(
            f"FAIL: routing: '{lane}' has an inline agents.prompt coexisting "
            f"with a body file - a native .opencode/agents/{lane}.md body wins "
            f"and leaves the inline key INERT (otherwise the inline prompt "
            f"shadows the OMO file); delete the inline key",
            file=sys.stderr,
        )
        bad += 1

for preset_name, block in presets.items():
    if not isinstance(block, dict):
        continue
    for lane, entry in block.items():
        if lane == "orchestrator" or not isinstance(entry, dict):
            continue
        if "prompt" in entry and has_body(lane):
            print(
                f"FAIL: routing: preset-scoped inline prompt at "
                f"presets.{preset_name}.{lane} coexists with a body file - a "
                f"native .opencode/agents/{lane}.md body wins and leaves the "
                f"inline key INERT (otherwise the inline prompt shadows the OMO "
                f"file); delete the inline key",
                file=sys.stderr,
            )
            bad += 1

if bad:
    sys.exit(1)

print(
    f"routing: {len(routing_lanes)} lane(s), {len(directory)} directory "
    f"lane(s), {sum(len(t.encode('utf-8')) for t in routing_lanes.values())} "
    f"routing bytes, 0 defect(s)"
)
PYROUT
)"; then
  echo "FAIL: check-orchestrator-prompt-drift: routing-layer defect(s) found" >&2
  exit 1
fi

echo "ok: check-orchestrator-prompt-drift: $preset_count preset(s) checked, ${#MARKERS[@]} markers each, 0 gaps, single source orchestrator.md, no inline prompt, $routing_stats"
exit 0
