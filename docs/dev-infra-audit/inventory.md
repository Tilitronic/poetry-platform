# Dev-Infrastructure Inventory — poetry-platform

Measured inside the dev container at HEAD `4c6b3b65` with the W1-C working tree applied; that container was the pre-cutover `poetry-dev-v2` service (`hostname` -> `poetry-dev-v2`, `bash scripts/in-container.sh` exit 0). The rows refreshed by W4-A (DIA-261119-cbjr) describe the post-cutover tree: one canonical `dev` service with `container_name`/`hostname` `poetry-dev`. Each statement below carries one of three provenance kinds: MEASURED from the live tree by a command named or implied in the entry; ATTRIBUTED from git history (`git log` / `git show`, e.g. "deleted in <sha>"); DEVELOPER-ATTESTED host or global-config notes that cannot be measured from inside this tree (e.g. the `~/.config/opencode/` contents). Where nothing was measured the entry says so instead of repeating an older claim.

## 1. Root Toolchain

- Repo root inside the container is `/workspace`; the host path is not measured.
- Workspace packages on disk: `apps/{api-server,author-studio}` and `packages/{analytics-pipeline,data-contracts,editor-engine,phonetics-core,visualizer-2d,visualizer-3d}` (`publishing-platform` and `stress-lang-core` were deleted 2026-08-25; `architecture.md` retains their future seams).
- package.json scripts: dev/build/lint/typecheck/clean = `turbo run <task>`; test = `turbo test`; stack = `bash scripts/dev-stack.sh`; format/format:check = prettier; verify:format → format:check; verify:js → lint+typecheck; verify:js-tests → test; verify:python → scripts/verify-python.sh; verify = all four; prepare = husky.
- pnpm-workspace.yaml: globs `apps/*` + `packages/*`; onlyBuiltDependencies `@parcel/watcher`, `esbuild`.
- turbo.json declares 8 tasks: generate:phonetic-atlas, codegen, build, test, dev, lint, typecheck, format.
- .npmrc: `shamefully-hoist` is NOT set (the file records its removal under DIA-002).
- .gitattributes: `* text=auto eol=lf`, binary markers for image/archive types, `*.lock text eol=lf`.
- .gitignore covers node_modules, build outputs, .turbo, Python artifacts, the `.env` family, logs, IDE dirs, generated `jsconfig.json`, `knowledge/*/sources/`, `knowledge/context7-docs/`, coverage, `.worktrees/`, `scripts/__tests__/vendor/`, `secrets/*` (README.md excepted), `.opencode/session/`, `.opencode/images/`, `.scratch/`, `.slim/worktrees*`.
- .prettierignore: deps/build outputs, Python artifacts, `**/generated/`, `.opencode/`, `tools/`, `secrets/`, `knowledge/`, `scripts/__tests__/vendor/`, `docs/dev-infra/eval-lite-tasks.md`, `openspec/changes/*/baseline-traces/**`, `jsconfig.json`.
- `tools/` exists but contains no entries.

## 2. Linters / Formatters / Static Analysis

- eslint flat configs: `eslint.config.js` (root), `eslint.base.config.js`, `apps/author-studio/eslint.config.js`.
- .prettierrc.json: singleQuote true, printWidth 100.
- lint-staged (package.json): js/ts/mjs/cjs/tsx/vue → eslint --fix + prettier --write; css/scss/html/md/json/yaml/yml → prettier --write; `apps/api-server`, `packages/analytics-pipeline` and `packages/phonetics-core` `**/*.py` → scripts/lint-python-files.sh; `*.sh` → `scripts/__tests__/bats-wrapper.sh --quick`.
- pyrightconfig.json: include apps/api-server + packages/analytics-pipeline + packages/phonetics-core, python 3.13, basic mode.
- `[tool.ruff]` is declared in three pyproject.toml files: apps/api-server, packages/analytics-pipeline, packages/phonetics-core.
- mypy: not measured.

## 3. Git Hooks (husky v9)

- `core.hooksPath` = `.husky/_`.
- Four tracked hooks (`git ls-files .husky`): pre-commit → `bash scripts/verify-pre-commit.sh`; pre-push → `bash scripts/verify-pre-push.sh`; commit-msg → `bash scripts/check-budget-gate.sh "$1"`; post-push → advisory `scripts/worktrees.sh cleanup --dry-run`.

## 4. Gates

### 4.1 `make test-shell` — exit 0

Legs, in log order:

