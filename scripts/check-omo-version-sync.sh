#!/usr/bin/env bash
# Active OMO runtime pin parity for the ONE canonical `dev` service (ADR 17;
# DIA-261119-cbjr): its opencode.jsonc / Dockerfile.dev declarations must agree
# with each other, and the loaded package cache must hold the declared pin.
#   The audited tree is the compose `dev` service's working_dir, mapped from
#   the /workspace mount to its repo-relative directory (default /workspace,
#   i.e. this root, when the key is absent; DIA-261125-p1kd). Config required,
#   image build file required.
#   Absent compose file / absent `dev` service / unresolvable working_dir all
#   FAIL (exit 2). The old degrade-to-skip branch silently passed the gate, so
#   it is gone: there is no second service to audit instead.
# A project-local tui.json is RETIRED, not optional: client config is
# global-only (task 8.5 deleted the file in bec4e9e8), so a re-introduced
# tui.json can never reach the runtime and its presence FAILS the gate
# (DIA-261112-exon Wave 1 review) instead of being silently ignored. The old
# optional pin-comparison leg was deleted with the file it read.
# Loaded-cache context split (P-04, DIA-261119-cbjr): the image bakes the pin
# into ~/.cache/opencode/node_modules, so inside the container a missing cache
# root FAILS closed; outside the container it is a counted skip. Unparseable or
# mismatched cache metadata fails in both contexts.
# The vendored source snapshot was removed 2026-10-22 (DIA-261022-5n2v); the
# npm package is the only runtime copy.
set -euo pipefail

root="${OMO_SYNC_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
# Shared in-container detector for the loaded-cache context split (P-04,
# DIA-261119-cbjr). Sourced from the SCRIPT's directory, not $root: $root is
# the audited tree (overridable in tests) and need not carry the helper.
# shellcheck source=scripts/in-container.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/in-container.sh"
compose="$root/docker-compose.yml"

# ---- pin extraction (one implementation, reused per service) ---------------
config_pin_of() { # <opencode.jsonc>
  sed -nE 's/^[[:space:]]*"oh-my-opencode-slim@([0-9]+\.[0-9]+\.[0-9]+)"[,]?[[:space:]]*$/\1/p' "$1"
}

image_pin_of() { # <Dockerfile.dev>
  sed -nE 's/^[[:space:]]*ARG[[:space:]]+OMO_VERSION=([0-9]+\.[0-9]+\.[0-9]+)[[:space:]]*$/\1/p' "$1"
}

require_source() { # <abs path>: a required pin source is missing -> exit 2
  [ -f "$1" ] || { echo "fail: OMO pin source missing: ${1#"$root/"}" >&2; exit 2; }
}

# require_one_pin <service tag> <file label> <value>: exactly one active pin.
require_one_pin() {
  local tag="$1" label="$2" value="$3" count
  count="$(printf '%s\n' "$value" | awk 'NF { count++ } END { print count + 0 }')"
  if [ -z "$value" ] || [ "$count" -ne 1 ]; then
    echo "fail: ${tag}: ${label} must declare exactly one active OMO version pin" >&2
    exit 2
  fi
}

# require_absent_tui <abs path> <service label>: a project-local TUI client
# config is RETIRED (client config is global-only), so its reappearance is a
# hard failure rather than a file this gate silently ignores - a silently
# ignored file is exactly how the old optional pin leg decayed into dead weight.
require_absent_tui() {
  local path="$1"
  [ ! -e "$path" ] && return 0
  echo "fail: project-local TUI client config is retired but present: ${path#"$root/"} ($2)" >&2
  exit 2
}

# check_drift <service tag> <config pin> <image pin>: the service's two
# declarations must agree. The image build file is a required source now, so
# there is no absent-leg case to tolerate.
check_drift() {
  local tag="$1" c="$2" i="$3" drifting=""
  [ "$i" = "$c" ] || drifting=" Dockerfile.dev=$i"
  [ -n "$drifting" ] || return 0
  echo "fail: OMO version drift: opencode.jsonc=$c Dockerfile.dev=$i [$tag; drifting file:$drifting]" >&2
  exit 1
}

