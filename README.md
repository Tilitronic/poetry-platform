# Poetry Platform — AI-Native Engineering Harness & Polyglot Monorepo

[![OpenCode V2](https://img.shields.io/badge/OpenCode-v2.6.1-6366F1)](https://opencode.ai)
[![OMO Slim](https://img.shields.io/badge/OMO_Slim-v3.0.9-3B82F6)](https://www.npmjs.com/package/oh-my-opencode-slim)
[![OpenSpec](https://img.shields.io/badge/Specs-OpenSpec_v1.7.0-F59E0B)](https://github.com/Fission-AI/OpenSpec)
[![Runtime](https://img.shields.io/badge/Container-Rootless_Podman-892CA0)](docs/docker-dev.md)
[![Simplicity](https://img.shields.io/badge/YAGNI-Ponytail_v5.3.3-10B981)](docs/PONYTAIL-DEBT.md)

A polyglot TypeScript + Python monorepo engineered around a **production-grade, container-isolated AI-Native Engineering Harness**.

While the domain application layer (**Poetry Analysis & Phonetic Studio**) is currently in active scaffolding (_Coming Soon_), the repository's multi-agent orchestration runtime, specification-driven workflow, and deterministic quality gates are fully operational on **OpenCode V2**.

---

## Why This Harness Exists

Unconstrained AI coding assistants drift from architecture, bypass tests, leak secrets, and accumulate speculative abstractions. This repository treats **agentic engineering infrastructure as first-class software** — combining Socratic specification authoring, strict RED/GREEN instance separation, cross-family model review, and fail-closed mechanical gates inside an isolated rootless container.

### Core Harness Stack

| Pillar                         | Technology                                                              | Role in the Workflow                                                                                                                                                                         |
| :----------------------------- | :---------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Agent Runtime**              | **OpenCode `v2.6.1`** + **OMO Slim `v3.0.9`**                           | Native V2 multi-agent runtime (`agents`, ordered `permissions`, root `policies`, background subagent Multiplexer).                                                                           |
| **Container Isolation**        | **Rootless Podman** (`poetry-dev` + `poetry-postgres`)                  | Reproducible Debian 13 workstation (`userns_mode: keep-id`, SHA256-verified toolchains, `/run/secrets` whitelist, zero host `node_modules` pollution).                                       |
| **Spec-Driven Dev & ADRs**     | **OpenSpec `v1.7.0`** + **`.sdd/`** + **`architecture.md`**             | Three-layer design authority: system architecture, module-level Architecture Decision Records (ADRs), and Socratic per-feature specs (`proposal.md`, `design.md`, `tasks.md`).               |
| **Agent-Driven TDD (ADD)**     | **`tdd-craftsman`** + **Instance Separation**                           | RED test-writing and GREEN implementation run in **separate `coder` sessions** so the test author never implements the slice it tested.                                                      |
| **YAGNI & Simplicity**         | **Ponytail `v5.3.3`** + **LOC Budget Gate**                             | Enforces a 7-rung simplicity ladder (reuse -> stdlib -> native -> minimal code), tracks intentional shortcuts in `docs/PONYTAIL-DEBT.md`, and caps plugin LOC growth at commit time.         |
| **Secret & Policy Floor**      | **V2 Root `policies`** + **`envsitter-guard`** + **Pre-commit Scanner** | Triple-layer credential containment: runtime dotenv edit floor (cannot be overridden by agent rules), value-redacted env inspection, and zero-dependency staged-secret scanning on the host. |
| **Deterministic Verification** | **Bats** + **Bun Test** + **Turborepo** + **Pytest/Ruff**               | Over 700 shell tests, 250+ plugin harness tests, and 50+ static config/drift/schema checks guarding every commit and push.                                                                   |

---

## Multi-Agent Fleet (`orchestrator` + 10 Specialized Subagents)

The default session starts in **`orchestrator`** mode - a strictly delegation-only coordinator (`shell` and source-tree reads are mechanically denied). All engineering work is routed across **10 specialized subagents** with least-privilege V2 permissions and cross-family model routing:

```mermaid
flowchart LR
  Orch["orchestrator\n(workflow & delegation only)"]

  subgraph Design["1. Architecture & Socratic Specs"]
    Arch["architector\n(.sdd/ ADRs)"]
    Plan["openspec-plan\n(OpenSpec interviews)"]
  end

  subgraph Build["2. Isolated TDD & Cross-Family Review"]
    Coder["coder\n(separate RED / GREEN / verifier)"]
    Rev["reviewer\nROLE: review (Standards + Spec + Falsification)\nROLE: audit (sec. 2.5 config audit, advisory)"]
    Obs["observer\n(multimodal visual checks)"]
  end

  subgraph Knowledge["3. Air-Gapped Research & Memory"]
    Res["researcher\n(3-tier archival fetch)"]
    Ana["analyst\nROLE: analyze | conspect"]
    Nav["code-navigator\n(fast local recon)"]
    Mem["memory-manager\n(sole memory-shelf writer)"]
  end

  subgraph Gov["4. Runtime Governance"]
    AIS["ai-specialist\n(sec. 2.5 Phase 1-5 config research)"]
  end

  Orch --> Design
  Orch --> Build
  Orch --> Knowledge
  Orch --> Gov
  Plan --> Coder --> Rev
  AIS -.gate record.-> Coder
  Rev -.ROLE: audit advisory.-> Orch
  Res --> Ana --> Mem
```

### Key Architectural Guarantees

- **Zero Self-Certification:** `reviewer` runs on a different model family from `coder`; `ROLE: review` produces two-axis code review (Standards + Spec fidelity) with a pre-injected, tamper-proof three-dot `git diff` envelope from the `FIXED_POINT` commit, while `ROLE: audit` provides the independent advisory section 2.5 config/plugin audit.
- **Citation Air Gap:** `researcher` captures external documentation via a typed `fetch-source` plugin tool (`context7`, `gh_grep`, `trafilatura`, `crawl4ai`), while `analyst` (ROLE: conspect) synthesizes MLA-cited conspects with **zero network and zero shell access**.
- **Protected Config Governance:** Any edit to `.opencode/*.jsonc`, `.opencode/plugins/**`, or `.opencode/package.json` is mechanically blocked by `delegation-observer` unless a ticket-attributed `ai-specialist` research record exists on disk, followed by an independent `reviewer` `ROLE: audit` pass (advisory, repo-truth only; `ai-specialist` remains the separate Phases 1-5 gate).
- **Parallel Worktree Ready:** Multiple `coder` instances can execute concurrently only when isolated in dedicated `.worktrees/` checkouts with disjoint file ownership.

---

## Quick Start

**Prerequisites:** Linux / macOS / WSL2 host with `git`, `make`, and **Podman** (recommended) or Docker.

```bash
# 1. Clone the repository (on WSL2, clone inside the Linux filesystem, never /mnt/c)
git clone <repo-url>
cd poetry-platform

# 2. Create gitignored secret placeholders (populate keys later per secrets/README.md)
mkdir -p secrets && touch \
  secrets/anthropic_api_key \
  secrets/openai_api_key \
  secrets/context7_api_key \
  secrets/github_token \
  secrets/exa_api_key
cp .env.example .env            # optional: override ports or USER_UID / USER_GID

# 3. Start the isolated Podman/Docker stack and install dependencies
make up                         # starts poetry-dev + poetry-postgres
make install                    # installs pnpm workspace deps + .opencode plugin deps

# 4. Launch the OpenCode V2 multi-agent TUI inside poetry-dev
make opencode
```

To run the web frontend scaffold (`author-studio` on `http://localhost:9000`) in parallel, run `make dev` in a second terminal.

---

## Command Reference

### Container & Daily Workflow

| Command                      | Context          | Description                                                                   |
| :--------------------------- | :--------------- | :---------------------------------------------------------------------------- |
| `make up` / `make down`      | Host             | Start or stop `poetry-dev` and `poetry-postgres` (preserves named volumes).   |
| `make build`                 | Host             | Rebuild the pinned `poetry-platform-dev:2.6.1` workstation image.             |
| `make shell`                 | Host             | Open an interactive `bash` session inside `poetry-dev`.                       |
| `make opencode`              | Host             | Launch OpenCode `v2.6.1` interactively inside `poetry-dev` as non-root `dev`. |
| `make presets`               | Host             | List available OMO Slim routing presets (`make opencode PRESET=<name>`).      |
| `make install`               | Host / Container | Install monorepo `pnpm` packages and `.opencode` SDK dependencies.            |
| `make dev`                   | Host / Container | Run `author-studio` dev server (`:9000`) via Turborepo.                       |
| `make worktree-gc`           | Host / Container | Clean up squash-merged feature branches and prune stale `.worktrees/`.        |
| `CLEAN_CONFIRM=1 make clean` | Host             | Stop stack and wipe **all** named volumes (including PostgreSQL `pgdata`).    |

### Verification & Quality Gates

| Command             | Context          | What It Verifies                                                                                                                                                                   |
| :------------------ | :--------------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `make test-config`  | Host / Container | OpenCode V2 JSONC schema, zero-V1-key regression, 4-source agent-name lockstep, prompt drift, skills, memory shelf, changelog, model catalog, tool coverage, and plugin structure. |
| `make test-shell`   | Host / Container | Toolchain pin parity (`.mise.toml` vs `Dockerfile.dev`), host `jq`/LSP probes, `bash -n`, and 48 Bats suites (`720+` assertions).                                                  |
| `make test-harness` | Host / Container | Bun unit and integration suites for local V2 plugins (`.opencode/plugins/__tests__/`).                                                                                             |
| `make test-python`  | Container / Host | `ruff` lint/format checks + `pytest` across Python services and packages.                                                                                                          |
| `make test-infra`   | Host             | Full end-to-end build, container smoke, Xvfb/Chromium probe, `:9000` HTTP check, plugin harness, and Python gates.                                                                 |
| `pnpm verify`       | Container        | Monorepo formatting (`Prettier`), `ESLint`, TypeScript `typecheck`, `vitest`, and Python checks.                                                                                   |

---

## Product Domain: Poetry Analysis Studio _(Coming Soon)_

The target application architecture (fully specified in [`architecture.md`](architecture.md)) is a low-latency linguistic and phonetic poetry environment:

- **Editor & Atomic State _(Scaffolding in progress)_:** CodeMirror 6 Rope buffer paired with an incremental Lezer MarkPoetry DSL parser and isolated per-line Signia atoms (`packages/editor-engine`, `apps/author-studio`).
- **Zero-Allocation Worker Pipeline _(Planned)_:** Direct `MessageChannel` pipeline between **W1** (language detection + Rust FST / WASM stress resolution + LightGBM OOV fallback) and **W2** (zero-copy **FlatBuffers** Phonetic Atlas + pre-allocated TypedArray Ring Buffer for real-time IPA transcription and metrical matrices; `packages/phonetics-core`).
- **Interactive 2D/3D Phonetic Visualizers _(Planned)_:** Event-delegated D3 SVG phoneme grids (`packages/visualizer-2d`) and lazy-loaded TresJS / Three.js WebGL topologies (`packages/visualizer-3d`) driven by governed **Protocol Buffers** (`packages/data-contracts`).
- **Cloud API & Offline Analytics _(Scaffolding in progress)_:** Async **FastAPI** + **PostgreSQL 16** persistence (`apps/api-server`) and a multiprocessing **NumPy** analytics pipeline (`packages/analytics-pipeline`) with optimistic concurrency control.

---

## Repository Layout

```text
poetry-platform/
├── AGENTS.md                       # Engineering rules, workflow chains (§2), agent lockstep (§9)
├── architecture.md                 # Target product architecture & boundary decision framework
├── CONTEXT.md                      # Canonical domain glossary
├── Dockerfile.dev                  # SHA256-verified workstation image (OpenCode 2.6.1, Node 24, Python, Rust)
├── docker-compose.yml              # Canonical poetry-dev + poetry-postgres stack (+ Podman/WSL overlays)
├── Makefile                        # Lifecycle orchestration and verification gate targets
├── .opencode/                      # Native V2 configs, custom governance plugins, skills, memory shelf
├── .sdd/                           # Module-level Software Design Documents & ADRs
├── openspec/                       # Socratic feature specifications (proposal / design / tasks)
├── knowledge/                      # Air-gapped research conspects, analyses & model-registry.yaml
├── scripts/                        # Gate validators, container engine adapter, tickets CLI & Bats tests
├── docs/                           # Onboarding, Docker/Podman guide, operational maps & DIA ticket ledger
├── apps/                           # author-studio (Vue 3 / Quasar) & api-server (FastAPI)
└── packages/                       # editor-engine, phonetics-core, data-contracts, visualizers, analytics
```

## Documentation Index

- **[Onboarding Guide](docs/onboarding.md)** — layered walkthrough of the OpenCode V2 architecture, agent permissions, skills, and TDD loop.
- **[Container & Podman/WSL2 Guide](docs/docker-dev.md)** — volume persistence, UID/GID mapping, secrets mounting, and troubleshooting.
- **[OpenCode Infrastructure Map](docs/dev-infra-audit/opencode-infrastructure.md)** — Mermaid diagrams of runtime topology, plugin hooks, and V2 `policies` smoke tests.
- **[Worktree Conventions](docs/dev-infra-audit/worktree-conventions.md)** — parallel `coder` branch isolation, PR squash-merge flow, and cleanup CLI.
- **[Engineering Standards (`AGENTS.md`)](AGENTS.md)** — authoritative rules read by both human developers and AI agents.
