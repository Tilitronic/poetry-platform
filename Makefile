# Poetry Platform — Dev Environment Makefile
# One dev workstation container + postgres service container.
#
#   make build        build the dev image
#   make up           start dev + postgres in background
#   make shell        open a shell in the dev container
#   make opencode PRESET=<name>  run opencode with a one-run preset override
#   make presets      list available preset names (registry keys)
#   make preset       DEPRECATED stub (exit 2, writes nothing)
#   make dev          start all app services (turbo run dev)
#   make install      pnpm install + the .opencode dependency install, in the dev container
#   make db-psql      psql into postgres
#   make logs         follow compose logs
#   make down         stop containers (keep data)
#   make clean        stop containers + wipe volumes (ALWAYS requires
#                     CLEAN_CONFIRM=1: down -v destroys postgres data, the V2
#                     state/cache and the V1 rollback snapshot)
#
#   make test-shell   unit-test dev-infra shell scripts (bats; Docker mocked)
#   make check-tools  host-runnable tool integrity check (mise vs node/pnpm/opencode/bun pins)
#   make test-infra   test-shell + full container-engine compose smoke test (heavy)
#   make test-config  validate OpenCode JSONC config syntax + interview + skills gate + plugin typecheck (needs node_modules)
#   VERBOSE=1         print full validator and bats output instead of concise summaries
#   make test-typecheck  typecheck the plugin surface (requires node_modules)
#   make test-interview  run scripts/test-interview-enforcement.sh (5 checks)
#   make test-skills  validate .opencode/skills/*/SKILL.md frontmatter (DIA-037)
#   make verify-fast format/typecheck only changed existing files (cached typecheck)
#   make audit-python  pip-audit both Python packages (requires uv + committed uv.lock)
#   make context7-docs  fetch library docs from Context7 (requires CONTEXT7_API_KEY; dry-run without it)
#   make test-harness  bun plugin tests inside the dev container (requires a running container engine)
#   make telemetry     report OpenCode session tokens, cache, tools and quota (TELEMETRY_ARGS forwards flags)
#   make telemetry-sync  refresh the Go pricing cache from models.dev + opencode.ai console

.PHONY: build up shell opencode preset presets dev stack install db-psql logs down clean check-pin-sync check-omo-version-sync check-compose-config check-tools check-host-jq check-host-lsp gen-jsconfig test-shell test-python test-infra test-config test-typecheck test-interview test-skills eval-lite audit-python context7-docs test-harness worktree-gc verify-fast telemetry telemetry-sync review-bundle

VERBOSE ?= 0

# Engine-aware compose stack (DIA-260826-766f + DIA-260912-y2uo): every bare
# `docker compose` target below routes through scripts/container-engine.sh,
# which resolves COMPOSE_ENGINE (authoritative) or autodetects and invokes the
# native `docker compose` / `podman compose`. COMPOSE_FILE is computed
# docker-free at parse time by scripts/compose-env.sh (no daemon call), so
# `make` stays host-runnable. In-container commands keep their exact form;
# only the outer host-side engine invocation is routed.
export COMPOSE_FILE := $(shell scripts/compose-env.sh)
COMPOSE := bash scripts/container-engine.sh compose

# Harness manifest values (DIA-261230-2tlq): product package roots, container
# workdir, project name and compose service come from .harness.yaml (fallback
# defaults when the manifest is absent). Values are resolved once at parse time.
HARNESS_VALUES := $(shell bash -c 'source scripts/lib/harness-config.sh 2>/dev/null && printf "%s %s %s %s %s\n" "$$HARNESS_APP_ROOT" "$$HARNESS_PKG_ROOT" "$$HARNESS_CONTAINER_WORKDIR" "$$HARNESS_PROJECT_NAME" "$$HARNESS_CONTAINER_SERVICE"' 2>/dev/null)
HARNESS_APP_ROOT := $(word 1,$(HARNESS_VALUES))
HARNESS_PKG_ROOT := $(word 2,$(HARNESS_VALUES))
HARNESS_CONTAINER_WORKDIR := $(word 3,$(HARNESS_VALUES))
HARNESS_PROJECT_NAME := $(word 4,$(HARNESS_VALUES))
HARNESS_CONTAINER_SERVICE := $(word 5,$(HARNESS_VALUES))
ifeq ($(strip $(HARNESS_VALUES)),)
$(error harness config resolution failed: scripts/lib/harness-config.sh returned no values (require Node 22+ or Bun 1.3+))
endif

