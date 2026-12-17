# Dev-Infra Audit -- Campaign Overview

Repo root: `/workspace` (inside canonical `poetry-dev` container)
Ledger: `docs/dev-infra-audit/tickets/` (queried via `scripts/tickets`)

## Purpose

A **multi-loop dev-infra audit** that systematically verifies and hardens developer
and AI-agent infrastructure across the repository:

1. **Inventory** -- capture the measured state of the infrastructure (`inventory.md`)
   and operational runtime map (`opencode-infrastructure.md`).
2. **Vertical test per surface** -- run deterministic automated gates and capture
   verbatim exit codes and summary lines.
3. **Fix** -- resolve defects via the governed workflow (`AGENTS.md` sec. 2.3-2.5:
   spec / gate -> RED `test-author` -> GREEN `implementer` -> `reviewer` (ROLE: review | audit)
   -> R5 fix loop -> `memory-manager`).
4. **Re-verify until 1 clean cycle** -- repeat verification until every automated gate
   exits `0` and zero open `Blocker` / `Critical` defects remain.

## Status Legend

| Status     | Meaning                                                                                      |
| ---------- | -------------------------------------------------------------------------------------------- |
| `OPEN`     | Ticket accepted; work not started or currently in progress.                                  |
| `FIXED`    | Fix implemented and committed; independent re-verification pending.                          |
| `VERIFIED` | Fix re-verified on a clean gate run with durable evidence recorded.                          |
| `CLOSED`   | Terminal completed/superseded/won't-fix state with commit SHA, `path:line`, or ADR evidence. |
| `DEFERRED` | Explicitly postponed by developer decision.                                                  |
| `MONITOR`  | Under observation; no immediate code mutation scheduled.                                     |
| `BLOCKED`  | Waiting on `blocked_by` dependency or explicit owner decision.                               |

Transitions: `OPEN -> FIXED -> VERIFIED -> CLOSED`, or `OPEN -> CLOSED` directly once
in-wave gates and review complete with recorded evidence. Legacy terminal aliases
(`DONE`, `COMPLETE`, `IMPLEMENTED`) normalize to `CLOSED`.

## Loop Protocol

1. **Baseline** -- execute automated gates and record verbatim results:
   - `make test-config` (OpenCode V2 JSONC, skills, lockstep, drift, shelf, changelog, plugin structure)
   - `make test-shell` (pin-sync, host tool probes, `bash -n`, Bats suites)
   - `make test-harness` (`bun test` across `.opencode/plugins/__tests__/`)
   - `pnpm verify` (`verify:format`, `verify:js`, `verify:js-tests`, `verify:python`)
   - `make test-infra` (host-side container smoke, Xvfb, `:9000` HTTP probe, harness, Python)
2. **Triage** -- create or update tickets exclusively via `scripts/tickets` (never
   hand-edit `tickets/README.md`).
3. **Fix wave** -- follow strict RED -> GREEN `coder` instance separation, and keep
   active wave tickets `OPEN` until review and all R5 fix loops finish.
4. **Re-verify & close** -- confirm all gates exit `0`, close verified tickets with
   commit/`path:line` evidence, run `scripts/tickets rollup`, and verify two-pass
   Prettier convergence (`pnpm verify:format`).

## Clean Cycle Definition

- **Every automated gate exits 0** (`make test-config`, `make test-shell`,
  `make test-harness`, `pnpm verify`, and host `make test-infra` /
  `scripts/verify-pre-push.sh`).
- **Zero open `Blocker` or `Critical` tickets** remain unaddressed in active scope.

## Campaign Artifacts

| Artifact                     | Content                                                                                    |
| ---------------------------- | ------------------------------------------------------------------------------------------ |
| `inventory.md`               | Measured V2 dev-infrastructure inventory with provenance labels.                           |
| `opencode-infrastructure.md` | Operational V2 diagrams (topology, plugins, sec. 2.5 flow, gates) + `policies` smoke test. |
| `NEXT-RUN.md`                | Orchestrator operating manual, quota guard, and multi-cycle redispatch protocol.           |
| `tickets/_TEMPLATE.md`       | Canonical ticket frontmatter and section template.                                         |
| `tickets/DIA-*.md`           | Individual ticket files (`DIA-001..234` + datetime `DIA-YYMMDD-XXXX`).                     |
| `tickets/README.md`          | Generated rollup index (`scripts/tickets rollup`).                                         |

## Severity Guide

- **Blocker** -- environment, gate, or containment cannot run; blocks dependent work.
- **Critical** -- security exposure, silent fail-open gate, or data-loss hazard.
- **High / Major** -- missing enforcement gate, functional defect, or major drift.
- **Medium** -- bounded workflow, tooling, or test-coverage improvement.
- **Minor / Low / Info** -- hygiene, docs, or non-blocking observation.

## Current State & Live Queries

The August 2026 bootstrap audit and the December 2026 OpenCode `2.3.2` / OMO Slim
`3.0.7` V2 cutover (PR #4, tag `opencode-v2-irreversible`) are complete.

Do not rely on static prose counts; query live ledger state via `scripts/tickets`:

```bash
scripts/tickets stats                  # live counts by status and severity
scripts/tickets frontier               # unblocked OPEN tickets
scripts/tickets list --status OPEN     # active backlog
scripts/tickets show <DIA-ID>          # single ticket details
scripts/tickets rollup --check         # verify README rollup sync
```
