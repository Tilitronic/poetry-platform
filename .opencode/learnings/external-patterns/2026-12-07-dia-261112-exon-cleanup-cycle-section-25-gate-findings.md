# Section 2.5 gate record: dead V1 plugin code, V2 config hygiene, and doc/prompt drift (DIA-261112-exon)

Ticket: DIA-261112-exon, DIA-261119-kq8x, DIA-261119-ud0v, DIA-261203-uwmi
Source: read-only ai-specialist section-2.5 gate
Date: 2026-12-07

---
## Scope

One combined cycle on branch migration/DIA-261112-exon at 40eb9b79, V2 container (poetry-dev-v2), oh-my-opencode-slim 3.0.7 on OpenCode 2.3.2. Three parts: (A) delete dead V1 plugin code, (B) V2 config hygiene, (C) doc and prompt drift.

## Verifier-confirmed baseline (same session)

- HEAD 40eb9b79, branch migration/DIA-261112-exon, porcelain empty, make test-config exit 0.
- Present: needs-input-observer.ts 1671 lines, lib/permission-fast-resolve.ts 216, preset-model-guard.ts 275, permission-ask-watchdog.ts 250, lib/bash-write-gate.ts 289.
- lsp appears exactly twice in opencode.jsonc: root key at :153 and orchestrator permission at :276.
- No dangling lane in .opencode/session/partial-results (newest 2026-11-20).

## Part A facts

- The ask-timeout replacement tier is live: permission-ask-watchdog.ts feature-detects typeof context.permission?.list === "function" && typeof context.permission?.reply === "function" at :66-71; the 2.3.2 ctx exposes permission { hook, list, get, reply, assert }, so detection passes. needs-input deletion creates NO protection gap (DIA-261119-ri5b evidence :36, :62-64).
- needs-input-observer.ts references: only importer of lib/permission-fast-resolve.ts (:67-72); comment-only mentions at delegation-observer.ts:51, :368, :1762 and lib/errors.ts:6-8; not in the plugin array; six suites under .opencode/plugins/__tests__/ (dia189, fast-resolve, per-permission-rows, platform-gate, reload-dedup, ticker-expiry).
- Script repairs owed by the needs-input deletion: scripts/verify-pre-push.sh:169-170 (dia189 toast leg, hard-fails every push under set -e); scripts/__tests__/verify-pre-push.bats:183-202, :204-230, :373-378; scripts/__tests__/batch-d-infra.test.mjs:709 (NOT :655 - that anchor in DIA-261119-ud0v is stale).
- preset-model-guard.ts: three suites (dia260918-t1, -t3, -t5) plus __tests__/helpers/preset-model-guard-fixture.mjs; ZERO script references; loads fine on 2.3.2 (51 attempts / 0 failures) but the env-preset auto-correction capability is an accepted loss (migration brief :107).
- lib/bash-write-gate.ts is RETAINED (DIA-261204-bnr2) and no deletion list touches it. It is absent from the validate-plugin-structure.sh:35-42 Gate A retained map, so its retention is not mechanically asserted - a candidate hardening, not this cycle.
- Guard reality: make test-config does NOT guard these deletions. The guards are pre-push, make test-harness (bun), and make test-shell.

## Part B facts

- Root "lsp": true (:152-153) is INERT on V2, not "on by default": V2 has no LSP subsystem - migrate-v1 states it "accepts and preserves lsp configuration, but it does not run language servers, expose LSP tools, or produce LSP diagnostics". The :152 comment is false on V2. Delete both lines.
- Orchestrator "lsp": "allow" (:276) is an ORPHAN: the V2 permissions actions table has no lsp action and states verbatim that "doom_loop and lsp are not current V2 Core permission actions". Unmatched allow is behavior-neutral.
- Same-class orphans deliberately NOT bundled (follow-up ticket): cancel_task :273, list :275, todowrite :279, coder doom_loop :347. todowrite needs a probe first.
- disable -> disabled: OPEN. Five disable-only entries at :161, :164, :172, :175, :178. It still works today via V2 in-memory normalization, but renaming inside a permission-carrying V1 entry would make V2 read the whole entry as V2 and drop V1 fields with warnings, turning restrictions into base-allow. Only the five disable-only entries are safe.
- disabled_agents IS accepted on 2.3.2 (OMO 3.0.7 full option reference: string[], default ["observer"], global not per-preset, removes agents from the roster). No per-agent fallback needed.
- skills.urls -> ordered skills array: OPEN, opencode.jsonc:700-702 is the empty V1 shape.
- mcp -> mcp.servers: OPEN, opencode.jsonc:707-724 (context7 carries enabled: true and timeout: 15000). V2 uses the INVERSE disabled field: renaming enabled: true to disabled: true would DISCONNECT context7. Timeout splits into { catalog, execution }.
- Not-work this cycle: ollama provider and models (:631-663), council seats, .opencode/tui.json deletion, scout entry (:177-179).

