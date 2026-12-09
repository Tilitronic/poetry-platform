#!/usr/bin/env bash
# overnight.sh - launch an autonomous overnight opencode session against the
# unified project config (.opencode/opencode.jsonc), which carries the hardened
# permission baseline itself (DIA-261119-yuv6, wave 3).
#
# Usage:
#   scripts/overnight.sh                  interactive TUI (opencode --auto)
#   scripts/overnight.sh run "prompt..."  scripted run (opencode run --auto)
#   scripts/overnight.sh [opencode flags] passthrough (e.g. -s <session>)
#   scripts/overnight.sh -h|--help        show usage
#
# WHY (the DIA-126 overnight stall/destruction problem):
#   An unattended run uses `opencode --auto`, which auto-approves every
#   ASK-level permission. DENY stays enforced (OpenCode short-circuits on deny
#   before any auto-approval), so the destructive-command baseline must be
#   declared as explicit denies in the config the run loads. Those rules now
#   live in the unified config: rm / rm -rf / rmdir / chmod / chown, the
#   docker/podman volume+prune family, podman compose down -v, the git
#   reset/clean/branch-delete guards and the whole force-push family
#   (including the --force-with-lease=<value> equals forms).
#
# WHY THERE IS NO OPENCODE_PERMISSION / SEPARATE PROFILE ANY MORE:
#   V1-era overnight.sh extracted a permission block from
#   .opencode/opencode-overnight.jsonc and exported it as OPENCODE_PERMISSION.
#   OpenCode 2.3.2 does not read that variable (zero occurrences in every
#   shipped binary; the V2 `permissions` array is the native channel), so the
#   overlay was inert and only the profile file itself had any effect. The
#   profile's genuinely-missing rules were merged into the unified config and
#   the profile was retired (DIA-261119-yuv6): this wrapper now launches the
#   project config with --auto and nothing else.
#
# SAFETY INVARIANT (fail closed): a missing unified config or a missing
# `opencode` binary exits 1 and NEVER launches opencode. The hardened rules
# themselves are gated by `make test-config` (audit-agent-tool-coverage plus
# review of this config's diff).
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="$PROJECT_ROOT/.opencode/opencode.jsonc"

usage() {
  cat <<'USAGE'
overnight.sh - autonomous overnight opencode session against the hardened
project config (.opencode/opencode.jsonc).

The config denies the destructive baseline (rm / rm -rf / rmdir / chmod / chown
/ docker+podman volume rm and system prune / podman compose down -v /
git reset --hard / git clean / git branch -d|-D|--delete / git push --force,
-f, --force-with-lease incl. the =<value> forms) for EVERY lane; --auto
auto-approves only what is not explicitly denied.

Usage:
  scripts/overnight.sh                  interactive TUI (opencode --auto)
  scripts/overnight.sh run "prompt..."  scripted run (opencode run --auto)
  scripts/overnight.sh [opencode flags] passthrough (e.g. -s <session>)
  scripts/overnight.sh -h|--help        show this usage
USAGE
}

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  usage
  exit 0
fi

if [ ! -f "$CONFIG" ]; then
  echo "error: unified opencode config not found: $CONFIG" >&2
  exit 1
fi

if ! command -v opencode >/dev/null 2>&1; then
  echo "error: opencode not found on PATH" >&2
  exit 1
fi

echo "=== overnight opencode session (DIA-126(a) + DIA-134 hardened config) ==="
echo "config  : $CONFIG"
echo "auto    : on (--auto: ask-level permissions auto-approved, explicit denies enforced)"
echo "hardened: destructive baseline declared as deny in the unified config"

if [ "${1:-}" = "run" ]; then
  shift
  exec opencode run --auto --title "overnight autonomous run (DIA-126 hardened)" "$@"
fi

exec opencode --auto "$@"
