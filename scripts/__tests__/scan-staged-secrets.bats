#!/usr/bin/env bats
# Contract tests for scripts/scan-staged-secrets.sh - the dependency-free
# staged-dotenv / staged-secret guard wired into the pre-commit hook.
#
# Every case runs the REAL script from inside a throwaway git repo built with
# the shared budget_git_init, so nothing here depends on the developer's index
# or on a real credential: seeded payloads are obviously fake (repeated
# letters, AWS's documented EXAMPLE id) and are only ever compared as
# substrings, never printed.
#
# Pinned contract (the implementation may change, these outcomes may not):
#   - DOTENV: a staged file named .env, .env.* or *.env blocks, except the
#     .env.example / *.env.example / .env.sample / .env.template family
#   - SECRET: an ADDED diff line matching a high-confidence provider pattern,
#     or an api_key/apikey/secret/token/password/client_secret assignment to a
#     16+ char literal, blocks
#   - placeholders and $REF references never block
#   - zero leakage: the matched value is never echoed
#   - fail closed: no resolvable repo => non-zero, never a silent pass
#
# Only staged ADD/MODIFY/RENAME entries count, so a dotenv-named file that is
# already tracked and not restaged is not a commit blocker by name alone.

load test-helper

SCANNER="$SCRIPTS_DIR/scan-staged-secrets.sh"

# scan_repo: hermetic fixture repo (budget_git_init) with one seed commit, so
# `git add` has a parent to diff the staged entries against. Echoes its path.
scan_repo() {
  local repo="$BATS_TEST_TMPDIR/scan-repo"
  mkdir -p "$repo"
  budget_git_init "$repo"
  printf 'seed\n' > "$repo/README.md"
  git -C "$repo" add README.md
  git -C "$repo" commit -q -m init
  echo "$repo"
}

# stage_scan <repo> <path>: takes the file body on stdin, stages <path>, then
# runs the scanner with cwd = the fixture repo - repo resolution from the
# current working directory is part of the behaviour under test. Leaves
# $status/$output exactly like run().
stage_scan() {
  local repo="$1" rel="$2"
  mkdir -p "$repo/$(dirname "$rel")"
  cat > "$repo/$rel"
  git -C "$repo" add -- "$rel"
  run bash -c "cd '$repo' && exec bash '$SCANNER'"
}

run_scanner_in() {
  run bash -c "cd '$1' && exec bash '$SCANNER'"
}

# ---------------------------------------------------------------------------
# DOTENV rule: a staged dotenv file blocks by name
# ---------------------------------------------------------------------------

@test "scan-staged-secrets: blocks a staged .env and names rule, path and remediation" {
  local repo
  repo="$(scan_repo)"

  stage_scan "$repo" ".env" <<< "APP_PORT=9000"

  assert_status 1
  assert_output_contains "DOTENV"
  assert_output_contains ".env"
  # remediation hint: the developer must be told how to unstage
  assert_output_contains "git restore --staged"
}

@test "scan-staged-secrets: blocks a staged .env.production" {
  local repo
  repo="$(scan_repo)"

  stage_scan "$repo" ".env.production" <<< "APP_PORT=9000"

  assert_status 1
  assert_output_contains "DOTENV"
  assert_output_contains ".env.production"
}

@test "scan-staged-secrets: blocks a staged file ending in .env" {
  local repo
  repo="$(scan_repo)"

  stage_scan "$repo" "api.env" <<< "APP_PORT=9000"

  assert_status 1
  assert_output_contains "DOTENV"
  assert_output_contains "api.env"
}

@test "scan-staged-secrets: blocks a nested config/.env.local" {
  local repo
  repo="$(scan_repo)"

  stage_scan "$repo" "config/.env.local" <<< "APP_PORT=9000"

  assert_status 1
  assert_output_contains "DOTENV"
  assert_output_contains "config/.env.local"
}

@test "scan-staged-secrets: allows the dotenv template family" {
  local repo
  repo="$(scan_repo)"
  printf 'APP_PORT=9000\n' > "$repo/.env.example"
  printf 'APP_PORT=9000\n' > "$repo/.env.sample"
  printf 'APP_PORT=9000\n' > "$repo/.env.template"
  mkdir -p "$repo/config"
  printf 'APP_PORT=9000\n' > "$repo/config/app.env.example"
  git -C "$repo" add .env.example .env.sample .env.template config/app.env.example

  run_scanner_in "$repo"

  assert_status 0
  assert_output_not_contains "DOTENV"
}

# ---------------------------------------------------------------------------
# SECRET rule: added diff lines only, and never echoed back
# ---------------------------------------------------------------------------

@test "scan-staged-secrets: blocks an AWS key id without echoing it or its line" {
  local repo payload
  repo="$(scan_repo)"
  # AWS's own documented EXAMPLE id: matches AKIA[0-9A-Z]{16}, is not a key
  payload="AKIAIOSFODNN7EXAMPLE"

  stage_scan "$repo" "deploy/config.txt" <<< "aws_access_key_id = $payload"

  assert_status 1
  assert_output_contains "SECRET"
  # SECRET diagnostics carry the line number next to the path
  [[ "$output" =~ deploy/config\.txt(:|[[:space:]]+)1 ]] || {
    echo "expected the SECRET diagnostic to name path plus line number" >&2
    echo "$output" >&2
    return 1
  }
  assert_output_not_contains "$payload"
}

@test "scan-staged-secrets: blocks a GitHub token without echoing it" {
  local repo payload
  repo="$(scan_repo)"
  # 36 repeated letters: the [A-Za-z0-9]{36,} body, obviously not a real token
  payload="ghp_$(printf 'a%.0s' {1..36})"

  stage_scan "$repo" "ci/notes.txt" <<< "token: $payload"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_contains "ci/notes.txt"
  assert_output_not_contains "$payload"
}