## Part C facts (doc and prompt drift)

- orchestrator_append.md routing-gate text is stale (:346-350, :368-370, :385): it claims a prior ai-specialist PARACRINE dispatch.started row in the same session. The live gate is lib/routing-gate.ts:163-201 hasPriorAiSpecialistGate reading the on-disk learnings corpus for a record whose header names the governing ticket and opens its Source with the ai-specialist lane; the journal row class died with ADR 16.
- AGENTS.md:28 still documents the retired DIA-063 weak/keyword correlation family as live. It was retired by DIA-261204-k6mf F5 (lib/ticket-gate.ts:8-9, :295-298). Live rule: a gated lane must resolve exactly one governing DIA id and it must name an OPEN ticket; escapes are the meta-task carve-out, a capability token, and the no-ticket-required lanes (ticket-gate.ts:113-126). CORRECTION 2026-12-09: only TWO escapes survive - the procedural carve-out (the literal `scripts/tickets new` invocation) and the no-ticket-required lanes; the capability-token escape and its `mint_capability` tool were retired in commit 59a06445 (`lib/capability.ts` deleted).
- Dead helper: delegation-observer.ts:144-154 parseTaskIdFromTaskOutput, sole call site :1572, unused text local :1568. On 2.3.2 the authoritative child id is result.metadata.sessionID.
- Stale probe 1: routing-order-gate.test.mjs:462 plus :469-477 assert a section-10 error prefix production can no longer emit; keep :460-468 and :478-482. Also fix the comment at lib/routing-gate.ts:250.
- Stale probe 2: validate-plugin-structure.bats fixtures :56-64, :109-110, :137, :157-158, :189, :235, :253 import retired exports (keywordsCorrelate, evaluateTicketCorrelation, isTicketGateBlocked, createRegistry, stallThresholdMinutes) and deleted libs. validate-plugin-structure.sh:73-74 likewise carries retired symbol names as vacuous prohibited_symbols.
- Prompt byte accounting: 40978 is the RESOLVED runtime surface measured live at e8169c36 (DIA-261119-ri5b:37, :65); 39893 is the composed static source (orchestrator.md 6136 + separator 2 + orchestrator_append.md 33755). The 1085 delta is OMO assembly glue (replacement md first, _append appended after, plus roster/displayName rewrites) plus any drift since e8169c36. Ruling: the resolved measurement is authoritative for what the model receives but is commit-scoped; the source pair is the controllable drift surface and is deliberately marker-gated, not byte-gated (check-orchestrator-prompt-drift.sh gates markers and structure only - keep it that way). Record the ruling in a DIA-261119-ri5b UPDATE block and re-measure the resolved surface at this cycle's merge point instead of carrying 40978 forward.

## Owed runtime probes (dev-v2 shell)

1. opencode mcp list - confirm context7 and gh_grep connect through the flat V1 mcp form on 2.3.2.
2. Roster check - confirm disabled_agents removes oracle/fixer/explorer/librarian on the live host.
3. Re-measure the resolved orchestrator prompt at the merge commit.
4. wc -c on orchestrator.md and orchestrator_append.md to confirm 6136 / 33755 / 39893.

## Sources (fetched 2026-12-07)

- https://opencode.ai/docs/config/
- https://opencode.ai/docs/permissions/
- https://opencode.ai/docs/agents/
- https://opencode.ai/docs/migrate-v1/
- https://opencode.ai/docs/mcp-servers/
- https://raw.githubusercontent.com/alvinunreal/oh-my-opencode-slim/v3.0.7/docs/configuration.md
---
