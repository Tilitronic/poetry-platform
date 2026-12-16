#!/usr/bin/env bats
# Unit tests for scripts/verify-pre-commit.sh (the husky pre-commit autofix
# gate). Mirrors the verify-pre-push.bats contexts, with one deliberate
# difference (D1): when the dev container is down the pre-commit hook FAILS —
# a commit-time autofix gate that silently passes would not be "maximum
# automatic linting" — so the developer must start the stack or use
# `git commit --no-verify` to bypass explicitly.
#
# Three execution contexts are exercised without ever touching a real
# container, a real npx, or a real commit:
#   1. host + container running -> delegates lint-staged via `docker compose exec`
#   2. host + container down    -> exit 1 with a clear "dev container not running"
#   3. inside the container     -> runs `npx lint-staged --allow-empty` directly
#
# DIA-261119-85dy adds a linked-worktree dimension on top of contexts 1 and 3
# (see the section comment below). The only real git commit any case performs
# is the throwaway `git commit -m init` inside that fixture repo.

load test-helper

setup() {
  mock_docker
  # Hermetic engine selection (DIA-260909-9api precedent): an inherited
  # COMPOSE_ENGINE would reroute the adapter past the docker fake these tests
  # assert on. Unset it; engine-specific coverage lives in container-engine.bats.
  unset COMPOSE_ENGINE
  # Hermetic host-context (DIA-071, 2026-08-12): fake hostname keeps every
  # non-direct test in the HOST + container-running delegation path even when
  # the suite runs inside poetry-dev; isolated POETRY_COMMANDS_DIR keeps the
  # /home/qualt guard hermetic. See setup_hermetic_host_context in
  # test-helper.bash. The dedicated "runs lint-staged directly" test shadows
  # the fake hostname with its own poetry-dev fake.
  setup_hermetic_host_context
}

# ---------------------------------------------------------------------------
# DIA-261119-85dy: lint-staged cwd must follow the COMMITTING worktree
# ---------------------------------------------------------------------------
# When git runs the hook for a commit made in a linked worktree it exports
# GIT_INDEX_FILE pointing at that worktree's index. lint-staged unsets
# GIT_DIR but not GIT_INDEX_FILE, so running it from the hardcoded /workspace
# (the MAIN worktree) evaluates that index against the wrong tree and dies
# with "Unstaged changes could not be restored due to a merge conflict!".
# Required behavior pinned by the cases at the bottom of this file:
#   - in-container: the lint-staged invocation's cwd (and therefore its file
#     view) is the committing worktree's top level; main-worktree behavior
#     stays /workspace.
#   - host: the delegated `cd` names the CONTAINER path of the committing
#     tree, never the host path (see container_path_for).

# make_main_repo: hermetic fixture MAIN checkout - a fresh git repo carrying
# scripts/guards/home-qualt.sh, which the hook sources from
# `git rev-parse --show-toplevel`. Uses the shared budget_git_init (hermetic
# repo init + test identity in test-helper.bash). Echoes its path.
make_main_repo() {
  local main="$BATS_TEST_TMPDIR/wt-main"
  mkdir -p "$main/scripts/guards"
  cp "$REPO_ROOT/scripts/guards/home-qualt.sh" "$main/scripts/guards/"
  budget_git_init "$main"
  git -C "$main" add scripts
  git -C "$main" commit -q -m init
  echo "$main"
}

# make_linked_worktree: hermetic fixture = make_main_repo + one linked
# worktree (the scripts/worktrees.sh layout, at a temp path). Echoes the
# linked worktree's git toplevel -- the anchor the in-container cases name.
make_linked_worktree() {
  local main linked
  main="$(make_main_repo)"
  linked="$BATS_TEST_TMPDIR/wt-linked"
  git -C "$main" worktree add -q -b bats-linked "$linked" main
  git -C "$linked" rev-parse --show-toplevel
}

# container_path_for <tree>: the path the HOST branch must `cd` to inside the
# dev container for a commit made in <tree> (campaign DIA-261119-vioa P1).
# Mapping rule: main_root is the dirname of `git rev-parse --git-common-dir`
# (resolved to an absolute path); a commit from main_root runs at /workspace,
# the container's main checkout, and a commit from any linked worktree runs at
# /workspace/.worktrees/<basename of the committing toplevel>. Derived from
# git on every call, never hardcoded, so the expectations hold from the main
# checkout and from any linked worktree.
container_path_for() {
  local tree="$1" top main_root
  top="$(cd "$tree" && git rev-parse --show-toplevel)"
  main_root="$(cd "$tree" && cd "$(dirname "$(git rev-parse --git-common-dir)")" && pwd)"
  [ -n "$top" ] && [ -n "$main_root" ] || {
    echo "container_path_for: cannot resolve git toplevel/common-dir under $tree" >&2
    return 1
  }
  if [ "$top" = "$main_root" ]; then
    printf '%s\n' "/workspace"
  else
    printf '%s\n' "/workspace/.worktrees/$(basename "$top")"
  fi
}

