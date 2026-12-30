#!/usr/bin/env bash
# Sourceable loader for the declarative harness manifest (DIA-261230-2tlq).
# Host hooks and scripts that source this helper require Node 22+ or Bun 1.3+
# on the host PATH (or at a standard absolute runtime path).
# Computes the repo root from this helper's location, invokes
# scripts/harness-config.mjs with node (or bun fallback), and evals ONLY the
# single-quote-escaped export lines emitted by --export-sh (safe for values
# containing quotes, backticks and $(...)). HARNESS_MANIFEST is honoured by
# the reader; no arguments are passed here so env override applies. The helper
# is intentionally re-runnable: sourcing it again after changing
# HARNESS_MANIFEST reloads the new manifest values.

_HARNESS_CONFIG_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_HARNESS_CONFIG_ROOT="$(cd "$_HARNESS_CONFIG_LIB_DIR/../.." && pwd)"
_HARNESS_CONFIG_MJS="$_HARNESS_CONFIG_ROOT/scripts/harness-config.mjs"

_HARNESS_CONFIG_RUNTIME=""
if command -v node >/dev/null 2>&1; then
  _HARNESS_CONFIG_RUNTIME="$(command -v node)"
elif command -v bun >/dev/null 2>&1; then
  _HARNESS_CONFIG_RUNTIME="$(command -v bun)"
else
  for _candidate in /usr/local/bin/node /usr/bin/node /usr/local/bin/bun /usr/bin/bun; do
    if [ -x "$_candidate" ]; then
      _HARNESS_CONFIG_RUNTIME="$_candidate"
      break
    fi
  done
  unset _candidate
fi
if [ -z "$_HARNESS_CONFIG_RUNTIME" ]; then
  echo "harness-config: Node 22+ or Bun 1.3+ is required (no node or bun runtime found)" >&2
  return 1 2>/dev/null || exit 1
fi

_HARNESS_CONFIG_EXPORTS="$("$_HARNESS_CONFIG_RUNTIME" "$_HARNESS_CONFIG_MJS" --export-sh)" || {
  echo "harness-config: failed to load manifest via $_HARNESS_CONFIG_MJS" >&2
  return 1 2>/dev/null || exit 1
}
eval "$_HARNESS_CONFIG_EXPORTS"
unset _HARNESS_CONFIG_EXPORTS