stack:
	bash scripts/dev-stack.sh

build:
	$(COMPOSE) build $(HARNESS_CONTAINER_SERVICE)

up:
	$(COMPOSE) up -d

shell:
	$(COMPOSE) exec --user dev $(HARNESS_CONTAINER_SERVICE) bash

# Single-path preset launch (DIA-260918-vsq8): `make opencode PRESET=<name>`
# is the only override path - one-run, nothing persisted, no OMO source
# involved (registry read is scripts/presets.py, python3 stdlib only, so the
# Makefile stays on the clean npm track). There is no second path: the recipe
# reads only make-level PRESET - any stale workspace-bridge export lingering
# in the host environment from an old session is simply ignored, never
# forwarded. An unknown name fails loudly with the available list before any
# container setup (the recipe maps the helper exit to an explicit exit 2).
# Only -e OH_MY_OPENCODE_SLIM_PRESET= (the sole preset env the 3.0.9 dist
# bundle reads) is forwarded into the container; bare `make opencode` forwards
# nothing and the runtime preset field applies.
opencode:
	@preset_override="$(PRESET)"; \
	if [ -n "$$preset_override" ]; then \
		python3 scripts/presets.py check "$$preset_override" >/dev/null || exit 2; \
		preset_source="OH_MY_OPENCODE_SLIM_PRESET override (via make PRESET=$$preset_override)"; \
		printf 'Effective preset: %s (source: %s)\n' "$$preset_override" "$$preset_source"; \
		$(COMPOSE) exec -it --user root -e OH_MY_OPENCODE_SLIM_PRESET="$$preset_override" $(HARNESS_CONTAINER_SERVICE) /usr/local/bin/dev-entrypoint.sh opencode; \
	else \
		preset_source="none"; \
		printf 'Effective preset: no override (source: %s; runtime preset field applies)\n' "$$preset_source"; \
		$(COMPOSE) exec -it --user root $(HARNESS_CONTAINER_SERVICE) /usr/local/bin/dev-entrypoint.sh opencode; \
	fi

# Registry list for the single path (python3 stdlib only, no new dependency).
presets:
	@python3 scripts/presets.py list

# Deprecated: the stored-selection path is gone. Exit 2, write nothing.
preset:
	@echo "make preset is deprecated: Use 'make opencode PRESET=<name>' instead (list names with 'make presets')."; exit 2

dev:
	$(COMPOSE) exec -it --user dev $(HARNESS_CONTAINER_SERVICE) pnpm dev

# .opencode is a SEPARATE dependency tree: its manifest is tracked
# (.opencode/package.json) while node_modules and the lockfile stay local, so
# the root pnpm install never covers it. Without the second step a fresh clone
# has no plugin SDK and the 2.6.1 loader cannot resolve @opencode/plugin
# (DIA-261204-l2kw). `npm install` reconciles against the manifest, so
# re-running this target is a no-op rather than a rebuild.
install:
	$(COMPOSE) exec -it --user dev $(HARNESS_CONTAINER_SERVICE) pnpm install
	$(COMPOSE) exec -it --user dev $(HARNESS_CONTAINER_SERVICE) npm --prefix .opencode install

db-psql:
	$(COMPOSE) exec postgres psql -U $${POSTGRES_USER:-poetry} -d $${POSTGRES_DB:-poetry}

logs:
	$(COMPOSE) logs -f

down:
	$(COMPOSE) down

