#!/usr/bin/env bash
# Staged-secret guard (DIA-261126-igip): refuses a commit that stages a dotenv
# file or an added line holding a live credential.
#
# Two rules:
#   DOTENV - a staged file named .env, .env.* or *.env blocks; the template
#            family (.env.example / *.env.example / .env.sample / .env.template)
#            is the committed form and stays allowed.
#   SECRET - an ADDED diff line matching a high-confidence provider pattern or a
#            generic *_KEY / secret / token / password assignment to a 16+ char
#            literal token blocks. The value must be EXACTLY ONE token of
#            [A-Za-z0-9_-] (quotes and a trailing # comment allowed): prose,
#            paths, backticked names and table rows must never trip the guard,
#            because a guard that blocks documentation gets bypassed with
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

# Repo resolved from the CWD: git runs the hook in the committing worktree, and
# a fixture repo replaces the real one in tests, so the CWD is the only seam.
# Failing closed is deliberate - an unresolved repo must never look clean.
if ! top="$(git rev-parse --show-toplevel 2>/dev/null)"; then
  echo "scan-staged-secrets: no git repository resolved from $PWD - refusing to pass." >&2
  exit 1
fi
cd "$top"

# Tracked non-secret exception: this file's name matches *.env but its content
# is release version pins. Only this exact path is exempt; a new *.env name is
# still blocked by the DOTENV rule.
ALLOW_PATHS="scripts/lsp-versions.env"

# High-confidence provider prefixes as one ERE. grep -P is unavailable on BSD
# and macOS, so bash's own =~ is used - no external tool, no PCRE.
PROVIDER_RE='AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{22,}|xox[baprs]-[A-Za-z0-9-]{10,}|sk-(ant-)?[A-Za-z0-9_-]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY-----'

# Key names that make a literal value suspicious even without a provider prefix.
KEYWORDS="api_key apikey secret token password client_secret"

blocked=0

# block <rule> <where> <why>: accumulates a block and reports it without content.
block() {
  printf 'scan-staged-secrets: BLOCKED [%s] %s - %s\n' "$1" "$2" "$3" >&2
  blocked=1
}

# literal_secret <value>: the remainder after the separator counts only when it
# is EXACTLY ONE literal token - 16+ chars of [A-Za-z0-9_-], optionally wrapped
# in matching quotes, optionally followed by a # comment. Prose, paths,
# backticked names, table-row pipes and $REF / <marker> placeholders are
# documentation, so a space, a backtick, /, \, ., <, > or $ rejects the value
# (the class check below covers all of them).
literal_secret() {
  local v="$1"
  # trim both ends before and after dropping a trailing comment, so
  # "KEY = token   # note" and CRLF endings normalise to the bare token
  v="${v#"${v%%[![:space:]]*}"}"
  v="${v%"${v##*[![:space:]]}"}"
  case "$v" in
    *'#'*)
      v="${v%%#*}"
      v="${v%"${v##*[![:space:]]}"}"
      ;;
  esac
  # unwrap a PAIR of matching quotes; a lone quote or backtick falls through to
  # the class check and is rejected
  case "$v" in
    \"*\") v="${v#\"}"; v="${v%\"}" ;;
    \'*\') v="${v#\'}"; v="${v%\'}" ;;
  esac
  [ "${#v}" -ge 16 ] || return 1
  case "$v" in
    *[!A-Za-z0-9_-]*) return 1 ;;
  esac
  # nocasematch keeps this a single case pattern instead of a case-mangled
  # alternation; -u restores the caller's matching behaviour.
  shopt -s nocasematch
  case "$v" in
    *placeholder*|*redacted*|*dummy*|*example*|*changeme*|*xxx*)
      shopt -u nocasematch
      return 1
      ;;
  esac
  shopt -u nocasematch
  return 0
}

# key_named <lhs>: does the text left of the separator name a secret-ish key?
key_named() {
  local word
  shopt -s nocasematch
  for word in $KEYWORDS; do
    case "$1" in
      *"$word"*)
        shopt -u nocasematch
        return 0
        ;;
    esac
  done
  shopt -u nocasematch
  return 1
}

# --- DOTENV: staged dotenv file names -------------------------------------
# Only staged ADD/COPY/MODIFY/RENAME entries count, so a dotenv-named file that
# is already tracked and untouched is history, not a new leak.
while IFS= read -r path; do
  [ -n "$path" ] || continue
  case " $ALLOW_PATHS " in
    *" $path "*) continue ;;
  esac
  base="${path##*/}"
  case "$base" in
    .env.example|*.env.example|.env.sample|.env.template) continue ;;
    .env|.env.*|*.env) ;;
    *) continue ;;
  esac
  block DOTENV "$path" "dotenv files carry live values; commit a template and keep the real file in .env or secrets/<name> (both gitignored)"
done < <(git diff --cached --name-only --diff-filter=ACMR)

# --- SECRET: added lines only ---------------------------------------------
# -U0 keeps the parse to one hunk header per change; the header's +start is the
# line number of the first added line, which is all the diagnostic needs.
cur=""
line_no=0
while IFS= read -r line; do
  case "$line" in
    '+++ '*)
      # Strip git's quotePath wrapper and the a//b/ prefix; /dev/null means a
      # deletion side, which carries no added line.
      cur="${line#+++ }"
      cur="${cur#\"}"
      cur="${cur%\"}"
      cur="${cur#b/}"
      if [ "$cur" = "/dev/null" ]; then
        cur=""
      fi
      continue
      ;;
    '@@ '*)
      if [[ "$line" =~ \+([0-9]+) ]]; then
        line_no="${BASH_REMATCH[1]}"
      fi
      continue
      ;;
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
done < <(git diff --cached -U0 --no-color --no-ext-diff)

if [ "$blocked" -eq 1 ]; then
  echo "scan-staged-secrets: unstage the entries above with: git restore --staged <path>" >&2
  echo "scan-staged-secrets: real values stay in .env or secrets/<name> (both gitignored); rotate the credential if it was real." >&2
  exit 1
fi
exit 0