@test "scan-staged-secrets: blocks a GitHub fine-grained PAT without echoing it" {
  local repo payload
  repo="$(scan_repo)"
  payload="github_pat_$(printf 'b%.0s' {1..22})"

  stage_scan "$repo" "ci/pat.txt" <<< "GH=$payload"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_not_contains "$payload"
}

@test "scan-staged-secrets: blocks a Slack token without echoing it" {
  local repo payload
  repo="$(scan_repo)"
  payload="xoxb-$(printf '9%.0s' {1..12})"

  stage_scan "$repo" "ci/slack.txt" <<< "SLACK=$payload"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_not_contains "$payload"
}

@test "scan-staged-secrets: blocks OpenAI and Anthropic style keys without echoing them" {
  local repo openai anthropic
  repo="$(scan_repo)"
  openai="sk-$(printf 'c%.0s' {1..24})"
  anthropic="sk-ant-$(printf 'd%.0s' {1..24})"
  mkdir -p "$repo/env"
  printf 'OPENAI=%s\n' "$openai" > "$repo/env/openai.txt"
  printf 'ANTHROPIC=%s\n' "$anthropic" > "$repo/env/anthropic.txt"
  git -C "$repo" add env/openai.txt env/anthropic.txt

  run_scanner_in "$repo"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_not_contains "$openai"
  assert_output_not_contains "$anthropic"
}

@test "scan-staged-secrets: blocks a private key header without echoing it" {
  local repo payload
  repo="$(scan_repo)"
  payload="-----BEGIN RSA PRIVATE KEY-----"

  stage_scan "$repo" "keys/service.pem" <<< "$payload"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_contains "keys/service.pem"
  assert_output_not_contains "$payload"
}

@test "scan-staged-secrets: blocks a generic secret assignment without echoing it" {
  local repo payload
  repo="$(scan_repo)"
  payload="a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6"

  stage_scan "$repo" "app/config.local" <<< "client_secret = \"$payload\""

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_not_contains "$payload"
}

# ---------------------------------------------------------------------------
# Safe values and staging scope
# ---------------------------------------------------------------------------

@test "scan-staged-secrets: passes placeholder values and variable references" {
  local repo
  repo="$(scan_repo)"

  stage_scan "$repo" "config/app.conf" <<'PLACEHOLDERS'
API_KEY=<your-key>
TOKEN=changeme
SECRET=placeholder
PASSWORD=REDACTED
CLIENT_SECRET=xxx
EMPTY_TOKEN=
REF_TOKEN=${SOME_VAR}
REF2_TOKEN=$SOME_VAR
EXAMPLE_KEY=example-value
DUMMY_TOKEN=dummy-value
LONG_PLACEHOLDER_KEY=your-key-goes-here-placeholder
LONG_REDACTED_SECRET=REDACTED-REDACTED-REDACTED
LONG_DUMMY_TOKEN=dummy-dummy-dummy-dummy
PLACEHOLDERS

  assert_status 0
  assert_output_not_contains "SECRET"
}

# Field-proven false positive: a docs line naming a secret PATH next to an "="
# blocked a real commit. A guard that blocks documentation gets bypassed with
# --no-verify, which is worse than no guard: only a single 16+ char literal
# token counts as a suspected value, never prose.
@test "scan-staged-secrets: passes a docs line naming a secret path next to an equals sign" {
  local repo
  repo="$(scan_repo)"

  stage_scan "$repo" "docs/NOTES.md" <<'DOC'
- `git ls-files secrets/` = `secrets/README.md` only.
DOC

  assert_status 0
  assert_output_not_contains "SECRET"
}

@test "scan-staged-secrets: passes documentation table rows and prose around equals signs" {
  local repo
  repo="$(scan_repo)"

  stage_scan "$repo" "docs/secrets.md" <<'DOC'
| `secrets/<name> = per-service-key-material` | gitignored, never committed |
Pass the token = abcdefghijklmnopqrstuvwxyz to the CLI once.
DOC

  assert_status 0
  assert_output_not_contains "SECRET"
}

@test "scan-staged-secrets: ignores a tracked dotenv-named file that is not restaged" {
  local repo
  repo="$(scan_repo)"
  printf 'APP_PORT=9000\n' > "$repo/legacy.env"
  git -C "$repo" add legacy.env
  git -C "$repo" commit -q -m "track legacy.env"

  # only an unrelated file is staged: the dotenv name is history, not a change
  printf 'more\n' >> "$repo/README.md"
  git -C "$repo" add README.md

  run_scanner_in "$repo"

  assert_status 0
}

@test "scan-staged-secrets: ignores a dotenv file present only in the working tree" {
  local repo
  repo="$(scan_repo)"
  printf 'APP_PORT=9000\n' > "$repo/.env"
  printf 'more\n' >> "$repo/README.md"
  git -C "$repo" add README.md

  run_scanner_in "$repo"

  assert_status 0
}

@test "scan-staged-secrets: fails closed outside a git repository" {
  local nogit="$BATS_TEST_TMPDIR/not-a-repo"
  mkdir -p "$nogit"

  # GIT_CEILING_DIRECTORIES stops git's upward discovery, so the case holds
  # even if the runner's temp dir happens to sit below a repository.
  run env GIT_CEILING_DIRECTORIES="$BATS_TEST_TMPDIR" bash -c "cd '$nogit' && exec bash '$SCANNER'"

  assert_status 1
  if [ -z "$output" ]; then
    echo "expected a diagnostic on a non-resolvable repo" >&2
    return 1
  fi
}
