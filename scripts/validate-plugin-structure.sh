#!/usr/bin/env bash
# validate-plugin-structure.sh — S10 structural gate (DIA-260902-eqgg correction 6, F4)
# Gate A: every retained lib's canonical production symbols are referenced outside import
# Gate B: no duplicate shell definitions/policy constants (manifest, including renamed duplicates)
# Gate C: tests do not import removed aliases or use alternate/probe interfaces
# Accepts optional fixture root/path: $1 = plugin file, $2 = test glob
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN="${1:-$ROOT/.opencode/plugins/delegation-observer.ts}"
LIB_DIR="$ROOT/.opencode/plugins/lib"
TEST_GLOB="${2:-$ROOT/.opencode/plugins/__tests__}"

# If first arg is a directory (fixture root), derive PLUGIN and TEST_GLOB from it
if [ -d "${1:-}" ]; then
  PLUGIN="$1/.opencode/plugins/delegation-observer.ts"
  TEST_GLOB="$1/.opencode/plugins/__tests__"
  # Fallback if not found, try second arg
  if [ ! -f "$PLUGIN" ] && [ -n "${2:-}" ] && [ -f "$2" ]; then
    PLUGIN="$2"
  fi
fi

fail=0
pass() { echo "PASS: $1"; }
fail_msg() { echo "FAIL: $1"; fail=1; }

# Gate A — each retained lib's canonical symbols must be referenced outside import, not merely imported
echo "=== Gate A: production symbol usage outside import ==="
# Map of lib -> canonical symbols that must be used outside import.
# DIA-261112-exon Commit A (closes DIA-261023-fuvx): the map started as the
# SIX live lib modules; DIA-261231-1x6m added lib/harness.ts as the seventh
# observer-imported module. lib/capability.ts and lib/circuit-breaker.ts are
# deleted, so their symbols moved to the Gate B anti-resurrection list below;
# a manifest entry for a deleted file can only ever pass vacuously.
# DIA-261204-k6mf: TICKET_ID_FIND_RE left this list. Id semantics consolidated
# into lib/ticket-gate.ts resolveGoverningTicketId, so the shell keeps the regex
# ONLY as a re-export for the parser-contract tests (dia-ticket-id-parser) and
# no longer uses it inline - the two remaining symbols still prove the seam is
# imported and used rather than reimplemented.
declare -A gateA_symbols=(
  ["errors"]="errorMessage"
  ["ticket-gate"]="scanTickets isMetaTaskBypass"
  ["routing-gate"]="evaluateRoutingGate"
  ["envelope-gate"]="evaluateEnvelopeDuplication"
  ["bash-write-gate"]="classifyBashWrite"
  ["formatter"]="runEditTimeFormatter"
  ["harness"]="loadHarnessConfig"
)
retained=(errors ticket-gate routing-gate envelope-gate bash-write-gate formatter harness)
# Manifest boundary (DIA-261112-exon E): these seven are the lib modules
# delegation-observer.ts imports. A separate live file, destination-policy.ts,
# is imported by .opencode/plugins/fetch-source-tool.ts (the V2 custom-tool
# plugin; it moved there from .opencode/tools in DIA-261204-l2kw) and is
# deliberately NOT in this manifest - this gate proves the observer's own
# seams, and adding a module the observer never imports would make the leg
# pass vacuously.
for lib in "${retained[@]}"; do
  # Check module is imported
  if ! grep -Fq "from \"./lib/${lib}.ts\"" "$PLUGIN" && ! grep -Fq "from './lib/${lib}.ts'" "$PLUGIN" && ! grep -Fq "from \"./lib/${lib}\"" "$PLUGIN"; then
    fail_msg "lib ${lib}.ts has NO production importer in delegation-observer.ts"
    continue
  fi
  # Check each canonical symbol is referenced outside import
  symbols_for_lib=${gateA_symbols[$lib]:-}
  for sym in $symbols_for_lib; do
    # Check symbol appears at least twice (once in import, once outside) and at least one outside import block inner lines
    total=$(grep -c -E "\b${sym}\b" "$PLUGIN" || true)
    outside=$(grep -Ev "^\s*(import|export)" "$PLUGIN" | grep -c -E "\b${sym}\b" || true)
    # Also check for actual usage (with parens, assignment, bracket, or closing bracket) to exclude import inner lines that are just "  sym,"
    usage=$(grep -E "\b${sym}\b" "$PLUGIN" | grep -v -E "^\s*(import|export)" | grep -E "\b${sym}\b.*\(|\b${sym}\b.*=|\b${sym}\b.*\[|\b${sym}\b.*\]|\b${sym}\b.*;" | wc -l || true)
    if [ "$total" -lt 2 ] || [ "$usage" -eq 0 ]; then
      fail_msg "lib ${lib}.ts symbol '${sym}' not referenced outside import (only imported, not used) total=$total usage=$usage"
    else
      pass "lib ${lib}.ts symbol '${sym}' referenced outside import"
    fi
  done
done

