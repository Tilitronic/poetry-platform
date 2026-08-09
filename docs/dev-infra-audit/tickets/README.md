# Dev-Infra Audit — Ticket Ledger

Ledger of all dev-infra audit tickets. Each row points to the ticket file, which
carries the full detail (description, verification, fix, re-verify evidence).

> RULE — ARCHIVE COMPLETED TICKETS (effective 2026-08-09): a ticket whose
> status is VERIFIED or CLOSED (and has not been reopened within 1 cycle)
> moves to `tickets/archive/` — renamed `DIA-<NNN>-<slug>.md`, kept forever
> (never deleted; git history preserves prior states). OPEN / DONE / BLOCKED /
> DEFERRED tickets stay in the main ledger. On closing a ticket: flip status,
> update counts, `git mv` to archive/, and re-point the index link.

## Index

| ID      | Title                                                                                           | Area            | Severity | Status   | Ticket file                    |
| ------- | ----------------------------------------------------------------------------------------------- | --------------- | -------- | -------- | ------------------------------ |
| DIA-045 | OpenCode config drift backlog (ai-specialist review 2026-08-04, findings F6–F21)                | opencode-config | Medium   | CLOSED   | [DIA-045-opencode-config-drift-backlog.md](archive/DIA-045-opencode-config-drift-backlog.md) |
| DIA-050 | .mise.toml ↔ Dockerfile.dev pin-sync gap (DIA-045 F15)                                          | dev-infra       | Low      | CLOSED   | [DIA-050-mise-dockerfile-pin-sync.md](archive/DIA-050-mise-dockerfile-pin-sync.md) |
| DIA-051 | Raw JSONL telemetry leak into human chat UI (messages.jsonl sidecar)                            | opencode-config | Medium   | CLOSED   | [DIA-051-raw-jsonl-telemetry-leak.md](archive/DIA-051-raw-jsonl-telemetry-leak.md) |
| DIA-052 | Skill dup cleanup + two-tier dup detection in validate-skills.sh (5 dirs)                       | scripts         | Major    | DONE     | [DIA-052-skill-dup-cleanup.md](DIA-052-skill-dup-cleanup.md) |
| DIA-053 | @ai-auditor 4-source registration + @ai-specialist docs-only narrowing                          | opencode-config | Medium   | DONE     | [DIA-053-ai-auditor-registration-narrowing.md](DIA-053-ai-auditor-registration-narrowing.md) |
| DIA-054 | NEXT-RUN.md §2 council budget guard (COUNCIL-BUDGET-GUARD)                                      | docs            | Medium   | DONE     | [DIA-054-council-budget-guard.md](DIA-054-council-budget-guard.md) |
| DIA-055 | Write-capable token_export exposed to all subagents (permission default-allow)                  | opencode-config | Medium   | CLOSED   | [DIA-055-token-export-default-allow.md](archive/DIA-055-token-export-default-allow.md) |
| DIA-056 | @ai-auditor subagent token-tool stacking loop (session error, cancelled)                        | opencode-config | Medium   | CLOSED   | [DIA-056-ai-auditor-token-tool-loop.md](archive/DIA-056-ai-auditor-token-tool-loop.md) |
| DIA-057 | Knowledge-workflow violation — conspect not created on research request (2026-08-06)            | docs            | Low      | VERIFIED | [DIA-057-knowledge-workflow-violation.md](archive/DIA-057-knowledge-workflow-violation.md) |
| DIA-058 | Research persistence gap — PERSISTENCE_RECOMMENDED flag auto-ignored by orchestrator            | docs            | Medium   | VERIFIED | [DIA-058-research-persistence-gap.md](archive/DIA-058-research-persistence-gap.md) |
| DIA-059 | §10 gate plugin not activated — silent failure on .opencode edits                               | opencode-config | Blocker  | VERIFIED | [DIA-059-section10-gate-plugin-inactive.md](archive/DIA-059-section10-gate-plugin-inactive.md) |
| DIA-060 | Orchestrator read scope missing tickets directory                                               | opencode-config | Blocker  | VERIFIED | [DIA-060-orchestrator-read-scope-tickets.md](archive/DIA-060-orchestrator-read-scope-tickets.md) |
| DIA-061 | Orchestrator fails to produce handoff files autonomously — core mechanism not triggered         | opencode-config | Blocker  | VERIFIED | [DIA-061-handoff-file-autonomy.md](archive/DIA-061-handoff-file-autonomy.md) |
| DIA-062 | Orchestrator running on deepseek-v4-pro instead of deepseek-v4-flash — model misconfiguration   | opencode-config | Blocker  | VERIFIED | [DIA-062-orchestrator-model-misconfig.md](archive/DIA-062-orchestrator-model-misconfig.md) |
| DIA-063 | Orchestrator starts §10 work without creating a ticket first — ticket-creation gate not enforced | opencode-config | Blocker  | OPEN     | [DIA-063-orchestrator-ticket-creation-gate.md](DIA-063-orchestrator-ticket-creation-gate.md) |
| DIA-064 | cebula preset models reverted flash→pro in commit 2e0c4f3e — restore pre-commit all-flash state | opencode-config | Critical | VERIFIED | [DIA-064-cebula-preset-models-reverted.md](archive/DIA-064-cebula-preset-models-reverted.md) |
| DIA-066 | Tool-coverage audit script — surface unlisted default-allow tools                               | scripts         | Low      | VERIFIED | [DIA-066-tool-coverage-audit-script.md](archive/DIA-066-tool-coverage-audit-script.md) |
| DIA-067 | Docker dev-tool access gap — agents cannot invoke trafilatura (blocks res003 persistence)       | docker          | Blocker  | VERIFIED | [DIA-067-docker-trafilatura-access.md](archive/DIA-067-docker-trafilatura-access.md) |
| DIA-068 | delegation-observer persistence trigger never fires — state-check regex format mismatch         | opencode-config | Major    | VERIFIED | [DIA-068-persistence-trigger-format.md](archive/DIA-068-persistence-trigger-format.md) |
| DIA-069 | opencode-telemetry registerCommands() rewrites command docs with literal $HOME paths            | opencode-config | Major    | CLOSED   | [DIA-069-telemetry-register-commands-home.md](archive/DIA-069-telemetry-register-commands-home.md) |
| DIA-070 | Telemetry plugin P2/P4 re-entrancy guard gaps (DIA-056(b) residuals)                            | opencode-config | Medium   | CLOSED   | [DIA-070-telemetry-reentrancy-guards.md](archive/DIA-070-telemetry-reentrancy-guards.md) |
| DIA-071 | make test-infra/test-shell exit 2 — host check-host-lsp gate fails                              | dev-infra       | Low      | OPEN     | [DIA-071-host-lsp-gate-exit-2.md](DIA-071-host-lsp-gate-exit-2.md) |
| DIA-072 | researcher returns unarchived facts: 4/16 sources failed to persist during conspect Phase A       | docs            | Medium   | CLOSED   | [DIA-072-source-archival-fallback.md](archive/DIA-072-source-archival-fallback.md) |
| DIA-073 | Investigate handoff coordination for parallel OpenCode sessions via session IDs                   | docs            | Medium   | CLOSED   | [DIA-073-handoff-parallel-coordination.md](archive/DIA-073-handoff-parallel-coordination.md) |
| DIA-074 | Ticket filenames lack human-readable descriptors — orchestrator ticket references are opaque to the developer | docs | Medium | CLOSED | [DIA-074-ticket-human-readable-names.md](DIA-074-ticket-human-readable-names.md) |

## Status summary

| Severity | Count |
| -------- | ----- |
| Blocker  | 6     |
| Critical | 1     |
| Major    | 3     |
| Medium   | 11    |
| Minor    | 0     |
| Low      | 4     |
| Info     | 0     |

| Status      | Count |
| ----------- | ----- |
| OPEN        | 2     |
| DONE        | 3     |
| VALIDATE    | 0     |
| E2E         | 0     |
| DEFERRED    | 0     |
| MONITOR     | 0     |
| FIXED       | 0     |
| IMPLEMENTED | 0     |
| VERIFIED    | 10    |
| CLOSED      | 10    |
| BLOCKED     | 0     |

## How to add a ticket

1. Copy `_TEMPLATE.md` → `DIA-<NNN>-<slug>.md` (YAML frontmatter format; slug =
   short kebab-case title, e.g. `DIA-072-source-archival-fallback.md`).
2. Fill all fields; `Fix` and `Re-verify` stay blank with a "fill at fix time /
   re-verify time" note until the work happens.
3. Add a row to the index table above with matching Severity and Status.
4. Update the status summary counts.
