# Ponytail debt ledger

Harvested 2026-08-16 (DIA-183 ponytail-half closure, Variant B); refreshed
2026-12-16 (DIA-261203-qw3j) via the ponytail-debt skill workflow: one row per
`ponytail:` comment marker found in the repo, grouped by file. Rows are
read-only records of deliberate shortcuts; the `/ponytail-debt` command
reproduces this scan on demand. Docs and tickets that merely MENTION the
convention (e.g. AGENTS.md section 5.1, lessons.md L931) are excluded per the
skill's comment-prefix rule. Sections marked CLOSED-BY-DELETION are historical
rows whose files have been deleted and are not part of the live harvest.

Row schema: location - what was deferred. ceiling: the limit named. upgrade:
the trigger to revisit. status: disposition.

## tools/opencode-docker/bin/opencode-docker (CLOSED-BY-DELETION, DIA-260824-8k62)

All four rows below are closed: the file was deleted in PHASE 3 retirement.

- :59 - block workspace=$HOME because a :Z relabel of the home dir fails on
  SELinux. ceiling: $HOME cannot be the docker workspace. upgrade: none named
  (implicit: revisit when SELinux relabel of $HOME works) -> no-trigger.
  status: closed-by-deletion.
- :114 - copy gitconfig into .opencode-docker so :Z works (home dir blocks
  relabel). ceiling: gitconfig must be staged into the container dir.
  upgrade: none named (same SELinux ceiling as :59) -> no-trigger.
  status: closed-by-deletion.
- :120 - mount ponytail plugin from host if present. ceiling: legacy fallback
  path only; canonical install is the project plugin array
  (@dietrichgebert/ponytail, DIA-183). upgrade: drop the host mount when the
  host-side checkout-copy use case is obsolete.
  status: closed-by-deletion.
- :131 - mount host container socket read-only so docker compose works inside
  the container. ceiling: rootless podman socket exposes only the host user's
  own containers; missing socket -> warn but still launch. upgrade: none
  named -> no-trigger (accepted warn-but-launch behavior). status: closed-by-deletion.

## tools/opencode-docker/Dockerfile (CLOSED-BY-DELETION, DIA-260824-8k62)

- :199 - touch pre-creates the bind target because podman cannot create a
  mountpoint on a --read-only rootfs at start. ceiling: placeholder file is
  replaced by the socket bind mount at run time. upgrade: none named ->
  no-trigger (implicit: revisit when podman supports creating mountpoints on
  read-only rootfs). status: closed-by-deletion.

## tools/opencode-docker/scripts/collect-runtime-deps.sh (CLOSED-BY-DELETION, DIA-260824-8k62)

- :87 - keep dash in the image for Node.js child_process.spawn. ceiling: dash
  is extra size on top of the base. upgrade: none named -> no-trigger
  (implicit: revisit if the image size budget tightens). status: closed-by-deletion.

## .opencode/oh-my-opencode-slim/src/ (CLOSED-BY-DELETION, DIA-261022-5n2v)

The vendored OMO source checkout was removed on 2026-10-22
(DIA-261022-5n2v) -- it was 8 releases behind the runtime, so no row here
could be actioned without diverging from the npm package that actually runs
(see .opencode/oh-my-opencode-slim/REFERENCE-ONLY.md). Rows kept for
history; the referenced files no longer exist in this tree.

- src/hooks/foreground-fallback/index.ts:46 - transient server errors are
  mixed into the retry regex list. ceiling: list grows unboundedly. upgrade:
  rename to isRetryableError and split from rate-limit detection when the
  list grows further (named in the comment). status: closed-by-deletion (DIA-261022-5n2v).
- src/tools/preset-manager.ts:220 - clarify that orchestratorPrompt is the
  config key name, not the agent name, in the excluded-fields doc. ceiling:
  field-mapping doc could mislead. upgrade: none named -> no-trigger
  (implicit: revisit on prompt/orchestratorPrompt field mapping change).
  status: closed-by-deletion (DIA-261022-5n2v).
- src/multiplexer/session-manager.ts:620 - intent-revealing query wrapper
  around backgroundJobBoard.isRunning. ceiling: thin wrapper, negligible.
  upgrade: none named -> no-trigger (rot risk). status: closed-by-deletion (DIA-261022-5n2v).

