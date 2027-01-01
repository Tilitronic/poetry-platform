#!/usr/bin/env bash
# Validates the YAML frontmatter of every .opencode/skills/*/SKILL.md
# (`make test-skills`, wired into `make test-config`).
#
# WHY this gate exists: OpenCode parses SKILL.md frontmatter at load time to
# register each skill. A typo, a name/directory drift, or an empty required
# field ships silently today — the skill fails to activate only when an agent
# tries to invoke it at runtime. This script is the deterministic pre-runtime
# gate (DIA-037).
#
# Checks per skill file:
#   HARD (exit 1 on any failure, collect-all — never fail-fast):
#     1. YAML frontmatter parses (PyYAML if available, stdlib fallback).
#     2. `name` present + non-empty.
#     3. `description` present + non-empty.
#     4. `name` equals the parent directory name.
#   COMPAT (exit 1 per unresolved entry, collect-all — never fail-fast):
#     5. Every `presets:` entry names a preset in the read-only preset
#        manifest (default: the `presets` block of the real
#        .opencode/oh-my-opencode-slim.jsonc; COMPAT_PRESETS_FILE override
#        points at a JSON file shaped like that block for hermetic tests).
#     6. Every `commands:` entry names a command in the read-only command
#        manifest (real opencode.jsonc `command` block plus *.md stems under
#        .opencode/commands; COMPAT_CONFIG_FILE / COMPAT_COMMANDS_DIR
#        overrides for hermetic tests).
#     7. Every `agents:` entry names an agent in the read-only agent manifest
#        (real opencode.jsonc `agent` block keys; same COMPAT_CONFIG_FILE
#        override). This is the agent-permission membership check.
#     8. Every `requires_binaries:` entry resolves on PATH (`command -v`,
#        each distinct binary probed once per run).
#     9. `requires_bash:` ("major.minor[.patch]" minimum) is satisfiable by
#        the PATH-resolved `bash --version` tuple comparison.
#        Empty entries and non-list shapes are HARD failures in every class.
#        Each compat FAIL names skill, class, declaration, and target.
#   SOFT (warn-only to stderr, never affects exit code):
#     10. Body's first non-blank line starts with an activation phrase
#         ("Use when" / "Invoke when" / "Trigger via" / "Use for" / "Use ONLY
#         when", case-insensitive).
#     11. Frontmatter declares a `license:` field (provenance audit concern,
#         not a runtime one — some vendored skills legitimately omit it).
#
#   SOFT checks are skipped for a file that fails any HARD check (no parsed
# frontmatter / no extracted body to inspect).
#
#   COMPAT checks run even when a file fails a form HARD check (collect-all):
# only explicit machine-readable `presets:` / `commands:` / `agents:` /
# `requires_binaries:` / `requires_bash:` declarations participate — prose is
# never inferred. Empty optional lists (absent key, `key:`, or `key: []`)
# are valid.
#
#   BODY-REF (body command references, DIA-261021-t8bh / DIA-261021-51pm) —
# validated outside fenced code blocks, which are NEVER scanned by either
# class: fences are indented or column-0, opened by three-or-more backticks
# OR three-or-more tildes, and are tracked by delimiter and run length (a
# 4-backtick fence is not closed by an inner 3-backtick line). One
# fence-stripped body feeds both streams:
#     12. HARD — a backticked span is a command reference only when its
#         first whitespace-delimited token is COMMAND-SHAPED
#         (^/[A-Za-z0-9_-]+$: single segment, no dot, no second slash, no
#         ".."). Unknown command => FAIL against the command manifest
#         unioned with the documented built-in/ponytail allow-list;
#         trailing arguments in the span are not validated.
#         WARN-only (never FAIL, never affect the exit status) —
#         path-shaped backticked tokens (further slash, dot, or ".."),
#         plain-text slash tokens NOT immediately followed by "/" (so the
#         first segment of a multi-segment path is never warned), and bare
#         at-sign tokens NOT immediately followed by "/" (a followed-by-slash
#         at-sign token is a scoped package spec, never warned).
#         Unterminated-fence diagnostic (DIA-261021-51pm item 5): reaching
#         EOF while still inside a fence means the stripper dropped the
#         remainder of that body, so exactly one line is emitted —
#         warn: skill '<name>': unterminated code fence in <file>; remainder
#         of body not scanned — warn-only, exit status unchanged.
#
# Exit codes: 0 all HARD pass (SOFT warnings may print), 1 HARD failure,
# 2 infrastructure failure (python3 missing / skills root missing /
# sha256sum missing while the global skills tree is present).
#
# SKILLS_ROOT env override points the walk elsewhere (defaults to the repo's
# .opencode/skills) — bats meta-tests use it to validate temp fixture trees.
#
# Cross-location duplicate detection (DIA-052): after the per-skill loop, the
# project tree (SKILLS_ROOT) is compared against the global skills tree
# (GLOBAL_SKILLS_ROOT, default ${XDG_CONFIG_HOME:-$HOME/.config}/opencode/skills) in two tiers:
#   HARD (exit 1)  — byte-exact duplicate (same sha256 in both trees).
#   SOFT (warn)    — near-duplicate (same dirname, different content).
# Matching policy is a human contract, documented not enforced: CASE-SENSITIVE
# exact match, and FOLLOWS SYMLINKS (sha256sum hashes the resolved file
# content, so a symlinked SKILL.md is compared by its target's bytes).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SKILLS_ROOT="${SKILLS_ROOT:-$ROOT/.opencode/skills}"

if ! command -v python3 >/dev/null 2>&1; then
  echo "error: python3 is required to validate YAML frontmatter." >&2
  exit 2
fi

if [ ! -d "$SKILLS_ROOT" ]; then
  echo "error: skills directory not found: $SKILLS_ROOT" >&2
  exit 2
