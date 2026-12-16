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
#     .env.example / *.env.example / .env.sample / .env.template family; a
#     rename or copy is checked on BOTH sides, so a dotenv source cannot be
#     laundered into an allowed destination name
#   - SECRET: an ADDED diff line matching a high-confidence provider pattern,
#     or a key segment (api_key/apikey, key, secret, token, password, passwd,
#     credential, client_secret) assigned a 16+ char literal, blocks
#   - placeholders and $REF references never block
#   - zero leakage: the matched value is never echoed
#   - fail closed: no resolvable repo, or a failed staged-diff read => non-zero
#
# Only staged ADD/COPY/MODIFY/RENAME/TYPE entries count, so a dotenv-named file
# that is already tracked and not restaged is not a commit blocker by name alone.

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

@test "scan-staged-secrets: blocks a dotenv name that changes type from symlink to file" {
  local repo
  repo="$(scan_repo)"
  # a T (type change) entry: the name was a symlink in history, is a plain file
  # now. Without T in the diff filter the dotenv name would slip past the rule
  # (F6).
  ln -s README.md "$repo/conf.env"
  git -C "$repo" add conf.env
  git -C "$repo" commit -q -m "symlink conf.env"
  rm "$repo/conf.env"
  printf 'APP_PORT=9000\n' > "$repo/conf.env"
  git -C "$repo" add conf.env

  run_scanner_in "$repo"

  assert_status 1
  assert_output_contains "DOTENV"
}

# R1: a pure rename carries no content hunk, and the destination name alone is
# not enough - a dotenv source must not be laundered into an allowed template.
@test "scan-staged-secrets: blocks a rename from a dotenv path into an allowed template name" {
  local repo
  repo="$(scan_repo)"
  printf 'APP_PORT=9000\n' > "$repo/legacy.env"
  git -C "$repo" add legacy.env
  git -C "$repo" commit -q -m "track legacy.env"
  mkdir -p "$repo/config"
  git -C "$repo" mv legacy.env config/.env.example

  run_scanner_in "$repo"

  assert_status 1
  assert_output_contains "DOTENV"
  # the diagnostic names the offending SOURCE side
  assert_output_contains "legacy.env"
}

@test "scan-staged-secrets: allows a rename between non-dotenv paths" {
  local repo
  repo="$(scan_repo)"
  printf 'notes\n' > "$repo/old-name.txt"
  git -C "$repo" add old-name.txt
  git -C "$repo" commit -q -m "add old-name.txt"
  git -C "$repo" mv old-name.txt new-name.txt

  run_scanner_in "$repo"

  assert_status 0
  assert_output_not_contains "DOTENV"
}

# git C-quotes non-ASCII / tab / backslash paths in --name-status, so a quoted
# .env source ended in a quote and slipped past dotenv_name. -z keeps the raw
# NUL-delimited path, so the rename is blocked and names the source.
@test "scan-staged-secrets: blocks a rename from a quoted dotenv source path" {
  local repo src
  repo="$(scan_repo)"
  src="$(printf 'l\303\251gacy\tname.env')"
  printf 'APP_PORT=9000\n' > "$repo/$src"
  git -C "$repo" add -- "$src"
  git -C "$repo" commit -q -m "track quoted dotenv"
  mkdir -p "$repo/config"
  git -C "$repo" mv -- "$src" config/safe.txt

  run_scanner_in "$repo"

  assert_status 1
  assert_output_contains "DOTENV"
  assert_output_contains "$src"
}