# install_container_fakes: the in-container execution context of the "runs
# lint-staged directly" test - a fake hostname answering poetry-dev
# (is_in_dev_container -> direct path) plus a recording `npx` that logs the
# cwd it was invoked from and the GIT_INDEX_FILE it inherited, instead of
# linting. Temp HOME + .bash_profile keep run_workspace's `bash -lc` login
# shell from re-prepending a host profile over the fake npx (DIA-071 /
# DIA-119 mirrors of that test). Deliberately does NOT set POETRY_WORKSPACE:
# these cases exercise the hook's own workspace resolution.
install_container_fakes() {
  local bindir="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$bindir"
  cat > "$bindir/hostname" <<'FAKEHOSTNAME'
#!/usr/bin/env bash
echo "poetry-dev"
FAKEHOSTNAME
  cat > "$bindir/npx" <<'FAKENPX'
#!/usr/bin/env bash
# DIA-261119-85dy seam: record where lint-staged would run (cwd = the file
# view the staged index is evaluated against) plus the inherited index path.
printf 'npx cwd=%s git_index=%s args=%s\n' "$PWD" "${GIT_INDEX_FILE:-}" "$*" >> "${NPX_LOG:?NPX_LOG not set}"
exit 0
FAKENPX
  chmod +x "$bindir/hostname" "$bindir/npx"
  export PATH="$bindir:$PATH"
  export NPX_LOG="$BATS_TEST_TMPDIR/npx.log"
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  printf 'export PATH="%s:$PATH"\n' "$bindir" > "$HOME/.bash_profile"
}

@test "verify-pre-commit: delegates lint-staged to the dev container when on the host" {
  export FAKE_DOCKER_SERVICES="dev"
  # HOST-branch contract (DIA-261119-vioa P1): the delegated cd names the
  # CONTAINER path of the committing tree (container_path_for), never the host
  # path. This fixture MAIN checkout has toplevel == main_root, so the rule
  # maps it to /workspace while the hook passes the HOST path
  # ($BATS_TEST_TMPDIR/wt-main). Deliberately not the suite's own tree: there
  # the worktree sits at /workspace/.worktrees/opencode-v2, so host path and
  # container path are the same string and no assertion could tell them apart
  # (vacuous for this defect). The linked-worktree case below pins the other
  # branch of the mapping rule.
  local main expected_ws
  main="$(make_main_repo)"
  expected_ws="$(container_path_for "$main")"

  run bash -c "cd '$main' && exec bash '$SCRIPTS_DIR/verify-pre-commit.sh'"

  assert_status 0
  assert_output_contains "delegating to dev container"
  assert_output_contains "autofix passed"
  # the full delegated command, including the --allow-empty flag; the inner cd
  # target is escaped-quoted so a space-containing WORKSPACE stays one argument
  assert_file_contains "$FAKE_DOCKER_LOG" "cd \"$expected_ws\" && npx lint-staged --allow-empty"
}

@test "verify-pre-commit: passes --allow-empty so empty commits are not blocked" {
  export FAKE_DOCKER_SERVICES="dev"

  run bash "$SCRIPTS_DIR/verify-pre-commit.sh"

  assert_status 0
  # --allow-empty is part of every lint-staged invocation (E1: a commit with
  # no staged files must not fail the hook)
  assert_file_contains "$FAKE_DOCKER_LOG" "lint-staged --allow-empty"
}

@test "verify-pre-commit: blocks the commit when the dev container is down" {
  export FAKE_DOCKER_SERVICES="postgres"

  run bash "$SCRIPTS_DIR/verify-pre-commit.sh"

  assert_status 1
  assert_output_contains "dev container not running"
  # fail-by-default: lint-staged must never be delegated when the stack is down
  run grep -c "compose exec" "$FAKE_DOCKER_LOG"
  [ "$output" = "0" ]
}