# Destructive clean. `down -v` always removes every named volume the project
# declares, so it is ALWAYS destructive: it takes the postgres data, the V2
# state/cache volumes (session DB, auth, caches) and the V1 rollback snapshot
# with it. It therefore requires an explicit CLEAN_CONFIRM=1 before compose is
# invoked at all (P-01, DIA-261119-cbjr); there is no state in which an
# unconfirmed `make clean` proceeds.
clean:
	@if [ "$${CLEAN_CONFIRM:-}" != "1" ]; then \
	  echo "'make clean' runs 'compose down -v' and destroys:"; \
	  echo "  - the postgres data volume (pgdata)"; \
	  echo "  - the V2 state and cache volumes (dev_v2_state, dev_v2_cache, pnpm_store_v2) - session DB, auth, caches, node_modules"; \
	  echo "  - the V1 rollback snapshot volumes (pnpm_store, dev_state, dev_cache)"; \
	  echo "Re-run as 'CLEAN_CONFIRM=1 make clean' to proceed."; \
	  exit 1; \
	fi
	$(COMPOSE) down -v

# Standalone source-parity validator (scripts/check-pin-sync.sh). Asserts
# .mise.toml <-> Dockerfile.dev parity for node/pnpm/bun, plus one opencode
# declared-vs-runtime verdict (opencode has no .mise.toml parity pin: the
# declared value is always the Dockerfile.dev ARG; ADR 17). Exit precedence
# 2>1>0 (INFRA>mismatch>match). 3 comparisons (3 pins x 1 Dockerfile) + 1
# opencode verdict. See openspec/changes/dev-infra-pin-sync/.
check-pin-sync:
	bash scripts/check-pin-sync.sh

# OMO pin gate (scripts/check-omo-version-sync.sh): pin parity inside the
# canonical `dev` service tree (resolved from its compose working_dir) plus the
# loaded package cache. Fails closed when the service or compose file is
# absent. Dedicated entry point for tasks.md group-1 references (DIA-261119-vioa
# task 1.6); test-config below also runs the script directly as a recipe step.
check-omo-version-sync:
	bash scripts/check-omo-version-sync.sh

# Host-only compose-config validation (scripts/check-compose-config.sh). Runs
# `<engine> compose config --quiet` via container-engine.sh. Client-side, no
# daemon needed. HARD-FAILS when the engine CLI is unavailable (never silently
# skips). Wired into pre-push (verify-pre-push.sh) above the container-down
# early-exit.
check-compose-config:
	bash scripts/check-compose-config.sh

# Host-runnable tool integrity check (seam S2; scripts/check-tools.sh). Verifies
# mise is on PATH, .mise.toml exists, `mise install` resolves the pins, and the
# mise-managed node/pnpm/bun match the pinned versions; the opencode pin comes
# from the .mise.toml key when present, else the Dockerfile.dev OPENCODE_VERSION
# ARG, and only its binary is version-checked. Deliberately NOT
# wired into test-shell/test-infra (design.md §2.8): it requires mise on PATH —
# the dev container or a host mise install — so it is a developer convenience,
# not a CI gate.
check-tools:
	bash scripts/check-tools.sh

# --- Test infrastructure (dev-infra artifacts) --------------------------------
# Host-runnable LSP integrity check (scripts/check-host-lsp.sh). Verifies the
# three LS binaries (TS/Python/Rust) are on PATH at the pinned versions from
# scripts/lsp-versions.env. Wired into test-shell so `make test-shell` fails
# fast on host-tool drift — Gate B of the host-scope 3-gate acceptance
# (proposal.md). rust-analyzer is skippable via SKIP_RUST=1 (see
# docs/dev-infra/host-lsp-setup.md).
check-host-lsp:
	bash scripts/check-host-lsp.sh

# Host-runnable jq integrity check (scripts/check-host-jq.sh). Verifies jq is on
# PATH and functional (jq -n '1+1' returns 2). Wired into test-shell so `make
# test-shell` fails fast on host-tool drift — Gate B of the jq probe acceptance
# (proposal.md). No version pin; presence + functional smoke only. See
# docs/dev-infra/host-lsp-setup.md.
check-host-jq:
	bash scripts/check-host-jq.sh

