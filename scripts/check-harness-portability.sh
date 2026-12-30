#!/usr/bin/env bash
# Portability gate for harness-owned files (DIA-261230-2tlq).
# Scans scripts/, .husky/, .github/workflows/ and the root Makefile for
# hardcoded project literals. Product trees, docs, the hidden agent runtime
# directory, the root manifest, test suites and this script itself are out of
# scope. The marked HARNESS-FALLBACK-DEFAULTS region in
# scripts/harness-config.mjs is the sole allowed location for repo defaults.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="${PORTABILITY_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"

if [ ! -d "$ROOT" ]; then
  echo "check-harness-portability: root not found: $ROOT" >&2
  exit 2
fi

LITERALS=(
  "poetry-platform"
  "poetry-dev"
  "apps/"
  "packages/"
  "docs/dev-infra-audit/tickets"
)

# SCAN_ROOTS mirrors .harness.yaml paths.harness_globs (scripts, .husky,
# .github/workflows, Makefile). The gate is intentionally self-contained so
# it can scan arbitrary PORTABILITY_ROOT trees without needing the manifest.
SCAN_ROOTS=()
[ -d "$ROOT/scripts" ] && SCAN_ROOTS+=("$ROOT/scripts")
[ -d "$ROOT/.husky" ] && SCAN_ROOTS+=("$ROOT/.husky")
[ -d "$ROOT/.github/workflows" ] && SCAN_ROOTS+=("$ROOT/.github/workflows")
[ -f "$ROOT/Makefile" ] && SCAN_ROOTS+=("$ROOT/Makefile")

files=()
if [ "${#SCAN_ROOTS[@]}" -gt 0 ]; then
  while IFS= read -r file; do
    [ -n "$file" ] || continue
    rel="${file#"$ROOT"/}"
    case "$rel" in
      scripts/__tests__/*) continue ;;
      scripts/__pycache__/*) continue ;;
      */__pycache__/*) continue ;;
      scripts/check-harness-portability.sh) continue ;;
      *.pyc) continue ;;
    esac
    files+=("$file")
  done < <(find "${SCAN_ROOTS[@]}" -type f -print 2>/dev/null | LC_ALL=C sort)
fi

status=0
for file in "${files[@]}"; do
  rel="${file#"$ROOT"/}"
  skip_fallback=0
  is_harness_mjs=0
  case "$rel" in
    scripts/harness-config.mjs) is_harness_mjs=1 ;;
  esac
  lineno=0
  while IFS= read -r line || [ -n "$line" ]; do
    lineno=$((lineno + 1))
    if [ "$is_harness_mjs" = 1 ]; then
      case "$line" in
        *HARNESS-FALLBACK-DEFAULTS-BEGIN*) skip_fallback=1; continue ;;
        *HARNESS-FALLBACK-DEFAULTS-END*) skip_fallback=0; continue ;;
      esac
      if [ "$skip_fallback" = 1 ]; then
        continue
      fi
    fi
    for literal in "${LITERALS[@]}"; do
      case "$line" in
        *"$literal"*)
          printf '%s:%s: forbidden literal: %s\n' "$rel" "$lineno" "$literal" >&2
          status=1
          ;;
      esac
    done
  done < "$file"
done

exit "$status"