@test "verify-pre-commit: runs lint-staged directly when already inside the dev container" {
  local bindir="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$bindir"
  cat > "$bindir/hostname" <<'FAKEHOSTNAME'
#!/usr/bin/env bash
echo "poetry-dev"
FAKEHOSTNAME
  cat > "$bindir/npx" <<'FAKENPX'
#!/usr/bin/env bash
printf 'npx %s\n' "$*" >> "${NPX_LOG:?NPX_LOG not set}"
exit 0
FAKENPX
  chmod +x "$bindir/hostname" "$bindir/npx"
  export PATH="$bindir:$PATH"
  export NPX_LOG="$BATS_TEST_TMPDIR/npx.log"
  export POETRY_WORKSPACE="$BATS_TEST_TMPDIR/ws"
  # run_workspace uses `bash -lc`, a login shell that sources ~/.profile, which
  # prepends $VOLTA_HOME/bin and would shadow our fake npx with the real one.
  # A temp HOME keeps the login shell clean so the fake npx is exercised.
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$POETRY_WORKSPACE" "$HOME"
  # DIA-119 (symmetric fix): the temp-HOME guard is the single defense against
  # a host login profile (~/.profile prepends $VOLTA_HOME/bin) shadowing the
  # fake npx with the real one, which then runs real lint-staged and errors in
  # this empty sandbox (npx ENOENT / lint-staged fetch, or "not a git
  # directory"). Seed an importer manifest + a local lint-staged stub (logging
  # to NPX_LOG exactly like the fake) so real npx resolves the stub from
  # node_modules/.bin and the outcome no longer depends on which npx resolves.
  cat > "$POETRY_WORKSPACE/package.json" <<EOF
{"name":"verify-pre-commit-sandbox","private":true}
EOF
  mkdir -p "$POETRY_WORKSPACE/node_modules/.bin"
  cat > "$POETRY_WORKSPACE/node_modules/.bin/lint-staged" <<'FAKELS'
#!/usr/bin/env bash
# F2: adaptive stub - log via "$*" (real npx invokes us with only the args
# after the binary name, so rebuild the full command from $0; the fake npx
# receives the whole command and logs the same line). Arg drift is detected.
printf 'npx %s\n' "$(basename "$0") $*" >> "${NPX_LOG:?NPX_LOG not set}"
exit 0
FAKELS
  chmod +x "$POETRY_WORKSPACE/node_modules/.bin/lint-staged"
  # DIA-071: Debian-style hosts reset PATH unconditionally in /etc/profile for
  # login shells, which would drop the fake bindir above; a temp ~/.bash_profile
  # that re-prepends it keeps the fake npx hermetic (mirror of the
  # verify-pre-push "runs steps directly" test).
  printf 'export PATH="%s:$PATH"\n' "$bindir" > "$HOME/.bash_profile"

  run bash "$SCRIPTS_DIR/verify-pre-commit.sh"

  assert_status 0
  assert_output_contains "running inside dev container"
  assert_output_contains "autofix passed"
  assert_file_contains "$NPX_LOG" "lint-staged --allow-empty"
  # docker must never be invoked from inside the container
  [ ! -s "$FAKE_DOCKER_LOG" ]
}

@test "verify-pre-commit: delegates a workspace path with spaces as one cd argument" {
  export FAKE_DOCKER_SERVICES="dev"
  export POETRY_WORKSPACE="$BATS_TEST_TMPDIR/ws with spaces"
  mkdir -p "$POETRY_WORKSPACE"

  run bash "$SCRIPTS_DIR/verify-pre-commit.sh"

  assert_status 0
  # the delegated log must preserve the space-containing path as ONE quoted cd
  # argument — an unquoted $WORKSPACE would split it at the first space (D2)
  assert_file_contains "$FAKE_DOCKER_LOG" "cd \"$POETRY_WORKSPACE\" &&"
}

@test "verify-pre-commit: sources the shared home-qualt guard and calls it, with no inline definition" {
  # F-6 (DIA-139): the /home/qualt grep behavior is canonical in
  # guards-home-qualt.bats; the hook only needs to source the helper and
  # call the function. Assert the wiring statically (batch-D grep pattern).
  # The source line must exist, the call site must remain, and the inline
  # function definition must be gone.
  run grep -F 'scripts/guards/home-qualt.sh' "$SCRIPTS_DIR/verify-pre-commit.sh"
  assert_status 0
  run grep -xF 'guard_no_home_qualt' "$SCRIPTS_DIR/verify-pre-commit.sh"
  assert_status 0
  run grep -F 'guard_no_home_qualt()' "$SCRIPTS_DIR/verify-pre-commit.sh"
  assert_status 1
}

@test "verify-pre-commit: runs lint-staged from the committing linked-worktree top level" {
  local linked wt_index
  linked="$(make_linked_worktree)"
  # the index git exports for a commit made in the linked worktree
  wt_index="$(git -C "$linked" rev-parse --absolute-git-dir)/index"
  install_container_fakes

  # same cwd + env git gives the hook for a linked-worktree commit
  run env GIT_INDEX_FILE="$wt_index" bash -c "cd '$linked' && exec bash '$SCRIPTS_DIR/verify-pre-commit.sh'"

  assert_status 0
  assert_output_contains "running inside dev container"
  assert_output_contains "autofix passed"
  # required: lint-staged's cwd (its file view) is the COMMITTING worktree's
  # top level, so cwd and GIT_INDEX_FILE describe the same tree
  assert_file_contains "$NPX_LOG" "npx cwd=$linked"
  # ... and never the hardcoded /workspace main worktree (the defect)
  run grep -cF "npx cwd=/workspace" "$NPX_LOG"
  [ "$output" = "0" ]
}