# bats unit tests for scripts/dev-stack.sh + dev-entrypoint.sh. Docker is
# mocked (never started); bats is vendored on first run if not installed.
test-shell: check-pin-sync check-host-jq check-host-lsp
	VERBOSE=$(VERBOSE) bash scripts/__tests__/bats-wrapper.sh

# Eval-lite harness (scripts/eval-lite.sh, change dia-086 task 8.1; design.md
# Decision 7). Runs the 20-task curated sweep from
# docs/dev-infra/eval-lite-tasks.md. Host-runnable (DIA-094 exemption, same
# category as test-config/test-shell) and container-aware: tasks whose 6th
# field is `yes` are skipped with a WARN when the dev container is down.
# Deliberately NOT wired into verify-pre-commit.sh (locked decision #4) and
# NOT wired into CI. Exit codes: 0 all non-skipped pass, 1 any fail,
# 2 manifest missing, 3 no tasks defined.
eval-lite:
	bash scripts/eval-lite.sh

# Regenerate jsconfig.json from the current workspace layout (pnpm-workspace.yaml
# + workspace globs). Output is gitignored; run on every devcontainer create via
# postCreateCommand and before test-infra so tests validate a fresh file.
gen-jsconfig:
	bash scripts/gen-jsconfig.sh > jsconfig.json

# Full dev-infra validation: regenerate jsconfig.json, unit shell tests,
# build+start the stack, run the heavy Docker smoke test, then the api-server
# pytest suite (which requires the stack to be UP — this is the M1 ordering
# fix; test-python used to run as a prerequisite on a cold start and failed).
# Single rebuild: smoke test leaves the stack up for test-python (SMOKE_LEAVE_UP=1,
# F-3, DIA-139) -- it is the sole bring-up; there is no second up --build.
# Requires a running container engine (Docker or Podman).
# DIA-260927-vmpa: tee the COMPLETE run (prereqs + body, stdout + stderr) to
# .opencode/session/test-infra.log (gitignored) so the orchestrator can read
# it directly instead of a chat paste. Console stays identical: the wrapper
# (scripts/test-infra-log.sh) holds the 2>&1 1>&3 fd juggle so each stream
# gets its own tee, and it runs under bash so `set -o pipefail` carries the
# inner exit code past both tees. The interpreter is pinned at the call site
# (`bash scripts/...`) rather than left to the recipe's /bin/sh: a /bin/sh
# without pipefail (dash < 0.5.12) either dies at `set -o pipefail` before
# the wrapper runs or continues with pipefail unset, in which case the
# trailer would record tee's 0 over a FAILED run (review FIX 1). Prereqs
# move into a submake so they sit inside the wrap; --no-print-directory
# keeps that submake console-identical to the old direct prereqs. The flag
# propagates to every recursed submake through MAKEFLAGS (verified:
# MAKEFLAGS=[ --no-print-directory] in the child), so the test-python
# submake below inherits it too - it prints no directory banners, matching
# the old direct-prereq layout.
test-infra:
	@bash scripts/test-infra-log.sh .opencode/session/test-infra.log \
	bash -c '{ $(MAKE) --no-print-directory gen-jsconfig test-shell test-harness && { \
	  orig_rc=0; \
	  trap "bash scripts/container-engine.sh compose down 2>/dev/null || true" EXIT; \
	  SMOKE_LEAVE_UP=1 bash scripts/test-docker-smoke.sh || orig_rc=$$?; \
	  if [ $$orig_rc -eq 0 ]; then \
	    $(MAKE) test-python || orig_rc=$$?; \
	  fi; \
	  exit $$orig_rc; \
	}; }'

