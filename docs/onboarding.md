# Onboarding: Poetry Platform & AI-Assisted Development

> **Target audience:** Developers working on the repository.
> **What you'll learn:** The monorepo structure, the containerized OpenCode V2 workflow, and how our 14-agent system and gates work.

---

## Table of Contents

1. [Project Overview](#1-project-overview)
2. [Quick Start](#2-quick-start)
3. [The AI Assistance Architecture](#3-the-ai-assistance-architecture)
4. [The Development Workflow](#4-the-development-workflow)
5. [Reference Tables](#5-reference-tables)
6. [Where Everything Lives](#6-where-everything-lives)

---

## 1. Project Overview

A **poetry analysis platform** -- a polyglot monorepo (TypeScript + Python) that:

- Provides a **CodeMirror 6 editor** (`author-studio`) for writing poetry with real-time linguistic analysis
- Detects **phonetic features** and generates **IPA transcriptions** using Web Workers
- Renders **2D/3D visualizations** of phonetic data
- Serves backend APIs via **FastAPI** (`api-server`) and runs **offline analytics** via Python (`analytics-pipeline`)

**Tech stack:** pnpm workspaces, Turborepo v2, TypeScript, Vue 3 / Quasar, Python 3.11+, FastAPI, PostgreSQL 16, Rootless Podman / Docker.

---

## 2. Quick Start

Development, tests, git hooks, and OpenCode run inside the canonical `poetry-dev` container paired with `poetry-postgres` (see `docs/docker-dev.md`). Commits hard-fail when `poetry-dev` is down.

```bash
# 1. First clone only: create gitignored secret placeholders
mkdir -p secrets && touch secrets/anthropic_api_key secrets/openai_api_key \
  secrets/context7_api_key secrets/github_token secrets/exa_api_key
cp .env.example .env            # optional: override ports or USER_UID / USER_GID

# 2. Bring up containers and install dependencies
make up                         # starts poetry-dev + poetry-postgres
make install                    # pnpm install + npm --prefix .opencode install
make dev                        # starts author-studio on http://localhost:9000

# 3. Launch OpenCode V2 inside poetry-dev (second terminal)
make opencode
```

**OpenCode (`v2.3.2`)** starts in **`orchestrator`** mode -- the primary coordinator that dispatches specialized subagents and never edits production code itself. Press **Ctrl+K** (or `/` slash commands) for custom commands.

---

## 3. The AI Assistance Architecture

```text
                    +------------------------+
                    |    LAYER 5: VALUES     |
                    |    Code Ownership      |
                    |  (AGENTS.md sec. 1-2)  |
                    +------------------------+
                    |    LAYER 4: SPEED      |
                    |   Commands + MCP       |
                    |  (Ctrl+K / slash cmds) |
                    +------------------------+
                    |    LAYER 3: GATES      |
                    |  Turbo + Bats + Bun    |
                    | (pre-commit/pre-push)  |
                    +------------------------+
                    |    LAYER 2: SKILLS     |
                    |  Reusable Playbooks    |
                    |  (.opencode/skills/)   |
                    +------------------------+
                    |    LAYER 1: AGENTS     |
                    |   Specialized Roles    |
                    |   (orchestrator +      |
                    |    13 subagents)       |
                    +------------------------+
                    |    LAYER 0: CONFIG     |
                    |   Rules + Policies     |
                    | (.opencode/*.jsonc +   |
                    |      AGENTS.md)        |
                    +------------------------+
```

### Layer 0: Configuration Files

| File                                  | Purpose                                                                                                                   | Who reads it            |
| ------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- | ----------------------- |
| `.opencode/opencode.jsonc`            | Native V2 config -- `agents`, ordered `permissions`, root `policies` (dotenv floor), `plugins`, `mcp.servers`, `commands` | OpenCode + config gates |
| `.opencode/oh-my-opencode-slim.jsonc` | Active `mimo-balanced` preset -- per-agent model routes, variants, skills, MCPs, role blurbs                              | OMO Slim + drift gates  |
| `AGENTS.md`                           | Project engineering handbook -- workflows (sec. 2.1-2.5), pre-work gates (sec. 6), agent table (sec. 9)                   | Humans + AI agents      |
| `architecture.md` & `.sdd/`           | System architecture authority and module ADRs                                                                             | Everyone                |
| `turbo.json`                          | Monorepo build/lint/typecheck/test task graph                                                                             | Developers + hooks      |

### Layer 1: Agents -- Specialized AI Roles

We have **12 active agents** (`orchestrator` plus 11 operational subagents) declared in `.opencode/opencode.jsonc` and routed in `.opencode/oh-my-opencode-slim.jsonc`:

| Agent            | Role                                                                                                                                                                              | Effective V2 Permissions                                                                                                                                                                                                                                                                                            |
| ---------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `orchestrator`   | Primary coordinator -- delegates work, enforces workflow gates                                                                                                                    | Scoped `read`/`glob` (docs, tickets, specs, knowledge); `edit` `.opencode/session/*` only; `shell` denied; `subagent`, `question`, `todowrite`, `skill` allowed                                                                                                                                                     |
| `architector`    | Architecture & ADRs (`.sdd/<module>/architecture.md`)                                                                                                                             | Read-only (`edit`, `shell`, `subagent` denied)                                                                                                                                                                                                                                                                      |
| `openspec-plan`  | Socratic spec authoring (`proposal.md`, `design.md`, `tasks.md`)                                                                                                                  | `edit` `openspec/*` only; `shell` `openspec *` only; `subagent` denied                                                                                                                                                                                                                                              |
| `coder`          | Implementation, tests, and gate verification (`test-author` / `implementer` / `verifier`)                                                                                         | `edit` allowed (dotenv protected by root `policies`); curated `shell` allowlist + `.scratch/*` cleanup; destructive git/rm & `subagent` denied                                                                                                                                                                      |
| `reviewer`       | Two-mode via ROLE marker: `ROLE: review` two-axis code review (Standards + Spec + Falsification) / `ROLE: audit` independent section 2.5 config audit (advisory, repo-truth only) | Read-only deny-first (`read`, `glob`, `grep`, `ast_grep_search` only; `edit`, `shell`, `subagent`, `ast_grep_replace`, `webfetch`, `websearch`, `fetch-source`, `context7_*`, `gh_grep_*`, `envsitter_*` denied); `FIXED_POINT` git envelope injected for `ROLE: review` only; step-5 + minimax-m3.1-flash fallback |
| `analyst`        | Two-mode knowledge specialist: `ROLE: analyze` reports & Mermaid; `ROLE: conspect` air-gapped MLA synthesis                                                                       | `edit` `knowledge/*` only; `shell`, `subagent`, `webfetch`, `websearch`, `fetch-source`, `ast_grep_search`, `context7_*`, `gh_grep_*` denied; no MCP                                                                                                                                                                |
| `code-navigator` | Fast read-only codebase reconnaissance                                                                                                                                            | Read-only (`edit`, `shell`, `subagent` denied)                                                                                                                                                                                                                                                                      |
| `researcher`     | External research, Phase-A source capture, `ai-assist-sources.yaml` curation                                                                                                      | `fetch-source` plugin tool; `edit` `knowledge/*` & OMO knowledge dir; MCP `websearch`, `context7`, `gh_grep`; `shell` and `webfetch` denied                                                                                                                                                                         |
| `designer`       | UI/UX implementation                                                                                                                                                              | `edit` allowed; `shell` and `subagent` denied                                                                                                                                                                                                                                                                       |
| `observer`       | Multimodal visual/image/diagram analysis                                                                                                                                          | Read-only (`edit`, `shell`, `subagent` denied); vision model route                                                                                                                                                                                                                                                  |
| `memory-manager` | Sole writer for `.opencode/memory-shelf.yaml`, `.opencode/memory/*`, `.opencode/learnings/*`                                                                                      | Scoped `edit` on memory/learnings/shelf; read-only `git` + `validate-memory-shelf.sh` in `shell`                                                                                                                                                                                                                    |
| `ai-specialist`  | Section 2.5 Phase-1 read-only research on OpenCode config/plugins (separate Phase 1-5 gate)                                                                                       | Read-only (`edit`, `shell`, `subagent` denied); MCP `websearch`                                                                                                                                                                                                                                                     |

### Layer 2: Skills -- Repeatable Step-by-Step Recipes

Project skills are pinned in `.opencode/skills/` (20 skill directories + `README.md` convention doc) so every container and developer machine resolves the exact same playbooks:

| Skill                             | What it does                                                                  |
| --------------------------------- | ----------------------------------------------------------------------------- |
| `tdd-craftsman`                   | Strict RED -> GREEN -> REFACTOR cycle with scientific verification            |
| `openspec-propose` / `openspec-*` | Interview-first OpenSpec authoring, updates, syncing, applying, and archiving |
| `domain-grilling`                 | Socratic domain modeling, `CONTEXT.md` glossary, and `.sdd/` ADR capture      |
| `to-tickets`                      | Vertical-slice breakdown published via `scripts/tickets new`                  |
| `code-review-fowler`              | 12-smell Fowler baseline for `reviewer`                                       |
| `review-re-verify`                | Targeted re-review verification loop (max 2 cycles)                           |
| `debugging-workflow`              | Reproduce -> isolate -> root-cause -> fix bug investigation                   |
| `resolving-merge-conflicts`       | Safe merge-conflict classification and escalation rules                       |
| `data-reducer`                    | In-worker reduction of large datasets/logs                                    |
| `git-diff` / `git-permissions`    | Diff inspection and safe/destructive git command policy                       |
| `mermaid-diagramming`             | Architecture and workflow diagram conventions                                 |
| `playwright-browser`              | Browser automation for E2E verification under Xvfb                            |

### Layer 3: Build Pipeline & Runtime Plugins

- **Turbo pipeline:** `compile:lezer -> build -> test` keeps workspace JS builds and Vitest runs ordered.
- **Project V2 plugins (`.opencode/plugins/`):** `delegation-observer.ts` (OPEN-ticket gate for `coder`, sec. 2.5 `ai-specialist` gate-record check, bash write-gate, duplicate-call loop-stop, reviewer ROLE mode gate + `ROLE: review` `FIXED_POINT` diff envelope, non-fatal edit-time Prettier), `permission-ask-watchdog.ts` (ask-timeout auto-reject), and `fetch-source-tool.ts` (researcher archival fetcher).

### Layer 4: Commands & MCP (Speed Layer)

- **Commands:** `/arch-check <path>`, `/code-ownership <path>`, `/frontier`, `/make-handoff`, `/read-handoff`, and `/ponytail*`.
- **MCP servers:** `context7` (library docs) and `gh_grep` (GitHub code search).

### Layer 5: Code Ownership & Values

1. Every module respects `architecture.md` and `.sdd/` boundaries.
2. Public APIs carry JSDoc/docstrings explaining **why**, not just what.
3. RED tests and GREEN code run in **different `coder` instances**; fix loops resume the **same** implementer session.
4. No speculative abstractions (YAGNI / Ponytail 7-rung ladder).
5. Every change passes deterministic gates + `reviewer` before merge (`ROLE: review` for code/dev-infra; `ROLE: audit` for sec. 2.5 config/plugin edits, advisory).

---

## 4. The Development Workflow

```text
1. SPEC PHASE (openspec-plan)
   Reads architecture.md + .sdd/ constraints.
   Socratic interview -> openspec/changes/<name>/{proposal,design,tasks}.md.
        |
        v
2. TDD CYCLE (coder + tdd-craftsman, backed by an OPEN DIA ticket)
   - RED instance (ROLE: test-author): writes failing test first.
   - GREEN instance (ROLE: implementer): writes minimum code to pass.
   - Runs gates: pnpm typecheck/test, make test-config, make test-shell, bun test.
        |
        v
3. REVIEW & FIX LOOP (reviewer ROLE: review; + reviewer ROLE: audit for sec. 2.5 config)
   Evaluates Standards + Spec fidelity against FIXED_POINT: <base_sha>.
   Accepted fixes resume the SAME coder session (max 2 re-review cycles).
        |
        v
4. PERSIST & PR MERGE (memory-manager + GitHub PR)
   Durable lessons/ADRs persisted to .opencode/memory/; merged via PR.
```

---

## 5. Reference Tables

### Package Status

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

### Root & Make Commands

| Command                                                     | What it does                                                           |
| ----------------------------------------------------------- | ---------------------------------------------------------------------- |
| `make up` / `make down`                                     | Start or stop `poetry-dev` + `poetry-postgres`                         |
| `make shell`                                                | Open interactive bash in `poetry-dev`                                  |
| `make opencode`                                             | Launch OpenCode V2 TUI inside `poetry-dev`                             |
| `make install`                                              | Run `pnpm install` + `npm --prefix .opencode install` in `poetry-dev`  |
| `make dev`                                                  | Start `author-studio` dev server (`:9000`) via Turbo                   |
| `pnpm build` / `pnpm test` / `pnpm lint` / `pnpm typecheck` | Workspace JS/TS tasks via Turbo                                        |
| `make test-config`                                          | Validate OpenCode V2 JSONC, skills, lockstep, drift, shelf, plugins    |
| `make test-shell`                                           | Run pin-sync, host tool probes, and Bats shell test suites             |
| `make test-harness`                                         | Run Bun plugin test suites (`.opencode/plugins/__tests__/`)            |
| `make test-python`                                          | Run Ruff + pytest across Python packages                               |
| `make test-infra`                                           | Full host-side build, smoke, Xvfb/HTTP probe, harness, and Python gate |

---

## 6. Where Everything Lives

```text
poetry-platform/
|-- AGENTS.md                       AI rules, workflows (sec. 2), agent lockstep table (sec. 9)
|-- CONTEXT.md                      Domain glossary
|-- architecture.md                 System design authority
|-- Dockerfile.dev                  Dev workstation image (OpenCode 2.3.2, OMO 3.0.7)
|-- docker-compose.yml              Canonical dev + postgres services (+ overlays)
|-- Makefile                        Container lifecycle and verification gate targets
|-- turbo.json                      Monorepo build pipeline
|-- .sdd/                           Module-level architecture docs & ADRs
|-- openspec/                       OpenSpec feature specifications and archives
|-- knowledge/                      Research conspects, analyses, and model-registry.yaml
|-- scripts/                        Validators, tickets CLI, worktrees CLI, Bats suites
|-- secrets/                        Gitignored API key files mounted at /run/secrets
|-- docs/
|   |-- onboarding.md               <- You are here
|   |-- docker-dev.md               Container, volume, UID, and Podman/WSL2 guide
|   |-- PONYTAIL-DEBT.md            Harvested ponytail: shortcut ledger
|   |-- dev-infra/                  Operational guides (LSP, presets, worktrees, eval-lite)
|   `-- dev-infra-audit/            Inventory, V2 runtime map, NEXT-RUN manual, DIA ledger
|-- .opencode/
|   |-- opencode.jsonc              Native V2 agents, permissions, policies, plugins, MCP, commands
|   |-- oh-my-opencode-slim.jsonc   Active mimo-balanced preset routing & role blurbs
|   |-- package.json                Plugin SDK dependencies (@opencode/plugin 2.3.2)
|   |-- plugins/                    V2 plugins (delegation-observer, watchdog, fetch-source)
|   |-- oh-my-opencode-slim/        Per-agent prompt overrides (orchestrator.md, coder.md, ...)
|   |-- agents/                     Agent contract docs (analyst, ai-specialist, memory-manager, researcher)
|   |-- commands/                   Slash commands (/make-handoff, /read-handoff, /frontier, ...)
|   |-- skills/                     20 project-pinned skills + README convention doc
|   |-- scripts/                    Config and skill validators
|   |-- learnings/                  External patterns & sec. 2.5 ai-specialist gate records
|   |-- memory/                     Durable ADRs, lessons, repo facts, failure root causes
|   `-- memory-shelf.yaml           Central index of conspects, analyses, ADRs, and specs
|-- apps/
|   |-- author-studio/              Vue 3 / Quasar SPA (:9000)
|   `-- api-server/                 FastAPI Python backend (:8000)
`-- packages/
    |-- editor-engine/              Core CM6 editor + state
    |-- phonetics-core/             IPA + phonetic metrics workers
    |-- data-contracts/             Shared JSON schemas
    |-- visualizer-2d/              D3 visualizations
    |-- visualizer-3d/              Three.js visualizations
    `-- analytics-pipeline/         Python offline analytics
```

---

_Last updated: December 2026_

Operational map: [OpenCode infrastructure](dev-infra-audit/opencode-infrastructure.md).
