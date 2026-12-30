#!/usr/bin/env bash
# lint-staged bridge for Python files (pre-commit autofix). lint-staged runs
# commands from the repo root where ruff is not on PATH (it lives in the
# api-server venv), and ruff resolves its config from the closest
# pyproject.toml, so we cd into each package root before invoking it.
#
# Path handling: lint-staged passes repo-root-relative paths. For each
# file we rebase to the package it belongs to, cd to that package root, and
# run ruff there so per-package config is picked up. Files outside the two
# Python packages are out of scope (no ruff config) and are skipped with a
# diagnostic instead of being forwarded to ruff as an unresolvable path.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/harness-config.sh"
read -r APP_GLOB PKG_GLOB _ <<<"$HARNESS_PRODUCT_GLOBS"
APP_ROOT="${APP_GLOB%/\*}"
PKG_ROOT="${PKG_GLOB%/\*}"
APP_PKG="$APP_ROOT/api-server"
PIPELINE_PKG="$PKG_ROOT/analytics-pipeline"
PHONETICS_PKG="$PKG_ROOT/phonetics-core"

# Group staged files by package: api-server paths are rebased to
# package-relative paths, analytics-pipeline paths likewise. Anything else is
# out of scope and skipped.
api_files=()
pipeline_files=()
phonetics_files=()

for f in "$@"; do
  # Normalize absolute paths (worktree or lint-staged may pass absolute)
  rel="$f"
  case "$rel" in
    "$ROOT"/*) rel="${rel#$ROOT/}" ;;
    */"$APP_PKG"/*) rel="$APP_PKG/${rel#*"$APP_PKG"/}" ;;
    */"$PIPELINE_PKG"/*) rel="$PIPELINE_PKG/${rel#*"$PIPELINE_PKG"/}" ;;
    */"$PHONETICS_PKG"/*) rel="$PHONETICS_PKG/${rel#*"$PHONETICS_PKG"/}" ;;
  esac
  case "$rel" in
    "$APP_PKG"/*) api_files+=("${rel#"$APP_PKG"/}") ;;
    "$PIPELINE_PKG"/*) pipeline_files+=("${rel#"$PIPELINE_PKG"/}") ;;
    "$PHONETICS_PKG"/*) phonetics_files+=("${rel#"$PHONETICS_PKG"/}") ;;
    *) echo "lint-python-files: skipping out-of-scope path: $f" >&2 ;;
  esac
done

# Same venv bootstrap as verify-python.sh: reuse the existing venv or create
# it on first run. `uv pip install -e ".[dev]"` is idempotent — a no-op when
# ruff (a [dev] extra) is already present. Only api-server owns a venv; the
# pipeline package reuses its ruff binary.
# DIA-260827-48iw: handle uv cache permission (root-owned /home/dev/.cache/uv)
export UV_CACHE_DIR="${UV_CACHE_DIR:-/tmp/uv-cache}"
mkdir -p "$UV_CACHE_DIR" 2>/dev/null || true
API_VENV="$ROOT/$APP_PKG/.venv"
if [ ! -x "$API_VENV/bin/python" ]; then
  (cd "$ROOT/$APP_PKG" && uv venv .venv) >/dev/null
fi
(cd "$ROOT/$APP_PKG" && uv pip install --python .venv/bin/python -q -e ".[dev]")

# run_ruff <pkg> <file...>: runs ruff check --fix + format from the package
# root so per-package pyproject.toml config applies.
run_ruff() {
  local pkg="$1"
  shift
  if [ "$#" -gt 0 ]; then
    (cd "$ROOT/$pkg" && "$ROOT/$APP_PKG/.venv/bin/ruff" check --fix "$@")
    (cd "$ROOT/$pkg" && "$ROOT/$APP_PKG/.venv/bin/ruff" format "$@")
  fi
}

# All staged paths out of scope -> do not invoke ruff at all: `ruff check --fix`
# with no paths would lint-and-fix the entire package from that cwd.
run_ruff "$APP_PKG" "${api_files[@]}"
run_ruff "$PIPELINE_PKG" "${pipeline_files[@]}"
run_ruff "$PHONETICS_PKG" "${phonetics_files[@]}"
