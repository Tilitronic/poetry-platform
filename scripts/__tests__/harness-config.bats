#!/usr/bin/env bats
# Contract tests for the declarative harness manifest reader
# (scripts/harness-config.mjs), the root .harness.yaml manifest, and the
# shared bash helper (scripts/lib/harness-config.sh).
# Campaign ticket DIA-261230-2tlq (RED lane).
#
# Fixtures are synthetic manifests and synthetic repos under the bats tmpdir;
# the real ledger is never mutated. The reader default manifest is resolved
# from the script location, never from the current working directory.

load test-helper

REPO_ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/../.." && pwd)"
HARNESS_MJS="$REPO_ROOT/scripts/harness-config.mjs"
HARNESS_SH="$REPO_ROOT/scripts/lib/harness-config.sh"

setup() {
  unset HARNESS_MANIFEST
}

# write_fixture_manifest <path> [name] [prefix] [tickets_dir] [readme]
#   [branch] [service] [container_name]
# Writes a complete valid manifest with distinguishable non-repo values so
# override behavior is observable. Arrays use block sequences (valid YAML).
write_fixture_manifest() {
  local path="$1"
  local name="${2:-sample-a}"
  local prefix="${3:-SMP}"
  local tdir="${4:-docs/sample-tickets}"
  local readme="${5:-docs/sample-tickets/README.md}"
  local branch="${6:-sample-main}"
  local service="${7:-sample-svc}"
  local cname="${8:-sample-dev}"
  cat > "$path" <<EOF
schema_version: 1
project:
  name: $name
  default_branch: $branch
  container:
    service: $service
    name: $cname
    workdir: /workspace
tickets:
  prefix: $prefix
  dir: $tdir
  readme: $readme
paths:
  runtime_dir: .sample-runtime
  changelog: docs/sample-changelog.yaml
  memory_dir: docs/sample-memory
  knowledge_dir: docs/sample-knowledge
  product_globs:
    - sample-apps/*
    - sample-packages/*
  harness_globs:
    - sample-scripts/*
    - sample-hooks/*
commands:
  format_check: echo format
  verify_fast: echo verify
  test_config: echo config
  test_shell: echo shell
EOF
}

# runtime_bins: node always; bun only when installed on PATH.
runtime_bins() {
  printf '%s\n' node
  if command -v bun >/dev/null 2>&1; then
    printf '%s\n' bun
  fi
}

# run_cli_clean <cwd> <runtime> <out_file> <err_file> <mjs> [cli args...]
# Runs the CLI with stdout/stderr separated so tests can assert zero stderr
# noise when the expected exit status is 0.
run_cli_clean() {
  local cwd="$1" rt="$2" out="$3" err="$4" mjs="$5"
  shift 5
  run bash -c 'cd "$1" || exit 1; rt="$2"; out="$3"; err="$4"; mjs="$5"; shift 5; "$rt" "$mjs" "$@" >"$out" 2>"$err"' \
    _ "$cwd" "$rt" "$out" "$err" "$mjs" "$@"
}

assert_clean_stderr() {
  local err="$1"
  if [ -s "$err" ]; then
    echo "expected empty stderr, got:" >&2
    cat "$err" >&2
    return 1
  fi
}

# assert_json_required_keys <json_file>: parses the resolved config and checks
# every schema key named by the contract.
assert_json_required_keys() {
  local file="$1"
  run node -e '
    const fs = require("fs");
    const d = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
    const fail = (m) => { console.error(m); process.exit(1); };
    if (String(d.schema_version) !== "1") fail("schema_version");
    for (const k of ["project", "tickets", "paths", "commands"]) {
      if (!d[k] || typeof d[k] !== "object" || Array.isArray(d[k])) fail(k);
    }
    for (const k of ["name", "default_branch", "container"]) {
      if (!(k in d.project)) fail("project." + k);
    }
    for (const k of ["service", "name", "workdir"]) {
      if (!(k in d.project.container)) fail("project.container." + k);
    }
    for (const k of ["prefix", "dir", "readme"]) {
      if (!(k in d.tickets)) fail("tickets." + k);
    }
    for (const k of ["runtime_dir", "changelog", "memory_dir", "knowledge_dir", "product_globs", "harness_globs"]) {
      if (!(k in d.paths)) fail("paths." + k);
    }
    for (const k of ["format_check", "verify_fast", "test_config", "test_shell"]) {
      if (!(k in d.commands)) fail("commands." + k);
    }
    if (!Array.isArray(d.paths.product_globs)) fail("paths.product_globs array");
    if (!Array.isArray(d.paths.harness_globs)) fail("paths.harness_globs array");
    true;
  ' "$file"
  assert_status 0
}

@test "cli: --validate exits 0 on the real manifest with clean stderr (node, bun)" {
  assert_file_exists "$REPO_ROOT/.harness.yaml"
  local rt out err
  for rt in $(runtime_bins); do
    out="$BATS_TEST_TMPDIR/validate-$rt.out"
    err="$BATS_TEST_TMPDIR/validate-$rt.err"
    run_cli_clean "$BATS_TEST_TMPDIR" "$rt" "$out" "$err" "$HARNESS_MJS" --validate
    assert_status 0
    assert_clean_stderr "$err"
  done
}

@test "cli: --get returns repo scalar values with clean stderr (node, bun)" {
  local rt out err key expected
  for rt in $(runtime_bins); do
    while IFS='=' read -r key expected; do
      out="$BATS_TEST_TMPDIR/get-$rt.out"
      err="$BATS_TEST_TMPDIR/get-$rt.err"
      run_cli_clean "$BATS_TEST_TMPDIR" "$rt" "$out" "$err" "$HARNESS_MJS" --get "$key"
      assert_status 0
      assert_clean_stderr "$err"
      [ "$(cat "$out")" = "$expected" ] || {
        echo "get $key: expected '$expected', got '$(cat "$out")'" >&2
        return 1
      }
    done <<'PAIRS'
project.name=poetry-platform
tickets.prefix=DIA
tickets.dir=docs/dev-infra-audit/tickets
project.container.name=poetry-dev
PAIRS
  done
}

@test "cli: --json parses and has all required keys (node, bun)" {
  local rt out err
  for rt in $(runtime_bins); do
    out="$BATS_TEST_TMPDIR/json-$rt.out"
    err="$BATS_TEST_TMPDIR/json-$rt.err"
    run_cli_clean "$BATS_TEST_TMPDIR" "$rt" "$out" "$err" "$HARNESS_MJS" --json
    assert_status 0
    assert_clean_stderr "$err"
    assert_json_required_keys "$out"
  done
}

@test "cli: --export-sh emits sourceable assignments with clean stderr (node, bun)" {
  local rt out err
  for rt in $(runtime_bins); do
    out="$BATS_TEST_TMPDIR/export-$rt.out"
    err="$BATS_TEST_TMPDIR/export-$rt.err"
    run_cli_clean "$BATS_TEST_TMPDIR" "$rt" "$out" "$err" "$HARNESS_MJS" --export-sh
    assert_status 0
    assert_clean_stderr "$err"
    run bash -c 'set -euo pipefail; source "$1"; printf "%s\n%s\n%s\n%s\n" "$HARNESS_PROJECT_NAME" "$HARNESS_TICKET_PREFIX" "$HARNESS_TICKETS_DIR" "$HARNESS_CONTAINER_NAME"' \
      _ "$out"
    assert_status 0
    [ "${lines[0]}" = "poetry-platform" ] || { echo "line0: ${lines[0]}" >&2; return 1; }
    [ "${lines[1]}" = "DIA" ] || { echo "line1: ${lines[1]}" >&2; return 1; }
    [ "${lines[2]}" = "docs/dev-infra-audit/tickets" ] || { echo "line2: ${lines[2]}" >&2; return 1; }
    [ "${lines[3]}" = "poetry-dev" ] || { echo "line3: ${lines[3]}" >&2; return 1; }
  done
}

@test "cli: absent manifest falls back to repo defaults (node, bun)" {
  local tree="$BATS_TEST_TMPDIR/worktree"
  mkdir -p "$tree/scripts"
  cp "$HARNESS_MJS" "$tree/scripts/harness-config.mjs"
  local mjs="$tree/scripts/harness-config.mjs"
  local rt out err key expected
  for rt in $(runtime_bins); do
    out="$BATS_TEST_TMPDIR/absent-$rt-validate.out"
    err="$BATS_TEST_TMPDIR/absent-$rt-validate.err"
    run_cli_clean "$BATS_TEST_TMPDIR" "$rt" "$out" "$err" "$mjs" --validate
    assert_status 0
    assert_clean_stderr "$err"
    while IFS='=' read -r key expected; do
      out="$BATS_TEST_TMPDIR/absent-$rt-get.out"
      err="$BATS_TEST_TMPDIR/absent-$rt-get.err"
      run_cli_clean "$BATS_TEST_TMPDIR" "$rt" "$out" "$err" "$mjs" --get "$key"
      assert_status 0
      assert_clean_stderr "$err"
      [ "$(cat "$out")" = "$expected" ] || {
        echo "absent get $key: expected '$expected', got '$(cat "$out")'" >&2
        return 1
      }
    done <<'PAIRS'
project.name=poetry-platform
tickets.prefix=DIA
tickets.dir=docs/dev-infra-audit/tickets
project.container.name=poetry-dev
PAIRS
    out="$BATS_TEST_TMPDIR/absent-$rt-json.out"
    err="$BATS_TEST_TMPDIR/absent-$rt-json.err"
    run_cli_clean "$BATS_TEST_TMPDIR" "$rt" "$out" "$err" "$mjs" --json
    assert_status 0
    assert_clean_stderr "$err"
    assert_json_required_keys "$out"
    out="$BATS_TEST_TMPDIR/absent-$rt-export.out"
    err="$BATS_TEST_TMPDIR/absent-$rt-export.err"
    run_cli_clean "$BATS_TEST_TMPDIR" "$rt" "$out" "$err" "$mjs" --export-sh
    assert_status 0
    assert_clean_stderr "$err"
    run bash -c 'set -euo pipefail; source "$1"; printf "%s\n%s\n" "$HARNESS_PROJECT_NAME" "$HARNESS_TICKET_PREFIX"' \
      _ "$out"
    assert_status 0
    [ "${lines[0]}" = "poetry-platform" ] || { echo "absent export line0: ${lines[0]}" >&2; return 1; }
    [ "${lines[1]}" = "DIA" ] || { echo "absent export line1: ${lines[1]}" >&2; return 1; }
  done
}

@test "cli: malformed, wrong-version, non-mapping, and incomplete manifests fail non-zero" {
  assert_file_exists "$HARNESS_MJS"
  local dir="$BATS_TEST_TMPDIR/bad"
  mkdir -p "$dir"
  write_fixture_manifest "$dir/unterminated.yaml"
  sed -i 's/^  name: sample-a$/  name: "unterminated/' "$dir/unterminated.yaml"
  write_fixture_manifest "$dir/invalid-line.yaml"
  printf '\nthis line has no colon\n' >> "$dir/invalid-line.yaml"
  write_fixture_manifest "$dir/wrong-version.yaml"
  sed -i 's/^schema_version: 1$/schema_version: 2/' "$dir/wrong-version.yaml"
  printf '%s\n' '- alpha' '- beta' > "$dir/non-mapping.yaml"
  cat > "$dir/missing-keys.yaml" <<'YAML'
schema_version: 1
project:
  name: incomplete
YAML
  local f mode first_status second_status
  for f in unterminated invalid-line wrong-version non-mapping missing-keys; do
    for mode in --validate --json; do
      run node "$HARNESS_MJS" "$mode" --manifest "$dir/$f.yaml"
      first_status="$status"
      if [ "$first_status" -eq 0 ]; then
        echo "expected non-zero for $f ($mode)" >&2
        echo "$output" >&2
        return 1
      fi
      run node "$HARNESS_MJS" "$mode" --manifest "$dir/$f.yaml"
      second_status="$status"
      [ "$first_status" = "$second_status" ] || {
        echo "non-deterministic exit for $f ($mode): $first_status vs $second_status" >&2
        return 1
      }
    done
  done
}

@test "cli: duplicate mapping keys fail validation deterministically" {
  local dir="$BATS_TEST_TMPDIR/dup-keys" first second
  mkdir -p "$dir"
  write_fixture_manifest "$dir/duplicate.yaml"
  sed -i 's/^  name: sample-a$/  name: sample-a\n  name: sample-a-duplicate/' "$dir/duplicate.yaml"
  run node "$HARNESS_MJS" --validate --manifest "$dir/duplicate.yaml"
  first="$status"
  [ "$first" -ne 0 ] || {
    echo "expected non-zero for duplicate mapping key" >&2
    echo "$output" >&2
    return 1
  }
  run node "$HARNESS_MJS" --validate --manifest "$dir/duplicate.yaml"
  second="$status"
  [ "$first" = "$second" ] || {
    echo "non-deterministic exit for duplicate key: $first vs $second" >&2
    return 1
  }
}

@test "cli: --manifest and HARNESS_MANIFEST override values; flag wins over env" {
  local a="$BATS_TEST_TMPDIR/a.yaml" b="$BATS_TEST_TMPDIR/b.yaml"
  write_fixture_manifest "$a" sample-a SMP docs/sample-tickets docs/sample-tickets/README.md branch-a svc-a dev-a
  write_fixture_manifest "$b" sample-b BPP docs/other-tickets docs/other-tickets/README.md branch-b svc-b dev-b
  local rt out err
  for rt in $(runtime_bins); do
    out="$BATS_TEST_TMPDIR/flag-$rt-get.out"
    err="$BATS_TEST_TMPDIR/flag-$rt-get.err"
    run_cli_clean "$BATS_TEST_TMPDIR" "$rt" "$out" "$err" "$HARNESS_MJS" --manifest "$a" --get project.name
    assert_status 0
    assert_clean_stderr "$err"
    [ "$(cat "$out")" = "sample-a" ] || {
      echo "flag get: expected sample-a, got '$(cat "$out")'" >&2
      return 1
    }

    out="$BATS_TEST_TMPDIR/flag-$rt-json.out"
    err="$BATS_TEST_TMPDIR/flag-$rt-json.err"
    run_cli_clean "$BATS_TEST_TMPDIR" "$rt" "$out" "$err" "$HARNESS_MJS" --manifest "$a" --json
    assert_status 0
    assert_clean_stderr "$err"
    assert_json_required_keys "$out"
    run node -e '
      const d = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
      if (d.tickets.prefix !== "SMP" || d.tickets.dir !== "docs/sample-tickets") process.exit(1);
    ' "$out"
    assert_status 0

    out="$BATS_TEST_TMPDIR/flag-$rt-array.out"
    err="$BATS_TEST_TMPDIR/flag-$rt-array.err"
    run_cli_clean "$BATS_TEST_TMPDIR" "$rt" "$out" "$err" "$HARNESS_MJS" --manifest "$a" --get paths.product_globs
    assert_status 0
    assert_clean_stderr "$err"
    run node -e '
      const a = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
      if (JSON.stringify(a) !== JSON.stringify(["sample-apps/*", "sample-packages/*"])) {
        console.error(JSON.stringify(a));
        process.exit(1);
      }
    ' "$out"
    assert_status 0

    export HARNESS_MANIFEST="$a"
    out="$BATS_TEST_TMPDIR/env-$rt-get.out"
    err="$BATS_TEST_TMPDIR/env-$rt-get.err"
    run_cli_clean "$BATS_TEST_TMPDIR" "$rt" "$out" "$err" "$HARNESS_MJS" --get project.name
    assert_status 0
    assert_clean_stderr "$err"
    [ "$(cat "$out")" = "sample-a" ] || {
      echo "env get: expected sample-a, got '$(cat "$out")'" >&2
      return 1
    }

    out="$BATS_TEST_TMPDIR/prec-$rt-get.out"
    err="$BATS_TEST_TMPDIR/prec-$rt-get.err"
    run_cli_clean "$BATS_TEST_TMPDIR" "$rt" "$out" "$err" "$HARNESS_MJS" --manifest "$b" --get project.name
    assert_status 0
    assert_clean_stderr "$err"
    [ "$(cat "$out")" = "sample-b" ] || {
      echo "precedence get: expected sample-b, got '$(cat "$out")'" >&2
      return 1
    }
    unset HARNESS_MANIFEST
  done
}

@test "helper: sourcing scripts/lib/harness-config.sh exports all HARNESS_ variables" {
  local script
  script='
set -euo pipefail
source "$1"
for v in \
  HARNESS_PROJECT_NAME HARNESS_DEFAULT_BRANCH HARNESS_CONTAINER_SERVICE \
  HARNESS_CONTAINER_NAME HARNESS_CONTAINER_WORKDIR HARNESS_TICKET_PREFIX \
  HARNESS_TICKETS_DIR HARNESS_TICKETS_README HARNESS_RUNTIME_DIR \
  HARNESS_CHANGELOG HARNESS_MEMORY_DIR HARNESS_KNOWLEDGE_DIR \
  HARNESS_PRODUCT_GLOBS HARNESS_APP_ROOT HARNESS_PKG_ROOT \
  HARNESS_HARNESS_GLOBS \
  HARNESS_COMMAND_FORMAT_CHECK HARNESS_COMMAND_VERIFY_FAST \
  HARNESS_COMMAND_TEST_CONFIG HARNESS_COMMAND_TEST_SHELL; do
  declare -p "$v" >/dev/null 2>&1 || { echo "unset: $v" >&2; exit 1; }
  printenv "$v" >/dev/null || { echo "not exported: $v" >&2; exit 1; }
done
printf "%s\n%s\n%s\n%s\n" "$HARNESS_PROJECT_NAME" "$HARNESS_TICKET_PREFIX" "$HARNESS_TICKETS_DIR" "$HARNESS_CONTAINER_NAME"
'
  run bash -c "$script" _ "$HARNESS_SH"
  assert_status 0
  [ "${lines[0]}" = "poetry-platform" ] || { echo "line0: ${lines[0]}" >&2; return 1; }
  [ "${lines[1]}" = "DIA" ] || { echo "line1: ${lines[1]}" >&2; return 1; }
  [ "${lines[2]}" = "docs/dev-infra-audit/tickets" ] || { echo "line2: ${lines[2]}" >&2; return 1; }
  [ "${lines[3]}" = "poetry-dev" ] || { echo "line3: ${lines[3]}" >&2; return 1; }
}

@test "helper: HARNESS_MANIFEST env override drives exported values" {
  local a="$BATS_TEST_TMPDIR/a.yaml"
  write_fixture_manifest "$a" sample-a SMP docs/sample-tickets docs/sample-tickets/README.md branch-a svc-a dev-a
  local script
  script='
set -euo pipefail
source "$1"
printf "%s\n%s\n%s\n%s\n%s\n%s\n" "$HARNESS_PROJECT_NAME" "$HARNESS_DEFAULT_BRANCH" "$HARNESS_CONTAINER_SERVICE" "$HARNESS_CONTAINER_NAME" "$HARNESS_TICKET_PREFIX" "$HARNESS_TICKETS_DIR"
printf "%s\n%s\n%s\n" "$HARNESS_TICKETS_README" "$HARNESS_PRODUCT_GLOBS" "$HARNESS_COMMAND_FORMAT_CHECK"
'
  run env HARNESS_MANIFEST="$a" bash -c "$script" _ "$HARNESS_SH"
  assert_status 0
  [ "${lines[0]}" = "sample-a" ] || { echo "line0: ${lines[0]}" >&2; return 1; }
  [ "${lines[1]}" = "branch-a" ] || { echo "line1: ${lines[1]}" >&2; return 1; }
  [ "${lines[2]}" = "svc-a" ] || { echo "line2: ${lines[2]}" >&2; return 1; }
  [ "${lines[3]}" = "dev-a" ] || { echo "line3: ${lines[3]}" >&2; return 1; }
  [ "${lines[4]}" = "SMP" ] || { echo "line4: ${lines[4]}" >&2; return 1; }
  [ "${lines[5]}" = "docs/sample-tickets" ] || { echo "line5: ${lines[5]}" >&2; return 1; }
  [ "${lines[6]}" = "docs/sample-tickets/README.md" ] || { echo "line6: ${lines[6]}" >&2; return 1; }
  [[ "${lines[7]}" == *"sample-apps"* ]] || { echo "line7: ${lines[7]}" >&2; return 1; }
  [ "${lines[8]}" = "echo format" ] || { echo "line8: ${lines[8]}" >&2; return 1; }
}

@test "helper: exports app and pkg roots derived from product_globs" {
  local a="$BATS_TEST_TMPDIR/roots-a.yaml" b="$BATS_TEST_TMPDIR/roots-b.yaml" script
  write_fixture_manifest "$a" sample-a SMP docs/sample-tickets docs/sample-tickets/README.md branch-a svc-a dev-a
  write_fixture_manifest "$b" sample-b BPP docs/sample-tickets docs/sample-tickets/README.md branch-b svc-b dev-b
  sed -i '/- sample-packages\/\*/d' "$b"
  script='
set -euo pipefail
source "$1"
printf "%s\n%s\n" "$HARNESS_APP_ROOT" "$HARNESS_PKG_ROOT"
'
  run env HARNESS_MANIFEST="$a" bash -c "$script" _ "$HARNESS_SH"
  assert_status 0
  [ "${lines[0]}" = "sample-apps" ] || { echo "line0: ${lines[0]}" >&2; return 1; }
  [ "${lines[1]}" = "sample-packages" ] || { echo "line1: ${lines[1]}" >&2; return 1; }
  run env HARNESS_MANIFEST="$b" bash -c "$script" _ "$HARNESS_SH"
  assert_status 0
  [ "${lines[0]}" = "sample-apps" ] || { echo "one-glob line0: ${lines[0]}" >&2; return 1; }
  [ -z "${lines[1]}" ] || { echo "one-glob line1: ${lines[1]}" >&2; return 1; }
}

