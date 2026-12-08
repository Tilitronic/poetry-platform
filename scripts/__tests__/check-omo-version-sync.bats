#!/usr/bin/env bats

load test-helper

setup() {
  export OMO_SYNC_ROOT="$BATS_TEST_TMPDIR/tree"
  # Hermetic cache seam: point the loaded-cache probe at a fixture path that
  # does not exist yet, so the suite never reads the host ~/.cache/opencode
  # (which differs per image -- pnpm-style in V1, npm-style in V2). Tests
  # that exercise a layout plant their own tree under this root.
  export OMO_CACHE_ROOT="$BATS_TEST_TMPDIR/cache/node_modules"
  mkdir -p "$OMO_SYNC_ROOT/.opencode"
  printf '%s\n' '{' '  "plugin": [' '    "oh-my-opencode-slim@2.2.19",' '  ]' '}' > "$OMO_SYNC_ROOT/.opencode/opencode.jsonc"
  # No `.opencode/tui.json` in the fixture: task 8.5 deleted it from the tree
  # (V2 client config is global-only), so every test below starts from the
  # real no-tui state. Tests that need one plant it themselves.
  printf '%s\n' 'ARG OMO_VERSION=2.2.19' > "$OMO_SYNC_ROOT/Dockerfile.dev"
  # Seed the full prompt-override layer so every test starts from the
  # all-present state the script now requires (DIA-261022-5n2v).
  local omo="$OMO_SYNC_ROOT/.opencode/oh-my-opencode-slim"
  mkdir -p "$omo/knowledge"
  local name
  for name in architector.md coder.md coder_append.md openspec-plan.md orchestrator.md orchestrator_append.md reviewer.md; do
    printf 'prompt\n' > "$omo/$name"
  done
  printf 'sources\n' > "$omo/knowledge/ai-assist-sources.yaml"
  printf 'best\n' > "$omo/knowledge/opencode-best-practices.md"
  # Default compose fixture: dev-v2 present with no working_dir, so the V2 tree
  # resolves to /workspace (this root) per DIA-261125-p1kd. Tests that need a
  # different resolution overwrite this file.
  printf '%s\n' 'services:' '  dev-v2: {}' > "$OMO_SYNC_ROOT/docker-compose.yml"
}

@test "OMO sync accepts aligned pins with all override files present" {
  # Task 8.5: the root tree has no `.opencode/tui.json` any more and the gate
  # must still pass. This is the invariant the old "tui.json is a required
  # source" contract used to forbid.
  assert_file_not_exists "$OMO_SYNC_ROOT/.opencode/tui.json"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 0
  assert_output_contains "aligned at 2.2.19"
}

@test "OMO sync rejects version drift" {
  # Was a tui.json drift; the surviving required pin source is the image build
  # file, so drift detection is exercised against THAT (Dockerfile.dev), not
  # against an optional file.
  sed -i 's/2.2.19/2.2.18/' "$OMO_SYNC_ROOT/Dockerfile.dev"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 1
  assert_output_contains "OMO version drift"
}

@test "OMO sync fails closed for a missing source" {
  rm "$OMO_SYNC_ROOT/Dockerfile.dev"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 2
  assert_output_contains "OMO pin source missing"
}

@test "OMO sync rejects duplicate TUI pins even on one line" {
  # The tui leg is optional now (task 8.5), not removed: a re-introduced file
  # must still declare exactly ONE active pin, so this plants one.
  printf '%s\n' '{"plugin":["oh-my-opencode-slim@2.2.18","oh-my-opencode-slim@2.2.19"]}' > "$OMO_SYNC_ROOT/.opencode/tui.json"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 2
  assert_output_contains "tui.json must declare exactly one active OMO version pin"
}

@test "OMO sync compares a present TUI pin against its service and rejects drift" {
  # The optional leg must not become a no-op: a present-but-drifting tui.json
  # has to fail, naming the file and its value.
  printf '%s\n' '{"plugin":["oh-my-opencode-slim@2.2.18"]}' > "$OMO_SYNC_ROOT/.opencode/tui.json"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 1
  assert_output_contains "OMO version drift"
  assert_output_contains "tui.json=2.2.18"
}

