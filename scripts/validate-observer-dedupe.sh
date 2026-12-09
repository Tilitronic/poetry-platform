#!/usr/bin/env bash
# DIA-260821-5r03: observer duplicate-registration dedupe gate (make test-config).
#
# Enforces the single-source-of-truth invariant: observer plugins load ONLY via
# auto-discovery of .opencode/plugins/*.ts. No config layer may contain an
# explicit plugin-array entry whose resolved basename matches an auto-discovered
# observer (that would double-load it: explicit + auto-discovery), nor may the
# same basename appear twice within one array.
#
# JSONC note: the config files are JSONC (// and /* */ comments + trailing
# commas). jq cannot parse JSONC, so we strip comments with a small string-aware
# node snippet (mirrors .opencode/scripts/lib/jsonc-parse.js, used by
# validate-opencode-config.sh). The resolution + duplicate logic is pure jq, so
# no new dependency is introduced beyond node (already required by test-config).
#
# Exit codes: 0 no duplicate registration, 1 duplicate found or listed config
# missing, 2 infra error.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGINS_DIR="$ROOT/.opencode/plugins"

# --- Auto-discovered observer basenames (canonical: strip .ts/.js) -----------
observed=""
if [ -d "$PLUGINS_DIR" ]; then
  # Indexed array (bash-3 safe). Collect every *.ts / *.js in the plugins dir.
  files=""
  for f in "$PLUGINS_DIR"/*.ts "$PLUGINS_DIR"/*.js; do
    [ -e "$f" ] || continue
    b="$(basename "$f")"
    # canonical: drop .ts/.js
    b="${b%.ts}"
    b="${b%.js}"
    if [ -z "$files" ]; then
      files="$b"
    else
      files="$files
$b"
    fi
  done
  observed="$(printf '%s\n' "$files" | grep -v '^$' | jq -R . | jq -s .)"
else
  observed="[]"
fi

# --- Config layers to inspect -------------------------------------------------
# `.opencode/tui.json` is deliberately absent: task 8.5 deleted it (V2 client
# config is global-only). The project-level layer it represented no longer
# exists, so listing it would fail closed on a file that cannot come back.
# OBSERVER_DEDUPE_CONFIGS is the hermetic-test seam (F-06): a space-separated
# list of config layers to inspect. The live gate always inspects the two
# project layers.
if [ -n "${OBSERVER_DEDUPE_CONFIGS:-}" ]; then
  # shellcheck disable=SC2206  # deliberate word-splitting of the seam list
  CONFIGS=(${OBSERVER_DEDUPE_CONFIGS})
else
  CONFIGS=(
    "$ROOT/.opencode/opencode.jsonc"
    "$ROOT/.opencode/oh-my-opencode-slim.jsonc"
  )
fi

# Emit the plugin array (array of strings) as JSON. JSONC comment-stripping via
# node (jq cannot parse JSONC). Reads the V2 canonical `plugins` key first and
# falls back to the deprecated V1 `plugin` alias (DIA-261112-exon); V2 object
# entries `{package, options}` are reduced to their package string. Returns
# "[]" when neither key is present.
plugin_array() {
  node -e '
    const fs = require("fs");
    const src = fs.readFileSync(process.argv[1], "utf8");
    let out = "", inStr = null, line = false, block = false;
    for (let i = 0; i < src.length; i++) {
      const c = src[i], n = src[i + 1];
      if (line) { if (c === "\n") { line = false; out += c; } continue; }
      if (block) { if (c === "*" && n === "/") { block = false; i++; } continue; }
      if (inStr) {
        if (c === "\\") { out += c + (n || ""); i++; continue; }
        out += c; if (c === inStr) inStr = null; continue;
      }
      if (c === "\"" || c === "'\''") { inStr = c; out += c; continue; }
      if (c === "/" && n === "/") { line = true; i++; continue; }
      if (c === "/" && n === "*") { block = true; i++; continue; }
      if (c === ",") {
        let j = i + 1;
        while (j < src.length && /\s/.test(src[j])) j++;
        if (src[j] === "}" || src[j] === "]") continue;
        out += c; continue;
      }
      out += c;
    }
    const cfg = JSON.parse(out);
    // Fail closed (DIA-261119-yuv6): a plugin-related key the gate does not
    // recognize would make every entry list empty and pass the duplicate check
    // vacuously. The V2 key is `plugins`; `plugin` is the deprecated V1 alias.
    const RECOGNIZED = ["plugins", "plugin"];
    const pluginish = Object.keys(cfg).filter((k) => /plugin/i.test(k) && !RECOGNIZED.includes(k));
    if (pluginish.length > 0) {
      console.error("unrecognized plugin key(s): " + pluginish.join(", "));
      process.exit(1);
    }
    const configured = cfg.plugins ?? cfg.plugin;
    // A config that declares no plugin array at all is not a plugin manifest
    // (the preset registry). "null" tells the caller nothing was checked here;
    // the caller fails closed when NO listed config declares one.
    if (configured === undefined) {
      process.stdout.write("null");
      process.exit(0);
    }
    if (!Array.isArray(configured)) {
      console.error("recognized plugin key is not an array");
      process.exit(1);
    }
    const entries = configured;
    const pkgs = entries.map((e) => {
      if (typeof e === "string") return e;
      if (Array.isArray(e)) return typeof e[0] === "string" ? e[0] : "";
      if (e && typeof e === "object") return typeof e.package === "string" ? e.package : "";
      return "";
    });
    process.stdout.write(JSON.stringify(pkgs.filter((e) => e.length > 0)));
  ' "$1"
}

fail=0
checked=0
for cfg in "${CONFIGS[@]}"; do
  if [ ! -f "$cfg" ]; then
    echo "FAIL  listed config layer not found: $cfg" >&2
    fail=1
    continue
  fi
  arr_json="$(plugin_array "$cfg")" || {
    echo "FAIL  unrecognized plugin array in: $cfg (expected the V2 'plugins' key or the V1 'plugin' alias)" >&2
    fail=1
    continue
  }
  if [ "$arr_json" = "null" ]; then
    echo "ok:   no plugin array declared in: $cfg (not a plugin manifest)"
    continue
  fi
  checked=$((checked + 1))
  # Resolve each entry to a canonical basename and flag duplicates:
  #   within_dup  - same basename twice in this array
  #   explicit_dup - a basename matches an auto-discovered observer
  check="$(printf '%s' "$arr_json" | jq -c --argjson obs "$observed" '
    def canon:
      gsub("^file://"; "")
      | gsub("^\\./"; "")
      | split("/") | last
      | gsub("@[^/]*$"; "")
      | sub("\\.(ts|js)$"; "");
    map(canon) as $names
    | ($names | length) as $n
    | ($names | unique | length) as $u
    | ([$names[] | select(. as $x | $obs | index($x))] | length) as $e
    | {names: $names, within_dup: ($n != $u), explicit_dup: ($e > 0)}
  ')"
  within_dup="$(printf '%s' "$check" | jq -r '.within_dup')"
  explicit_dup="$(printf '%s' "$check" | jq -r '.explicit_dup')"
  if [ "$within_dup" = "true" ] || [ "$explicit_dup" = "true" ]; then
    echo "FAIL  duplicate observer registration in: $cfg"
    echo "      resolved plugin basenames: $(printf '%s' "$check" | jq -c '.names')"
    if [ "$explicit_dup" = "true" ]; then
      echo "      an explicit entry matches an auto-discovered observer in .opencode/plugins/"
    fi
    if [ "$within_dup" = "true" ]; then
      echo "      a basename appears more than once in this plugin array"
    fi
    fail=1
  else
    echo "ok:   no duplicate observer registration in: $cfg"
  fi
done

if [ "$checked" -eq 0 ]; then
  echo "FAIL  no listed config declares a plugin array - the duplicate check would pass vacuously" >&2
  fail=1
fi

if [ "$fail" -ne 0 ]; then
  echo "error: observer duplicate-registration gate failed." >&2
  exit 1
fi
echo "ok: observer duplicate-registration gate passed"
exit 0
