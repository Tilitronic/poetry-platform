# Software Design Documents (.sdd/)

Long-lived, module-level architecture decisions and design records
for the Poetry Platform monorepo.

## Purpose

.sdd/ documents capture **system-level architecture decisions** that:

- Outlive any single feature change
- Govern ALL features, not just one
- Must be consistent across changes
- Are written on rare, deliberate occasions

These are **not** feature specs — those live in `openspec/changes/`.

## Three-Layer Model

| Layer                   | Location                    | Owner | Lifecycle                            |
| ----------------------- | --------------------------- | ----- | ------------------------------------ |
| L0: Domain Vocabulary   | `CONTEXT.md` (root)         | owner | Lazily filled glossary (per session) |
| L1: System Architecture | `.sdd/` + `architecture.md` | owner | Long-lived (months/years)            |
| L2: Technical Specs     | `.tss/` (future)            | owner | Semi-stable                          |
| L3: Feature Specs       | `openspec/changes/`         | owner | Ephemeral (per change, archived)     |

## Conventions

- Each module or decision gets a numbered subdirectory
- Use ADR format for key decisions
- Cross-reference other .sdd/ documents where relevant
- Update via ADR lifecycle: proposed → accepted → deprecated → superseded

## Index

| Document                    | Summary                                                                  |
| --------------------------- | ------------------------------------------------------------------------ |
| `dev-infra/architecture.md` | Decisions about the dev container, its engine, the hooks and their tests |

The system architecture is the root `architecture.md`.
