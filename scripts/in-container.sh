#!/usr/bin/env bash
# in-container.sh — shared in-container detection (S6, DIA-260922-cp0m).
#
# WHY: the dev-container hostname was repeated as a raw primitive in scripts
# (check-compose-config.sh, verify-pre-push.sh, verify-pre-commit.sh,
# check-stack-ready.sh). This helper provides one canonical definition: an
# explicit exact-match allowlist of the accepted hostnames, never a prefix
# match (a prefix match would wrongly accept a suffixed lookalike). Any other
# hostname is rejected and the caller's existing not-in-container message
# applies unchanged.
#
# Usage: source "$(dirname "${BASH_SOURCE[0]}")/in-container.sh"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/harness-config.sh"

# Accepted in-container hostnames (exact match, space-separated).
DEV_CONTAINER_HOSTNAMES="${HARNESS_CONTAINER_NAME:-}"

is_in_dev_container() {
  local host
  host="$(hostname 2>/dev/null || true)"
  [ -n "$host" ] || return 1
  # Pad both sides with spaces so the match is whole-token, not a prefix.
  case " $DEV_CONTAINER_HOSTNAMES " in
    *" $host "*) return 0 ;;
    *) return 1 ;;
  esac
}
