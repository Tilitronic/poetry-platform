#!/usr/bin/env bats
# DIA-261204-l2kw: durability of the .opencode dependency tree.
#
# .opencode is its OWN dependency tree (npm, not the root pnpm workspace) and
# the 2.3.2 plugin loader resolves @opencode/plugin from it. Before this ticket
# its manifest was git-ignored, so a fresh clone or linked worktree had no
# manifest and no install step: plugins failed to resolve their authoring SDK
# (lesson L20260825-007 - the untracked .opencode/.gitignore was the root
# cause, which is why the ignore file is asserted as TRACKED here).
#
# Each test pins one half of the fix - the manifest and its ignore file are
# tracked, the lockfile and node_modules stay ignored, and BOTH bootstrap
# surfaces (make install, devcontainer postCreateCommand) run the install AFTER
# the root install - so a future .gitignore edit or a dropped recipe line
# reddens here instead of failing silently on someone else's machine.

load test-helper

PKG="$REPO_ROOT/.opencode/package.json"
IGNORE="$REPO_ROOT/.opencode/.gitignore"

@test "opencode deps: the manifest and its ignore file are tracked (DIA-261204-l2kw)" {
  # git ls-files reads the index, so staging is enough - the test does not
  # require the commit to exist yet.
  run git -C "$REPO_ROOT" ls-files --error-unmatch .opencode/package.json .opencode/.gitignore
  assert_status 0
  assert_output_contains ".opencode/package.json"
  assert_output_contains ".opencode/.gitignore"
}

@test "opencode deps: node_modules and the npm lockfile stay ignored (DIA-261204-l2kw)" {
  # --no-index keeps this a test of the RULE, not of tracking state: a path that
  # happens to be tracked is never reported as ignored, which would mask a
  # re-added rule.
  run git -C "$REPO_ROOT" check-ignore -q --no-index .opencode/node_modules
  assert_status 0
  run git -C "$REPO_ROOT" check-ignore -q --no-index .opencode/package-lock.json
  assert_status 0
  # The manifest must NOT be ignored any more. Asserted against the rule file
  # itself so the invariant survives the file becoming tracked.
  run git -C "$REPO_ROOT" check-ignore -q --no-index .opencode/package.json
  assert_status 1
  ! grep -qxF 'package.json' "$IGNORE"
}

@test "opencode deps: the manifest pins the V2 SDK and drops the V1 one (DIA-261204-l2kw)" {
  # PARSED, not text-matched: the invariant is "the 2.3.2 authoring SDK is
  # pinned and the V1 compat bridge is gone", so a reformat or an added
  # dependency does not break it.
  run python3 -c '
import json, sys
deps = json.load(open(sys.argv[1])).get("dependencies", {})
assert deps.get("@opencode/plugin") == "2.3.2", "missing @opencode/plugin 2.3.2: %r" % deps
assert "@opencode-ai/plugin" not in deps, "V1 SDK still declared: %r" % deps
print("ok: dependency manifest is V2-clean")
' "$PKG"
  assert_status 0
  assert_output_contains "ok: dependency manifest is V2-clean"
}

@test "opencode deps: make install installs the .opencode tree after the root install (DIA-261204-l2kw)" {
  local dry_run pnpm_line npm_line
  dry_run="$(make -C "$REPO_ROOT" -n install 2>/dev/null)"
  # ORDER is the assertion, not mere presence: the root pnpm install does not
  # touch .opencode, so running the npm install first would leave the tree
  # stale whenever the root install rewrites anything.
  pnpm_line="$(printf '%s\n' "$dry_run" | grep -nF 'pnpm install' | head -1 | cut -d: -f1)"
  npm_line="$(printf '%s\n' "$dry_run" | grep -nF 'npm --prefix .opencode install' | head -1 | cut -d: -f1)"
  [ -n "$pnpm_line" ] || { echo "make -n install no longer runs the root pnpm install" >&2; return 1; }
  [ -n "$npm_line" ] || { echo "make -n install does not install the .opencode tree" >&2; return 1; }
  [ "$npm_line" -gt "$pnpm_line" ]
}

@test "opencode deps: devcontainer postCreateCommand installs .opencode after pnpm install (DIA-261204-l2kw)" {
  run python3 -c '
import json, sys
cmd = json.load(open(sys.argv[1]))["postCreateCommand"]
script = " ".join(cmd) if isinstance(cmd, list) else cmd
npm = "npm --prefix .opencode install"
if npm not in script:
    sys.exit("postCreateCommand does not install the .opencode tree: " + script)
if script.index("pnpm install") > script.index(npm):
    sys.exit("postCreateCommand runs the .opencode install before the root install: " + script)
print("ok: postCreateCommand installs the .opencode tree after the root install")
' "$REPO_ROOT/.devcontainer/devcontainer.json"
  assert_status 0
  assert_output_contains "ok: postCreateCommand installs the .opencode tree after the root install"
}