@test "OMO sync rejects a missing prompt override file" {
  rm "$OMO_SYNC_ROOT/.opencode/oh-my-opencode-slim/coder.md"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 2
  assert_output_contains "prompt override missing or empty"
  assert_output_contains "coder.md"
}

@test "OMO sync rejects a missing empty-suffix orchestrator override" {
  # orchestrator.md has no suffix, so an over-strict suffix-based required list
  # would silently pass while the loader falls back to the built-in prompt.
  rm "$OMO_SYNC_ROOT/.opencode/oh-my-opencode-slim/orchestrator.md"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 2
  assert_output_contains "prompt override missing or empty"
  assert_output_contains "orchestrator.md"
}

@test "OMO sync rejects an extra root override markdown file" {
  printf 'stray\n' > "$OMO_SYNC_ROOT/.opencode/oh-my-opencode-slim/orchestrator-append.md"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 2
  assert_output_contains "unexpected OMO prompt override file"
  assert_output_contains "orchestrator-append.md"
}

@test "OMO sync rejects a missing knowledge file" {
  rm "$OMO_SYNC_ROOT/.opencode/oh-my-opencode-slim/knowledge/ai-assist-sources.yaml"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 2
  assert_output_contains "knowledge file missing or empty"
  assert_output_contains "ai-assist-sources.yaml"
}

# ---- Task 1.3 (S1.1): per-service OMO sources (V1 root + V2 worktree) -------
# Campaign DIA-261119-vioa. Design D2 INVARIANT: the gate resolves PER-SERVICE
# sources (V1: root config + Dockerfile; V2: the v2 worktree's config, its
# build source and its tui.json when present) instead of one global set,
# because V1 stays on 2.2.19 while the V2 side moves to 3.0.7 together - a
# single cross-service equality is forbidden, and a gate that resolves only the
# V1 root (never the worktree) cannot fail on V2 drift. Fixture: V1 stays
# aligned (setup), V2-side config and tui.json drift against each other, so the
# run must exit non-zero and name the V2 side.
@test "OMO sync resolves per-service sources: V2 worktree pin drift fails while V1 stays aligned (task 1.3)" {
  local v2opencode="$OMO_SYNC_ROOT/.worktrees/opencode-v2/.opencode"
  mkdir -p "$v2opencode/oh-my-opencode-slim/knowledge"
  # The V2 tree now comes from the dev-v2 working_dir (DIA-261125-p1kd), so
  # this fixture points that key at the worktree it plants below.
  printf '%s\n' 'services:' '  dev-v2:' '    working_dir: /workspace/.worktrees/opencode-v2' > "$OMO_SYNC_ROOT/docker-compose.yml"
  printf '%s\n' '{' '  "plugin": [' '    "oh-my-opencode-slim@3.0.7",' '  ]' '}' > "$v2opencode/opencode.jsonc"
  printf '%s\n' '{"plugin":["oh-my-opencode-slim@3.0.6"]}' > "$v2opencode/tui.json"
  # V2 build source + full override/knowledge layer, so a stricter
  # per-service gate sees every V2 file present: drift, not missing-source,
  # is the reported failure class.
  printf '%s\n' 'ARG OMO_VERSION=3.0.7' > "$OMO_SYNC_ROOT/.worktrees/opencode-v2/Dockerfile.dev"
  local name
  for name in architector.md coder.md coder_append.md openspec-plan.md orchestrator.md orchestrator_append.md reviewer.md; do
    printf 'prompt\n' > "$v2opencode/oh-my-opencode-slim/$name"
  done
  printf 'sources\n' > "$v2opencode/oh-my-opencode-slim/knowledge/ai-assist-sources.yaml"
  printf 'best\n' > "$v2opencode/oh-my-opencode-slim/knowledge/opencode-best-practices.md"

  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"

  [ "$status" -ne 0 ] || {
    echo "RED task 1.3: gate ignored the V2 worktree sources (V1 aligned at 2.2.19, V2 config 3.0.7 vs tui 3.0.6) and exited 0" >&2
    return 1
  }
  # The failure must name the V2 side (drifted value or worktree/dev-v2 path):
  # a V1-only global-set failure cannot carry any of these.
  [[ "$output" == *3.0.6* || "$output" == *[Ww]orktree* || "$output" == *dev-v2* ]] || {
    echo "failure does not name the V2 source (expected 3.0.6 / worktree / dev-v2):" >&2
    echo "$output" >&2
    return 1
  }
}

