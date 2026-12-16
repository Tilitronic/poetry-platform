#!/usr/bin/env bash
# Staged-secret guard (DIA-261126-igip): refuses a commit that stages a dotenv
# file or an added line holding a live credential.
#
# Standalone on purpose: unlike the sourced /home/qualt guard under
# scripts/guards/, this one resolves the repository from the CALLER's CWD and
# runs as a subprocess (git runs the hook in the committing worktree, and the
# CWD is the only seam a fixture repo can replace), so it cannot be sourced.
#
# Two rules:
#   DOTENV - a staged ADD/COPY/MODIFY/RENAME/TYPE-file entry named .env, .env.*
#            or *.env blocks; the committed template family (.env.example,
#            *.env.example, .env.sample, .env.template) stays allowed and the
#            ignore rules and the guard agree. A rename or copy is checked on
#            BOTH sides, so a dotenv source cannot be laundered into an allowed
#            destination name. The single ALLOW_PATH pin file is exempt on
#            either side.
#   SECRET - an ADDED diff line blocks when either
#            a) it matches a high-confidence provider pattern: AWS AKIA/ASIA key
#               ids, GitHub tokens/PATs, Slack xox*, OpenAI/Anthropic sk- keys,
#               Google AIza keys, Stripe sk_live/sk_test keys, or a
#               "-----BEGIN ... PRIVATE KEY-----" header; or
#            b) a key named as its own segment - api_key/apikey, key, secret,
#               token, password, passwd, credential, client_secret (bounded by
#               start, "_" or end, case-insensitive) - is assigned a value that
#               is EXACTLY ONE literal token of 16+ chars from
#               [A-Za-z0-9_+/=.-] (base64, JWT, hex and AWS secret shapes),
#               optionally quoted, optionally followed by a # comment.
#            Placeholder vocabulary is matched as whole WORDS (your, here,
#            replace, insert, sample, fake, demo, todo, placeholder, example,
#            dummy, redacted, changeme, xxx), so a real token that merely
#            contains such a word still blocks.
#            Prose, paths, backticked names and table rows must never trip the
#            guard: a guard that blocks documentation gets bypassed with
#            --no-verify, which is worse than no guard.
#
# Never prints the matched value, the matched line or the hunk: a secret echoed
# into a terminal, a log or a CI transcript is still leaked. Diagnostics name
# only the rule id and the path (plus the line for SECRET).
#
# Dependency-free (git + bash builtins), no network, no temp file ever sees a
# staged value. Wired into scripts/verify-pre-commit.sh on the HOST path so a
# leak is refused even when the dev container is down.
set -euo pipefail

# Repo resolved from the CWD (see the header): failing closed is deliberate - an
# unresolved repo must never look clean.
if ! top="$(git rev-parse --show-toplevel 2>/dev/null)"; then
  echo "scan-staged-secrets: no git repository resolved from $PWD - refusing to pass." >&2
  exit 1
fi
cd "$top"

# Single tracked exception (see .gitignore): release version pins, not a secret.
# Only this exact path is exempt; a new *.env name is still blocked.
ALLOW_PATH="scripts/lsp-versions.env"

# High-confidence provider prefixes as one ERE. grep -P is unavailable on BSD
# and macOS, so bash's own =~ is used - no external tool, no PCRE.
PROVIDER_RE='AKIA[0-9A-Z]{16}|ASIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{35}|gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{22,}|xox[baprs]-[A-Za-z0-9-]{10,}|(^|[^[:alnum:]_-])sk-(ant-)?[A-Za-z0-9_-]{20,}|sk_(live|test)_[A-Za-z0-9]{16,}|-----BEGIN [A-Z ]*PRIVATE KEY-----'

# Key names matched as whole segments: start, "_" or end bound them, so
# SIGNING_KEY and aws_secret_access_key count while "monkey" does not.
KEY_NAME_RE='(^|_)(api_?key|key|secret|token|password|passwd|credential|client_secret)(_|$)'

blocked=0

