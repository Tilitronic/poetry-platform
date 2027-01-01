# Poetry Platform

A poetry-writing platform: a pnpm/Turborepo monorepo in TypeScript and Python. Overview: `README.md`.

## Read before changing code

1. `architecture.md`: system boundaries, data flow and decisions. It is authoritative.
2. `CONTEXT.md`: domain terms; use them in names.
3. `openspec/`: feature specifications; `.sdd/dev-infra/`: container and build design.
4. The module's `CLAUDE.md` or `AGENTS.md` for work in an app or package.

Design drives code. If a module has no design document, say so before implementing.
`architecture.md` describes the target: many of its parts are not built yet.

## Rules

- Keep modules decoupled, each with one responsibility and testable in isolation.
- No global state, no `new` of dependencies inside business logic; pass dependencies in.
- Before writing new code: is it needed at all; does this repo, the standard library, the platform or an
  installed dependency already do it?
- A deliberate shortcut carries a comment `ponytail: <its limit>, <when to revisit>`; the list is `docs/PONYTAIL-DEBT.md`.
- Generated files (`**/generated/`) are changed through their generator only.
- The repository is public: no keys, private paths or personal data in code, documents or tasks.
- The owner writes feature proposals and decides architecture and TDD edge cases: ask guiding questions there.

## Scientific grade and code style

- Make every value in a data product traceable to its source, version and licence.
- Stop with an error on unexpected input, and keep each rejected record with its reason.
- Give every linguistic rule and numeric threshold its source, or call it arbitrary.
- Write code a person can read top to bottom, as the book _Eloquent JavaScript_ teaches, in every language here.
- Name things in the words of the subject, keep one level of detail per function, and let comments say why.
- Prefer functions without side effects; read and write files only at the edges of a module.

## Checks

| What                          | Command                                                        | Where                                                                 |
| ----------------------------- | -------------------------------------------------------------- | --------------------------------------------------------------------- |
| Changed files and types       | `make verify-fast`                                             | host                                                                  |
| Format, lint, types, JS tests | `pnpm verify:format && pnpm verify:js && pnpm verify:js-tests` | host or container                                                     |
| Python lint and tests         | `pnpm verify:python`                                           | host or container                                                     |
| Shell scripts                 | `make test-shell`                                              | host                                                                  |
| Containers end to end         | `make test-infra`                                              | host; builds the image and starts the containers, even with `make -n` |

- Turborepo replays cached results, even over a broken install: add `--force` before reporting a pass.
- Only the root `node_modules` is a container volume. An install on the host or in the container can break the other.

Git hooks run in the `poetry-dev` container: start it with `make up` before a commit or push. Never use `--no-verify`.
Containers, secrets and troubleshooting: `docs/docker-dev.md`.

<!-- BACKLOG.MD GUIDELINES START -->
<!-- backlog.md-instructions-version: 2.0.0 -->

## Backlog.md

This project uses Backlog.md for tasks (plans, acceptance criteria, Q&A), drafts, milestones, docs and project decisions.

- `backlog agent-instructions` — Start here for Backlog work.
- `backlog <command> --help` — Commands and options (record changes via CLI only).
<!-- BACKLOG.MD GUIDELINES END -->