fi

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
fm_tmp="$workdir/frontmatter.yaml"
body_tmp="$workdir/body.txt"
body_scan_tmp="$workdir/body-scan.txt"
# Sentinel file: the fence stripper writes a "1" to it when EOF lands inside
# an unterminated fence (DIA-261021-51pm item 5); bash turns that into exactly
# one stderr warn line plus one warning count.
unterm_tmp="$workdir/unterminated.fence"
py_out="$workdir/py.out"
py_err="$workdir/py.err"

# ---------------------------------------------------------------------------
# Inline python3 frontmatter validator. Emits a line protocol on stdout:
#   HARD|<message>   -> bash prints "FAIL: <message>" to stderr, file fails
#   WARN|<message>   -> bash prints "warn: <message>" to stderr, counts warning
#   OK               -> no HARD failures for this file
# Exit status is non-zero iff at least one HARD check failed for the file.
# WARN lines are emitted only when no HARD failure exists (E6: SOFT checks
# need successfully parsed data).
# ---------------------------------------------------------------------------
cat > "$workdir/validate.py" <<'PYEOF'
import re
import sys


def parse_flat(text):
    """Minimal YAML-subset parser for SKILL.md frontmatter.

    Handles flat top-level `key: value` mappings (quoted or unquoted scalars),
    the `>-` folded block scalar, comments, and blank lines. Indented
    continuation lines that belong to nested maps (e.g. `metadata:`) are
    skipped — the gate only inspects top-level keys (name/description/license
    plus the compat declaration lists) and several real skills carry nested
    metadata blocks, so a strict flat parser would false-positive on them. Any non-indented line that is not a
    `key:` pair raises a parse error so genuinely malformed frontmatter (and
    non-mapping roots like bare scalars or lists) is still caught.

    Observed inventory (2026-08): 17 of 19 skills carry nested metadata maps,
    1 uses the `>-` folded block scalar (book-rag), and no skill uses literal
    block style — so only `>-` is handled.

    Limitation: quoted-string stripping removes the surrounding quotes but
    does not unescape `\"` inside values — the PyYAML path handles that
    correctly when available.
    """
    result = {}
    block_key = None
    list_key = None
    skipped_nested = False
    # Compat declaration keys whose block-sequence form the fallback parser
    # collects (`key:` followed by indented `- item` lines). `[]` on one of
    # these is an inline empty list (F3: valid empty optional list).
    list_keys = {"presets", "commands", "agents", "requires_binaries"}
    for raw in text.splitlines():
        line = raw.rstrip("\n")
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        stripped = line.lstrip()
        if line != stripped:
            # Indented line: `>-` block-scalar continuation, a `- item` list
            # entry under a known list key (the compat tier needs lists even
            # on PyYAML-less hosts), or nested-map content. Anything else is
            # tolerated (permissive subset parser) and flagged once per file
            # so the tolerance stays visible.
            if block_key is not None:
                result[block_key] = (result.get(block_key, "") + " " + stripped).strip()
            elif list_key is not None and stripped.startswith("- "):
                item = stripped[2:].strip()
                if len(item) >= 2 and item[0] == item[-1] and item[0] in "\"'":
                    item = item[1:-1]
                result[list_key].append(item)
            else:
                list_key = None
                skipped_nested = True
            continue
        block_key = None
        match = re.match(r"^([A-Za-z0-9_.-]+):\s*(.*)$", line)
        if not match:
            raise ValueError("not a YAML mapping")
        key, value = match.group(1), match.group(2).strip()
        if value == ">-":
            list_key = None
            block_key = key
            result[key] = ""
            continue
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        if value == "" and key in list_keys:
            # Empty value on a known compat list key: tentatively a block
            # sequence; following indented `- item` lines append above. Any
            # other indented content cancels the list (nested-map tolerance).
            list_key = key
            result[key] = []
            continue
        if value == "[]" and key in list_keys:
            # Inline empty list: valid empty optional list, no entries.
            list_key = None
            result[key] = []
            continue
        list_key = None
        result[key] = value
    return result, skipped_nested


def load(text):
    try:
        import yaml
        return yaml.safe_load(text), False
    except ImportError:
        # stdlib-only fallback (bare CI runners / host python without PyYAML)
        return parse_flat(text)


def emit_compat_list(data, key, cls, tag, skill_name, skill_file):
    """Validate one compat list declaration; return 1 if a HARD check fired.

    Shape problems (non-list, empty entries, non-string entries) print HARD.
    Valid entries print a COMPAT_<tag>|<entry> line for bash-side resolution
    against the startup manifest snapshot. Absent key or empty list (None from
    a bare `key:`, [] from `key: []` or an empty block sequence): valid, silent.
    """
    values = data.get(key)
    if values is None:
        return 0
    if not isinstance(values, list):
        print(f"HARD|skill '{skill_name}': '{key}' must be a list of names (class {cls}) in {skill_file}")
        return 1
    hard = 0
    for entry in values:
        if entry is None or (isinstance(entry, str) and not entry.strip()):
            print(f"HARD|skill '{skill_name}': empty entry in '{key}' declaration (class {cls}) in {skill_file}")
            hard = 1
        elif not isinstance(entry, str):
            print(f"HARD|skill '{skill_name}': non-string entry {entry!r} in '{key}' declaration (class {cls}) in {skill_file}")
            hard = 1
        else:
            print(f"COMPAT_{tag}|{entry.strip()}")
    return hard


