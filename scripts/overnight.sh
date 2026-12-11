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
#   declared as explicit denies in the config the run loads. Those rules live in
#   the unified config: rm / rm -rf / rmdir / chmod / chown, the docker/podman
#   volume+prune family, podman compose down -v, the git reset/clean/branch-
#   delete guards and the whole force-push family (including the
#   --force-with-lease=<value> equals forms).
#
# WHY THERE IS NO OPENCODE_PERMISSION / SEPARATE PROFILE ANY MORE:
#   V1-era overnight.sh extracted a permission block from
#   .opencode/opencode-overnight.jsonc and exported it as OPENCODE_PERMISSION.
#   OpenCode 2.3.2 does not read that variable (zero occurrences in every
#   shipped binary; the V2 `permissions` array is the native channel), so the
#   overlay was inert and only the profile file itself had any effect. The
#   profile's genuinely-missing rules were merged into the unified config and
#   the profile was retired (DIA-261119-yuv6): this wrapper now launches the
#   project config with --auto.
#
# SAFETY INVARIANT (fail closed, DIA-261119-yuv6 F-01):
#   BEFORE exec'ing opencode the launcher proves the baseline is actually
#   enforced: every pattern of OVERNIGHT_DENY_BASELINE must resolve to "deny"
#   under V2 last-match evaluation (a later allow rule out-ranks an earlier
#   deny, so key presence is NOT evidence). Resolution runs through the shared
#   .opencode/scripts/lib/jsonc-parse.js --deny-baseline mode - the same parser
#   and resolver the config gate uses, never a second tokenizer. A missing
#   config, a missing `permissions` array, a softened/overridden rule, or a
#   missing node/opencode binary exits 1 and NEVER launches opencode.
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="$PROJECT_ROOT/.opencode/opencode.jsonc"
LIB="$PROJECT_ROOT/.opencode/scripts/lib/jsonc-parse.js"
NODE_BIN="${NODE_BIN:-node}"

usage() {
  cat <<'USAGE'
overnight.sh - autonomous overnight opencode session against the hardened
project config (.opencode/opencode.jsonc).

The config denies the destructive baseline (rm / rm -rf / rmdir / chmod / chown
/ docker+podman volume rm and system prune / podman compose down -v /
git reset --hard / git clean / git branch -d|-D|--delete / git push --force,
-f, --force-with-lease incl. the =<value> forms) for EVERY lane; --auto
auto-approves only what is not explicitly denied.

Before launching, every one of the 15 baseline patterns is resolved against the
config with last-match semantics; a missing, softened or overridden deny exits 1
(fail closed).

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

if ! command -v "$NODE_BIN" >/dev/null 2>&1; then
  echo "error: node not found (NODE_BIN=$NODE_BIN); cannot verify the hardened baseline" >&2
  exit 1
fi

# Fail-closed preflight (POSIX: no arrays, one quoted argument per pattern).
# The DIA-134 baseline v2 is the launcher's expected contract (developer-approved
# 2026-08-14; v2 adds the four DIA-186 podman mirrors, approved 2026-09-22).
# The library resolves each pattern with findLast over the V2 `permissions`
# ruleset and exits 1 naming every pattern that is missing or not denied.
if ! "$NODE_BIN" "$LIB" --deny-baseline "$CONFIG" \
  'rm *' \
  'rm -rf *' \
  'rmdir *' \
  'chmod *' \
  'chown *' \
  'docker volume rm *' \
  'docker system prune *' \
  'docker system prune -af*' \
  'podman volume rm *' \
  'podman system prune *' \
  'podman system prune -af*' \
  'podman compose down -v' \
  'git reset --hard *' \
  'git clean -fd*' \
  'git push --force*'
then
  echo "error: overnight baseline is not fully denied in $CONFIG; refusing to launch opencode" >&2
  exit 1
fi

echo "=== overnight opencode session (DIA-126(a) + DIA-134 hardened config) ==="
echo "config  : $CONFIG"
echo "auto    : on (--auto: ask-level permissions auto-approved, explicit denies enforced)"
echo "hardened: 15-rule destructive baseline verified -> DENY (last-match resolved)"

if [ "${1:-}" = "run" ]; then
  shift
  exec opencode run --auto --title "overnight autonomous run (DIA-126 hardened)" "$@"
fi

exec opencode --auto "$@"