# Unit tests for the Python packages (pytest): api-server + the
# analytics-pipeline (DIA-013 — it was previously outside all Python gates)
# + phonetics-core (DIA-260827-48iw).
# Runs inside the dev container. Debian's system python3 is PEP 668
# externally-managed, so deps go into a project-local venv (.venv) bootstrapped
# on demand via uv — never the system site-packages. Re-runs reuse the venv.
test-python:
	@if [ -z "$(HARNESS_APP_ROOT)" ] || [ -z "$(HARNESS_PKG_ROOT)" ] || [ -z "$(HARNESS_CONTAINER_WORKDIR)" ] || [ -z "$(HARNESS_CONTAINER_SERVICE)" ]; then echo "error: harness config resolution failed: product roots/workdir/service are empty" >&2; exit 1; fi
	$(COMPOSE) exec -T --user dev $(HARNESS_CONTAINER_SERVICE) bash -c 'cd $(HARNESS_CONTAINER_WORKDIR)/$(HARNESS_APP_ROOT)/api-server && { test -x .venv/bin/python || uv venv .venv; } && uv pip install --python .venv/bin/python -e ".[dev]"'
	$(COMPOSE) exec -T --user dev $(HARNESS_CONTAINER_SERVICE) bash -c 'cd $(HARNESS_CONTAINER_WORKDIR)/$(HARNESS_APP_ROOT)/api-server && .venv/bin/python -m pytest'
	$(COMPOSE) exec -T --user dev $(HARNESS_CONTAINER_SERVICE) bash -c 'cd $(HARNESS_CONTAINER_WORKDIR)/$(HARNESS_PKG_ROOT)/analytics-pipeline && { test -x .venv/bin/python || uv venv .venv; } && uv pip install --python .venv/bin/python -e ".[dev]"'
	$(COMPOSE) exec -T --user dev $(HARNESS_CONTAINER_SERVICE) bash -c 'cd $(HARNESS_CONTAINER_WORKDIR)/$(HARNESS_PKG_ROOT)/analytics-pipeline && .venv/bin/python -m pytest'
	$(COMPOSE) exec -T --user dev $(HARNESS_CONTAINER_SERVICE) bash -c 'cd $(HARNESS_CONTAINER_WORKDIR)/$(HARNESS_PKG_ROOT)/phonetics-core && { test -x .venv/bin/python || uv venv .venv; } && uv pip install --python .venv/bin/python -e ".[dev]"'
	$(COMPOSE) exec -T --user dev $(HARNESS_CONTAINER_SERVICE) bash -c 'cd $(HARNESS_CONTAINER_WORKDIR)/$(HARNESS_PKG_ROOT)/phonetics-core && .venv/bin/python -m pytest'

# Interview-first spec-authoring enforcement (scripts/test-interview-enforcement.sh,
# 5 grep/python checks). DIA-009: the script was orphaned — the CHANGELOG claimed
# Makefile registration that did not exist; this target makes that claim true and
# is wired into test-config below.
test-interview:
	bash scripts/test-interview-enforcement.sh

# Skill frontmatter validation (.opencode/scripts/validate-skills.sh, DIA-037).
# Walks .opencode/skills/*/SKILL.md — HARD: valid YAML, name+description
# present+non-empty, name==dirname; SOFT (warn-only): activation-phrase prefix,
# license notice. Exit codes: 0 all pass, 1 HARD failure, 2 infra error.
test-skills:
	bash .opencode/scripts/validate-skills.sh