def main():
    fm_file, skill_name, skill_file = sys.argv[1], sys.argv[2], sys.argv[3]
    with open(fm_file) as f:
        text = f.read()
    try:
        data, skipped_nested = load(text)
    except ValueError as e:
        if str(e) == "not a YAML mapping":
            print(f"HARD|frontmatter is not a YAML mapping (expected key-value pairs) in {skill_file}")
        else:
            print(f"HARD|YAML parse error in {skill_file}: {' '.join(str(e).split())}")
        sys.exit(1)
    except Exception as e:  # PyYAML parse errors (ScannerError etc.)
        # Collapse multi-line parser diagnostics into one line so the
        # HARD|... line protocol stays intact (bash consumes it line-by-line).
        print(f"HARD|YAML parse error in {skill_file}: {' '.join(str(e).split())}")
        sys.exit(1)

    # Empty frontmatter parses to None; treat it as an empty mapping so the
    # missing-name/description HARD checks fire (E3) instead of a mapping error.
    if data is None:
        data = {}
    if not isinstance(data, dict):
        print(f"HARD|frontmatter is not a YAML mapping (expected key-value pairs) in {skill_file}")
        sys.exit(1)

    hard = 0
    name = data.get("name")
    if not name:
        print(f"HARD|missing or empty: name in {skill_file}")
        hard = 1
    description = data.get("description")
    if not description:
        print(f"HARD|missing or empty: description in {skill_file}")
        hard = 1
    # E5: exact string equality — accidental whitespace around a name is a bug.
    if name and str(name) != skill_name:
        print(f"HARD|name mismatch in {skill_file}: expected '{skill_name}', got '{name}'")
        hard = 1

    # E6: skip SOFT (license WARN, activation phrase) if any HARD failed;
    # D7: HARD checks accumulate within a file (collect-all, never fail-fast).
    #
    # Compat tier (DIA-260831-j5k6): explicit capability declarations are the
    # only compat input — prose is never inferred. Shape problems (empty
    # entries, wrong types, malformed versions) are HARD here; cross-manifest
    # resolution happens in bash against the one startup snapshot. COMPAT lines
    # print regardless of `hard` so compat findings join the collect-all set
    # instead of hiding behind an unrelated form failure.
    #
    # Four declaration classes (spec.md:9): presets, commands, agents
    # (agent-permission membership against the agent registry), and
    # required binaries (PATH availability), plus the requires_bash floor.
    if emit_compat_list(data, "presets", "preset", "PRESET", skill_name, skill_file):
        hard = 1
    if emit_compat_list(data, "commands", "command", "COMMAND", skill_name, skill_file):
        hard = 1
    if emit_compat_list(data, "agents", "agent", "AGENT", skill_name, skill_file):
        hard = 1
    if emit_compat_list(data, "requires_binaries", "binary", "BINARY", skill_name, skill_file):
        hard = 1
    req_bash = data.get("requires_bash")
    if req_bash is not None:
        req_str = str(req_bash).strip()
        if not req_str:
            print(f"HARD|skill '{skill_name}': empty 'requires_bash' declaration (class bash) in {skill_file}")
            hard = 1
        elif not re.match(r"^[0-9]+(\.[0-9]+){0,2}$", req_str):
            print(f"HARD|skill '{skill_name}': malformed 'requires_bash' version {req_str!r} (expected major.minor, class bash) in {skill_file}")
            hard = 1
        else:
            print(f"COMPAT_BASH|{req_str}")
    if not hard:
        if not data.get("license"):
            print(f"WARN|no license declared in {skill_file} — verify provenance")
        # B4: the fallback subset parser tolerates nested maps (17 of 19 real
        # skills carry nested `metadata:` blocks) by skipping their indented
        # lines. Surface that tolerance as one WARN per file so it stays
        # visible in the warn count instead of being silently swallowed.
        if skipped_nested:
            print(f"WARN|nested frontmatter content skipped (fallback subset parser) in {skill_file}")
        print("OK")
    sys.exit(1 if hard else 0)


if __name__ == "__main__":
    main()
PYEOF

failures=0
passed=0
warnings=0

# ---------------------------------------------------------------------------
# Compat tier snapshot (DIA-260831-j5k6): parsed ONCE at startup, held in
# memory, never re-parsed per skill or per reference.
#
# One snapshot script reads every manifest in a single python3 invocation and
# emits a sectioned line protocol (PRESET| / COMMAND| / AGENT|) that bash
# loads into in-memory sets:
#   - presets: COMPAT_PRESETS_FILE override (hermetic bats fixtures) or the
#     real .opencode/oh-my-opencode-slim.jsonc `presets` block.
#   - commands: COMPAT_CONFIG_FILE `command` block (default the real
#     .opencode/opencode.jsonc) UNION the *.md stems under COMPAT_COMMANDS_DIR
#     (default the real .opencode/commands). COMPAT_CONFIG_FILE override
#     points at a JSON file shaped like that block for hermetic tests.
#   - agents: COMPAT_CONFIG_FILE `agent` block keys (agent-permission class
#     resolves membership against the agent registry).
# JSONC comments are stripped string-aware (naive // stripping would corrupt
# URLs inside prompt strings); an unterminated /* block is malformed input,
# never silently accepted. A missing/malformed manifest is a validation
# failure (exit 1, spec "Required manifest unavailable"), not infra (exit 2).
#
# Bash floor: `bash --version` resolves via PATH (fixtures stub it) and is
# probed exactly once; every requires_bash declaration compares in memory,
# patch included (5.1.0 does NOT satisfy 5.1.999).
#
# Required binaries (`requires_binaries:`) resolve against PATH at check time
# via the `command -v` builtin, cached so each distinct binary is probed once
# no matter how many declarations reference it.
# ---------------------------------------------------------------------------
COMPAT_PRESETS_FILE="${COMPAT_PRESETS_FILE:-$ROOT/.opencode/oh-my-opencode-slim.jsonc}"
COMPAT_CONFIG_FILE="${COMPAT_CONFIG_FILE:-$ROOT/.opencode/opencode.jsonc}"
COMPAT_COMMANDS_DIR="${COMPAT_COMMANDS_DIR:-$ROOT/.opencode/commands}"

cat > "$workdir/compat-snapshot.py" <<'PYEOF'
import json
import os
import sys


