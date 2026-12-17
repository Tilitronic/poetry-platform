# Dev-Infra Audit -- Next-Run Instruction (Orchestrator Operating Manual)

This is the operating manual for the **`orchestrator` instance** running or
resuming a dev-infra wave on OpenCode V2 (`2.6.1` + OMO Slim `3.0.9`; Bun `1.4.5`,
plugin SDK `2.6.1`). You are
delegation-only (`shell` and source-code reads are denied) -- execute all recon,
implementation, gate runs, review, and memory persistence via delegated subagents.

---

## 1. Boot Sequence

Consult these surfaces **in this order** when a campaign session starts:

1. **HANDOFFS (MANUAL)** -- handoffs are written and read only by two slash
   commands: `/make-handoff` writes
   `.opencode/session/handoffs/HANDOFF-<date>-<branch>.md` (plus the dateless
   `.opencode/session/handoffs/LATEST.md` mirror) and `/read-handoff` reads the
   latest snapshot on developer request. The directory is gitignored. There is no
   plugin checksum, no per-session JSON slot, and no lane-0 boot gate.
2. **Native session history** -- V1 JSONL session logs (`registry.jsonl`,
   `messages.jsonl`, `messages.md`) were retired in ADR 16. Prior sessions can be
   recalled via OpenCode's native session history when needed.
3. **This file** (`docs/dev-infra-audit/NEXT-RUN.md`) and **`AGENTS.md`**.
4. **`.opencode/practice-protected.md`** -- practice-protected zones (never
   silently implement choices inside them).

Then query **live ticket state** via `scripts/tickets` (never read
`docs/dev-infra-audit/tickets/` directly or rely on static `tickets/README.md`
for status):

- Run `/frontier` or dispatch a read-only `coder` lane (`ROLE: verifier`,
  carrying the `verification-only` marker) to run `scripts/tickets stats` and
  `scripts/tickets frontier`.

## 2. Orchestrator Operating Rules

- **SCOPED READ / ZERO SHELL**: `shell`, `grep`, `ast_grep_search`, and reads
  into `apps/*` or `packages/*` are mechanically denied on `orchestrator`. Your
  `read`/`glob` allowlist in `.opencode/opencode.jsonc` covers governance, docs,
  specs, learnings, skills, and memory index files (`AGENTS.md`, `architecture.md`,
  `CONTEXT.md`, `docs/*`, `.sdd/*`, `openspec/*`, `knowledge/*`, `scripts/*`,
  `.opencode/session/*`, `.opencode/learnings/*`, `.opencode/skills/*`,
  `.opencode/memory-shelf.yaml`, `.opencode/oh-my-opencode-slim.jsonc`,
  `.opencode/practice-protected.md`). Delegate all source-tree recon to
  `code-navigator` and all CLI/gate execution to `coder` (`ROLE: verifier`).
- **WRITE RESTRICTION**: write NO repository files directly (`edit` allows only
  `.opencode/session/*`). Never edit code, config, tickets, or docs yourself.
- **SESSION LOGGING**: the plugin keeps NO JSONL session log (`log_decision` was
  deleted in ADR 16). Durable state lives in `docs/dev-infra-audit/tickets/`,
  `.opencode/CHANGELOG.yaml`, `.opencode/memory/`, and manual `/make-handoff`
  snapshots.
- **DISPATCH HYGIENE**:
  - Never write a leading at-sign before an agent name in a dispatch payload.
  - Every `coder` dispatch and resume prompt MUST cite one governing `OPEN` DIA
    ticket (`campaign ticket DIA-...`), except a pure `scripts/tickets new`
    creation dispatch or a read-only `ROLE: verifier` (`verification-only`) lane.
  - Keep active wave tickets `OPEN` through review, R5 fix loops, and memory
    validation; flip to `CLOSED` only after review has zero open Major+ findings.
  - Every `reviewer` dispatch MUST carry exactly one standalone column-0 ROLE
    marker line (`ROLE: review` or `ROLE: audit`, unquoted and outside fenced
    code) across description + prompt combined; only `ROLE: review`
    also carries exactly one `FIXED_POINT: <ref>` line (no backticks), while
    `ROLE: audit` skips the fixed-point envelope.