# block <rule> <where> <why>: accumulates a block and reports it without content.
block() {
  printf 'scan-staged-secrets: BLOCKED [%s] %s - %s\n' "$1" "$2" "$3" >&2
  blocked=1
}

# trim <text>: strip leading and trailing whitespace ([[:space:]] includes CR,
# so CRLF checkouts are covered).
trim() {
  local v="$1"
  v="${v#"${v%%[![:space:]]*}"}"
  printf '%s' "${v%"${v##*[![:space:]]}"}"
}

# unwrap_quotes <text>: drop ONE pair of matching surrounding quotes; a lone
# quote or backtick is left in place and the token check rejects it.
unwrap_quotes() {
  local v="$1"
  case "$v" in
    \"*\") v="${v#\"}"
      v="${v%\"}" ;;
    \'*\') v="${v#\'}"
      v="${v%\'}" ;;
  esac
  printf '%s' "$v"
}

# literal_secret <value>: the remainder after the separator counts only when it
# is EXACTLY ONE literal token - 16+ chars of [A-Za-z0-9_+/=.-] after quote
# unwrapping, optionally followed by a # comment. The charset intentionally
# covers base64/JWT/AWS-secret shapes while excluding whitespace, backticks,
# quotes, $, < and > so prose, paths and table rows never match.
literal_secret() {
  local v words word
  v="$(trim "$1")"
  case "$v" in
    *'#'*)
      v="$(trim "${v%%#*}")"
      ;;
  esac
  v="$(unwrap_quotes "$v")"
  [ "${#v}" -ge 16 ] || return 1
  case "$v" in
    *[!A-Za-z0-9_+/=.-]*) return 1 ;;
  esac
  # Split on non-alphanumerics so vocabulary matches whole words only: AWS's own
  # ...CYEXAMPLEKEY must block, your-api-key-here must not.
  words="${v//[^A-Za-z0-9]/ }"
  # nocasematch keeps this a single case pattern instead of a case-mangled
  # alternation; -u restores the caller's matching behaviour.
  shopt -s nocasematch
  for word in $words; do
    case "$word" in
      your|here|replace|insert|sample|fake|demo|todo)
        shopt -u nocasematch
        return 1
        ;;
      placeholder|example|dummy|redacted|changeme|xxx)
        shopt -u nocasematch
        return 1
        ;;
    esac
  done
  shopt -u nocasematch
  return 0
}

# key_named <lhs>: does the text left of the separator name a secret-ish key?
key_named() {
  local lhs
  lhs="$(unwrap_quotes "$(trim "$1")")"
  shopt -s nocasematch
  if [[ "$lhs" =~ $KEY_NAME_RE ]]; then
    shopt -u nocasematch
    return 0
  fi
  shopt -u nocasematch
  return 1
}

# dotenv_name <path>: true when the basename is a dotenv name that blocks.
dotenv_name() {
  case "${1##*/}" in
    .env.example|*.env.example|.env.sample|.env.template) return 1 ;;
    .env|.env.*|*.env) return 0 ;;
  esac
  return 1
}

DOTENV_WHY="dotenv files carry live values; commit a template and keep the real file in .env or secrets/<name> (both gitignored)"

# Staged status list in NUL-delimited form so git never C-quotes paths (a
# quoted path ends in `"` and used to slip past dotenv_name). -M forces
# rename detection even when diff.renames=false; copy detection is left off
# (-C absent), so a copy is reported as A and its added lines are scanned by
# SECRET. A failed git call must still fail the commit: pipefail reports its
# status, and only rc 0 (or 42 = a DOTENV block was reported) passes this phase.
list_rc=0
git diff --cached --name-status -z -M --diff-filter=ACMRT | (
  while IFS= read -r -d '' st; do
    case "$st" in
      R*|C*)
        IFS= read -r -d '' src || exit 1
        IFS= read -r -d '' dst || exit 1
        if [ "$src" != "$ALLOW_PATH" ] && dotenv_name "$src"; then
          block DOTENV "$src" "$DOTENV_WHY"
        fi
        if [ "$dst" != "$ALLOW_PATH" ] && dotenv_name "$dst"; then
          block DOTENV "$dst" "$DOTENV_WHY"
        fi
        ;;
      *)
        IFS= read -r -d '' path || exit 1
        if [ "$path" != "$ALLOW_PATH" ] && dotenv_name "$path"; then
          block DOTENV "$path" "$DOTENV_WHY"
        fi
        ;;
    esac
  done
  if [ "$blocked" -eq 1 ]; then exit 42; fi
) || list_rc=$?
if [ "$list_rc" -eq 42 ]; then
  blocked=1
