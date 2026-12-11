#!/usr/bin/env bats
# DIA-126(a) / DIA-134 / DIA-261119-yuv6 overnight.sh unit tests.
#
# History: the launcher used to extract a hardened `permission` block from
# .opencode/opencode-overnight.jsonc and export it as OPENCODE_PERMISSION. On
# OpenCode 2.3.2 that variable is not read at all, the profile's genuinely
# missing rules were merged into .opencode/opencode.jsonc, and the profile was
# retired (DIA-261119-yuv6). What remains is a `--auto` launcher that FIRST
# proves the 15-rule destructive baseline still resolves to deny under V2
# last-match evaluation (F-01) and only then execs opencode.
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

# write_hardened_config <tree>: the unified config fixture carrying the full
# DIA-134 baseline v2 as explicit V2 denies (the launcher's preflight contract).
write_hardened_config() {
  local tree="$1"
  mkdir -p "$tree/.opencode"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "permissions": [
    { "action": "shell", "resource": "rm *", "effect": "deny" },
    { "action": "shell", "resource": "rm -rf *", "effect": "deny" },
    { "action": "shell", "resource": "rmdir *", "effect": "deny" },
    { "action": "shell", "resource": "chmod *", "effect": "deny" },
    { "action": "shell", "resource": "chown *", "effect": "deny" },
    { "action": "shell", "resource": "docker volume rm *", "effect": "deny" },
    { "action": "shell", "resource": "docker system prune *", "effect": "deny" },
    { "action": "shell", "resource": "docker system prune -af*", "effect": "deny" },
    { "action": "shell", "resource": "podman volume rm *", "effect": "deny" },
    { "action": "shell", "resource": "podman system prune *", "effect": "deny" },
    { "action": "shell", "resource": "podman system prune -af*", "effect": "deny" },
    { "action": "shell", "resource": "podman compose down -v", "effect": "deny" },
    { "action": "shell", "resource": "git reset --hard *", "effect": "deny" },
    { "action": "shell", "resource": "git clean -fd*", "effect": "deny" },
    { "action": "shell", "resource": "git push --force*", "effect": "deny" }
  ]
}
JSONC
}

# copy_launcher <tree>: the script resolves PROJECT_ROOT from its own location,
# so a hermetic tree must carry the launcher AND the shared resolver library it
# invokes for the preflight (copying the real file keeps the test honest - a
# stub library would test nothing).
copy_launcher() {
  local tree="$1"
  mkdir -p "$tree/scripts" "$tree/.opencode/scripts/lib"
  cp "$REPO_ROOT/scripts/overnight.sh" "$tree/scripts/overnight.sh"
  cp "$REPO_ROOT/.opencode/scripts/lib/jsonc-parse.js" "$tree/.opencode/scripts/lib/jsonc-parse.js"
}

# setup_tree: copies overnight.sh + the resolver lib into an isolated temp tree
# with a hardened unified config, so the preflight is satisfied without touching
# the repo.
setup_tree() {
  local tree="$BATS_TEST_TMPDIR/tree"
  copy_launcher "$tree"
  write_hardened_config "$tree"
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
  assert_output_contains "fail closed"
}

@test "overnight: TUI mode verifies the 15-rule baseline then launches opencode --auto" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fake_opencode "$fakes"
  tree="$(setup_tree)"

  run env PATH="$fakes:/usr/local/bin:/usr/bin:/bin" bash "$tree/scripts/overnight.sh"

  assert_status 0
  assert_output_contains "ok: 15/15 destructive baseline patterns resolve to deny"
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

  run env PATH="$fakes:/usr/local/bin:/usr/bin:/bin" bash "$tree/scripts/overnight.sh" run "archive the night queue"

  assert_status 0
  assert_output_contains "ARGS: run --auto --title overnight autonomous run (DIA-126 hardened) archive the night queue"
}

@test "overnight: pass-through flags reach opencode unchanged" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fake_opencode "$fakes"
  tree="$(setup_tree)"

  run env PATH="$fakes:/usr/local/bin:/usr/bin:/bin" bash "$tree/scripts/overnight.sh" -s abc123 --fork

  assert_status 0
  assert_output_contains "ARGS: --auto -s abc123 --fork"
}

@test "overnight: F-01 empty permissions ruleset exits 1 and never launches" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fake_opencode "$fakes"
  tree="$BATS_TEST_TMPDIR/tree-empty-ruleset"
  copy_launcher "$tree"
  printf '{ "permissions": [] }\n' > "$tree/.opencode/opencode.jsonc"

  run env PATH="$fakes:/usr/local/bin:/usr/bin:/bin" bash "$tree/scripts/overnight.sh"

  assert_status 1
  assert_output_contains 'no native V2 "permissions" ruleset'
  assert_output_contains "refusing to launch opencode"
  assert_output_not_contains "ARGS:"
}