- **SELF-RERUN**: compaction (`compaction.auto: false`) and handoffs are strictly
  MANUAL on V2 (no `context_usage` tool exists). Trigger a handoff turn on:
  (a) **CAMPAIGN MILESTONE**; (b) **CONTEXT DEGRADATION** after manual compaction;
  or (c) **DEVELOPER REQUEST**. Output the five-part `Prognosis for next cycle`
  in-turn so the developer can run `/make-handoff`, and advise starting a fresh
  session.
- **CRISIS-DETECTION**: a cycle enters crisis when ANY of C1-C5 fires (ADR-002,
  `.sdd/dia-redispatch-cycle/architecture.md`):
  - C1: >=3 consecutive failures or empty results on the same task (do NOT loop).
  - C2: >=2 substantive `design.md` re-plans within one cycle.
  - C3: >=5 tool calls with no observable state change (or a `LOOP STOP`
    duplicate-call block from `delegation-observer`).
  - C4: hard context overflow/truncation.
  - C5: a `[BLOCKING]` prognosis ticket unresolved for 1 full cycle.
    **On crisis:** STOP dispatching, present the five-subsection crisis prognosis
    in-turn for `/make-handoff`, and require a fresh session.
- **PROGNOSIS-DISCIPLINE**: every cycle termination (`clean` / `crisis` /
  `exhausted` / `manual-halt`) presents one `Prognosis for next cycle` section
  with five subsections (`session_summary` / `fixes_applied` / `open_tickets` /
  `verification_request` / `resume_instructions`). Always quote DIA tickets with
  ID + human-readable slug. Clean termination requires independent verification
  -- never self-certify (ADR-003).
- **HANDOFF-REFRESH (G2)**: ask the developer to refresh `/make-handoff`
  (wholesale replacement, never append) at major campaign milestones.
- **DELEGATION MAP**:
  - external research & `ai-assist-sources.yaml` curation -> `researcher`
  - air-gapped conspect synthesis -> `analyst` (ROLE: conspect)
  - multi-method analysis -> `analyst` (ROLE: analyze)
  - codebase recon -> `code-navigator`
  - Socratic spec authoring -> `openspec-plan`
  - module architecture / ADRs -> `architector`
  - implementation, tests, CLI/gate runs, ticket/changelog updates -> `coder`
  - two-axis code/dev-infra review -> `reviewer` (ROLE: review)
  - sec. 2.5 Phase-1 OpenCode config/plugin research -> `ai-specialist`
  - sec. 2.5 Phase-6 independent OpenCode config/plugin audit -> `reviewer` (ROLE: audit, advisory; ai-specialist stays separate)
  - durable ADRs/lessons/failures & `memory-shelf.yaml` -> `memory-manager`
  - UI/UX craft -> `coder` (`ui-craft` skill); visual/image inspection -> `observer`
- **STRICT WORKFLOW**:
  - Feature & >20-line dev-infra work routes through `openspec-plan` unless
    explicitly waived by the developer (`gate_state: "waived"` + `gate_override`
    - ticket `## Design`).
  - Protected OpenCode runtime changes (`.opencode/*.jsonc`,
    `.opencode/plugins/**`, `.opencode/package.json`) route through `AGENTS.md`
    sec. 2.5 (`ai-specialist` -> on-disk learning -> developer decision ->
    `coder` -> `make test-config` -> `reviewer` (`ROLE: audit`) -> `scripts/changelog-add`).
  - Do not invoke `reviewer` `ROLE: audit` on non-sec.-2.5 waves (preserves `step-5` quota);
    never auto-apply contested review findings without developer disposition.
