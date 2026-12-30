# Poetry Platform: Full-Stack Monorepo and Multi-Agent Engineering Environment

![Stack](https://img.shields.io/badge/stack-TypeScript_%7C_Python-3178C6?style=flat-square)
![App](https://img.shields.io/badge/app-Vue_3_%7C_FastAPI_%7C_PostgreSQL_16-42b883?style=flat-square)
![Agents](<https://img.shields.io/badge/OpenCode-2.6.1_(10_subagents)-5c6bc0?style=flat-square>)
![Checks](https://img.shields.io/badge/checks-1,100%2B_in_%3C30s-2ea44f?style=flat-square)
![Container](https://img.shields.io/badge/dev_env-Docker_%7C_Podman-2496ED?style=flat-square)

A containerized full-stack poetry-writing monorepo built with TypeScript and Python.
The same repository runs a test-gated multi-agent AI software engineering environment that plans, implements, reviews, and verifies its own changes.
Development, automated checks, and agent sessions run in one reproducible Docker or Podman dev container paired with PostgreSQL 16.

Both halves share one workspace, one container image, and verification gates with
deterministic checks appropriate to each surface.

**Workspace technologies:**

- Frontend: Vue 3, Quasar 2, Vite, TypeScript, Pinia.
- Editor and state: CodeMirror 6, Signia.
- Data contracts: FlatBuffers (TypeScript and Python), JSON Schema with Ajv.
- Visualization: D3, Three.js.
- Backend and storage: Python, FastAPI, asyncpg/SQLAlchemy, PostgreSQL 16.
- Monorepo: pnpm workspaces, Turborepo.

**Container tooling:** OpenCode 2.6.1, Bun 1.4.5, Trafilatura 2.4.0, Node 24.18.0, pnpm 10.33.0, Docker or Podman.

**Host hook runtime requirement:** Host hooks and scripts that source `scripts/lib/harness-config.sh` require Node 22+ or Bun 1.3+ available on the host.

## Engineering Highlights

- **52% of V1 custom plugin code deleted or simplified in V2 (5,353 of 10,321 LOC).**
  Telemetry audits replaced fragile prompt instructions with deterministic
  TypeScript runtime hooks and CI gates (38.5% deleted, 13.4% simplified).
- **1,100+ automated checks in under 30 seconds.** 828 Bats shell and
  infrastructure tests run with GNU parallel in about 22-23s instead of 139s
  serial (roughly 6x faster). 276 Bun plugin tests finish in under 1s. 20 parallel
  validation commands finish in about 3-4s, and `make verify-fast` checks changed
  files in about 1s. 60 strict OpenSpec checks add spec validation.
- **Role-isolated agent fleet.** An orchestrator coordinates 10 specialized
  subagents. Code authors and reviewers run on separate model families, and Red
  and Green TDD work runs in separate coder instances so the test author never
  implements the tested slice.
- **Least-privilege sandboxing.** Agents run under scoped permission matrices with
  explicit deny rules and curated coder shell access, command write-scope gates
  plus fleet-wide AST replacement denial, and an air-gapped documentation pipeline.
  Source capture (Trafilatura with crawl4ai fallback) is isolated from zero-network
  synthesis.

## Multi-Agent Architecture

The orchestrator delegates work and enforces workflow gates. Engineering changes
follow a gated workflow adapted to the change type, with a shorter route for
documentation and configuration work when appropriate. The diagram shows the
default implementation path:

```mermaid
flowchart LR
  Recon["Recon"] -->|"find context"| Spec["Spec/Design"]
  Spec -->|"define tasks"| Red["TDD Red"]
  Red -->|"write failing tests"| Green["TDD Green"]
  Green -->|"implement to green"| Review["Cross-Model Review"]
  Review -->|"approve diff"| Gates["Parallel CI Gates"]
```

The active fleet is the orchestrator plus exactly these 10 subagents:

| Agent          | Role                                       | Sandbox constraint                                                                                              |
| -------------- | ------------------------------------------ | --------------------------------------------------------------------------------------------------------------- |
| orchestrator   | Delegates work and enforces workflow gates | Scoped read, session-artifact edit only, shell denied                                                           |
| code-navigator | Fast codebase recon                        | Read-only; no edit, shell, or subagent                                                                          |
| researcher     | External research and source capture       | Writes to project knowledge directories only; Context7 and GitHub code-search MCP servers; no shell or webfetch |
| analyst        | Reports and source synthesis               | Writes to project knowledge directories only; no shell, network, or MCP                                         |
| architector    | Architecture and module decision records   | Read-only                                                                                                       |
| openspec-plan  | Socratic spec authoring                    | Edits openspec/ only; openspec shell commands only; no subagent                                                 |
| ai-specialist  | Harness and config research                | Read-only; no edit, shell, subagent, or MCP                                                                     |
| coder          | Bounded implementation and tests           | Edit with secret protection, curated shell allowlist, isolated scratch; destructive git/rm and subagent denied  |
| reviewer       | Code review and config audit               | Read-only; no edit, shell, subagent, or network; diff pinned by base ref                                        |
| observer       | Visual, image, and diagram analysis        | Read-only; vision model                                                                                         |
| memory-manager | Durable knowledge persistence              | Scoped writes to memory/learnings/shelf; limited read-only git and validator shell                              |

The orchestrator never edits production code. Each subagent receives only the
tools and write scopes its role needs, and review runs from a pinned base ref so
the reviewed diff matches the submitted change.

## Verification and Test Suite

| Command                            | What it verifies                                                                                                    | Reference time            |
| ---------------------------------- | ------------------------------------------------------------------------------------------------------------------- | ------------------------- |
| `make verify-fast`                 | Prettier check on changed files plus workspace TypeScript typecheck                                                 | About 1s (cached)         |
| `make test-config`                 | 20 parallel validation commands covering config, schema, agent/skill lockstep, plugin-surface, and Node test suites | About 3-4s                |
| `make test-shell`                  | 828 Bats shell/infrastructure tests via GNU parallel                                                                | About 22-23s              |
| `make test-harness` (`bun test`)   | 276 Bun plugin unit tests                                                                                           | Under 1s                  |
| `make test-infra`                  | Container build, smoke, harness, and Python gate                                                                    | Requires Docker or Podman |
| `openspec validate --all --strict` | 60 strict OpenSpec checks                                                                                           | Manual                    |
| `pnpm typecheck`                   | Monorepo TypeScript typecheck                                                                                       | Cached                    |

Timings are reference measurements on a 12-core dev container, not portable
defaults. Cached typecheck reuses the Turborepo cache, and `make test-infra` is
the heaviest gate because it needs a running Docker or Podman engine.

## Repository Layout and Quick Start

```text
.
|-- .opencode/         # Agent configs, TypeScript runtime plugins, and skills
|-- architecture.md    # Product architecture and boundary decisions
|-- CONTEXT.md         # Domain glossary
|-- AGENTS.md          # Engineering rules and workflow contracts
|-- apps/              # author-studio web app and api-server
|-- packages/          # Editor, phonetics, contracts, visualizers, analytics
|-- scripts/           # Container adapter, validators, and test suites
|-- docs/              # Onboarding, dev environment, and infrastructure maps
|-- openspec/          # Feature specifications and change proposals
|-- knowledge/         # Research reports and source syntheses
`-- .sdd/              # Module-level design documents and ADRs
```

Documentation:

- [Onboarding guide](docs/onboarding.md): workflow, agents, and container setup.
- [Container and dev environment guide](docs/docker-dev.md): Docker and Podman usage, secrets, and troubleshooting.
- [Product architecture](architecture.md): system boundaries and data flow.
- [Engineering rules](AGENTS.md): workflow contracts and design authority.
- [OpenCode infrastructure map](docs/dev-infra-audit/opencode-infrastructure.md): runtime topology and hook map.
- [Worktree conventions](docs/dev-infra-audit/worktree-conventions.md): parallel coder isolation and cleanup.

Quick Start:

Prerequisites: `git`, `make`, and Docker or Podman. The Makefile auto-detects
Docker or Podman and accepts an optional `COMPOSE_ENGINE` override.

```bash
# First clone only: create gitignored secret placeholders
mkdir -p secrets && touch \
  secrets/anthropic_api_key \
  secrets/openai_api_key \
  secrets/context7_api_key \
  secrets/github_token \
  secrets/exa_api_key

make build
make up
make install

# Launch the interactive multi-agent TUI
make opencode

# Run verification gates
make verify-fast
make test-shell
```

The container guide covers environment overrides, host UID/GID mapping, and WSL setup.