@test "overnight: F-01 a later allow rule overriding one baseline deny exits 1 and never launches" {
  # Last-match-wins: the deny is present but a trailing allow out-ranks it, so
  # key presence alone would pass - the preflight must resolve the effect.
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fake_opencode "$fakes"
  tree="$BATS_TEST_TMPDIR/tree-softened"
  copy_launcher "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "permissions": [
    { "action": "shell", "resource": "rm *", "effect": "deny" },
    { "action": "shell", "resource": "rm -rf *", "effect": "deny" },
    { "action": "shell", "resource": "rmdir *", "effect": "deny" },
    { "action": "shell", "resource": "chmod *", "effect": "deny" },
    { "action": "shell", "resource": "chown *", "effect": "deny" },
    { "action": "shell", "resource": "docker volume rm *", "effect": "deny" },
    { "action": "shell", "resource": "docker system prune *", "effect": "deny" },
    { "action": "shell", "resource": "docker system prune -af*", "effect": "deny" },
    { "action": "shell", "resource": "podman volume rm *", "effect": "deny" },
    { "action": "shell", "resource": "podman system prune *", "effect": "deny" },
    { "action": "shell", "resource": "podman system prune -af*", "effect": "deny" },
    { "action": "shell", "resource": "podman compose down -v", "effect": "deny" },
    { "action": "shell", "resource": "git reset --hard *", "effect": "deny" },
    { "action": "shell", "resource": "git clean -fd*", "effect": "deny" },
    { "action": "shell", "resource": "git push --force*", "effect": "deny" },
    { "action": "shell", "resource": "rm *", "effect": "allow" }
  ]
}
JSONC

  run env PATH="$fakes:/usr/local/bin:/usr/bin:/bin" bash "$tree/scripts/overnight.sh"

  assert_status 1
  # `rm *` also matches the `rm -rf *` probe (a trailing `*` matches any run),
  # so the trailing allow out-ranks both baseline denies.
  assert_output_contains 'global: rm * -> "allow"'
  assert_output_contains 'global: rm -rf * -> "allow"'
  assert_output_contains "(2 violation(s))"
  assert_output_not_contains "ARGS:"
}

@test "overnight: R-01 a LATER active-agent allow on a baseline pattern exits 1 and never launches" {
  # Global ruleset denies the full baseline, but an active agent appends its own
  # allow AFTER it. Agent rules are appended to the global array, so that lane
  # can run the destructive command unattended - the per-agent preflight must
  # catch it even though the global-only check would pass.
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fake_opencode "$fakes"
  tree="$BATS_TEST_TMPDIR/tree-agent-lift"
  copy_launcher "$tree"
  cat > "$tree/.opencode/opencode.jsonc" <<'JSONC'
{
  "permissions": [
    { "action": "shell", "resource": "rm *", "effect": "deny" },
    { "action": "shell", "resource": "rm -rf *", "effect": "deny" },
    { "action": "shell", "resource": "rmdir *", "effect": "deny" },
    { "action": "shell", "resource": "chmod *", "effect": "deny" },
    { "action": "shell", "resource": "chown *", "effect": "deny" },
    { "action": "shell", "resource": "docker volume rm *", "effect": "deny" },
    { "action": "shell", "resource": "docker system prune *", "effect": "deny" },
    { "action": "shell", "resource": "docker system prune -af*", "effect": "deny" },
    { "action": "shell", "resource": "podman volume rm *", "effect": "deny" },
    { "action": "shell", "resource": "podman system prune *", "effect": "deny" },
    { "action": "shell", "resource": "podman system prune -af*", "effect": "deny" },
    { "action": "shell", "resource": "podman compose down -v", "effect": "deny" },
    { "action": "shell", "resource": "git reset --hard *", "effect": "deny" },
    { "action": "shell", "resource": "git clean -fd*", "effect": "deny" },
    { "action": "shell", "resource": "git push --force*", "effect": "deny" }
  ],
  "agents": {
    "lane-x": {
      "mode": "subagent",
      "permissions": [
        { "action": "shell", "resource": "rm *", "effect": "allow" }
      ]
    },
    "lane-off": {
      "disabled": true,
      "permissions": [
        { "action": "shell", "resource": "rm *", "effect": "allow" }
      ]
    }
  }
}
JSONC

  run env PATH="$fakes:/usr/local/bin:/usr/bin:/bin" bash "$tree/scripts/overnight.sh"

  assert_status 1
  # The active agent is named; the DISABLED agent is not (it cannot be dispatched).
  assert_output_contains 'agents.lane-x: rm * -> "allow"'
  assert_output_contains 'agents.lane-x: rm -rf * -> "allow"'
  assert_output_not_contains "agents.lane-off"
  assert_output_contains "refusing to launch opencode"
  assert_output_not_contains "ARGS:"
}

@test "overnight: fails closed when the unified config is missing (never launches)" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fake_opencode "$fakes"
  tree="$BATS_TEST_TMPDIR/tree-noconfig"
  copy_launcher "$tree"

  run env PATH="$fakes:/usr/local/bin:/usr/bin:/bin" bash "$tree/scripts/overnight.sh"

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

@test "overnight: fails closed when node is missing (cannot verify the baseline)" {
  fakes="$BATS_TEST_TMPDIR/fakes"
  install_fake_opencode "$fakes"
  tree="$(setup_tree)"

  run env PATH="$fakes:/usr/local/bin:/usr/bin:/bin" NODE_BIN="$BATS_TEST_TMPDIR/no-such-node" \
    bash "$tree/scripts/overnight.sh"

  assert_status 1
  assert_output_contains "error: node not found"
  assert_output_not_contains "ARGS:"
}
