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
pids=()
cleanup() {
  local pid
  for pid in "${pids[@]}"; do
    [ -n "$pid" ] || continue
    kill -TERM "$pid" 2>/dev/null || true
  done
  for pid in "${pids[@]}"; do
    [ -n "$pid" ] || continue
    wait "$pid" 2>/dev/null || true
  done
  pids=()
  rm -rf "$tmpdir"
}
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM
trap cleanup EXIT

i=0
for cmd in "$@"; do
  i=$((i + 1))
  # Each command is one shell string; its own shell preserves exact status.
  bash -c "$cmd" >"$tmpdir/$i.out" 2>&1 &
  pids+=("$!")
done

rcs=()
j=0
while [ "$j" -lt "${#pids[@]}" ]; do
  pid="${pids[$j]}"
  rc=0
  wait "$pid" || rc=$?
  rcs+=("$rc")
  pids[$j]=""
  j=$((j + 1))
done
pids=()

rc=0
i=0
for cmd in "$@"; do
  i=$((i + 1))
  cat "$tmpdir/$i.out" || true
  cmd_rc="${rcs[$((i - 1))]:-1}"
  if [ "$rc" -eq 0 ] && [ "$cmd_rc" -ne 0 ]; then
    rc="$cmd_rc"
  fi
done

exit "$rc"