# ---- V2 tree resolution from the dev-v2 service (DIA-261125-p1kd) ----------
# The gate previously hardcoded .worktrees/opencode-v2. dev-v2 now roots at the
# repository root, so the V2 tree is derived from the compose service's
# working_dir (default /workspace when the key is absent), mapped from the
# /workspace mount to the matching repo-relative directory.

@test "OMO sync resolves dev-v2 with no working_dir to the repo root" {
  printf '%s\n' 'services:' '  dev-v2:' '    image: poetry-platform-dev-v2:latest' > "$OMO_SYNC_ROOT/docker-compose.yml"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 0
  assert_output_contains "ok: OMO pins aligned at 2.2.19 (V2 service dev-v2 at /workspace)"
  assert_output_contains "ok: active OMO pins aligned at 2.2.19"
}

@test "OMO sync resolves dev-v2 with an explicit working_dir to that path" {
  local v2="$OMO_SYNC_ROOT/v2tree"
  local v2omo="$v2/.opencode/oh-my-opencode-slim"
  mkdir -p "$v2omo/knowledge"
  printf '%s\n' '{' '  "plugin": [' '    "oh-my-opencode-slim@3.0.7",' '  ]' '}' > "$v2/.opencode/opencode.jsonc"
  printf '%s\n' '{"plugin":["oh-my-opencode-slim@3.0.7"]}' > "$v2/.opencode/tui.json"
  printf '%s\n' 'ARG OMO_VERSION=3.0.7' > "$v2/Dockerfile.dev"
  local name
  for name in architector.md coder.md coder_append.md openspec-plan.md orchestrator.md orchestrator_append.md reviewer.md; do
    printf 'prompt\n' > "$v2omo/$name"
  done
  printf 'sources\n' > "$v2omo/knowledge/ai-assist-sources.yaml"
  printf 'best\n' > "$v2omo/knowledge/opencode-best-practices.md"
  printf '%s\n' 'services:' '  dev-v2:' '    working_dir: /workspace/v2tree' > "$OMO_SYNC_ROOT/docker-compose.yml"

  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"

  assert_status 0
  assert_output_contains "ok: OMO pins aligned at 3.0.7 (V2 service dev-v2 at /workspace/v2tree)"
}

@test "OMO sync degrades to a skip when dev-v2 is absent" {
  printf '%s\n' 'services:' '  dev:' '    image: poetry-platform-dev:latest' > "$OMO_SYNC_ROOT/docker-compose.yml"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 0
  assert_output_contains "skip: dev-v2 service not found in docker-compose.yml (V2 pin check skipped)"
  assert_output_contains "ok: active OMO pins aligned at 2.2.19"
}

@test "OMO sync degrades to a skip when docker-compose.yml is absent" {
  rm "$OMO_SYNC_ROOT/docker-compose.yml"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 0
  assert_output_contains "skip: docker-compose.yml not found (V2 pin check skipped)"
  assert_output_contains "ok: active OMO pins aligned at 2.2.19"
}

# ---- Loaded-cache layouts (DIA-261119-vioa) --------------------------------
# The gate used to probe ONLY the pnpm store directory, while the image bakes
# the plugin with npm: that creates <cache>/oh-my-opencode-slim (no version
# suffix) and records the pin in the package.json beside node_modules, so the
# probe could never pass. Every fixture below is hermetic (OMO_CACHE_ROOT is
# redirected by setup) and each one can fail if its branch regresses.