def strip_jsonc(text):
    out = []
    i, n = 0, len(text)
    in_str = False
    esc = False
    while i < n:
        c = text[i]
        if in_str:
            out.append(c)
            if esc:
                esc = False
            elif c == "\\":
                esc = True
            elif c == '"':
                in_str = False
            i += 1
            continue
        if c == '"':
            in_str = True
            out.append(c)
            i += 1
            continue
        if c == "/" and i + 1 < n and text[i + 1] == "/":
            while i < n and text[i] != "\n":
                i += 1
            continue
        if c == "/" and i + 1 < n and text[i + 1] == "*":
            i += 2
            closed = False
            while i + 1 < n:
                if text[i] == "*" and text[i + 1] == "/":
                    closed = True
                    break
                i += 1
            if not closed:
                # F5: an unterminated block comment swallows the rest of the
                # file — accepting it would silently validate against a
                # truncated manifest, so it is malformed input, not EOF.
                raise ValueError("unterminated /* block comment")
            i += 2
            continue
        out.append(c)
        i += 1
    return "".join(out)


def load_jsonc(path):
    with open(path) as f:
        return json.loads(strip_jsonc(f.read()))


presets_path, config_path, commands_dir = sys.argv[1], sys.argv[2], sys.argv[3]

presets = load_jsonc(presets_path).get("presets")
if not isinstance(presets, dict):
    raise ValueError('missing top-level "presets" object in ' + presets_path)
for name in presets:
    print(f"PRESET|{name}")

config = load_jsonc(config_path)
# Native V2 root key is `commands` (DIA-261119-yuv6 F-07). The V1 spelling is
# rejected outright instead of dual-read: a config carrying both would resolve
# the wrong registry and hide the migration gap.
if "command" in config:
    raise ValueError('V1 root key "command" is not allowed in ' + config_path + ' (native V2 key is "commands")')
commands = config.get("commands")
if not isinstance(commands, dict):
    raise ValueError('missing top-level "commands" object in ' + config_path)
seen = set()
for name in commands:
    seen.add(name)
    print(f"COMMAND|{name}")
# V2 `agents` first, then the deprecated V1 `agent` (DIA-261119-yuv6).
agents = config.get("agents")
if not isinstance(agents, dict):
    agents = config.get("agent")
if not isinstance(agents, dict):
    raise ValueError('missing top-level "agents" object in ' + config_path)
for name in agents:
    print(f"AGENT|{name}")

# Command files on disk (*.md stems) complete the command registry alongside
# the inline config block. A missing dir contributes nothing — fixtures point
# this at an empty temp dir for full hermeticity.
if os.path.isdir(commands_dir):
    for entry in sorted(os.listdir(commands_dir)):
        if entry.endswith(".md"):
            stem = entry[:-3]
            if stem and stem not in seen:
                print(f"COMMAND|{stem}")
PYEOF

declare -A compat_presets=()
declare -A compat_commands=()
declare -A compat_agents=()
compat_snapshot_ok=1
if snapshot_out="$(python3 "$workdir/compat-snapshot.py" "$COMPAT_PRESETS_FILE" "$COMPAT_CONFIG_FILE" "$COMPAT_COMMANDS_DIR" 2>"$workdir/snapshot.err")"; then
  while IFS= read -r sline; do
    # if-guard (not &&): an empty line must not fail under set -e.
    if [ -n "$sline" ]; then
      case "$sline" in
        PRESET\|*) compat_presets["${sline#PRESET|}"]=1 ;;
        COMMAND\|*) compat_commands["${sline#COMMAND|}"]=1 ;;
        AGENT\|*) compat_agents["${sline#AGENT|}"]=1 ;;
        *)
          echo "FAIL: unexpected compat snapshot output: $sline" >&2
          failures=$((failures + 1))
          compat_snapshot_ok=0
          ;;
      esac
    fi
  done <<< "$snapshot_out"
else
  echo "FAIL: compat manifest missing or malformed (presets: $COMPAT_PRESETS_FILE, config: $COMPAT_CONFIG_FILE)" >&2
  if [ -s "$workdir/snapshot.err" ]; then
    tr '\n' ' ' < "$workdir/snapshot.err" >&2
    echo "" >&2
  fi
  failures=$((failures + 1))
  compat_snapshot_ok=0
fi

# ---------------------------------------------------------------------------
# Documented body-reference allow-list (DIA-261021-t8bh): command names that
# are valid references WITHOUT a manifest entry - the OpenCode built-in
# commands and the ponytail plugin command family. This is THE one place that
# list lives; body backticked slash references (HARD class) and frontmatter
# `commands:` declarations resolve against manifest UNION this list.
# ---------------------------------------------------------------------------
for compat_allowed_command in \
  init undo redo help compact share unshare models agents exit editor details export theme \
  ponytail ponytail-review ponytail-audit ponytail-debt ponytail-gain ponytail-help; do
  compat_commands["$compat_allowed_command"]=1
done

compat_bash_actual=""
compat_bash_major=0
compat_bash_minor=0
compat_bash_patch=0
# Do not pipe to head: under 'set -euo pipefail' an early pipe close can
# SIGPIPE bash --version (141), which would falsely report the version as
# unknown. (declare -A below requires bash 4.0+, so no bash-3.2 concern.)
# LC_ALL=C: normalize `bash --version` output to English so the "version"
# literal in the regex below matches even when the host locale is non-English
# (e.g. Fedora with uk_UA emits "версія" instead of "version").
if bash_line="$(LC_ALL=C bash --version 2>/dev/null)"; then
  bash_line="${bash_line%%$'\n'*}"
  if [[ "$bash_line" =~ version\ ([0-9]+)\.([0-9]+)(\.([0-9]+))? ]]; then
    compat_bash_major="${BASH_REMATCH[1]}"
    compat_bash_minor="${BASH_REMATCH[2]}"
    compat_bash_patch="${BASH_REMATCH[4]:-0}"
    compat_bash_actual="$compat_bash_major.$compat_bash_minor.$compat_bash_patch"
  fi
fi