@test "helper: re-sourcing reloads changed HARNESS_MANIFEST in the same shell" {
  local a="$BATS_TEST_TMPDIR/reload-a.yaml" b="$BATS_TEST_TMPDIR/reload-b.yaml" script
  write_fixture_manifest "$a" sample-a SMP docs/sample-tickets docs/sample-tickets/README.md branch-a svc-a dev-a
  write_fixture_manifest "$b" sample-b BPP docs/other-tickets docs/other-tickets/README.md branch-b svc-b dev-b
  script='
set -euo pipefail
export HARNESS_MANIFEST="$2"
source "$1"
first="$HARNESS_PROJECT_NAME/$HARNESS_TICKET_PREFIX"
export HARNESS_MANIFEST="$3"
source "$1"
printf "%s\n%s\n" "$first" "$HARNESS_PROJECT_NAME/$HARNESS_TICKET_PREFIX"
'
  run bash -c "$script" _ "$HARNESS_SH" "$a" "$b"
  assert_status 0
  [ "${lines[0]}" = "sample-a/SMP" ] || { echo "line0: ${lines[0]}" >&2; return 1; }
  [ "${lines[1]}" = "sample-b/BPP" ] || { echo "line1: ${lines[1]}" >&2; return 1; }
}

@test "helper: manifest shell metacharacters load literally and never execute" {
  local marker="$BATS_TEST_TMPDIR/injected-marker"
  local m="$BATS_TEST_TMPDIR/inject.yaml"
  cat > "$m" <<'YAML'
schema_version: 1
project:
  name: "sample 'quoted' $(touch __MARKER__) `touch __MARKER__` end"
  default_branch: "main 'q' $(touch __MARKER__)"
  container:
    service: sample-svc
    name: sample-dev
    workdir: /workspace
tickets:
  prefix: SMP
  dir: docs/sample-tickets
  readme: docs/sample-tickets/README.md
paths:
  runtime_dir: .sample-runtime
  changelog: docs/sample-changelog.yaml
  memory_dir: docs/sample-memory
  knowledge_dir: docs/sample-knowledge
  product_globs:
    - sample-apps/*
    - sample-packages/*
  harness_globs:
    - sample-scripts/*
    - sample-hooks/*
commands:
  format_check: echo format
  verify_fast: echo verify
  test_config: echo config
  test_shell: echo shell
YAML
  sed -i "s|__MARKER__|$marker|g" "$m"
  local valfile="$BATS_TEST_TMPDIR/name.txt"
  local branchfile="$BATS_TEST_TMPDIR/branch.txt"
  run env HARNESS_MANIFEST="$m" bash -c '
set -euo pipefail
source "$1" >/dev/null
printf "%s" "$HARNESS_PROJECT_NAME" > "$2"
printf "%s" "$HARNESS_DEFAULT_BRANCH" > "$3"
' _ "$HARNESS_SH" "$valfile" "$branchfile"
  assert_status 0
  assert_file_not_exists "$marker"
  local expected_name expected_branch
  expected_name="sample 'quoted' \$(touch $marker) \`touch $marker\` end"
  expected_branch="main 'q' \$(touch $marker)"
  [ "$(cat "$valfile")" = "$expected_name" ] || {
    echo "name mismatch: '$(cat "$valfile")' != '$expected_name'" >&2
    return 1
  }
  [ "$(cat "$branchfile")" = "$expected_branch" ] || {
    echo "branch mismatch: '$(cat "$branchfile")' != '$expected_branch'" >&2
    return 1
  }
}

# setup_decoupled_repo <tree>: synthetic repo with only the portable pieces
# under test. Ledger fixture mirrors scripts/__tests__/tickets.bats setup_tree
# but is relocated under docs/tickets.
setup_decoupled_repo() {
  local tree="$1"
  mkdir -p "$tree/scripts/lib" "$tree/docs/tickets"
  cp "$REPO_ROOT/scripts/tickets" "$tree/scripts/tickets"
  cp "$REPO_ROOT/scripts/validate-dia-mentions.sh" "$tree/scripts/validate-dia-mentions.sh"
  cp "$REPO_ROOT/scripts/harness-config.mjs" "$tree/scripts/harness-config.mjs"
  cp "$REPO_ROOT/scripts/lib/harness-config.sh" "$tree/scripts/lib/harness-config.sh"
  if [ -f "$REPO_ROOT/scripts/allocate-id" ]; then
    cp "$REPO_ROOT/scripts/allocate-id" "$tree/scripts/allocate-id"
  fi
  cp "$REPO_ROOT/docs/dev-infra-audit/tickets/_TEMPLATE.md" "$tree/docs/tickets/_TEMPLATE.md"
  cat > "$tree/docs/tickets/README.md" <<'README'
# Sample Ledger

## Index

| ID | Title | Area | Severity | Status | Ticket file |
| --- | --- | --- | --- | --- | --- |

## Status summary

| Severity | Count |
| -------- | ----- |
| Blocker  | 0     |
| Critical | 0     |
| Major    | 0     |
| Medium   | 0     |
| Minor    | 0     |
| Low      | 0     |
| Info     | 0     |

| Status      | Count |
| ----------- | ----- |
| OPEN        | 0     |
| DONE        | 0     |
| VALIDATE    | 0     |
| E2E         | 0     |
| DEFERRED    | 0     |
| MONITOR     | 0     |
| FIXED       | 0     |
| IMPLEMENTED | 0     |
| VERIFIED    | 0     |
| CLOSED      | 0     |
| BLOCKED     | 0     |
| DISPATCHED  | 0     |
| RUNNING     | 0     |
| COMPLETE    | 0     |
README
  write_fixture_manifest "$tree/.harness.yaml" sample-service APP docs/tickets docs/tickets/README.md main svc dev
}

@test "decoupled: tickets new uses APP prefix and configured docs/tickets ledger" {
  local tree="$BATS_TEST_TMPDIR/decoupled"
  setup_decoupled_repo "$tree"
  run bash "$tree/scripts/tickets" new "Sample item"
  assert_status 0
  assert_output_contains "docs/tickets"
  assert_output_contains "APP-"
  local created
  created="$(find "$tree/docs/tickets" -maxdepth 1 -type f -name 'APP-*.md')"
  [ -n "$created" ] || {
    echo "no APP-*.md file created under docs/tickets" >&2
    ls -la "$tree/docs/tickets" >&2
    return 1
  }
  assert_file_exists "$created"
  assert_file_contains "$created" "id: APP-"
  assert_file_contains "$created" 'title: "Sample item"'
  [ ! -e "$tree/docs/dev-infra-audit" ] || {
    echo "unexpected poetry-platform ledger path created" >&2
    return 1
  }
}

@test "decoupled: validate-dia-mentions reads configured APP prefix from manifest" {
  local tree="$BATS_TEST_TMPDIR/decoupled-mentions"
  setup_decoupled_repo "$tree"
  cat > "$tree/AGENTS.md" <<'EOF'
# Sample harness

See APP-001 'sample-item' for details.
EOF
  run bash "$tree/scripts/validate-dia-mentions.sh"
  assert_status 0
  assert_output_contains "APP"
  assert_output_contains "ok"
  [ ! -e "$tree/docs/dev-infra-audit" ] || {
    echo "unexpected poetry-platform ledger path touched" >&2
    return 1
  }
}
