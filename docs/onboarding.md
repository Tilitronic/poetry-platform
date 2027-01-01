# Onboarding: Poetry Platform

## Project Overview

A **poetry analysis platform** -- a polyglot monorepo (TypeScript + Python) that:

- Provides a **CodeMirror 6 editor** (`author-studio`) for writing poetry with real-time linguistic analysis
- Detects **phonetic features** and generates **IPA transcriptions** using Web Workers
- Renders **2D/3D visualizations** of phonetic data
- Serves backend APIs via **FastAPI** (`api-server`) and runs **offline analytics** via Python (`analytics-pipeline`)

**Tech stack:** pnpm workspaces, Turborepo v2, TypeScript, Vue 3 / Quasar, Python 3.11+, FastAPI, PostgreSQL 16, Rootless Podman / Docker.

## Quick Start

Development, tests and git hooks run inside the `poetry-dev` container paired with `poetry-postgres` (see `docs/docker-dev.md`). Commits fail when `poetry-dev` is down.

```bash
# First clone only: create gitignored secret placeholders
mkdir -p secrets && touch secrets/anthropic_api_key secrets/openai_api_key \
  secrets/context7_api_key secrets/github_token secrets/exa_api_key
cp .env.example .env            # optional: override ports or USER_UID / USER_GID

make up                         # starts poetry-dev + poetry-postgres
make install                    # pnpm install in the container
make dev                        # starts author-studio on http://localhost:9000
```

Rules for changes and the list of checks are in `AGENTS.md`; open tasks are in `backlog/` (`backlog task list`).

## Package Status

| Package / App         | Location                      | What it does                                         | Tests                         |
| --------------------- | ----------------------------- | ---------------------------------------------------- | ----------------------------- |
| `author-studio`       | `apps/author-studio`          | Quasar 2 + Vue 3 SPA (`:9000`)                       | `vitest` + Playwright         |
| `api-server`          | `apps/api-server`             | FastAPI Python backend (`:8000`)                     | `pytest` (`make test-python`) |
| `editor-engine`       | `packages/editor-engine`      | CodeMirror 6 editor + Signia state + orchestrator    | `vitest`                      |
| `data-contracts`      | `packages/data-contracts`     | Shared JSON Schema & TS contracts                    | `vitest`                      |
| `phonetics-core`      | `packages/phonetics-core`     | W2 worker: IPA + metrics + ring buffer               | `vitest` + `pytest`           |
| `analytics-pipeline`  | `packages/analytics-pipeline` | Python offline analytics (NumPy, asyncpg)            | `pytest` (`make test-python`) |
| `visualizer-2d`       | `packages/visualizer-2d`      | D3 SVG phonetic visualizations                       | Planned                       |
| `visualizer-3d`       | `packages/visualizer-3d`      | TresJS / Three.js visualizations                     | Planned                       |
| `stress-lang-core`    | _(deleted 2026-08-25)_        | W1 WASM stress worker (Rust toolchain kept in image) | Re-scaffold when W1 lands     |
| `publishing-platform` | _(deleted 2026-08-25)_        | Former Nuxt 3 stub removed in Ponytail audit         | Re-scaffold when needed       |