# Binary availability cache: each distinct binary is probed once per run via
# the `command -v` builtin; per-declaration checks read this in-memory map.
declare -A compat_bin_found=()
compat_probe_binary() {
  local bin="$1"
  # ${var:-} guard required under `set -u`: an unprobed binary is unset.
  if [ -z "${compat_bin_found[$bin]+x}" ]; then
    if command -v "$bin" >/dev/null 2>&1; then
      compat_bin_found["$bin"]=1
    else
      compat_bin_found["$bin"]=0
    fi
  fi
}

for skill_dir in "$SKILLS_ROOT"/*/; do
  # With nullglob off, an empty root leaves the literal glob pattern — skip it.
  [ -d "$skill_dir" ] || continue
  # The glob pattern carries a trailing slash; drop it so error messages and
  # the name==dirname comparison use clean single-slash paths.
  skill_dir="${skill_dir%/}"
  skill_name="$(basename "$skill_dir")"
  skill_file="$skill_dir/SKILL.md"

  if [ ! -f "$skill_file" ]; then
    echo "FAIL: no SKILL.md found in $skill_dir" >&2
    failures=$((failures + 1))
    continue
  fi

  # Extract frontmatter (between the first two ^---$ delimiters) and the body
  # (everything after the second delimiter). awk tracks the delimiter count so
  # missing/truncated frontmatter is detected in the same single pass.
  #
  # State machine: n=0 (pre-first-`---`), n=1 (inside frontmatter, write to
  # fm), n=2 (post-second-`---`, write to body). The delimiter is matched only
  # at a full-line `^---$`. END prints the count for bash to parse.
  # Pre-create the temp files: an empty frontmatter block (two adjacent ---
  # lines) never triggers awk's print, and python must still open the file.
  : > "$fm_tmp"
  : > "$body_tmp"
  delim_count="$(awk -v fm="$fm_tmp" -v body="$body_tmp" '
    /^---$/ { if (n < 2) { n++; next } }
    n == 1 { print > fm; next }
    n >= 2 { print > body }
    END { print n + 0 }
  ' "$skill_file")"

  if [ "$delim_count" -lt 2 ]; then
    if [ "$delim_count" -eq 0 ]; then
      echo "FAIL: no frontmatter found (expected \`---\` delimiters) in $skill_file" >&2
    else
      echo "FAIL: truncated frontmatter (expected two \`---\` delimiters, found one) in $skill_file" >&2
    fi
    failures=$((failures + 1))
    continue
  fi

  file_failed=0
  file_warned=0
  compat_preset_entries=()
  compat_command_entries=()
  compat_agent_entries=()
  compat_binary_entries=()
  compat_bash_req=""
  compat_fails=0
  if ! python3 "$workdir/validate.py" "$fm_tmp" "$skill_name" "$skill_file" >"$py_out" 2>"$py_err"; then
    file_failed=1
  fi
  while IFS= read -r line; do
    case "$line" in
      HARD\|*)
        echo "FAIL: ${line#HARD|}" >&2
        file_failed=1
        ;;
      COMPAT_PRESET\|*)
        # Stashed, not printed: resolution against the startup snapshot below
        # is an in-memory set lookup — no subprocess per reference.
        compat_preset_entries+=("${line#COMPAT_PRESET|}")
        ;;
      COMPAT_COMMAND\|*)
        compat_command_entries+=("${line#COMPAT_COMMAND|}")
        ;;
      COMPAT_AGENT\|*)
        compat_agent_entries+=("${line#COMPAT_AGENT|}")
        ;;
      COMPAT_BINARY\|*)
        compat_binary_entries+=("${line#COMPAT_BINARY|}")
        ;;
      COMPAT_BASH\|*)
        compat_bash_req="${line#COMPAT_BASH|}"
        ;;
      WARN\|*)
        echo "warn: ${line#WARN|}" >&2
        file_warned=$((file_warned + 1))
        ;;
      OK|"") : ;;
      *)
        # Unrecognized protocol line — never silently swallow python output.
        echo "FAIL: unexpected validator output: $line" >&2
        file_failed=1
        ;;
    esac
  done < "$py_out"
  if [ -s "$py_err" ]; then
    # python3 crashed outside its error handlers — surface the traceback.
    cat "$py_err" >&2
    file_failed=1
  fi
  form_failed="$file_failed"

  # Compat resolution (in-memory; the manifests were snapshotted once at
  # startup). Each unresolved entry is one distinct FAIL naming skill, class,
  # declaration, and target; collect-all, never fail-fast. Runs even when the
  # file failed a form check so compat findings never hide behind form noise.
  if [ "$compat_snapshot_ok" -eq 1 ]; then
    for entry in "${compat_preset_entries[@]}"; do
      # The ${var:-} guard is required under `set -u`: an absent preset is an
      # unset assoc key.
      if [ -z "${compat_presets[$entry]:-}" ]; then
        echo "FAIL: skill '$skill_name': preset '$entry' not found in preset manifest (class preset, declaration 'presets' in $skill_file)" >&2
        compat_fails=$((compat_fails + 1))
        file_failed=1
      fi
    done
    for entry in "${compat_command_entries[@]}"; do
      if [ -z "${compat_commands[$entry]:-}" ]; then
        echo "FAIL: skill '$skill_name': command '$entry' not found in command manifest (class command, declaration 'commands' in $skill_file)" >&2
        compat_fails=$((compat_fails + 1))
        file_failed=1
      fi
    done
    # DIA-261021-t8bh/51pm body command-reference class. ONE fence-stripped
    # body feeds BOTH extraction streams, so fenced code blocks are never
    # scanned in either class. Fences are indented or column-0, opened by
    # three-or-more backticks OR three-or-more tildes, and tracked by
    # delimiter + run length: a 4-backtick fence stays open across an inner
    # 3-backtick line (only a same-delimiter run >= the opener closes it).
    # DIA-261021-51pm item 5: EOF while a fence is still open means the
    # remainder of this body was dropped by the stripper - drop the sentinel
    # so bash can surface exactly one warn line (warn-only, exit unchanged).
    rm -f "$unterm_tmp"
    awk -v diag="$unterm_tmp" '
      {
        line = $0
        sub(/^[[:space:]]*/, "", line)
        d = substr(line, 1, 1)
        if (d == "`" || d == "~") {
          n = 0
          while (substr(line, n + 1, 1) == d) { n++ }
          if (n >= 3) {
            if (!in_fence) { in_fence = 1; fc = d; fl = n; next }
            if (d == fc && n >= fl) { in_fence = 0; next }
            next
          }
        }
        if (in_fence) { next }
        print
      }
      END {
        if (in_fence) { print "1" > diag }
      }
    ' "$body_tmp" > "$body_scan_tmp"
    if [ -s "$unterm_tmp" ]; then
      echo "warn: skill '$skill_name': unterminated code fence in $skill_file; remainder of body not scanned" >&2
      file_warned=$((file_warned + 1))
      rm -f "$unterm_tmp"
    fi
    # HARD class: backticked spans whose FIRST whitespace-delimited token is
    # command-shaped - ^/[A-Za-z0-9_-]+$ (single segment, no dot, no second
    # slash, no ".."). Unknown => FAIL. Trailing arguments are not validated.
    # Path-shaped first tokens are WARN-only, never a FAIL (DIA-261021-51pm R1).
    while IFS= read -r span; do
      span_content="${span#\`}"
      span_content="${span_content%\`}"
      token="${span_content%%[[:space:]]*}"
      if [ "${token:0:1}" != "/" ]; then
        continue
      fi
      command_name="${token#/}"
      if [[ ! "$command_name" =~ ^[A-Za-z0-9_-]+$ ]]; then
        # Path-shaped (further slash / dot / "..") - not a command reference:
        # report at warn level, never FAIL, never change the exit status.
        echo "warn: skill '$skill_name': path-shaped backticked token '$token' is not a command reference (class body command reference in $skill_file)" >&2
        file_warned=$((file_warned + 1))
        continue
      fi
      if [ -z "${compat_commands[$command_name]:-}" ]; then
        echo "FAIL: skill '$skill_name': command '$command_name' not found in command manifest (class body command reference in $skill_file)" >&2
        compat_fails=$((compat_fails + 1))
        file_failed=1
      fi
    done < <(grep -oE '`[^`]+`' "$body_scan_tmp" | sort -u || true)
    # WARN class: plain-text (non-backticked) slash references and bare
    # at-sign references that do not resolve. Reported to stderr, never
    # affecting the exit status. Trailing-context guards (DIA-261021-51pm R2):
    #   - a slash token IMMEDIATELY followed by "/" is the first segment of a
    #     multi-segment path - never warned (the trailing class excludes both
    #     "/" and token characters so backtracking cannot defeat it);
    #   - an at-sign token IMMEDIATELY followed by "/" is a scoped package
    #     spec - never warned. Bare at-sign tokens stay WARN-only.
    while IFS= read -r reference; do
      case "$reference" in
        @*)
          command_name="${reference#@}"
          if [ -n "${compat_commands[$command_name]:-}" ]; then
            continue
          fi
          echo "warn: skill '$skill_name': at-sign reference '$reference' not in command manifest (class body command reference in $skill_file)" >&2
          file_warned=$((file_warned + 1))
          ;;
        *)
          if [ -n "${compat_commands[$reference]:-}" ]; then
            continue
          fi
          echo "warn: skill '$skill_name': plain-text slash reference '/$reference' not in command manifest (class body command reference in $skill_file)" >&2
          file_warned=$((file_warned + 1))
          ;;
      esac
    done < <(
      {
        sed -E 's/`[^`]*`//g' "$body_scan_tmp" |
          grep -oE '(^|[^[:alnum:]_`/$:>])/[[:alnum:]_][[:alnum:]_-]*([^[:alnum:]_/-]|$)' |
          sed -E 's/^[^/]*//; s/[^[:alnum:]_-]*$//' || true
        grep -oE '(^|[^[:alnum:]_@.])@[[:alnum:]_][[:alnum:]_-]*([^[:alnum:]_/-]|$)' "$body_scan_tmp" |
          sed -E 's/^[^@]*//; s/[^[:alnum:]_-]*$//' || true
      } | sort -u
    )
    for entry in "${compat_agent_entries[@]}"; do
      if [ -z "${compat_agents[$entry]:-}" ]; then
        echo "FAIL: skill '$skill_name': agent '$entry' not found in agent manifest (class agent, declaration 'agents' in $skill_file)" >&2
        compat_fails=$((compat_fails + 1))
        file_failed=1
      fi
    done
    for entry in "${compat_binary_entries[@]}"; do
      # One cached probe per distinct binary per run; every further reference
      # to the same name reads the in-memory map, never re-probes PATH.
      compat_probe_binary "$entry"
      if [ "${compat_bin_found[$entry]}" != "1" ]; then
        echo "FAIL: skill '$skill_name': required binary '$entry' not found on PATH (class binary, declaration 'requires_binaries' in $skill_file)" >&2
        compat_fails=$((compat_fails + 1))
        file_failed=1
      fi
    done
  fi
  # An unloadable snapshot already emitted its own FAIL at startup; per-entry
  # checks are skipped (nothing to resolve against), not re-reported.
  if [ -n "$compat_bash_req" ]; then
    req_major="${compat_bash_req%%.*}"
    req_rest="${compat_bash_req#*.}"
    req_patch=0
    if [ "$req_rest" = "$compat_bash_req" ]; then
      req_minor=0
    elif [[ "$req_rest" == *.* ]]; then
      req_minor="${req_rest%%.*}"
      req_patch="${req_rest#*.}"
    else
      req_minor="$req_rest"
    fi
    # F4: full major.minor.patch tuple comparison — a higher patch demand on
    # an equal major.minor is unsatisfiable (5.1.0 does NOT satisfy 5.1.999).
    if [ -z "$compat_bash_actual" ]; then
      echo "FAIL: skill '$skill_name': requires_bash '$compat_bash_req' cannot be satisfied, bash version unknown (class bash in $skill_file)" >&2
      compat_fails=$((compat_fails + 1))
      file_failed=1
    elif [ "$compat_bash_major" -gt "$req_major" ] \
      || { [ "$compat_bash_major" -eq "$req_major" ] && [ "$compat_bash_minor" -gt "$req_minor" ]; } \
      || { [ "$compat_bash_major" -eq "$req_major" ] && [ "$compat_bash_minor" -eq "$req_minor" ] && [ "$compat_bash_patch" -ge "$req_patch" ]; }; then
      : # Satisfied: running bash meets the declared minimum.
    else
      echo "FAIL: skill '$skill_name': requires_bash '$compat_bash_req' cannot be satisfied by bash $compat_bash_actual (class bash in $skill_file)" >&2
      compat_fails=$((compat_fails + 1))
      file_failed=1
    fi
  fi

  # SOFT check: activation-phrase prefix on the body's first non-blank line.
  if [ "$file_failed" -eq 0 ]; then
    first_body="$(awk 'NF { print; exit }' "$body_tmp")"
    matched=0
    # B2/S2: lowercase via tr, not bash 4+ parameter-expansion case-folding
    # (the var,, / var^^ forms) — keeps the script POSIX-portable across shells.
    lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
    for phrase in "Use when" "Invoke when" "Trigger via" "Use for" "Use ONLY when"; do
      if [[ "$(lower "$first_body")" == "$(lower "$phrase")"* ]]; then
        matched=1
        break
      fi
    done
    if [ "$matched" -eq 0 ]; then
      echo "warn: no activation phrase found in $skill_file (expected 'Use when', 'Invoke when', 'Trigger via', 'Use for', or 'Use ONLY when')" >&2
      warnings=$((warnings + 1))
    fi
  fi

  if [ "$file_failed" -eq 1 ]; then
    # Form HARD counts once per file (existing convention); each compat entry
    # is a distinct failure (spec: one FAIL per unresolved declaration).
    if [ "$form_failed" -eq 1 ]; then
      failures=$((failures + 1))
    fi
    failures=$((failures + compat_fails))
  else
    echo "ok: $skill_file"
    passed=$((passed + 1))
  fi
  warnings=$((warnings + file_warned))
