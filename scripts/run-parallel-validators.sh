#!/usr/bin/env bash
# Run validation commands concurrently, then print each command's buffered
# stdout+stderr in argv order (deterministic, non-interleaved). Exits with the
# first failing command's exact status in argv order, or 0 if all pass
# (DIA-261218-scee).
set -uo pipefail

if [ "$#" -eq 0 ]; then
  exit 0
fi

tmpdir="$(mktemp -d)" || exit 1
trap 'rm -rf "$tmpdir"' EXIT

pids=()
i=0
for cmd in "$@"; do
  i=$((i + 1))
  out="$tmpdir/$i.out"
  st="$tmpdir/$i.status"
  # Each command is one shell string; run it in its own subshell so the
  # caller's shell options cannot alter its exit status.
  (
    bash -c "$cmd" >"$out" 2>&1
    printf '%s\n' "$?" >"$st"
  ) &
  pids+=("$!")
done

# Wait for every job so no background command outlives the helper.
j=0
while [ "$j" -lt "${#pids[@]}" ]; do
  wait "${pids[$j]}" || true
  j=$((j + 1))
done

rc=0
i=0
for cmd in "$@"; do
  i=$((i + 1))
  cat "$tmpdir/$i.out" || true
  cmd_rc="$(cat "$tmpdir/$i.status" 2>/dev/null || echo 1)"
  if [ "$rc" -eq 0 ] && [ "$cmd_rc" -ne 0 ]; then
    rc="$cmd_rc"
  fi
done

exit "$rc"
