# Poetry Platform

![Stack](https://img.shields.io/badge/stack-TypeScript_%7C_Python-3178C6?style=flat-square)
![App](https://img.shields.io/badge/app-Vue_3_%7C_FastAPI_%7C_PostgreSQL_16-42b883?style=flat-square)
![Container](https://img.shields.io/badge/dev_env-Docker_%7C_Podman-2496ED?style=flat-square)

A containerized full-stack poetry-writing monorepo built with TypeScript and Python.
Development and automated checks run in one reproducible Docker or Podman dev container paired with PostgreSQL 16.

**Workspace technologies:**

- Frontend: Vue 3, Quasar 2, Vite, TypeScript, Pinia.
- Editor and state: CodeMirror 6, Signia.
- Data contracts: FlatBuffers (TypeScript and Python), JSON Schema with Ajv.
- Visualization: D3, Three.js.
- Backend and storage: Python, FastAPI, asyncpg/SQLAlchemy, PostgreSQL 16.
- Monorepo: pnpm workspaces, Turborepo.

**Container tooling:** Bun 1.4.5, Trafilatura 2.4.0, Node 24.18.0, pnpm 10.33.0, Docker or Podman.

## Checks

| Command            | What it verifies                                      |
| ------------------ | ----------------------------------------------------- |
| `make verify-fast` | Prettier on changed files and the workspace typecheck |
| `pnpm verify`      | Format, lint, types, JavaScript and Python tests      |
| `make test-shell`  | Bats tests of the container, hook and build scripts   |
| `make test-infra`  | Image build, container smoke test and Python tests    |

## Repository Layout and Quick Start

```text
.
|-- architecture.md    # Product architecture and boundary decisions
|-- CONTEXT.md         # Domain glossary
|-- AGENTS.md          # Engineering rules
|-- apps/              # author-studio web app and api-server
|-- packages/          # Editor, phonetics, contracts, visualizers, analytics
|-- scripts/           # Container, hook and build scripts with their tests
|-- docs/              # Onboarding, dev environment, and infrastructure maps
|-- openspec/          # Feature specifications and change proposals
|-- knowledge/         # Research reports and source syntheses
|-- backlog/           # Task board (Backlog.md)
`-- .sdd/              # Design of the dev environment
```

Documentation:

- [Onboarding guide](docs/onboarding.md): packages, commands and first start.
- [Container and dev environment guide](docs/docker-dev.md): Docker and Podman usage, secrets, and troubleshooting.
- [Product architecture](architecture.md): system boundaries and data flow.
- [Engineering rules](AGENTS.md): rules for changes and checks.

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

# Start the editor on http://localhost:9000
make dev

# Run verification gates
make verify-fast
make test-shell
```

The container guide covers environment overrides, host UID/GID mapping, and WSL setup.