# scripts/lsp-versions.env is the single ALLOW_PATH exception; a rename away
# from that path must not be blocked by the *.env source-side check.
@test "scan-staged-secrets: allows renaming the tracked ALLOW_PATH pin file" {
  local repo
  repo="$(scan_repo)"
  mkdir -p "$repo/scripts"
  printf 'node=22\n' > "$repo/scripts/lsp-versions.env"
  git -C "$repo" add scripts/lsp-versions.env
  git -C "$repo" commit -q -m "track pin file"
  git -C "$repo" mv scripts/lsp-versions.env scripts/versions.txt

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
  # AWS's own documented EXAMPLE id: matches AKIA[0-9A-Z]{16}, is not a key.
  # Built at runtime so this test file's own diff never trips the guard (F5).
  payload="AKIA$(printf 'IOSFODNN7EXAMPLE')"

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

@test "scan-staged-secrets: blocks sk- provider tokens after ERE-safe left boundaries" {
  local repo payload
  repo="$(scan_repo)"
  payload="sk-$(printf 'c%.0s' {1..24})"
  mkdir -p "$repo/sk-boundary"
  printf '%s\n' "$payload" > "$repo/sk-boundary/start.txt"
  printf 'OPENAI=%s\n' "$payload" > "$repo/sk-boundary/equals.txt"
  printf 'OPENAI="%s"\n' "$payload" > "$repo/sk-boundary/double-quote.txt"
  printf "OPENAI='%s'\n" "$payload" > "$repo/sk-boundary/single-quote.txt"
  printf 'Authorization: Bearer %s\n' "$payload" > "$repo/sk-boundary/bearer.txt"
  git -C "$repo" add sk-boundary

  run_scanner_in "$repo"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_contains "sk-boundary/start.txt:1"
  assert_output_contains "sk-boundary/equals.txt:1"
  assert_output_contains "sk-boundary/double-quote.txt:1"
  assert_output_contains "sk-boundary/single-quote.txt:1"
  assert_output_contains "sk-boundary/bearer.txt:1"
  assert_output_not_contains "$payload"
}

@test "scan-staged-secrets: ignores sk- inside task-/ask-/risk- and -sk- kebab slugs" {
  local repo
  repo="$(scan_repo)"
  mkdir -p "$repo/docs"
  cat > "$repo/docs/slugs.md" <<'SLUGS'
task-idempotency-reservation-after-failed-dispatch
ask-resolve-non-fatally-empty-envelope
risk-assessment-documentation-bundle
scope-sk-abcdefghijklmnopqrstuvwxyz
| DIA-260825-lro1 | Release task idempotency reservation | [DIA-260825-lro1-release-task-idempotency-reservation-after-failed-dispatch.md](DIA-260825-lro1-release-task-idempotency-reservation-after-failed-dispatch.md) |
SLUGS
  git -C "$repo" add docs/slugs.md

  run_scanner_in "$repo"

  assert_status 0
  assert_output_not_contains "SECRET"
}

@test "scan-staged-secrets: blocks a private key header without echoing it" {
  local repo payload
  repo="$(scan_repo)"
  # Assembled from parts: the literal header must not appear in this file (F5).
  payload="$(printf -- '-----BEGIN %s PRIVATE KEY-----' 'RSA')"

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

# F1: "+ /dev/null" as added CONTENT renders as "+++ /dev/null" in the diff. It
# used to be read as a file header, blanking the path so every later added line
# of that file was skipped - a secret reached the index.
@test "scan-staged-secrets: scans past an added line that looks like a file header" {
  local repo payload
  repo="$(scan_repo)"
  payload="AKIA$(printf 'IOSFODNN7EXAMPLE')"
  mkdir -p "$repo/notes"
  {
    printf '%s\n' '++ /dev/null'
    printf 'aws_access_key_id = %s\n' "$payload"
  } > "$repo/notes/deploy.txt"
  git -C "$repo" add notes/deploy.txt

  run_scanner_in "$repo"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_contains "notes/deploy.txt"
  assert_output_not_contains "$payload"
}

# F3: real-world secret shapes contain /, +, = or . - the old charset rejected
# them and let AWS secret keys, base64 blobs and JWTs through.
@test "scan-staged-secrets: blocks an AWS secret access key containing a slash" {
  local repo payload
  repo="$(scan_repo)"
  payload="wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY"

  stage_scan "$repo" "conf/aws.conf" <<< "aws_secret_access_key=$payload"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_not_contains "$payload"
}

@test "scan-staged-secrets: blocks a base64 literal secret" {
  local repo payload
  repo="$(scan_repo)"
  # base64 with +, / and = padding: the old charset rejected all three
  payload="dGhlK3NlY3JldC9pc0hlcmUxMjM0NTY3OA=="

  stage_scan "$repo" "conf/app.ini" <<< "api_key=$payload"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_not_contains "$payload"
}

@test "scan-staged-secrets: blocks a JWT" {
  local repo payload
  repo="$(scan_repo)"
  payload="eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dBjftJeZ4CVPmB92K27uhbUJU1p1r_wW1gFWFOEjXk"

  stage_scan "$repo" "conf/jwt.txt" <<< "token=$payload"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_not_contains "$payload"
}

@test "scan-staged-secrets: blocks a Stripe live key" {
  local repo payload
  repo="$(scan_repo)"
  payload="sk_live_$(printf 'a%.0s' {1..24})"

  stage_scan "$repo" "conf/stripe.txt" <<< "STRIPE_KEY=$payload"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_not_contains "$payload"
}

@test "scan-staged-secrets: blocks a temporary AWS key id (ASIA)" {
  local repo payload
  repo="$(scan_repo)"
  payload="ASIA$(printf 'IOSFODNN7EXAMPLE')"

  stage_scan "$repo" "conf/sts.txt" <<< "AccessKeyId=$payload"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_not_contains "$payload"
}

@test "scan-staged-secrets: blocks a Google API key (AIza)" {
  local repo payload
  repo="$(scan_repo)"
  payload="AIza$(printf 'SyA1b2C3d4E5f6G7h8I9j0K1l2M3n4O5pQ6')"

  stage_scan "$repo" "conf/google.txt" <<< "GOOGLE=$payload"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_not_contains "$payload"
}

# F4: key names are matched as whole segments, so *_KEY / credential are covered
# while a word that merely ends in "key" is not.
@test "scan-staged-secrets: blocks a *_KEY assignment" {
  local repo payload
  repo="$(scan_repo)"
  payload="abcdefghijklmnopqrstuvwxyz"

  stage_scan "$repo" "conf/signing.txt" <<< "SIGNING_KEY=$payload"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_not_contains "$payload"
}

@test "scan-staged-secrets: does not block a word that merely ends in key" {
  local repo
  repo="$(scan_repo)"

  stage_scan "$repo" "conf/monkey.txt" <<< "monkey=abcdefghijklmnopqrstuvwxyz"

  assert_status 0
  assert_output_not_contains "SECRET"
}

# F11: a CRLF checkout must not hide the value behind the trailing CR.
@test "scan-staged-secrets: blocks a keyword assignment whose value ends with CR" {
  local repo
  repo="$(scan_repo)"
  mkdir -p "$repo/conf"
  printf 'token=abcdefghijklmnopqrstuvwxyz\r\n' > "$repo/conf/crlf.conf"
  git -C "$repo" add conf/crlf.conf

  run_scanner_in "$repo"

  assert_status 1
  assert_output_contains "SECRET"
}

# N1: `in_hunk` used to stay 1 for the rest of the diff, so a DELETION as the
# first file ("+++ /dev/null") blanked the path and every added line of the
# later files was skipped - a staged secret reached the index.
@test "scan-staged-secrets: still scans later files when the first staged change is a deletion" {
  local repo payload
  repo="$(scan_repo)"
  payload="AKIA$(printf 'IOSFODNN7EXAMPLE')"
  mkdir -p "$repo/docs" "$repo/src"
  printf 'gone\n' > "$repo/docs/gone.txt"
  git -C "$repo" add docs/gone.txt
  git -C "$repo" commit -q -m "add docs/gone.txt"
  git -C "$repo" rm -q docs/gone.txt
  printf 'aws_access_key_id = %s\n' "$payload" > "$repo/src/leak.txt"
  git -C "$repo" add src/leak.txt

  run_scanner_in "$repo"

  assert_status 1
  assert_output_contains "SECRET"
  assert_output_contains "src/leak.txt"
  assert_output_not_contains "$payload"
}

# N1: per-file state must reset, otherwise every later file is reported under
# the FIRST file's path.
@test "scan-staged-secrets: names the second file when a multi-file diff carries the secret" {
  local repo payload
  repo="$(scan_repo)"
  payload="AKIA$(printf 'IOSFODNN7EXAMPLE')"
  mkdir -p "$repo/a" "$repo/b"
  printf 'one\n' > "$repo/a/notes.txt"
  git -C "$repo" add a/notes.txt
  git -C "$repo" commit -q -m "add a/notes.txt"
  printf 'one\ntwo\n' > "$repo/a/notes.txt"
  git -C "$repo" add a/notes.txt
  printf 'aws_access_key_id = %s\n' "$payload" > "$repo/b/secret.txt"
  git -C "$repo" add b/secret.txt

  run_scanner_in "$repo"

  assert_status 1
  assert_output_contains "b/secret.txt:1"
  # the first file must not be blamed
  assert_output_not_contains "a/notes.txt"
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

# F8: placeholder vocabulary is matched as whole words, so "your"/"here"/
# "replace" count while a real token that merely contains a vocabulary word
# still blocks.
@test "scan-staged-secrets: passes your-key-here and replace-me placeholders" {
  local repo
  repo="$(scan_repo)"

  stage_scan "$repo" "config/local.conf" <<'PLACEHOLDERS'
API_KEY=your-api-key-here
API_KEY=replace-me-in-local-env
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

# F5: the guard must not block its own fixtures. Every seeded provider shape in
# this file is assembled at runtime, so staging this file is a clean diff.
@test "scan-staged-secrets: does not block its own test file" {
  local repo
  repo="$(scan_repo)"
  mkdir -p "$repo/scripts/__tests__"
  cp "$SCRIPTS_DIR/__tests__/scan-staged-secrets.bats" \
    "$repo/scripts/__tests__/scan-staged-secrets.bats"
  git -C "$repo" add scripts/__tests__/scan-staged-secrets.bats

  run_scanner_in "$repo"

  assert_status 0
  assert_output_not_contains "SECRET"
}

# F2: a failed `git diff` used to disappear inside process substitution, so the
# scan came back empty and the commit passed. It must fail closed.
@test "scan-staged-secrets: fails closed when the staged diff cannot be read" {
  local repo bin
  repo="$(scan_repo)"
  bin="$BATS_TEST_TMPDIR/failbin"
  mkdir -p "$bin"
  cat > "$bin/git" <<'FAKEGIT'
#!/usr/bin/env bash
# Fault injection: repo resolution succeeds, every diff fails.
case "${1:-}" in
  rev-parse) printf '%s\n' "${FAKE_GIT_TOP:?}"; exit 0 ;;
  diff) exit 1 ;;
esac
exit 0
FAKEGIT
  chmod +x "$bin/git"
  printf 'more\n' >> "$repo/README.md"
  git -C "$repo" add README.md

  run env FAKE_GIT_TOP="$repo" PATH="$bin:$PATH" \
    bash -c "cd '$repo' && exec bash '$SCANNER'"

  assert_status 1
  assert_output_contains "refusing to pass"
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
