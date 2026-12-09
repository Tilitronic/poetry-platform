#!/usr/bin/env bash
# in-container.sh — shared in-container detection (S6, DIA-260922-cp0m).
#
# WHY: the dev-container hostname was repeated as a raw primitive in scripts
# (check-compose-config.sh, verify-pre-push.sh, verify-pre-commit.sh,
# check-stack-ready.sh). This helper provides one canonical definition: an
# explicit exact-match allowlist of the accepted hostnames, never a prefix
# match (a prefix match would wrongly accept "poetry-dev-evil"). Any other
# hostname is rejected and the caller's existing not-in-container message
# applies unchanged.
#
# Usage: source "$(dirname "${BASH_SOURCE[0]}")/in-container.sh"

# Accepted in-container hostnames (exact match, space-separated).
# TODO(DIA-261119-cbjr): poetry-dev-v2 is the single transitional allowance -
# it survives exactly ONE commit because the pre-commit hook reads this script
# from the working tree, so removing the entry in the cutover commit would
# hard-block that commit on the host it runs on. Remove it right after the host
# switchover to the canonical poetry-dev container.
DEV_CONTAINER_HOSTNAMES="poetry-dev poetry-dev-v2"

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
