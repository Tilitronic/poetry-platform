#!/usr/bin/env bash
# Run validation commands concurrently, then either print each command's
# buffered stdout+stderr in argv order (VERBOSE=1 or --verbose) or print a
# concise pass/fail summary (default). Exits with the first failing command's
# exact status in argv order, or 0 if all pass (DIA-261218-scee,
# DIA-261230-ul8u).
set -uo pipefail

verbose="${VERBOSE:-0}"
args=()
for arg in "$@"; do
  if [ "$arg" = "--verbose" ]; then
    verbose=1
  else
    args+=("$arg")
  fi
done

if [ "${#args[@]}" -eq 0 ]; then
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
for cmd in "${args[@]}"; do
  i=$((i + 1))
  timer_file="$tmpdir/$i.time"
  # Each command is one shell string; its own shell preserves exact status.
  # The timer prefix/suffix records elapsed seconds without changing status.
  wrapped="start=\$SECONDS; $cmd"$'\n'"rc=\$?; printf '%s\n' \"\$((SECONDS - start))\" > \"$timer_file\"; exit \"\$rc\""
  bash -c "$wrapped" >"$tmpdir/$i.out" 2>&1 &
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

if [ "$verbose" = "1" ]; then
  rc=0
  i=0
  for cmd in "${args[@]}"; do
    i=$((i + 1))
    cat "$tmpdir/$i.out" || true
    cmd_rc="${rcs[$((i - 1))]:-1}"
    if [ "$rc" -eq 0 ] && [ "$cmd_rc" -ne 0 ]; then
      rc="$cmd_rc"
    fi
  done
  exit "$rc"
fi

rc=0
passed=0
failed=0
i=0
for cmd in "${args[@]}"; do
  i=$((i + 1))
  cmd_rc="${rcs[$((i - 1))]:-1}"
  if [ "$rc" -eq 0 ] && [ "$cmd_rc" -ne 0 ]; then
    rc="$cmd_rc"
  fi
  elapsed=0
  if [ -f "$tmpdir/$i.time" ]; then
    elapsed="$(cat "$tmpdir/$i.time" 2>/dev/null || echo 0)"
  fi
  if [ "$cmd_rc" -eq 0 ]; then
    passed=$((passed + 1))
    warn_count="$(grep -ciE 'warn:' "$tmpdir/$i.out" 2>/dev/null || true)"
    [ -n "$warn_count" ] || warn_count=0
    if [ "$warn_count" -gt 0 ]; then
      printf '[PASS] %s (%ss), %s warnings suppressed\n' "$cmd" "$elapsed" "$warn_count"
    else
      printf '[PASS] %s (%ss)\n' "$cmd" "$elapsed"
    fi
  else
    failed=$((failed + 1))
    printf '[FAIL] %s (exit %s, %ss)\n' "$cmd" "$cmd_rc" "$elapsed"
    cat "$tmpdir/$i.out" || true
    printf -- '--- END %s output ---\n' "$cmd"
  fi
done

printf 'Totals: %s passed, %s failed\n' "$passed" "$failed"
printf 'Set VERBOSE=1 for full validator output\n'

exit "$rc"