# OpenCode JSONC config syntax validation + interview-enforcement regression
# checks + skill frontmatter gate + agent-name cross-reference + HANDOFF
# prognosis-schema gate (change dev-infra-config-validators, T4) +
# tool-coverage audit (change dia-066-tool-coverage-audit, T6) + memory-shelf JSON Schema gate
# (DIA-180 A2: scripts/validate-memory-shelf.sh validates
# .opencode/memory-shelf.yaml against scripts/schemas/memory-shelf.schema.json -
# the first agent-written YAML artifact under a machine-enforced shape
# contract) + changelog ledger schema gate (DIA-194 Variant B:
# scripts/validate-changelog.sh validates .opencode/CHANGELOG.yaml against
# scripts/schemas/changelog.schema.json - the second YAML artifact under
# contract, extension of the Deliverable-A pattern) + DIA mention format
# gate (DIA-234: scripts/validate-dia-mentions.sh, warn-not-fail on
# grandfathered bare references) + model-ID catalog gate (DIA-261022-6vcz:
# scripts/validate-model-ids.sh cross-references every dispatch-actuating
# model ID against `opencode models`; SKIP-clean exit 0 when the catalog is
# unavailable so a cold checkout never hard-fails) + compose-config validation is HOST-SCOPED
# (PHASE 5: check-compose-config.sh runs host-side via verify-pre-push.sh,
# removed from in-container test-config recipe). Invariant: test-config passes
# iff no HARD write-capable gaps remain -- WARN-only gaps (the ~440 unlisted
# default-allow non-write-capable tools) do NOT break the gate (Decision 6
# scoping; see scripts/audit-agent-tool-coverage.sh).
test-config: test-interview test-skills test-typecheck
	@echo "NOTE: compose config validation is host-scoped (PHASE 5, T12.4). It runs host-side via make check-compose-config / verify-pre-push.sh, not here."
	# DIA-261218-scee: run the read-only validators and node suites concurrently
	# through the helper, which buffers each output and prints it in argv order.
	VERBOSE=$(VERBOSE) bash scripts/run-parallel-validators.sh \
	  'bash .opencode/scripts/validate-opencode-config.sh' \
	  'bash scripts/check-omo-version-sync.sh' \
	  'bash scripts/validate-agent-names.sh' \
	  'bash scripts/validate-reviewer-sections.sh' \
	  'bash scripts/check-orchestrator-prompt-drift.sh' \
	  'bash scripts/validate-plugin-loads.sh' \
	  'bash scripts/test-builtin-containment.sh' \
	  'bash scripts/validate-memory-shelf.sh' \
	  'bash scripts/validate-changelog.sh' \
	  'bash scripts/validate-dia-mentions.sh' \
	  'bash scripts/check-harness-portability.sh' \
	  'bash scripts/validate-model-ids.sh' \
	  'bash scripts/audit-agent-tool-coverage.sh .opencode/opencode.jsonc' \
	  'node scripts/__tests__/batch-d-infra.test.mjs' \
	  'node scripts/__tests__/dia261217-2fgk-retire-designer.test.mjs' \
	  'node scripts/__tests__/routing-order-gate.test.mjs' \
	  'node scripts/__tests__/envelope-gate.test.mjs' \
	  'node scripts/__tests__/destination-policy.test.mjs' \
	  'node scripts/__tests__/tripwire-classifier.test.mjs' \
	  'bash scripts/validate-observer-dedupe.sh' \
	  'bash scripts/validate-plugin-structure.sh'

# Fast local verification gate (DIA-261218-scee): Prettier check only on changed
# existing files from origin/main...HEAD plus tracked uncommitted changes, then
# the cached workspace typecheck (never --force). Diff discovery is fail-closed,
# NUL-delimited, and Prettier receives -- before filenames.
verify-fast: SHELL := /bin/bash
verify-fast:
	@set -euo pipefail; \
	tmpdir="$$(mktemp -d)"; \
	trap 'rm -rf "$$tmpdir"' EXIT; \
	trap 'rm -rf "$$tmpdir"; exit 130' INT; \
	trap 'rm -rf "$$tmpdir"; exit 143' HUP TERM; \
	git diff -z --name-only --diff-filter=ACMR origin/main...HEAD > "$$tmpdir/committed"; \
	git diff -z --name-only --diff-filter=ACMR HEAD > "$$tmpdir/uncommitted"; \
	{ cat "$$tmpdir/committed"; cat "$$tmpdir/uncommitted"; } | sort -z -u | while IFS= read -r -d '' f; do if [ -f "$$f" ]; then printf '%s\0' "$$f"; fi; done > "$$tmpdir/files"; \
	if [ -s "$$tmpdir/files" ]; then \
	  xargs -0 -r npx --no-install prettier --check --ignore-unknown -- < "$$tmpdir/files"; \
	else \
	  echo "verify-fast: no changed existing files to check with prettier"; \
	fi; \
	pnpm typecheck

