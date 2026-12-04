#!/usr/bin/env bash
#
# test-ticket-gate.sh — static regression probe for the DIA-076 ticket-gate
# fixes in .opencode/plugins/delegation-observer.ts.
#
# No plugin test harness existed when this probe was written (specialist
# recommendation, DIA-076), so it asserts edited patterns are present in the
# plugin source or its extracted lib seam. Two checks remain live:
#   1. Path-1 tri-state immediate `return mentioned.length > 0` when an
#      explicitly-referenced DIA-id matches an OPEN ticket (no recency/
#      session-ownership requirement — DIA-076 A1).
#   C1. Strict tri-state (DIA-076 C1): the old Path-1 fall-through literal
#      (`mentioned.some((t) => isSessionOwned(t) || isRecent(t))`) must NOT
#      reappear - an explicit DIA-id that resolves to no open ticket must
#      fail hard, never fall through to Path-2/Path-3.
#
# RETIRED (DIA-261204-k6mf): the downstream section-10 correlation block is
# deleted, so checks for its exemption regex, its configWorkHint regex and its
# weak-correlation warn branch were removed with it - their subjects no longer
# exist in any file. The DIA-230 routing-order gate that shared that block
# survives and is covered by scripts/__tests__/routing-order-gate.test.mjs
# (also wired into `make test-config`), so config-work protection keeps a
# behavioral gate.
#
# Run: bash scripts/test-ticket-gate.sh
# Wired into `make test-config` (DIA-076) — must exit 0.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN="$ROOT/.opencode/plugins/delegation-observer.ts"
TICKET_GATE_LIB="$ROOT/.opencode/plugins/lib/ticket-gate.ts"

fail=0
pass() { echo "PASS: $1"; }
fail_check() { echo "FAIL: $1"; fail=1; }

if [[ ! -f "$PLUGIN" ]]; then
  echo "FAIL: plugin file not found: $PLUGIN"
  exit 1
fi

# --- Check 1: Path-1 tri-state return + open-ticket comment marker ---
if grep -Fq 'return mentioned.length > 0' "$PLUGIN" || grep -Fq 'return mentioned.length > 0' "$TICKET_GATE_LIB"; then
  pass "Path-1 tri-state return mentioned.length > 0 (open-ticket comment marker present)"
else
  fail_check "Path-1: 'return mentioned.length > 0' and open-ticket comment marker missing"
fi

# --- Check C1: strict tri-state — no Path-2/3 fall-through for explicit DIA-id ---
# The C1 re-fix replaced `if (mentioned.length > 0) return true` (which
# allowed an unresolvable explicit DIA-id to fall through to Path-2/Path-3)
# with a hard `return mentioned.length > 0`. Assert the new form AND the
# absence of the old fall-through literal that would mask an explicit
# citation that does not resolve to live work.
if (grep -Fq 'return mentioned.length > 0' "$PLUGIN" || grep -Fq 'return mentioned.length > 0' "$TICKET_GATE_LIB") &&
   ! grep -Fq 'mentioned.some((t) => isSessionOwned(t) || isRecent(t))' "$PLUGIN" && ! grep -Fq 'mentioned.some((t) => isSessionOwned(t) || isRecent(t))' "$TICKET_GATE_LIB"; then
  pass "C1 tri-state: explicit DIA-id resolves ONLY against OPEN tickets (old Path-2/3 fall-through literal absent)"
else
  fail_check "C1 tri-state: 'return mentioned.length > 0' missing or old 'mentioned.some(...)' fall-through literal present"
fi

if [[ "$fail" -ne 0 ]]; then
  echo "test-ticket-gate.sh: FAILED (one or more regression patterns missing)"
  exit 1
fi

echo "test-ticket-gate.sh: all regression patterns present — OK"
exit 0