1. `scripts/check-pin-sync.sh` — 4 ok / 0 fail / 0 skip (node 24.18.0, pnpm 10.33.0, opencode V2 2.3.2, bun 1.4.2, all parity with Dockerfile.dev).
2. `scripts/check-host-jq.sh` — 1 ok / 0 fail.
3. `scripts/check-host-lsp.sh` — 4 ok / 0 fail (typescript-language-server 5.3.0, yaml-language-server 1.24.0, pyright 1.1.411, rust-analyzer 1.97.1).
4. `scripts/__tests__/bats-wrapper.sh` — `bash -n` over the auto-discovered shell set (41 `scripts/*.sh`, `.opencode/scripts/*.sh`, `dev-entrypoint.sh`, `test-helper.bash`, `scripts/tickets`), `node --check` over `scripts/context7-docs.mjs`, then the bats suites.

Measured TAP: plan `1..709`, 709 `ok`, 0 `not ok`, 16 skipped by design (W3-D3 measurement; the F-01/R-01 preflight cases, the F-06/F-07 negative tests and the extra F-03 audit cases added 13 cases over the W3-B baseline). 48 suite files live under `scripts/__tests__/`. Wrapper warning (non-fatal): vendored bats-core is v1.11.0 while the wrapper pins v1.14.0.

### 4.2 `make test-config` — exit 0

Prerequisites (`test-config: test-interview test-skills test-typecheck`):

- `scripts/test-interview-enforcement.sh` — 4 checks PASS (the former Check 4 moved into `test-builtin-containment.sh` P2; DIA-261112-exon W2-A2).
- `.opencode/scripts/validate-skills.sh` — 22 passed / 0 failed / 34 warnings.
- `npx --no-install tsc --noEmit -p .opencode/plugins/tsconfig.json` — 0 diagnostics.

Recipe legs, in log order: `validate-opencode-config.sh` (2 JSONC configs valid - the overnight profile was retired in DIA-261119-yuv6 - and the deny-first contract over 11 in-scope agents), `check-omo-version-sync.sh` (pins aligned at 3.0.7), `validate-agent-names.sh`, `validate-reviewer-sections.sh` (M1/M2 output-contract blocks + the M3 Falsification section + the reviewer two-mode contract: 6 passed — the separate `validate-output-contracts.sh` leg was folded into it in DIA-261112-exon W2-A2), `check-orchestrator-prompt-drift.sh`, `validate-plugin-loads.sh`, `test-builtin-containment.sh` (its N3 §9-row check was dropped in W2-A2: `validate-agent-names.sh` invariant 2 owns that lockstep on the parsed §9 column), `validate-memory-shelf.sh`, `validate-changelog.sh`, `validate-dia-mentions.sh`, `validate-model-ids.sh`, `audit-agent-tool-coverage.sh .opencode/opencode.jsonc` (12 agents audited, 0 gaps, 205 warnings - the audit now reads the native V2 `permissions` ruleset and enforces the reviewer network invariant), then five node suites — `batch-d-infra.test.mjs` (77 pass), `routing-order-gate.test.mjs` (40), `envelope-gate.test.mjs` (5), `destination-policy.test.mjs` (7), `tripwire-classifier.test.mjs` (6) — then `validate-observer-dedupe.sh` and `validate-plugin-structure.sh`.

Aggregate measured: 51 `PASS:` lines, 0 `FAIL:`, 114 node subtests passing, 0 failing. Compose validation is deliberately NOT part of this gate; the recipe prints that it is host-scoped.

### 4.3 Other declared gate targets

Present in the Makefile (`grep -oE '^[a-zA-Z][a-zA-Z0-9_-]*:'`): stack, build, up, shell, opencode, presets, preset, dev, install, db-psql, logs, down, clean, check-pin-sync, check-omo-version-sync, check-compose-config, check-tools, check-host-lsp, check-host-jq, test-shell, eval-lite, gen-jsconfig, test-infra, test-python, test-interview, test-skills, test-config, test-typecheck, audit-python, context7-docs, test-harness, worktree-gc. Not executed in this measurement: test-infra, test-python, audit-python, eval-lite, check-compose-config, check-tools, worktree-gc, context7-docs. `test-harness` runs the same bun suite inside the container (`cd .opencode/plugins/__tests__ && bun test`).

## 5. OpenCode Configuration