# Typecheck the plugin surface (requires node_modules), run as a test-config prerequisite.
test-typecheck:
	@echo "==> typecheck .opencode/plugins"
	@npx --no-install tsc --noEmit -p .opencode/plugins/tsconfig.json

# Python dependency vulnerability audit via pip-audit (DIA-028). Exports the
# locked runtime dependency set per package with uv (exact pins + hashes) and
# audits it with a pinned pip-audit version. --disable-pip skips pip's resolver,
# so no scratch venv / ensurepip is needed on the host. Requires uv + uvx on the
# host PATH and the committed uv.lock in each package (DIA-029). Both packages
# are always audited — findings are accumulated and the target fails at the end
# if any package has vulnerabilities. Fixing Python vulns is tracked separately;
# this target only establishes the capability.
audit-python:
	@if [ -z "$(HARNESS_APP_ROOT)" ] || [ -z "$(HARNESS_PKG_ROOT)" ]; then echo "error: harness config resolution failed: product roots are empty" >&2; exit 1; fi
	@rc=0; \
	for pkg in $(HARNESS_APP_ROOT)/api-server $(HARNESS_PKG_ROOT)/analytics-pipeline; do \
		f="$$(mktemp)"; \
		uv export --project "$$pkg" --no-dev -o "$$f" && uvx pip-audit@2.10.1 --disable-pip -r "$$f" || rc=1; \
		rm -f "$$f"; \
	done; \
	exit $$rc

# Fetch Context7 library docs for the monorepo's workspace dependencies
# (scripts/context7-docs.mjs -> knowledge/context7-docs/). Developer-triggered,
# deliberately NOT part of test-infra: the free Context7 plan allows 1000
# calls/month, so running this in CI would exhaust the shared quota. Without
# CONTEXT7_API_KEY the script runs in dry-run mode (inventory only, exit 0).
context7-docs:
	node scripts/context7-docs.mjs

# Review context bundle (DIA-261231-1x6m): writes the supplemental reviewer
# bundle for a fixed point via scripts/review-bundle.mjs (BASE is required,
# TICKET=<id|path> is optional and forwarded when non-empty).
review-bundle:
	@if [ -z "$(BASE)" ]; then echo "error: BASE is required: make review-bundle BASE=<ref> [TICKET=<id|path>]" >&2; exit 1; fi
	@if [ -n "$(TICKET)" ]; then \
	  node scripts/review-bundle.mjs --base "$(BASE)" --ticket "$(TICKET)"; \
	else \
	  node scripts/review-bundle.mjs --base "$(BASE)"; \
	fi

# Plugin test gate: the bun plugin tests run inside the dev container and
# validate the C1-C4 contracts against the real plugin. The bats scenario-replay
# leg retired with the C5 corpus (DIA-261112-exon: registry.jsonl is gone, so
# the replay could only report green by skipping).
test-harness:
	$(COMPOSE) exec -T --user dev $(HARNESS_CONTAINER_SERVICE) bash -lc 'cd /workspace/.opencode/plugins/__tests__ && bun test'

# Post-merge worktree GC: delete merged feature/* branches + sweep orphaned
# dirs in .worktrees/ + prune stale git worktree admin files. The documented
# post-merge step (DIA-203). Advisory: runs cleanup (which deletes merged
# branches under the configured window) then git worktree prune. Exit 0 on
# a clean tree.
worktree-gc:
	bash scripts/worktrees.sh cleanup
	git worktree prune

# Standalone OpenCode session telemetry (DIA-261230-jk6q). Node 24 is the
# primary runtime; bun is the fallback when node is absent.
TELEMETRY_RUNNER ?= $(shell command -v node >/dev/null 2>&1 && echo node || echo bun)

# Report token/cache/tool/subagent usage and Go plan quota burn.
telemetry:
	@$(TELEMETRY_RUNNER) scripts/harness-telemetry.mjs $(TELEMETRY_ARGS)

# Refresh the Go pricing cache (offline falls back to bundled defaults).
telemetry-sync:
	@$(TELEMETRY_RUNNER) scripts/harness-telemetry.mjs --sync $(TELEMETRY_ARGS)
