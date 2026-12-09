#!/usr/bin/env bats
# DIA-126(a) / DIA-134 / DIA-261119-yuv6 overnight.sh unit tests.
#
# History: the launcher used to extract a hardened `permission` block from
# .opencode/opencode-overnight.jsonc and export it as OPENCODE_PERMISSION. On
# OpenCode 2.3.2 that variable is not read at all, the profile's genuinely
# missing rules were merged into .opencode/opencode.jsonc, and the profile was
# retired (DIA-261119-yuv6). What remains is a thin `--auto` launcher against
# the unified config - these tests pin exactly that, plus the anti-resurrection
# contract (no OPENCODE_PERMISSION payload, no profile file).
#
# The script is copied into an isolated temp tree and opencode is replaced by a
# recording FAKE on PATH (check-host-jq.bats FAKE-mock pattern), so the launch
# line is asserted WITHOUT ever launching the real opencode.

load test-helper

REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/../.." && pwd)"

# install_fake_opencode <dir>: plants a recording fake `opencode` binary.
# The fake prints its argv plus the env vars the wrapper must NOT set, then
# exits 0 - enough to verify the launch contract end-to-end.
install_fake_opencode() {
  local dir="$1"
  mkdir -p "$dir"
  cat > "$dir/opencode" <<'FAKEOPENCODE'
#!/usr/bin/env bash
printf 'ARGS: %s\n' "$*"
printf 'OPENCODE_CONFIG=%s\n' "${OPENCODE_CONFIG:-}"
printf 'OPENCODE_PERMISSION=%s\n' "${OPENCODE_PERMISSION:-}"
FAKEOPENCODE
  chmod +x "$dir/opencode"
}

# setup_tree: copies overnight.sh into an isolated temp tree whose
# .opencode/opencode.jsonc stands in for the unified config, so the script's
# config-existence gate is satisfied without touching the repo.
setup_tree() {
  local tree="$BATS_TEST_TMPDIR/tree"
  mkdir -p "$tree/scripts" "$tree/.opencode"
  cp "$REPO_ROOT/scripts/overnight.sh" "$tree/scripts/overnight.sh"
  printf '{ "permissions": [] }\n' > "$tree/.opencode/opencode.jsonc"
  echo "$tree"
}

@test "overnight: script exists and is executable" {
  [ -f "$REPO_ROOT/scripts/overnight.sh" ]
  [ -x "$REPO_ROOT/scripts/overnight.sh" ]
}

@test "overnight: the retired overnight profile is gone and never comes back" {
  assert_file_not_exists "$REPO_ROOT/.opencode/opencode-overnight.jsonc"
  # Anti-resurrection: the script may DESCRIBE the retired V1 channel in its
  # history comment, but it must not EXPORT any OPENCODE_* env var and its only
  # config source must be the unified project config.
  run grep -E '^[[:space:]]*export[[:space:]]+OPENCODE_' "$REPO_ROOT/scripts/overnight.sh"
  assert_status 1
  run grep -E '^[[:space:]]*(OVERNIGHT_CONFIG|CONFIG)=' "$REPO_ROOT/scripts/overnight.sh"
  assert_status 0
  assert_output_contains '.opencode/opencode.jsonc'
  assert_output_not_contains 'overnight.jsonc'
}

@test "overnight: --help prints usage and exits 0" {
  tree="$(setup_tree)"

  run bash "$tree/scripts/overnight.sh" --help

  assert_status 0
  assert_output_contains "overnight.sh - autonomous overnight opencode session"
  assert_output_contains "Usage:"
  assert_output_contains "opencode --auto"
}

@test "overnight: TUI mode launches fake opencode --auto against the unified config" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fake_opencode "$fakes"
  tree="$(setup_tree)"

  run env PATH="$fakes:/usr/bin:/bin" bash "$tree/scripts/overnight.sh"

  assert_status 0
  assert_output_contains "ARGS: --auto"
  # The launcher no longer injects any config/permission env: the project
  # config is what opencode loads on its own.
  assert_output_contains "OPENCODE_CONFIG="
  assert_output_not_contains "OPENCODE_CONFIG=$tree"
  assert_output_contains "OPENCODE_PERMISSION="
  assert_output_not_contains "OPENCODE_PERMISSION={"
}

@test "overnight: run mode forwards message to opencode run --auto with title" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fake_opencode "$fakes"
  tree="$(setup_tree)"

  run env PATH="$fakes:/usr/bin:/bin" bash "$tree/scripts/overnight.sh" run "archive the night queue"

  assert_status 0
  assert_output_contains "ARGS: run --auto --title overnight autonomous run (DIA-126 hardened) archive the night queue"
}

@test "overnight: pass-through flags reach opencode unchanged" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fake_opencode "$fakes"
  tree="$(setup_tree)"

  run env PATH="$fakes:/usr/bin:/bin" bash "$tree/scripts/overnight.sh" -s abc123 --fork

  assert_status 0
  assert_output_contains "ARGS: --auto -s abc123 --fork"
}

@test "overnight: fails closed when the unified config is missing (never launches)" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fake_opencode "$fakes"
  tree="$BATS_TEST_TMPDIR/tree-noconfig"
  mkdir -p "$tree/scripts"
  cp "$REPO_ROOT/scripts/overnight.sh" "$tree/scripts/overnight.sh"

  run env PATH="$fakes:/usr/bin:/bin" bash "$tree/scripts/overnight.sh"

  assert_status 1
  assert_output_contains "error: unified opencode config not found"
  assert_output_not_contains "ARGS:"
}

@test "overnight: fails closed when opencode is not on PATH (never launches)" {
  tree="$(setup_tree)"

  # A PATH with coreutils but WITHOUT /usr/local/bin: bash/dirname resolve, and
  # `opencode` (installed under /usr/local/bin) does not. An empty PATH would
  # break the interpreter and `dirname` lookup instead of the guard under test.
  run env PATH="/usr/bin:/bin" "$(command -v bash)" "$tree/scripts/overnight.sh"

  assert_status 1
  assert_output_contains "error: opencode not found on PATH"
  assert_output_not_contains "ARGS:"
}