- Runtime: `opencode --version` → `opencode v2.3.2`; Dockerfile.dev `ARG OPENCODE_VERSION=2.3.2`; the canonical `dev` service forwards `${OPENCODE_VERSION:-2.3.2}` to that ARG (the `_V2` runtime variables retired with the parallel service in W4-A).
- Active plugin pins in `.opencode/opencode.jsonc` (`plugins` array): `oh-my-opencode-slim@3.0.7`, `@dietrichgebert/ponytail@5.3.3`, `envsitter-guard@0.1.1`. `scripts/check-omo-version-sync.sh` reports all OMO pins aligned at 3.0.7 for the `dev` service.
- Local dependency manifest `.opencode/package.json` is TRACKED (W3-A, DIA-261204-l2kw) and declares `@opencode/plugin` 2.3.2; `.opencode/node_modules/@opencode/plugin` resolves to 2.3.2. `@opencode-ai/plugin` 1.19.6 is still installed but no non-test module imports it (the V1 imports are gone; the remaining references are test mocks and comments).
- Config files present and JSONC-valid: `.opencode/opencode.jsonc` (100% native OpenCode 2.3.2 V2 schema since DIA-261119-yuv6: `agents`, ordered `permissions`, `mcp.servers`), `.opencode/oh-my-opencode-slim.jsonc`. The overnight profile `.opencode/opencode-overnight.jsonc` was retired in the same change (its rules were merged into `opencode.jsonc`; `scripts/overnight.sh` now launches the unified config with `--auto` after resolving the 15-rule destructive baseline per active agent).
- Agents: the tool-coverage audit audits 12 live agents from config (V2 `agents` block, disabled built-ins skipped; reviewer is the merged two-mode review/audit lane per DIA-261216-lird); `.opencode/agents/` holds 4 markdown files (ai-specialist, analyst, memory-manager, researcher) - the other lanes are config-only entries.
- Skills: `.opencode/skills/` holds 20 directory entries plus README.md. Commands: 11 files in `.opencode/commands/`.
- MCP servers (native V2 `mcp.servers`, DIA-261119-yuv6): `context7` (remote, Bearer via env, oauth false, `timeout {catalog: 15000, execution: 15000}`) and `gh_grep` (remote). Both active; the V1 flat map, the `description` keys and the `enabled` toggle are gone.
- Plugin tool code: `.opencode/plugins/` contains delegation-observer.ts, fetch-source-tool.ts, permission-ask-watchdog.ts and lib/. There is no `.opencode/tools/` directory any more.

### 5.1 Retired surface, verified absent

- `provider.ollama`: 0 hits in `.opencode/opencode.jsonc` (deleted in 8c40ce39).
- The four V1 permission keys deleted from the orchestrator block — `mint_capability`, `cancel_task`, `wait_for_user`, `list` — each return 0 hits in `.opencode/opencode.jsonc`. `doom_loop` appears exactly once, inside the comment that records its deletion; no agent declares it.
- Project-local TUI client config `.opencode/tui.json`: the file does not exist and `git ls-files .opencode/tui.json` is empty (deleted in bec4e9e8). The gates that required it were retargeted; `.opencode/scripts/validate-opencode-config.sh` records that V2 client config is global-only. The global client dir `~/.config/opencode/` holds only `service.json` — no `tui.json`.
- `scripts/session-analytics.sh` and `scripts/__tests__/session-analytics.bats`: absent (this commit, MEASURED). The defensible claim is narrower than "nothing mentions it": no LIVE Makefile target names it (absent from the target list and `.PHONY`), no ACTIVE validator (`scripts/*.sh`, `.opencode/scripts/*.sh`) references it, and no AGENTS.md directive names it. Historical tickets and dated learnings records keep their archive mentions by design; those are not evidence of a live surface.
- Retired jsonl session tooling: `scripts/jsonl-stats.sh`, `scripts/jsonl-cross-check.sh`, `scripts/session-log-render`, `scripts/session-query`, `scripts/session-log`, `.opencode/scripts/jsonl-stats.sh` and `.opencode/scripts/jsonl-cross-check.sh` are all absent, and no matching Make target remains. `git ls-files .opencode/session` is empty: session state is gitignored, so no session artifact is tracked.

## 6. scripts/ and Test Suites

- `scripts/` holds 41 `*.sh` files plus the extension-less CLIs `changelog-add`, `changelog-render`, `tickets`, `allocate-id`, `opencode-dev`.
- `.opencode/scripts/` holds `validate-opencode-config.sh`, `validate-skills.sh` and `lib/`.
- `scripts/__tests__/` holds 48 `*.bats` suites, `bats-wrapper.sh`, `test-helper.bash`, `check-bats-vendor-drift.sh` and the node/mjs suites used by test-config.

## 7. Docker

