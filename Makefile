# Poetry Platform — Dev Environment Makefile
# One dev workstation container + postgres service container.
#
#   make build        build the dev image
#   make up           start dev + postgres in background
#   make shell        open a shell in the dev container
#   make dev          start all app services (turbo run dev)
#   make install      pnpm install in the dev container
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
#   make verify-fast format/typecheck only changed existing files (cached typecheck)
#   make audit-python  pip-audit both Python packages (requires uv + committed uv.lock)

.PHONY: build up shell dev stack install db-psql logs down clean check-pin-sync check-compose-config check-tools check-host-jq check-host-lsp gen-jsconfig test-shell test-python test-infra audit-python verify-fast

# Engine-aware compose stack (DIA-260826-766f + DIA-260912-y2uo): every bare
# `docker compose` target below routes through scripts/container-engine.sh,
# which resolves COMPOSE_ENGINE (authoritative) or autodetects and invokes the
# native `docker compose` / `podman compose`. COMPOSE_FILE is computed
# docker-free at parse time by scripts/compose-env.sh (no daemon call), so
# `make` stays host-runnable. In-container commands keep their exact form;
# only the outer host-side engine invocation is routed.
export COMPOSE_FILE := $(shell scripts/compose-env.sh)
COMPOSE := bash scripts/container-engine.sh compose

stack:
	bash scripts/dev-stack.sh

build:
	$(COMPOSE) build dev

up:
	$(COMPOSE) up -d

shell:
	$(COMPOSE) exec --user dev dev bash

dev:
	$(COMPOSE) exec -it --user dev dev pnpm dev

install:
	$(COMPOSE) exec -it --user dev dev pnpm install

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
	bash scripts/__tests__/bats-wrapper.sh

# Regenerate jsconfig.json from the current workspace layout (pnpm-workspace.yaml
# + packages/*). Output is gitignored; run on every devcontainer create via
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
# .cache/test-infra.log (gitignored) so it can be read
# after the run. Console stays identical: the wrapper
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
	@bash scripts/test-infra-log.sh .cache/test-infra.log \
	bash -c '{ $(MAKE) --no-print-directory gen-jsconfig test-shell && { \
	  orig_rc=0; \
	  trap "bash scripts/container-engine.sh compose down 2>/dev/null || true" EXIT; \
	  SMOKE_LEAVE_UP=1 bash scripts/test-docker-smoke.sh || orig_rc=$$?; \
	  if [ $$orig_rc -eq 0 ]; then \
	    $(MAKE) test-python || orig_rc=$$?; \
	  fi; \
	  exit $$orig_rc; \
	}; }'

# Unit tests for the Python packages (pytest): apps/api-server + the
# analytics-pipeline (DIA-013 — it was previously outside all Python gates)
# + phonetics-core (DIA-260827-48iw).
# Runs inside the dev container. Debian's system python3 is PEP 668
# externally-managed, so deps go into a project-local venv (.venv) bootstrapped
# on demand via uv — never the system site-packages. Re-runs reuse the venv.
test-python:
	$(COMPOSE) exec -T --user dev dev bash -c 'cd /workspace/apps/api-server && { test -x .venv/bin/python || uv venv .venv; } && uv pip install --python .venv/bin/python -e ".[dev]"'
	$(COMPOSE) exec -T --user dev dev bash -c 'cd /workspace/apps/api-server && .venv/bin/python -m pytest'
	$(COMPOSE) exec -T --user dev dev bash -c 'cd /workspace/packages/analytics-pipeline && { test -x .venv/bin/python || uv venv .venv; } && uv pip install --python .venv/bin/python -e ".[dev]"'
	$(COMPOSE) exec -T --user dev dev bash -c 'cd /workspace/packages/analytics-pipeline && .venv/bin/python -m pytest'
	$(COMPOSE) exec -T --user dev dev bash -c 'cd /workspace/packages/phonetics-core && { test -x .venv/bin/python || uv venv .venv; } && uv pip install --python .venv/bin/python -e ".[dev]"'
	$(COMPOSE) exec -T --user dev dev bash -c 'cd /workspace/packages/phonetics-core && .venv/bin/python -m pytest'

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

# Python dependency vulnerability audit via pip-audit (DIA-028). Exports the
# locked runtime dependency set per package with uv (exact pins + hashes) and
# audits it with a pinned pip-audit version. --disable-pip skips pip's resolver,
# so no scratch venv / ensurepip is needed on the host. Requires uv + uvx on the
# host PATH and the committed uv.lock in each package (DIA-029). Both packages
# are always audited — findings are accumulated and the target fails at the end
# if any package has vulnerabilities. Fixing Python vulns is tracked separately;
# this target only establishes the capability.
audit-python:
	@rc=0; \
	for pkg in apps/api-server packages/analytics-pipeline; do \
		f="$$(mktemp)"; \
		uv export --project "$$pkg" --no-dev -o "$$f" && uvx pip-audit@2.10.1 --disable-pip -r "$$f" || rc=1; \
		rm -f "$$f"; \
	done; \
	exit $$rc

