#!/usr/bin/env bats

load test-helper

# plant_hostname <dir> <name>: fake `hostname` prepended to PATH so the
# two-context loaded-cache contract (P-04) is deterministic wherever the suite
# runs.
plant_hostname() {
  local dir="$1" name="$2"
  mkdir -p "$dir"
  printf '#!/usr/bin/env bash\necho "%s"\n' "$name" > "$dir/hostname"
  chmod +x "$dir/hostname"
  PATH="$dir:$PATH"
  export PATH
}

setup() {
  export OMO_SYNC_ROOT="$BATS_TEST_TMPDIR/tree"
  # Default context: HOST, outside the dev container. The pin/override cases
  # below never plant a cache root, and an absent cache is a legitimate host
  # skip; the in-container fail-closed path has its own case.
  plant_hostname "$BATS_TEST_TMPDIR/hostctx" "bare-host"
  # Hermetic cache seam: point the loaded-cache probe at a fixture path that
  # does not exist yet, so the suite never reads the host ~/.cache/opencode.
  # Tests that exercise a layout plant their own tree under this root.
  export OMO_CACHE_ROOT="$BATS_TEST_TMPDIR/cache/node_modules"
  mkdir -p "$OMO_SYNC_ROOT/.opencode"
  printf '%s\n' '{' '  "plugin": [' '    "oh-my-opencode-slim@2.2.19",' '  ]' '}' > "$OMO_SYNC_ROOT/.opencode/opencode.jsonc"
  # No `.opencode/tui.json` in the fixture: task 8.5 deleted it from the tree
  # (V2 client config is global-only), so every test below starts from the
  # real state. Only the retired-file guard plants one.
  printf '%s\n' 'ARG OMO_VERSION=2.2.19' > "$OMO_SYNC_ROOT/Dockerfile.dev"
  # Seed the full prompt-override layer so every test starts from the
  # all-present state the script now requires (DIA-261022-5n2v).
  local omo="$OMO_SYNC_ROOT/.opencode/oh-my-opencode-slim"
  mkdir -p "$omo/knowledge"
  local name
  for name in architector.md coder.md openspec-plan.md orchestrator.md reviewer.md; do
    printf 'prompt\n' > "$omo/$name"
  done
  printf 'sources\n' > "$omo/knowledge/ai-assist-sources.yaml"
  printf 'best\n' > "$omo/knowledge/opencode-best-practices.md"
  # Default compose fixture: the canonical `dev` service present with no
  # working_dir, so the audited tree resolves to /workspace (this root) per
  # DIA-261125-p1kd. Tests that need a different resolution overwrite this file.
  printf '%s\n' 'services:' '  dev: {}' > "$OMO_SYNC_ROOT/docker-compose.yml"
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

@test "OMO sync fails when the retired project-local tui.json reappears" {
  # V2 client config is global-only, so a planted file must fail loud (exit 2)
  # - never be silently ignored, which is how the old optional pin leg decayed.
  printf '%s\n' '{"plugin":["oh-my-opencode-slim@2.2.19"]}' > "$OMO_SYNC_ROOT/.opencode/tui.json"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 2
  assert_output_contains "project-local TUI client config is retired but present"
  assert_output_contains ".opencode/tui.json"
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

@test "OMO sync rejects extra/reintroduced prompt override markdown files" {
  # Neither a near-miss name (orchestrator-append.md) nor a reintroduced
  # deleted append file (coder_append.md) is loaded by the 5-file override
  # layer; both must fail as unexpected extras.
  printf 'stray\n' > "$OMO_SYNC_ROOT/.opencode/oh-my-opencode-slim/orchestrator-append.md"
  printf 'stray\n' > "$OMO_SYNC_ROOT/.opencode/oh-my-opencode-slim/coder_append.md"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 2
  assert_output_contains "unexpected OMO prompt override file"
  assert_output_contains "orchestrator-append.md"
  assert_output_contains "coder_append.md"
}

@test "OMO sync rejects a missing knowledge file" {
  rm "$OMO_SYNC_ROOT/.opencode/oh-my-opencode-slim/knowledge/ai-assist-sources.yaml"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 2
  assert_output_contains "knowledge file missing or empty"
  assert_output_contains "ai-assist-sources.yaml"
}

# ---- Task 1.3 (S1.1): the audited sources come from the compose service -----
# Campaign DIA-261119-vioa, retargeted by DIA-261119-cbjr (ADR 17: one `dev`
# service). INVARIANT: the gate resolves the tree from the compose service
# instead of assuming the repo root, so a service rooted elsewhere is audited
# where it actually runs. Fixture: the `dev` service is rooted at a planted
# subtree whose config and Dockerfile.dev drift against each other, so the run
# must exit non-zero and name that tree.
@test "OMO sync resolves the dev service tree: pin drift there fails (task 1.3)" {
  local v2opencode="$OMO_SYNC_ROOT/.worktrees/opencode-v2/.opencode"
  mkdir -p "$v2opencode/oh-my-opencode-slim/knowledge"
  # The audited tree comes from the `dev` service working_dir
  # (DIA-261125-p1kd), so this fixture points that key at the worktree it
  # plants below.
  printf '%s\n' 'services:' '  dev:' '    working_dir: /workspace/.worktrees/opencode-v2' > "$OMO_SYNC_ROOT/docker-compose.yml"
  printf '%s\n' '{' '  "plugin": [' '    "oh-my-opencode-slim@3.0.9",' '  ]' '}' > "$v2opencode/opencode.jsonc"
  # V2 build source + full override/knowledge layer, so a stricter
  # per-service gate sees every V2 file present: drift (config 3.0.9 vs image
  # 3.0.6), not missing-source, is the reported failure class.
  printf '%s\n' 'ARG OMO_VERSION=3.0.6' > "$OMO_SYNC_ROOT/.worktrees/opencode-v2/Dockerfile.dev"
  local name
  for name in architector.md coder.md openspec-plan.md orchestrator.md reviewer.md; do
    printf 'prompt\n' > "$v2opencode/oh-my-opencode-slim/$name"
  done
  printf 'sources\n' > "$v2opencode/oh-my-opencode-slim/knowledge/ai-assist-sources.yaml"
  printf 'best\n' > "$v2opencode/oh-my-opencode-slim/knowledge/opencode-best-practices.md"

  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"

  [ "$status" -ne 0 ] || {
    echo "RED task 1.3: gate ignored the resolved service tree (config 3.0.9 vs image 3.0.6) and exited 0" >&2
    return 1
  }
  # The failure must name the resolved tree (drifted value or the worktree
  # path): a root-only global-set failure cannot carry either.
  [[ "$output" == *3.0.6* || "$output" == *[Ww]orktree* || "$output" == *service\ dev* ]] || {
    echo "failure does not name the resolved service tree (expected 3.0.6 / worktree / service dev):" >&2
    echo "$output" >&2
    return 1
  }
}

# ---- dev tree resolution from the compose service (DIA-261125-p1kd) --------
# The audited tree is derived from the `dev` service's working_dir (default
# /workspace when the key is absent), mapped from the /workspace mount to the
# matching repo-relative directory.

@test "OMO sync resolves the dev service with no working_dir to the repo root" {
  printf '%s\n' 'services:' '  dev:' '    image: poetry-platform-dev:2.6.1' > "$OMO_SYNC_ROOT/docker-compose.yml"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 0
  assert_output_contains "ok: OMO pins aligned at 2.2.19 (service dev at /workspace)"
  assert_output_contains "ok: active OMO pins aligned at 2.2.19"
}

@test "OMO sync resolves the dev service with an explicit working_dir to that path" {
  local v2="$OMO_SYNC_ROOT/v2tree"
  local v2omo="$v2/.opencode/oh-my-opencode-slim"
  mkdir -p "$v2omo/knowledge"
  printf '%s\n' '{' '  "plugin": [' '    "oh-my-opencode-slim@3.0.9",' '  ]' '}' > "$v2/.opencode/opencode.jsonc"
  printf '%s\n' 'ARG OMO_VERSION=3.0.9' > "$v2/Dockerfile.dev"
  local name
  for name in architector.md coder.md openspec-plan.md orchestrator.md reviewer.md; do
    printf 'prompt\n' > "$v2omo/$name"
  done
  printf 'sources\n' > "$v2omo/knowledge/ai-assist-sources.yaml"
  printf 'best\n' > "$v2omo/knowledge/opencode-best-practices.md"
  printf '%s\n' 'services:' '  dev:' '    working_dir: /workspace/v2tree' > "$OMO_SYNC_ROOT/docker-compose.yml"

  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"

  assert_status 0
  assert_output_contains "ok: OMO pins aligned at 3.0.9 (service dev at /workspace/v2tree)"
}

@test "OMO sync fails closed when the dev service is absent" {
  # DIA-261119-cbjr: the degrade-to-skip branch is gone. With no `dev` service
  # in the compose file the gate has nothing to audit and must SAY so, not
  # exit 0 with a skip line (that was a vacuous green).
  printf '%s\n' 'services:' '  postgres:' '    image: postgres:16-alpine' > "$OMO_SYNC_ROOT/docker-compose.yml"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 2
  assert_output_contains "fail: 'dev' service not found in docker-compose.yml"
  assert_output_not_contains "skip:"
}

@test "OMO sync fails closed when docker-compose.yml is absent" {
  rm "$OMO_SYNC_ROOT/docker-compose.yml"
  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"
  assert_status 2
  assert_output_contains "fail: docker-compose.yml not found"
  assert_output_not_contains "skip:"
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

@test "OMO sync fails closed when the in-container cache root is absent (P-04)" {
  # The image bakes oh-my-opencode-slim into ~/.cache/opencode/node_modules, so
  # inside the container a missing cache root is a broken image/volume, not a
  # reason to pass. Outside the container it stays a counted skip.
  plant_hostname "$BATS_TEST_TMPDIR/containerctx" "poetry-dev"
  assert_file_not_exists "$OMO_CACHE_ROOT"

  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"

  assert_status 1
  assert_output_contains "fail: OMO cache root absent inside the dev container"
  assert_output_not_contains "skip:"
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
  printf '%s\n' '{' '  "version": "1.0.0",' '  "dependencies": {' '    "oh-my-opencode-slim": "3.0.9"' '  }' '}' > "$cache_dir/package.json"

  run bash "$REPO_ROOT/scripts/check-omo-version-sync.sh"

  assert_status 1
  assert_output_contains "fail: OMO loaded cache pin mismatch"
  assert_output_contains "oh-my-opencode-slim@2.2.19"
  assert_output_contains "oh-my-opencode-slim@3.0.9"
  assert_output_contains "$cache_dir/package.json"
  assert_output_contains "hint: refresh the persistent cache with: npm --prefix /home/dev/.cache/opencode install oh-my-opencode-slim@2.2.19"
}