elif [ "$list_rc" -ne 0 ]; then
  echo "scan-staged-secrets: staging list failed (git diff --cached --name-status) - refusing to pass." >&2
  exit 1
fi

# --- DOTENV: staged dotenv file names -------------------------------------
# ACMRT keeps type changes (symlink -> file) in scope; a dotenv-named file that
# is already tracked and untouched stays history, not a new leak. A rename or
# copy is checked on BOTH sides: an allowed destination never launders a dotenv
# source, and ALLOW_PATH is exempt on either side.

# Staged content diff, same explicit status check as the name list.
if ! patch="$(git diff --cached -U0 --no-color --no-ext-diff)"; then
  echo "scan-staged-secrets: staged content diff failed (git diff --cached) - refusing to pass." >&2
  exit 1
fi

# --- SECRET: added lines only ---------------------------------------------
# Per-file state resets on EVERY "diff --git " line, outside any guard: leaking
# the first file's in_hunk/cur into files 2..N mis-names their findings and, when
# file 1 is a deletion ("+++ /dev/null" blanks the path), silently skips every
# later added line (N1). Inside a hunk a "+" line is content even when it reads
# "+++ ...".
cur=""
line_no=0
in_hunk=0
after_minus=0
while IFS= read -r line; do
  case "$line" in
    'diff --git '*)
      cur=""
      in_hunk=0
      after_minus=0
      continue
      ;;
    '@@ '*)
      in_hunk=1
      after_minus=0
      if [[ "$line" =~ \+([0-9]+) ]]; then
        line_no="${BASH_REMATCH[1]}"
      fi
      continue
      ;;
  esac

  if [ "$in_hunk" -eq 0 ]; then
    case "$line" in
      '--- '*)
        after_minus=1
        continue
        ;;
      '+++ '*)
        if [ "$after_minus" -eq 1 ]; then
          # Strip git's quotePath wrapper and the b/ prefix; /dev/null is the
          # deletion side and carries no added line.
          cur="$(unwrap_quotes "${line#+++ }")"
          cur="${cur#b/}"
          if [ "$cur" = "/dev/null" ]; then
            cur=""
          fi
          after_minus=0
          continue
        fi
        ;;
    esac
  fi

  case "$line" in
    '+'*) ;;
    *) continue ;;
  esac

  added="${line#+}"
  lineno="$line_no"
  line_no=$((line_no + 1))
  [ -n "$cur" ] || continue

  hit=0
  if [[ "$added" =~ $PROVIDER_RE ]]; then
    hit=1
  else
    lhs="${added%%[=:]*}"
    if [ "$lhs" != "$added" ] && key_named "$lhs"; then
      if literal_secret "${added#*[=:]}"; then
        hit=1
      fi
    fi
  fi
  if [ "$hit" -eq 1 ]; then
    block SECRET "$cur:$lineno" "looks like a live credential; keep it in .env or secrets/<name> (both gitignored) and rotate it if it was real"
  fi
done <<< "$patch"

if [ "$blocked" -eq 1 ]; then
  echo "scan-staged-secrets: unstage the entries above with: git restore --staged <path>" >&2
  echo "scan-staged-secrets: real values stay in .env or secrets/<name> (both gitignored); rotate the credential if it was real." >&2
  exit 1
fi
exit 0
