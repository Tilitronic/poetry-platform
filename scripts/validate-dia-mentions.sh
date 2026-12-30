#!/usr/bin/env bash
# Validates DIA ticket mention format (DIA-234): every DIA reference in prose
# text should include a human-readable slug (e.g., "DIA-190 'fix-auth-bug'"),
# not a bare ID alone (e.g., just "DIA-190").
#
# Scope: AGENTS.md only (the canonical reference for DIA mention format).
# Dispatch payloads and review output (session logs, handoffs) are ephemeral
# and rotated, so bare references there are acceptable. AGENTS.md is the
# persistent documentation that agents and humans reference, so it must be
# correct. CHANGELOG.md is excluded -- historical bare refs are grandfathered.
# Exclusions: README index table rows, ticket filenames, frontmatter, code.
# Grandfathering: the bare references already in AGENTS.md when this gate became
# enforcing are allowed (DIA-234) as a `<relative path>:<matched id token>`
# MULTISET allowlist (see GRANDFATHERED_REFS). A NEW bare reference, or one more
# occurrence of an already-listed token, pushes the observed multiset above the
# allowlist for that entry and fails the gate; fixing an old one only shrinks
# the observed set, so the baseline never needs to grow. No line numbers are
# pinned - they are brittle and an unrelated edit must not redden the gate.
# Exit codes: 0 clean or only grandfathered bare references, 1 new bare reference.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/harness-config.sh"
TICKET_PREFIX="${HARNESS_TICKET_PREFIX:-DIA}"

# Grandfathered bare references, one '<relative path>:<matched id token>' per
# line, duplicates meaningful (multiset). Kept sorted for reviewability; the
# comparison sorts both sides anyway.
GRANDFATHERED_REFS="$(
  cat <<'EOF'
AGENTS.md:DIA-001
AGENTS.md:DIA-063
AGENTS.md:DIA-079
AGENTS.md:DIA-094
AGENTS.md:DIA-094
AGENTS.md:DIA-094
AGENTS.md:DIA-105
AGENTS.md:DIA-105-edit
AGENTS.md:DIA-115
AGENTS.md:DIA-174
AGENTS.md:DIA-174
AGENTS.md:DIA-174
AGENTS.md:DIA-174
AGENTS.md:DIA-175
AGENTS.md:DIA-175
AGENTS.md:DIA-183
AGENTS.md:DIA-190
AGENTS.md:DIA-217
AGENTS.md:DIA-217
AGENTS.md:DIA-217
AGENTS.md:DIA-217
AGENTS.md:DIA-229
AGENTS.md:DIA-234
AGENTS.md:DIA-234
AGENTS.md:DIA-260819-a1b2
AGENTS.md:DIA-260820-jlu0
AGENTS.md:DIA-260820-y268
AGENTS.md:DIA-260831-h3i4
AGENTS.md:DIA-260831-h3i4
AGENTS.md:DIA-260831-h3i4
AGENTS.md:DIA-260831-h3i4
AGENTS.md:DIA-260831-h3i4
AGENTS.md:DIA-261006-y72h
AGENTS.md:DIA-261021-cs3v
AGENTS.md:DIA-261112-exon
EOF
)"

observed=()

check_file() {
  local src="$1" rel="$2" linenum=0 line
  while IFS= read -r line; do
    linenum=$((linenum + 1))
    # Skip non-prose lines
    case "$line" in
      '---') continue ;;
      '<!--'*) continue ;;
      '-->'*) continue ;;
      '~~~'*) continue ;;
      '    '*) continue ;;
      "| $TICKET_PREFIX-"*) continue ;;
      "$TICKET_PREFIX-"*'.md'*) continue ;;
      'schema-version'*) continue ;;
      '#!'*) continue ;;
    esac
    # Find ticket-prefix references
    local dia_ids
    dia_ids="$(printf '%s' "$line" | grep -oE "${TICKET_PREFIX}-[0-9]+(-[a-z0-9]{4})?" || true)"
    [ -n "$dia_ids" ] || continue
    local dia_id rest
    while IFS= read -r dia_id; do
      [ -n "$dia_id" ] || continue
      rest="${line#*"$dia_id"}"
      # Strip leading whitespace, then check for quote (slug follows space+quote)
      rest="${rest#"${rest%%[![:space:]]*}"}"
      if [ "${rest:0:1}" = "'" ] || [ "${rest:0:1}" = '"' ]; then
        continue  # Has slug
      fi
      echo "warn: $rel:$linenum: bare '$dia_id' (expected '$dia_id slug')" >&2
      observed+=("$rel:$dia_id")
    done <<< "$dia_ids"
  done < "$src"
}

# Scan AGENTS.md only (CHANGELOG.md excluded -- historical bare refs are grandfathered)
[ -f "$ROOT/AGENTS.md" ] && check_file "$ROOT/AGENTS.md" "AGENTS.md"

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

# Multiset difference: `comm -13` prints exactly the observed entries with no
# remaining allowance - a new token, or one occurrence beyond the listed count.
# An entry the allowlist marks but the tree no longer contains simply drops out
# of the difference, so cleaning one up keeps the gate green.
if [ "${#observed[@]}" -gt 0 ]; then
  printf '%s\n' "${observed[@]}" | sort > "$workdir/observed"
else
  : > "$workdir/observed"
fi
printf '%s\n' "$GRANDFATHERED_REFS" | sed '/^$/d' | sort > "$workdir/allowed"

new_refs="$(comm -13 "$workdir/allowed" "$workdir/observed")"

if [ -n "$new_refs" ]; then
  new_count="$(printf '%s\n' "$new_refs" | wc -l | tr -d ' ')"
  while IFS= read -r ref; do
    echo "new: $ref has no allowance left" >&2
  done <<< "$new_refs"
  echo "$TICKET_PREFIX mention check: ${#observed[@]} bare reference(s) found, $(wc -l < "$workdir/allowed" | tr -d ' ') grandfathered - $new_count beyond the allowlist (add a slug)" >&2
  exit 1
fi
if [ "${#observed[@]}" -gt 0 ]; then
  echo "$TICKET_PREFIX mention check: ${#observed[@]} bare reference(s) found (all grandfathered in AGENTS.md)"
else
  echo "ok: all $TICKET_PREFIX references in AGENTS.md include slugs"
fi
exit 0