done

# ---------------------------------------------------------------------------
# M4 check (change dia-086-m1-m5-agent-contracts-eval-lite, task 4.2;
# design.md Seam S3): the hypothesis question must appear AFTER the
# `<!-- FIRST-QUESTION -->` anchor in the two Socratic-interview skills, and
# each file must carry at least one explicit '?'-ending example question after
# the anchor (defense-in-depth so the anchor is never orphaned). Scoped to
# the two files below -- other skill files are unaffected (task 4.2 AC5).
# Participates in the shared HARD accounting: a missing anchor, missing
# question, wrong line order, or missing example question all FAIL and
# contribute to the existing exit-1 path.
# ---------------------------------------------------------------------------
M4_ANCHOR='<!-- FIRST-QUESTION -->'
M4_QUESTION='What is the primary hypothesis this feature/design validates, and how will you know if it is falsified?'
for m4_file in "$SKILLS_ROOT/openspec-propose/SKILL.md" "$SKILLS_ROOT/domain-grilling/SKILL.md"; do
  if [ ! -f "$m4_file" ]; then
    echo "FAIL: M4: missing skill file $m4_file" >&2
    failures=$((failures + 1))
    continue
  fi

  # `|| true` guards `set -e` when grep finds no match (exit 1).
  anchor_line="$(grep -nF "$M4_ANCHOR" "$m4_file" | head -n1 | cut -d: -f1 || true)"
  question_line="$(grep -nF "$M4_QUESTION" "$m4_file" | head -n1 | cut -d: -f1 || true)"

  m4_failed=0
  if [ -z "$anchor_line" ]; then
    echo "FAIL: M4: missing <!-- FIRST-QUESTION --> anchor in $m4_file" >&2
    m4_failed=1
  fi
  if [ -z "$question_line" ]; then
    echo "FAIL: M4: missing hypothesis question in $m4_file" >&2
    m4_failed=1
  elif [ -n "$anchor_line" ] && [ "$question_line" -le "$anchor_line" ]; then
    echo "FAIL: M4: hypothesis question (line $question_line) must appear after the FIRST-QUESTION anchor (line $anchor_line) in $m4_file" >&2
    m4_failed=1
  fi

  # Defense-in-depth: at least one explicit '?'-ending example question AFTER
  # the anchor, distinct from the hypothesis question itself. The scan stops at
  # the next section heading (`## ` or numbered step line) so it stays within
  # the file's Phase 1 section rather than counting unrelated `?`-ending lines
  # in later sections.
  if [ -n "$anchor_line" ]; then
    example_count="$(awk -v start="$anchor_line" -v skip="$question_line" '
      NR > start && NR != skip {
        if ($0 ~ /^## / || $0 ~ /^[0-9]+\. /) { exit }
        if ($0 ~ /\?[[:space:]]*$/) { n++ }
      }
      END { print n + 0 }
    ' "$m4_file")"
    if [ "$example_count" -lt 1 ]; then
      echo "FAIL: M4: no explicit '?'-ending example question after the FIRST-QUESTION anchor in $m4_file" >&2
      m4_failed=1
    fi
  fi

  if [ "$m4_failed" -eq 1 ]; then
    failures=$((failures + 1))
  else
    echo "ok: M4 hypothesis-question placement: $m4_file"
    passed=$((passed + 1))
  fi
done

# ---------------------------------------------------------------------------
# DIA-052 (T1) — two-tier cross-location duplicate detection.
#
# Tier 1 (HARD, exit 1) — byte-exact duplicate. Every SKILL.md under both
# trees is hashed once (O(n) hashing); a project file whose hash appears in
# the global tree is a byte-exact duplicate. One FAIL per project/global
# pair, collect-all (never fail-fast). Group-by-hash avoids the O(n^2)
# content comparison of the naive pairwise diff (design.md Q3 ruling).
#
# Tier 2 (SOFT, warn-only) — near-duplicate. A project skill that did NOT
# match byte-exact but shares its dirname with a global skill is diffed
# (`diff -r`); any difference emits one warn and joins the warnings bucket.
# Never flips the exit code — legitimate project-local divergence must not
# fail the build (design.md Q2 ruling).
#
# Empty project OR global tree -> dup checks are skipped (falls through to
# the summary). Missing global dir -> warn only when GLOBAL_SKILLS_ROOT was
# explicitly configured (non-empty env var); an absent default tree is the
# normal environment (contract change 2026-08-12, DIA-071; DIA-261231-dls1).
# Missing sha256sum command while the global tree is present -> exit 2 INFRA.
# ---------------------------------------------------------------------------
if [ -n "${GLOBAL_SKILLS_ROOT:-}" ]; then
  global_skills_root_explicit=1
else
  global_skills_root_explicit=0
  GLOBAL_SKILLS_ROOT="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/skills"
fi

# The global skills tree is OPTIONAL (contract change 2026-08-12, DIA-071):
# environments without global skills (the poetry-dev image ships none) skip
# the duplicate-detection tier - absence of the global tree cannot invalidate
# the project frontmatter checks (DIA-037 core purpose). Only when the dir
# EXISTS does the tier run, and only then is sha256sum required. An absent
# default tree is not a misconfiguration (DIA-261231-dls1): emit an ok line
# and keep the warning count at zero. An explicitly configured missing path
# still warns.
if [ ! -d "$GLOBAL_SKILLS_ROOT" ]; then
  if [ "$global_skills_root_explicit" -eq 1 ]; then
    echo "warn: global skills directory not found: $GLOBAL_SKILLS_ROOT - DIA-052 duplicate-detection tier skipped (global skills tree is optional; project frontmatter checks unaffected)" >&2
    warnings=$((warnings + 1))
  else
    echo "ok: global skills directory not found (default: $GLOBAL_SKILLS_ROOT) - DIA-052 duplicate-detection tier skipped"
  fi
else
  if ! command -v sha256sum >/dev/null 2>&1; then
    echo "error: sha256sum is required for duplicate detection." >&2
    exit 2
  fi
fi

# has_skill_dirs <root>: returns 0 iff <root> holds at least one
# subdirectory. With nullglob off, an empty root leaves the literal glob
# pattern — the [ -d ] guard catches that. Shared by the empty-tree guard
# below (the full processing loop keeps its inline per-dir guard to stay a
# minimal-diff from the pre-DIA-052 shape).
has_skill_dirs() {
  local root="$1"
  for d in "$root"/*/; do
    [ -d "$d" ] && return 0
  done
  return 1
}

# Empty-tree guard: no dup checks when either root holds no skill dirs
# (parallel to the existing empty-SKILLS_ROOT fall-through, design.md Q5).
if has_skill_dirs "$SKILLS_ROOT" && has_skill_dirs "$GLOBAL_SKILLS_ROOT"; then
  # Tier 1 pre-pass: hash every global SKILL.md once into an associative
  # array (hash -> dirname). O(n) build + O(1) lookups keep the detection
  # phase linear end-to-end (design.md §1); a per-project linear scan of a
  # flat file would be O(n*m). Requires bash 4+ (declared shebang bash).
  declare -A hash_to_name
  for skill_file in "$GLOBAL_SKILLS_ROOT"/*/SKILL.md; do
    [ -f "$skill_file" ] || continue
    hash_to_name["$(sha256sum "$skill_file" | cut -d' ' -f1)"]="$(basename "$(dirname "$skill_file")")"
  done

  for skill_dir in "$SKILLS_ROOT"/*/; do
    [ -d "$skill_dir" ] || continue
    skill_dir="${skill_dir%/}"
    skill_name="$(basename "$skill_dir")"
    skill_file="$skill_dir/SKILL.md"
    [ -f "$skill_file" ] || continue

    project_hash="$(sha256sum "$skill_file" | cut -d' ' -f1)"
    # O(1) hash lookup (bash 4+ assoc array). The ${var:-} guard is required
    # under `set -u`: a hash absent from the global table is an unset key.
    global_name="${hash_to_name[$project_hash]:-}"
    if [ -n "$global_name" ]; then
      # Tier 1 — byte-exact duplicate (HARD): identical content is loaded from
      # both locations, wasting context and masking drift. Name the global
      # counterpart so the project copy can be deleted (the global remains
      # authoritative).
      echo "FAIL: duplicate skill '$skill_name' (byte-exact match with global '$GLOBAL_SKILLS_ROOT/$global_name/SKILL.md')" >&2
      failures=$((failures + 1))
    elif [ -d "$GLOBAL_SKILLS_ROOT/$skill_name" ]; then
      # Tier 2 — near-duplicate (SOFT, warn-only): same dirname in both roots
      # but different content (whitespace/comment drift or an intentional
      # project-local extension such as playwright-browser / git-diff).
      if ! diff -r "$skill_dir" "$GLOBAL_SKILLS_ROOT/$skill_name" >/dev/null 2>&1; then
        echo "warn: near-duplicate skill '$skill_name' (differs from global '$GLOBAL_SKILLS_ROOT/$skill_name')" >&2
        warnings=$((warnings + 1))
      fi
    fi
  done
fi

echo "$passed passed, $failures failed, $warnings warnings"
if [ "$failures" -gt 0 ]; then
  exit 1
fi
exit 0