- docker-compose.yml services (W4-A, DIA-261119-cbjr): `dev` only workstation service - image `poetry-platform-dev:2.3.2` (version-pinned tag, not `:latest`), container/hostname `poetry-dev`, host ports 9000/8000/3000 mapped to the same container ports through the canonical env names, userns keep-id, and the promoted V2 build args `OPENCODE_VERSION` 2.3.2 / `OMO_VERSION` 3.0.7; and `postgres` (postgres:16-alpine with a healthcheck; its host port mapping is commented out). Named volumes: `pgdata`, `pnpm_store_v2`, `dev_v2_state`, `dev_v2_cache` and `dev_v2_config` mounted, plus `pnpm_store`/`dev_state`/`dev_cache` declared but UNMOUNTED as the V1 rollback snapshot; network `poetry-net`.
- Persisted vs image-materialized client paths (P-03): volume-backed `/home/dev/.local/share` (auth.json, session DB, logs), `/home/dev/.cache` (OMO/model caches) and `/home/dev/.config/opencode` (runtime-minted `service.json` credential). `~/.config/opencode` is NOT baked into the image - the image creates the directory empty and the runtime writes the credential on first use - so it is volume-backed from W4-A2 onward. `/home/dev/.local/state` is container-local (runtime service registration, TUI tab state, prompt history) and is regenerated per container.
- Retired by the same change: the `dev-v2` service, its `v2` compose profile, the 9100/8100/3100 disjoint host ports and the `_PORT_V2` / `_V2` pin interpolation hooks. `make clean` always requires `CLEAN_CONFIRM=1` (W4-A2) because `down -v` destroys the postgres data, the V2 state/cache volumes and the V1 snapshot.
- Dockerfile.dev: `FROM debian:13-slim@sha256:4e401d95…`; ARGs measured: USER_UID/GID 1000, NODE 24.18.0, OPENCODE 2.3.2, OMO 3.0.7, PNPM 10.33.0, BUN 1.4.2, OPENSPEC 1.7.0, UV 0.11.29, RUST 1.83.0, RUSTUP 1.28.2, TINI 0.19.0, TYPESCRIPT_LS 5.3.0, TYPESCRIPT 5.9.3, PYRIGHT 1.1.411, YAML_LS 1.24.0, RUST_ANALYZER 1.97.1, MISE 2026.8.0, TRAFILATURA 2.2.0.
- `.devcontainer/devcontainer.json` is present. `tools/` is empty, so no second server-side image config exists in the tree.

## 8. Test Infrastructure

- bats (make test-shell): 48 suites, TAP plan 1..709 as measured in section 4.1.
- Plugin surface: `bun test` from `.opencode/plugins` → 258 pass / 0 fail / 479 expect() calls across 18 files; `npx tsc --noEmit -p .opencode/plugins/tsconfig.json` → 0 diagnostics.
- Vitest: configs exist in apps/author-studio, packages/data-contracts, packages/editor-engine and packages/phonetics-core; 6 `*.test.ts` files were found. The turbo `test` task was not executed in this measurement.
- Pytest: tests directories exist for apps/api-server (2 `test_*.py`), packages/analytics-pipeline (2) and packages/phonetics-core (3); `scripts/verify-python.sh` runs ruff + pytest for all three (`verify_package` calls at the end of the script). `make test-python` was not executed in this measurement.

## 9. Ticket Ledger

`scripts/tickets stats` at this commit: 461 tickets total — OPEN 86, CLOSED 322, VERIFIED 28, DONE 17, COMPLETE 2, FIXED 2, IMPLEMENTED 2, DEFERRED 1, MONITOR 1; VALIDATE, E2E, BLOCKED, DISPATCHED and RUNNING are 0. Severity split: Medium 237, Major 119, Low 40, Critical 26, High 21, Blocker 8, Minor 6, Info 3. `docs/dev-infra-audit/tickets/` holds 464 `*.md` files: the 461 DIA tickets plus README.md, COORDINATION.md and \_TEMPLATE.md.

## 10. Secrets / Env Handling

- `secrets/` on disk holds README.md (tracked) plus six key files; `git ls-files secrets/` returns only README.md, so every key file is ignored.
- Sizes measured: anthropic_api_key, exa_api_key, github_token and openai_api_key are 0 bytes; context7_api_key is 44 bytes; openai_api_key.disabled is 165 bytes. Key files are mode 600, README.md is 644.
- `.env` content: not measured (gitignored).

## 11. Docs / Process

- Root design docs: `architecture.md`, `AGENTS.md`, `CONTEXT.md`; `.sdd/` holds README.md plus capability-authorization, dev-infra, dia-redispatch-cycle, opencode-config, permission-stall-hardening and scratch-lifecycle.
- `docs/`: PONYTAIL-DEBT.md, docker-dev.md, onboarding.md.
- `openspec/` holds config.yaml, changes (61 entries), schemas, specs and templates.
- `knowledge/` holds the research/analysis conspects and `model-registry.yaml`; the sources directories are gitignored.

## 12. CI

There is no `.github/` directory, so every gate in this inventory runs locally or in husky hooks; no hosted CI configuration exists in the tree.

## 13. .vscode

- `settings.json` and `extensions.json` are the only two files; their contents were not re-measured in this pass.