# check_override_layer <omo dir> <display label>: prompt-override + knowledge
# guards (DIA-261022-5n2v). OMO discovers overrides by exact filename under
# this directory: a missing file silently falls back to the built-in prompt,
# and a near-miss name is never loaded at all -- so both conditions must fail
# loud here. The relative paths in the messages already name the file inside
# the resolved `dev` tree.
check_override_layer() {
  local omo="$1" display="$2" name base file extras=""
  # orchestrator.md is the empty-suffix prompt override the 3.0.9 loader
  # resolves from this ROOT directory (the preset subdir is only an overlay
  # that is tried first); it is a required override, not a tolerated extra.
  local required_overrides=(architector.md coder.md openspec-plan.md orchestrator.md reviewer.md)
  # REFERENCE-ONLY.md is the deliberate vendored-snapshot marker, not a prompt
  # override; it is the only tolerated extra *.md at the directory root.
  local allowed_extra_md=(REFERENCE-ONLY.md)

  for name in "${required_overrides[@]}"; do
    if [ ! -s "$omo/$name" ]; then
      echo "fail: OMO prompt override missing or empty: ${omo#"$root/"}/$name" >&2
      exit 2
    fi
  done

  extras=""
  for file in "$omo"/*.md; do
    base="$(basename "$file")"
    case " ${required_overrides[*]} ${allowed_extra_md[*]} " in
      *" $base "*) ;;
      *) extras="$extras $base" ;;
    esac
  done
  if [ -n "$extras" ]; then
    echo "fail: unexpected OMO prompt override file(s) at ${display}:${extras}" >&2
    exit 2
  fi

  for name in knowledge/ai-assist-sources.yaml knowledge/opencode-best-practices.md; do
    if [ ! -s "$omo/$name" ]; then
      echo "fail: OMO knowledge file missing or empty: ${omo#"$root/"}/$name" >&2
      exit 2
    fi
  done
}

# ---- canonical `dev` service: resolve its working_dir ----------------------
# Resolve the tree from the compose service so the gate reads the SAME tree the
# container runs (DIA-261125-p1kd, retargeted by DIA-261119-cbjr). The service
# mounts .:/workspace, so a working_dir of /workspace or /workspace/<sub> maps
# to the repo root or the matching repo-relative directory. There is exactly
# one workstation service since ADR 17, so an absent compose file, an absent
# `dev` service or an unresolvable working_dir FAILS (exit 2) - the old
# degrade-to-skip branch let the gate go vacuously green.
resolve_dev_working_dir() { # <compose file>: echo working_dir or a sentinel
  [ -f "$1" ] || { printf 'NO_COMPOSE\n'; return 0; }
  python3 - "$1" <<'PY' 2>/dev/null || printf 'RESOLVE_FAILED\n'
import sys
try:
    import yaml
except Exception:
    print("NO_PYYAML")
    raise SystemExit(0)
try:
    with open(sys.argv[1], encoding="utf-8") as fh:
        data = yaml.safe_load(fh) or {}
except Exception:
    print("BAD_COMPOSE")
    raise SystemExit(0)
svc = (data.get("services") or {}).get("dev")
if svc is None:
    print("NO_DEV_SERVICE")
else:
    print(svc.get("working_dir") or "/workspace")
PY
}

dev_root="" dev_tag=""
dev_wd="$(resolve_dev_working_dir "$compose")"
[ -n "$dev_wd" ] || dev_wd="RESOLVE_FAILED"
case "$dev_wd" in
  NO_COMPOSE)
    echo "fail: docker-compose.yml not found at ${compose#"$root/"}" >&2
    exit 2 ;;
  NO_DEV_SERVICE)
    echo "fail: 'dev' service not found in docker-compose.yml" >&2
    exit 2 ;;
  NO_PYYAML | BAD_COMPOSE | RESOLVE_FAILED)
    echo "fail: could not resolve the 'dev' service working_dir from docker-compose.yml" >&2
    exit 2 ;;
  /workspace)
    dev_root="$root"
    dev_tag="service dev at /workspace" ;;
  /workspace/*)
    dev_root="$root/${dev_wd#/workspace/}"
    dev_tag="service dev at $dev_wd" ;;
  *)
    echo "fail: 'dev' working_dir '$dev_wd' is outside /workspace" >&2
    exit 2 ;;
esac

config="$dev_root/.opencode/opencode.jsonc"
dockerfile="$dev_root/Dockerfile.dev"
omo_dir="$dev_root/.opencode/oh-my-opencode-slim"

require_absent_tui "$dev_root/.opencode/tui.json" "$dev_tag"
require_source "$config"
require_source "$dockerfile"

config_pin="$(config_pin_of "$config")"
image_pin="$(image_pin_of "$dockerfile")"

require_one_pin "$dev_tag" "opencode.jsonc" "$config_pin"
require_one_pin "$dev_tag" "Dockerfile.dev" "$image_pin"
check_drift "$dev_tag" "$config_pin" "$image_pin"
check_override_layer "$omo_dir" "${omo_dir#"$root/"}"

echo "ok: OMO pins aligned at $config_pin ($dev_tag)"

# ---- Loaded cache (ADR 11 decision 4) --------------------------------------
# The declared pin must be present in the package cache the runtime loads
# from. Probed against the resolved service declaration: that is the cache
# this run can see, and it is asserted after every pin/override guard so a
# missing-source or drift report keeps its own failure class. The image cache
# root is ~/.cache/opencode/node_modules (Dockerfile.dev OMO pre-population
# layer).
# Layout-aware (DIA-261119-vioa): a pnpm bake writes the versioned store
# directory <cache>/oh-my-opencode-slim@<pin>, but the image bake runs npm
# (Dockerfile.dev `npm install oh-my-opencode-slim@${OMO_VERSION}`), which
# writes <cache>/oh-my-opencode-slim and records the pin as a dependency in
# the package.json beside node_modules -- so a store-directory-only probe can
# never pass on the image. Both layouts are accepted; metadata that is absent
# or unreadable fails loud and names every path it probed (never a silent
# success, never a silent skip).
# ponytail: one cache root, one declared pin; add a second probe only if a
# cache must be checked outside the one this run can see.
cache_root="${OMO_CACHE_ROOT:-${HOME:-}/.cache/opencode/node_modules}"
cache_pkg_near="$(dirname "$cache_root")/package.json"
cache_pkg_up="$(dirname "$(dirname "$cache_root")")/package.json"

# cache_metadata_pin <package.json>: echo the declared oh-my-opencode-slim
# version and exit 0, or exit 1 when the file is unreadable or never names
# the package with a semver. Reads dependencies / devDependencies, including
# npm-alias spellings (value `npm:<name>@<ver>`, or an alias key whose value
# points at <name>@<ver>). The top-level "version" field is deliberately
# ignored: `npm init -y` seeds it with 1.0.0, which would be a false match.
cache_metadata_pin() {
  node -e '
const pkg = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
const name = "oh-my-opencode-slim";
for (const section of ["dependencies", "devDependencies"]) {
  const deps = pkg[section];
  if (!deps) continue;
  for (const key of Object.keys(deps)) {
    const spec = String(deps[key]).replace(/^npm:/, "");
    if (key !== name && !key.startsWith(name + "@") && !spec.startsWith(name + "@")) continue;
    const m = spec.match(/\d+\.\d+\.\d+/);
    if (m) { process.stdout.write(m[0]); process.exit(0); }
  }
}
process.exit(1);
' "$1" 2>/dev/null
}

if [ ! -d "$cache_root" ]; then
  # S1: name the path that was probed -- a silent skip hid that nothing ran.
  # Two contexts (P-04, DIA-261119-cbjr): the image PRE-POPULATES this cache
  # (Dockerfile.dev bakes oh-my-opencode-slim@${OMO_VERSION} into
  # ~/.cache/opencode/node_modules), and ~/.cache is a named volume seeded from
  # that image layer. Inside the container the path must therefore exist; its
  # absence means a broken image/volume, so fail closed rather than pass.
  # Outside the container the cache may legitimately be absent -- skip, never
  # count as ok. An unparseable or mismatched cache fails in BOTH contexts.
  if is_in_dev_container; then
    echo "fail: OMO cache root absent inside the dev container: ${cache_root} (the image bakes the pinned package here; a missing cache means a broken image or volume)" >&2
    exit 1
  fi
  echo "skip: OMO cache root absent: ${cache_root} (loaded-cache pin check skipped outside the dev container)"
elif [ -d "$cache_root/oh-my-opencode-slim@$config_pin" ]; then
  : # pnpm-style store entry: the directory name already carries the pin.
else
  cache_pin="" cache_meta=""
  for pkg in "$cache_pkg_near" "$cache_pkg_up"; do
    if [ -f "$pkg" ] && cache_pin="$(cache_metadata_pin "$pkg")"; then
      cache_meta="$pkg"
      break
    fi
  done
  if [ -z "$cache_pin" ]; then
    echo "fail: OMO loaded cache missing declared pin: oh-my-opencode-slim@$config_pin ($cache_root; probed package.json: $cache_pkg_near, $cache_pkg_up - absent or unreadable)" >&2
    exit 1
  fi
  if [ "$cache_pin" != "$config_pin" ]; then
    echo "fail: OMO loaded cache pin mismatch: declared oh-my-opencode-slim@$config_pin, cache metadata says oh-my-opencode-slim@$cache_pin ($cache_root; via $cache_meta)" >&2
    echo "hint: refresh the persistent cache with: npm --prefix /home/dev/.cache/opencode install oh-my-opencode-slim@$config_pin" >&2
    exit 1
  fi
fi

echo "ok: active OMO pins aligned at $config_pin"