@test "verify-pre-commit: keeps lint-staged at the repo root when committing from the main worktree" {
  install_container_fakes

  # main-worktree context: hook cwd is the repo root (what git hands it)
  run bash -c "cd '$REPO_ROOT' && exec bash '$SCRIPTS_DIR/verify-pre-commit.sh'"

  assert_status 0
  assert_output_contains "running inside dev container"
  assert_output_contains "autofix passed"
  # unchanged behavior: the main worktree still runs lint-staged at the repo
  # root (the hook resolves it, so the assertion holds on a host checkout too,
  # not only where the repo happens to be mounted at /workspace)
  assert_file_contains "$NPX_LOG" "npx cwd=$REPO_ROOT"
}

@test "verify-pre-commit: host dispatch still runs exactly one lint-staged invocation for a linked-worktree commit" {
  local linked
  linked="$(make_linked_worktree)"
  export FAKE_DOCKER_SERVICES="dev"

  run bash -c "cd '$linked' && exec bash '$SCRIPTS_DIR/verify-pre-commit.sh'"

  assert_status 0
  assert_output_contains "delegating to dev container"
  # one delegated lint-staged only: worktree-aware resolution must not add a
  # second invocation on top of the delegation
  run grep -c "lint-staged" "$FAKE_DOCKER_LOG"
  [ "$output" = "1" ]
}

# ---------------------------------------------------------------------------
# Staged-secret / staged-dotenv guard wiring (campaign DIA-261126-igip)
# ---------------------------------------------------------------------------
# scripts/scan-staged-secrets.sh must fire on the HOST right after the
# home-qualt guard and BEFORE container detection, so a staged .env or key is
# rejected even when the dev container is down. The static case pins the
# ordering against the lint-staged invocation; the fixture case proves it
# behaviourally (the DIA-094 gate's message must never be the reason a commit
# carrying a staged .env is refused).

@test "verify-pre-commit: wires the staged-secret scanner before the lint-staged invocation" {
  run grep -nF 'scripts/scan-staged-secrets.sh' "$SCRIPTS_DIR/verify-pre-commit.sh"
  assert_status 0
  local scan_line="${output%%:*}"

  run grep -nF 'npx lint-staged --allow-empty' "$SCRIPTS_DIR/verify-pre-commit.sh"
  assert_status 0
  local lint_line="${output%%:*}"

  if [ "$scan_line" -ge "$lint_line" ]; then
    echo "scanner wiring (line $scan_line) must precede lint-staged (line $lint_line)" >&2
    return 1
  fi
}

@test "verify-pre-commit: blocks a staged .env before the dev-container gate runs" {
  export FAKE_DOCKER_SERVICES="postgres"
  local main
  main="$(make_main_repo)"
  # The hook resolves the scanner from its own ROOT (the real checkout); the
  # fixture copy also covers a hook that resolves it from the committing
  # toplevel, so this case pins behaviour, not the resolution seam.
  if [ -f "$SCRIPTS_DIR/scan-staged-secrets.sh" ]; then
    cp "$SCRIPTS_DIR/scan-staged-secrets.sh" "$main/scripts/"
  fi
  printf 'APP_PORT=9000\n' > "$main/.env"
  git -C "$main" add .env

  run bash -c "cd '$main' && exec bash '$SCRIPTS_DIR/verify-pre-commit.sh'"

  assert_status 1
  # the scanner's remediation hint, i.e. the secret guard refused the commit
  assert_output_contains "git restore --staged"
  # ordering proof: with the container down, the DIA-094 gate is never the
  # refusing stage for a staged .env
  assert_output_not_contains "dev container not running"
}

@test "verify-pre-commit: host dispatch delegates lint-staged to the linked worktree's container path" {
  local linked expected_ws
  linked="$(make_linked_worktree)"
  # Mapping rule for this fixture: its toplevel ($linked, under /tmp) is not
  # the fixture main_root, so the container path is
  # /workspace/.worktrees/<basename of the committing toplevel> -
  # /workspace/.worktrees/wt-linked - while the hook passes the HOST toplevel,
  # a path the container cannot see at all.
  expected_ws="$(container_path_for "$linked")"
  export FAKE_DOCKER_SERVICES="dev"

  run bash -c "cd '$linked' && exec bash '$SCRIPTS_DIR/verify-pre-commit.sh'"

  assert_status 0
  assert_output_contains "delegating to dev container"
  # the delegated `cd` must name the container path, never the host path
  assert_file_contains "$FAKE_DOCKER_LOG" "cd \"$expected_ws\" && npx lint-staged --allow-empty"
}