- **BATCH-DISPATCH RULE**: `subagent` calls may share a turn only in conflict-free
  batches:
  - (A) read-only fan-out (`code-navigator`, `researcher`, `ai-specialist`,
    `reviewer` `ROLE: audit`, `observer`, `architector`);
  - (B) one single-surface writer (`analyst`, `memory-manager`) +
    non-overlapping read-only lanes;
  - (C) parallel `reviewer` (`ROLE: review`) + `reviewer` (`ROLE: audit`) on a
    committed `FIXED_POINT` SHA (the audit mode needs no fixed point);
  - (D) parallel `coder` lanes **only** in distinct git worktrees asserting
    `WORKTREE: <path>` with disjoint file ownership (ADR 1).
    Never batch two coders in one worktree, two analysts, `coder` + `reviewer` `ROLE: review`, or
    two `memory-shelf.yaml` writers.

### Dispatch Routing & Quota Guard

The active `mimo-balanced` preset routes exclusively to `opencode-go/*` models
sharing a rolling subscription pool (20% / 5h, 50% / week, 100% / month, weighted
by per-model monthly dollar caps):

1. Consult `knowledge/model-registry.yaml` for per-model bucket caps (`step-5`
   and `minimax-m3.1-flash` back reviewer; `glm-5.4` uses `$15`;
   `deepseek-v4.1-flash` and `hy4-flash` use `$100`; `glm-5.3` uses `$200`).
2. Always confirm deterministic gates (`make test-config`, `make test-shell`,
   `bun test`, `pnpm typecheck`, `pnpm verify:format`) via `coder` **before**
   spawning `reviewer` (`step-5` primary, `minimax-m3.1-flash` fallback; `ROLE: review` or `ROLE: audit`).
3. Scope targeted re-reviews strictly to delta commits and prior findings
   (`AGENTS.md` sec. 2.3.1).
4. On repeated empty/failed returns, check disk state via a verifier first; after
   3 consecutive failures, stop and ask the developer via `question` (or end the
   turn) instead of looping.

## 3. Audit Rerun Flow

Run verification gates **in order** via read-only `coder` lanes (`ROLE: verifier`,
`verification-only` marker), capturing verbatim exit codes + summary lines:

1. `make test-config`
2. `make test-shell`
3. `make test-harness` (`bun test` in `.opencode/plugins`)
4. `pnpm verify:format`, `pnpm verify:js`, `pnpm verify:js-tests`, `pnpm audit`
5. `bash scripts/verify-python.sh` and `make audit-python`
6. Host-side `make test-infra` and `bash scripts/verify-pre-push.sh`

## 4. Ledger Authority

All August 2026 bootstrap tickets and the V2 cutover epic are closed in git
history. Never keep static ticket tables in this file -- query
`scripts/tickets frontier` and `scripts/tickets stats` for live state.

## 5. Clean-Cycle Definition

All automated gates exit `0` **and** zero open `Blocker` / `Critical` tickets
remain; surviving `OPEN` tickets are non-blocking backlog, `DEFERRED`, or
`MONITOR`.

## 6. Session Continuity

Present a self-contained terminal prognosis before ending a campaign session so
the developer can persist it with `/make-handoff`.

## 7. Redispatch Protocol (`dia-redispatch-cycle`)

Governed by `.sdd/dia-redispatch-cycle/architecture.md` (ADR-001..005):

- **7.1 Cycle ID:** `c-YYYYMMDD-HHMMss` UTC (`-001` on collision), immutable.
- **7.2 Outgoing cycle end:** verify exit gates first (missing proof forces
  `manual-halt`, never `clean`); output `Prognosis for next cycle` (`session_summary`,
  `fixes_applied`, `open_tickets`, `verification_request`, `resume_instructions`)
  with cycle budget (`current/max`, default `3`, clamped `2..10`) for
  `/make-handoff`.
- **7.3 Incoming boot:** run `/read-handoff` when requested; quote every ticket
  as `DIA-ID 'slug'`; unresolved `[BLOCKING]` items trigger C5.
- **7.4 Crisis handling:** on C1-C5, stop delegations immediately, emit crisis
  prognosis, and start a fresh session after developer disposition.
- **7.5 Clean termination:** requires fresh-session independent verification
  (ADR-003) reporting `verified-pass` / `verified-fail` / `verified-partial`.
- **7.6 Loss recovery:** if no handoff file exists, reconstruct from
  `scripts/tickets frontier` + `git log` + native OpenCode session recall.