# Gate B — manifest of prohibited shell definitions/policy constants, including renamed duplicates
echo "=== Gate B: no duplicate shell definitions (manifest) ==="
# Symbol-name prohibitions — must only appear as imports, never as local defs.
# DIA-261204-k6mf F5: keywordsCorrelate / evaluateTicketCorrelation /
# isTicketGateBlocked left the list with the section-10 correlation code - a
# name that no longer exists anywhere can only produce a vacuous PASS.
# DIA-261203-uwmi, same reason: appendRow / captureConfigLoadSignal /
# atomicWriteBootMarker (journal, ADR 16) and stallThresholdMinutes /
# STALL_SWEEP_KEY (stall sweep) are gone. appendMessageRow stays on purpose:
# an anti-resurrection guard on a name that must not come back.
# DIA-261112-exon Commit A: the circuit-breaker and capability modules are now
# DELETED, so their symbols are kept here as anti-resurrection guards - a
# re-added local definition anywhere in the shell fails this gate.
prohibited_symbols=(
  parseFrontmatterFields parseTicketDate scanTickets isMetaTaskBypass
  appendMessageRow
  isFormatterIgnoredPath extractPatchPaths runEditTimeFormatter
  ToolCircuitBreaker CB_WINDOW_SIZE CB_ERROR_THRESHOLD CB_COOLDOWN_MS
  mintCapabilityToken verifyCapabilityToken CAPABILITY_SECRET
)
for sym in "${prohibited_symbols[@]}"; do
  if grep -Eq "^\s*(function|const|let|var|class)\s+${sym}\b" "$PLUGIN"; then
    fail_msg "shell defines duplicate seam symbol '${sym}' (should only be import)"
  else
    pass "no duplicate shell def for '${sym}'"
  fi
done

# Policy constants / behavioral strings that survive renaming — even renamed duplicates must be caught
# Check for duplicate constant values or behavioral patterns that indicate inline reimplementation
# FORMATTER_MAX_BYTES duplicated as 1024*1024 or 1048576, FORMATTER_TIMEOUT, stall intervals, HMAC, etc.
# The formatter policy lives in lib/formatter.ts, so a renamed duplicate
# constant in the shell is an inlined formatter body. Runs UNCONDITIONALLY: the
# old wrapper only fired when the module was NOT imported, which is never true
# while delegation-observer.ts imports ./lib/formatter.ts, so the leg asserted
# nothing (DIA-261112-exon E).
if grep -Eq "^\s*(const|let|var)\s+MY_FORMATTER" "$PLUGIN"; then
  fail_msg "shell defines renamed duplicate formatter policy constant (MY_FORMATTER_*)"
fi
# Check for inline HMAC reimplementation. lib/capability.ts is deleted
# (DIA-261112-exon Commit A), so this is now a pure anti-resurrection guard:
# no HMAC may re-enter the shell at all.
if grep -q "createHmac.*sha256" "$PLUGIN"; then
  fail_msg "shell contains inline HMAC logic (capability tokens are deleted)"
fi
# Check for renamed stall logic: getStallMinutes, MY_STALL_KEY, etc.
if grep -Eq "^\s*function\s+getStallMinutes\b|^\s*const\s+MY_STALL" "$PLUGIN"; then
  fail_msg "shell defines renamed duplicate stall-sweep logic (getStallMinutes/MY_STALL_*)"
fi
# Check for renamed formatter duplicate
if grep -Eq "^\s*const\s+MY_FORMATTER" "$PLUGIN" || grep -Eq "^\s*function\s+checkIgnored" "$PLUGIN"; then
  fail_msg "shell defines renamed duplicate formatter logic"
fi

# Gate C — tests must use canonical production interface only, no alternate/probe
echo "=== Gate C: tests on production interface (canonical only) ==="
removed_aliases=(
  checkTicketGate evaluateGate isMetaTask shouldBypassTicketGate
  createStallSweeper createToolCircuitBreaker createBreaker parseAndExec
)
for alias in "${removed_aliases[@]}"; do
  if grep -R --include='*.mjs' --include='*.ts' -n "import.*\b${alias}\b" "$TEST_GLOB" 2>/dev/null | grep -v "^\s*//" | grep -q .; then
    fail_msg "test file imports removed alias '${alias}'"
  else
    pass "no test imports removed alias '${alias}'"
  fi
done

# Check for alternate/probe pattern: requireAny, alternate-name arrays
if grep -R --include='*.mjs' --include='*.ts' -n "requireAny" "$TEST_GLOB" 2>/dev/null | grep -v "^\s*//" | grep -q .; then
  fail_msg "test uses requireAny alternate/probe interface (must use canonical import directly)"
else
  pass "no requireAny probe in tests"
fi

# Check for alternate-name probe arrays like ["scanTickets","scan"] or ["mintCapabilityToken","mintToken"]
if grep -R --include='*.mjs' -q "from.*lib.*scanTickets.*scan\|from.*lib.*mintCapabilityToken.*mintToken" "$TEST_GLOB" 2>/dev/null; then
  fail_msg "test uses alternate-name probe array for canonical symbols"
else
  pass "no alternate-name probe arrays"
fi

# Ensure at least one canonical import exists (positive check) — check for createTicketGate string anywhere (dynamic or static import)
if ! grep -R --include='*.mjs' -q "createTicketGate" "$TEST_GLOB" 2>/dev/null; then
  fail_msg "no canonical import of createTicketGate found in tests (Gate C positive check)"
else
  pass "canonical import createTicketGate found"
fi

if [ "$fail" -ne 0 ]; then
  echo "validate-plugin-structure.sh: FAILED"
  exit 1
fi
echo "validate-plugin-structure.sh: all structural gates PASS"
exit 0