## scripts/**tests**/check-compose-config.bats

- :195 - duplicate docker fake retained for a targeted compose-config-failure
  path instead of extending mock_docker. ceiling: a second docker fake to
  maintain. upgrade: extend mock_docker with
  FAKE_DOCKER_COMPOSE_CONFIG_FAIL if a third consumer appears.
  status: open.

## scripts/check-budget-gate.sh

- :19 - duplication detector canonicalize strips whitespace and folds quote
  bytes, but matches literal fixed strings only. ceiling: string-concat
  splitting and identifier renaming evade the match. upgrade: AST call-shape
  match. Trigger: an observed real bypass, not a hypothetical one.
  status: open.

## scripts/check-omo-version-sync.sh

- :210 - one cache root, one declared pin. ceiling: only the cache root this
  run can see is probed. upgrade: add a second probe only if a cache must be
  checked outside the one this run can see. status: open.

## scripts/opencode-dev

- :38 - launcher exports the engine/OS override instead of wrapping the shared
  helper. ceiling: launcher bypasses the helper's docker-free probe.
  upgrade: none named -> no-trigger (implicit: revisit if helper probe contract
  changes). status: open.
- :74 - derive the -f flags from COMPOSE_FILE instead of re-declaring the
  helper's merge. ceiling: assumes the helper's merged-set layout.
  upgrade: none named -> no-trigger (implicit: revisit if compose-env merge
  layout changes). status: open.

## scripts/validate-memory-shelf.sh

- :211 - substring match of a knowledge dir name against registered path
  strings. ceiling: substring matching can misclassify similarly named dirs.
  upgrade: normalized exact-prefix matching if false negatives appear.
  status: open.

## .opencode/plugins/**tests**/formatter.test.mjs

- :50 - per-test afterEach is node:test native; suite after() would batch
  cleanups to end-of-file and leave workspaces alive across tests (the exit
  handler becomes primary if it() throws before push). ceiling: cleanup relies
  on per-test afterEach plus fail-safe after(). upgrade: none named ->
  no-trigger (implicit: revisit if node:test cleanup semantics change).
  status: open.

## .opencode/plugins/fetch-source-tool.ts

- :69 - single-process 60s cap per tier; killing crwl on timeout can orphan a
  Chromium child. ceiling: single-process timeout, no process-group kill.
  upgrade: process-group kill if orphans bite. status: open.

## .opencode/plugins/lib/bash-write-gate.ts

- :153 - value-taking uniq flags (`-f N`) shift the positional index.
  ceiling: positional index heuristic for uniq output detection. upgrade:
  revisit if a miss is ever observed in a denial registry row. status: open.

## .opencode/plugins/lib/routing-gate.ts

- :53 - the verification-only marker is self-declared, so a brief could stamp
  it on a real config edit; the resulting diff still passes reviewer
  (ROLE: review + ROLE: audit). ceiling: self-declared marker exemption. upgrade: drop the
  exemption if a stamped marker is ever observed on an actual config edit.
  status: open.

## dev-entrypoint.sh

- :98 - su fallback re-parses "$\*" which breaks quoted args; only reached if
  gosu+runuser are both missing. ceiling: su fallback breaks quoted args.
  upgrade: none named -> no-trigger (implicit: revisit if su-only environments
  must support quoted args). status: open.

## apps/author-studio/src/stores/example-store.test.ts

- :1 - TODO(ponytail) variant (not a `ponytail:` marker): template-store
  boilerplate coverage only. ceiling: scaffold test, not real business
  coverage. upgrade: replace once real stores (Orchestrator-backed state)
  exist (named in the comment). status: kept-as-is (genuine test-coverage
  deferral, serviced by /ponytail-debt).

---

Summary (live harvest 2026-12-16): 11 `ponytail:` markers across 10 source
files + 1 TODO(ponytail) variant = 12 live ledger rows; live `shortcut:`
markers = 0. Of the live rows, 8 name an explicit upgrade trigger and 4 carry
no named trigger (opencode-dev :38, opencode-dev :74, formatter.test.mjs :50,
dev-entrypoint.sh :98). Retained closed-by-deletion history: 9 rows (6
tools/opencode-docker, 3 .opencode/oh-my-opencode-slim/src), all files no
longer present in the tree; not counted in the live summary.