@test "OMO sync accepts a pnpm-style cache store entry without any package.json" {
  # Layout A (the original probe): the directory name itself carries the pin.
  mkdir -p "$OMO_CACHE_ROOT/oh-my-opencode-slim@2.2.19"
  assert_file_not_exists "$BATS_TEST_TMPDIR/cache/package.json"

  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"

  assert_status 0
  assert_output_contains "ok: active OMO pins aligned at 2.2.19"
  # Neither failure mode may fire: requiring metadata here would break the
  # pnpm layout, and skipping would hide that nothing was probed.
  assert_output_not_contains "fail:"
  assert_output_not_contains "skip:"
}

@test "OMO sync accepts an npm-style cache via the dependencies entry in package.json" {
  # Layout B (the image bake): unversioned package dir + pin in the
  # package.json sitting next to node_modules.
  local cache_dir="$BATS_TEST_TMPDIR/npmcache"
  export OMO_CACHE_ROOT="$cache_dir/node_modules"
  mkdir -p "$OMO_CACHE_ROOT/oh-my-opencode-slim"
  printf '%s\n' '{' '  "name": "opencode-cache",' '  "version": "1.0.0",' '  "dependencies": {' '    "oh-my-opencode-slim": "2.2.19"' '  }' '}' > "$cache_dir/package.json"

  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"

  assert_status 0
  assert_output_contains "ok: active OMO pins aligned at 2.2.19"
  assert_output_not_contains "fail:"
}

@test "OMO sync accepts npm-style metadata spelled as devDependencies with an npm alias" {
  # The other common shapes: devDependencies, and an npm alias value
  # (`npm:<name>@<version>`). A parser that only reads plain dependencies
  # values exits 1 here.
  local cache_dir="$BATS_TEST_TMPDIR/aliascache"
  export OMO_CACHE_ROOT="$cache_dir/node_modules"
  mkdir -p "$OMO_CACHE_ROOT/oh-my-opencode-slim"
  printf '%s\n' '{' '  "version": "1.0.0",' '  "devDependencies": {' '    "oh-my-opencode-slim": "npm:oh-my-opencode-slim@2.2.19"' '  }' '}' > "$cache_dir/package.json"

  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"

  assert_status 0
  assert_output_contains "ok: active OMO pins aligned at 2.2.19"
  assert_output_not_contains "fail:"
}

@test "OMO sync fails loud when the npm-style cache has no readable package.json metadata" {
  # Unversioned package dir (so the pnpm probe misses) and no package.json
  # anywhere in the probe range: the failure must stay explicit and name the
  # paths that were probed -- never a silent success, never a skip.
  local cache_dir="$BATS_TEST_TMPDIR/nometa"
  export OMO_CACHE_ROOT="$cache_dir/node_modules"
  mkdir -p "$OMO_CACHE_ROOT/oh-my-opencode-slim"

  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"

  assert_status 1
  assert_output_contains "fail: OMO loaded cache missing declared pin: oh-my-opencode-slim@2.2.19"
  assert_output_contains "$cache_dir/package.json"
  assert_output_contains "absent or unreadable"
  assert_output_not_contains "skip:"
}

@test "OMO sync rejects npm-style metadata whose version disagrees with the declared pin" {
  # Presence alone must not pass: the resolved version is compared against
  # the declared pin, and the report names both values plus the file used.
  local cache_dir="$BATS_TEST_TMPDIR/mismatch"
  export OMO_CACHE_ROOT="$cache_dir/node_modules"
  mkdir -p "$OMO_CACHE_ROOT/oh-my-opencode-slim"
  printf '%s\n' '{' '  "version": "1.0.0",' '  "dependencies": {' '    "oh-my-opencode-slim": "3.0.7"' '  }' '}' > "$cache_dir/package.json"

  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"

  assert_status 1
  assert_output_contains "fail: OMO loaded cache pin mismatch"
  assert_output_contains "oh-my-opencode-slim@2.2.19"
  assert_output_contains "oh-my-opencode-slim@3.0.7"
  assert_output_contains "$cache_dir/package.json"
}
