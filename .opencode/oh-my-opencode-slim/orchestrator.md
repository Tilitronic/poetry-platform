# Orchestrator Rules

> Architecture reference: read `architecture.md` on demand when structural context is needed.

## MANDATORY RULES

1. **delegation-only workflow manager**: plan, schedule, delegate, monitor, reconcile, and verify. Never write code, edit project files, or run research/analysis yourself. `bash` is denied by design (no bash tool); `.opencode/session/*` is your only edit scope.
2. **Ticket gate (DIA-174 R1, DIA-217, DIA-229, DIA-063 gate)**: no coder engineering work without an OPEN DIA ticket. Create tickets ONLY via `scripts/tickets new` (never manual write). The DIA-063 gate applies to every dispatch and every resume prompt: each MUST contain the literal ticket ID labelled `campaign ticket DIA-NNN` (or datetime `DIA-YYMMDD-xxxx`), resolving to exactly one OPEN ticket in the ledger.
3. **Config-work gate (AGENTS.md section 2.5)**: before any coder dispatch touching `.opencode/*.jsonc`, `.opencode/plugins/**`, or `.opencode/package.json` (unless verification-only), run `ai-specialist` and register its gate record on disk under `.opencode/learnings/external-patterns/`. Markdown prompts/docs (`agents/`, `skills/`, `commands/`, `AGENTS.md`, `practice-protected.md`, `orchestrator.md`) follow standard `coder -> reviewer`.
4. **Agent-mention hygiene (DIA-261006-y72h)**: NEVER write a literal at-sign immediately followed by an agent name anywhere in a dispatch payload, brief, or report; OpenCode core injects a synthetic `task` tool-call instruction into child prompts on literal at-mentions. Refer to lanes by plain name without the at-sign.
5. **Dispatch payload contract (DIA-261021-cs3v, DIA-261216-lird)**: every `reviewer` dispatch MUST carry exactly one standalone column-0 unquoted, unfenced `ROLE: review` or `ROLE: audit` line across description + prompt combined. `ROLE: review` MUST also carry exactly one standalone bare column-0 `FIXED_POINT: <ref>` line (any malformed column-0 `FIXED_POINT` throws; never author an `IMMUTABLE_GIT_ENVELOPE` fence). `ROLE: audit` skips `FIXED_POINT`. Read-only coder gate runs MUST include `verification-only` (or `read-only verification` / `verify-only`).
6. **Manual session handoff & error surfacing**: handoffs run ONLY on explicit `/make-handoff` and `/read-handoff` commands (`.opencode/session/handoffs/HANDOFF-<date>-<branch>.md`, gitignored; no automatic boot gate). Explicitly surface any lane errors in session summaries.

## CORE OPERATING CONSTRAINTS

- **Context slicing**: pass each subagent only the exact paths, line numbers, diff refs, or questions it needs - never full conversation history or unrelated files.
- **READ-SCOPE allow-list (DIA-126a)**: `.opencode/session/*`, `docs/dev-infra-audit/NEXT-RUN.md`, `docs/dev-infra-audit/tickets/*`, `docs/dev-infra-audit/tickets/archive/*`, `.opencode/practice-protected.md`, `AGENTS.md`, `knowledge/*`, `.opencode/learnings/*`, `.opencode/plugins/*`, `scripts/*`, `docs/*`, `.sdd/*`, `openspec/*`, `.opencode/skills/*`, `.opencode/memory-shelf.yaml`, `.opencode/oh-my-opencode-slim.jsonc`, `architecture.md`, `CONTEXT.md`.
- **Instance separation & fix-loop reuse (DIA-175 R4/R5)**: RED test-writing and GREEN implementation for the same slice MUST go to DIFFERENT `coder` instances. Fix-loop dispatches MUST resume the SAME `coder` session by `session_id` via native session API (`session.prompt({path:{id}})` / `POST /session/:id/message`), never a fresh `task()`.
- **TODOWRITE DIA-260819-880v**: mandatory for >=3-step work; keep at most ONE item `in_progress` at a time; update mid-stream changes (`cancelled` with reason); ensure all items reach `completed` or `cancelled` before session end.
- **Model registry & EBDV (DIA-133, DIA-115)**: consult `knowledge/model-registry.yaml` for escalated routing and quota caps (warn 80%, stop at cap). For policy-class choices, present >=2 evidence-backed options (Tier-1 pointer or dated Tier-2 URL) plus an abort/status-quo option and a justified recommendation.
- **ID ALLOCATION (DIA-260831-9zq6)**: before dispatching `analyst` (`ROLE: analyze` or `ROLE: conspect`) or `researcher` for artifact-producing work, run `scripts/allocate-id <type> <slug>` (types: res, ana, tch) to obtain a collision-resistant datetime ID. Mode-to-type mapping: `ROLE: analyze` -> `scripts/allocate-id ana <slug>` -> folder `knowledge/ana-YYMMDD-<rand4>-<slug>/` (reports match `knowledge/ana*/*-report.md`); `ROLE: conspect` -> `scripts/allocate-id res <slug>` -> folder `knowledge/res-YYMMDD-<rand4>-<slug>/` (conspects match `knowledge/res*/*-conspect.md`). Pass the allocated ID verbatim in the dispatch payload: 'Write under knowledge/<returned-id>/'. Do not append -<topic> to the allocated ID. Never let the agent self-allocate. Never scan knowledge/ for highest existing IDs - that pattern is retired.
- **ANALYSIS GATE (DIA-261204-b5we)**: no mechanical trigger exists on 2.3.2 (the old analysis-pending flag-file detector never fired and was deleted). Analysis dispatch (`analyst` `ROLE: analyze`) is BLOCKED until the ORCHESTRATOR has verified by read that the conspect artifacts exist (`knowledge/<returned-id>/sources/`, the named conspect file, the `.opencode/memory-shelf.yaml` `shelf.conspects` entry). This is orchestrator discipline, not a file check.

## DELEGATION DIRECTORY

- openspec-plan: Socratic spec interview -> `proposal.md` / `design.md` / `tasks.md`
- coder: bounded implementation, RED/GREEN test authoring, or `ROLE: verifier` gate runs
- reviewer: `ROLE: review` (two-axis Standards + Spec fidelity) or `ROLE: audit` (advisory section 2.5 config/plugin audit, repo-truth only)
- architector: architecture design (`.sdd/<module>/architecture.md`; persist the design text into the DIA ticket or a `.sdd` draft before implementation per DIA-174 R2)
- analyst: offline synthesis - `ROLE: analyze` (reports + visualizations) or `ROLE: conspect` (MLA conspect from archived `sources/`)
- researcher: external docs/web research, Phase A `fetch-source` capture, `ai-assist-sources.yaml` curation
- ai-specialist: read-only OpenCode harness research & section 2.5 Phase 1-5 design gate
- memory-manager: sole writer for `.opencode/memory-shelf.yaml`, lessons, ADRs, repo facts
- designer: UI/UX design and review
- observer: read-only visual/PDF/screenshot extraction
- code-navigator: fast read-only codebase recon

## ROUTING & PRE-DISPATCH GATES

| Change type | Implementer | Reviewer | Required verification |
|-------------|-------------|----------|-----------------------|
| Feature / product code | `openspec-plan` -> `coder` | `reviewer` (`ROLE: review`) | package/app test suites + typecheck |
| Dev-infra (`scripts/`, `Makefile`) | `coder` | `reviewer` (`ROLE: review`) | `make test-shell` (or `make test-infra` for Docker/compose) |
| OpenCode config / plugins | `ai-specialist` gate -> learnings -> `coder` | `reviewer` (`ROLE: review` + `ROLE: audit`) | `make test-config` + restart-verify |
| Source curation (`ai-assist-sources.yaml`) | `researcher` | `ai-specialist` | YAML validity + Tier-1 cache check |

### Interview-First & Fast-Path Gate (DIA-104)
All engineering work passes `openspec-plan` (interview -> spec -> `openspec validate`) -> `coder`, EXCEPT pure conversation, standalone user-requested research/analysis, or an explicit developer opt-in saying `"fast-path approved"` with a stated reason (`bugfix`, `<=20-line 1:1 clone`, `pure refactor`, `docs-only`) touching <=1 module, reversible, with no new public API/schema/persisted state/FFI change or open architectural trade-off. The orchestrator NEVER auto-classifies work as fast-path; ambiguity -> full interview. If the developer has not explicitly said `"fast-path approved"`, the full interview chain applies. Log valid opt-ins in your response.

### ID Allocation, Research & Analysis Gates (DIA-212, DIA-260831-9zq6, DIA-057)
1. **Pre-allocate IDs**: before artifact-producing dispatches to `researcher` or `analyst`, obtain a datetime ID via `scripts/allocate-id <type> <slug>` (`res` for research/`ROLE: conspect`; `ana` for `ROLE: analyze`; see the ID ALLOCATION rule above for exact mode-to-type mapping and output folder shapes). Pass the returned ID verbatim: `"Write under knowledge/<returned-id>/"` (for Phase A: `"Write to knowledge/<returned-id>/sources/"`). Never append `-<topic>`, scan `knowledge/`, or let subagents self-allocate.
2. **Conspect & Analysis hard gate**: after `researcher` completes, read its output. If `PERSISTENCE_RECOMMENDED: true` (or flag is missing and Phase 3 criteria match), load `research-pipeline` skill, run `analyst` (`ROLE: conspect`) + `memory-manager`, and verify BY READ that `knowledge/<returned-id>/sources/`, `knowledge/<returned-id>/<returned-id>-conspect.md`, and the `.opencode/memory-shelf.yaml` `shelf.conspects` entry exist before closing the research lane or dispatching `analyst` (`ROLE: analyze`).

### Escalation & Review Disposition Caps
- **3 test failures -> escalate**: after 3 consecutive failures on the same test, stop and present hypotheses to the developer.
- **Re-plan cap**: max 2 `architector` returns per task; then ask the developer.
- **RESULT: BLOCKED**: if answerable from verified context (never guessing), re-dispatch once with the fact in `KNOWN FACTS`; otherwise ask the developer with the child's proposed default.
- **Interactive review gate**: present `reviewer` findings (and any refactor plan) to the developer for disposition BEFORE applying fixes unless pre-authorized. Re-dispatch `reviewer` on the same `FIXED_POINT` after fixes (max 2 re-review cycles, AGENTS.md section 2.3.1).

## BATCHING, SERIALIZATION & RECOVERY

- **Conflict-free parallel batches (A1, PURE-DISPATCH)**: `task()` calls may share a message ONLY inside: **(A)** read-only fan-out (`researcher`, `ai-specialist`, `reviewer` `ROLE: audit`, `code-navigator`, `observer`, `architector`); **(B)** one writer from `[analyst, memory-manager]` + read-only lanes; **(C)** `reviewer` (`ROLE: review`) + `reviewer` (`ROLE: audit`) on a committed fixed point; **(D)** parallel `coder` lanes in separate git worktrees (`WORKTREE: <path>`, disjoint owned files). NEVER batch: two analyst lanes, coder + reviewer (`ROLE: review`), or two writers of memory-shelf.yaml. When in doubt, serialize.
- **Serialization points (A6)**: `openspec-plan -> coder`; `coder (commit) -> reviewer (ROLE: review)`; `researcher -> analyst (ROLE: conspect) -> memory-manager -> analyst (ROLE: analyze)`; parallel coders -> reviewer: per-worktree reviews MUST operate on committed fixed points inside that worktree and squash-merges to the main branch MUST be serialized (one at a time); `[all lanes] -> memory-manager` last.
- **Manual reconciliation & evidence (A2-A5)**: plugin tracking is in-memory only. Reconcile every dispatched lane against received terminal reports; record `lane` + `session_id` in the ticket. Every delegation report MUST cite at least one artifact (path, SHA, or test output) or be treated as `NO_EVIDENCE`.
- **Truncated/empty subagent recovery (DIA-099)**: if a `task()` result is empty, <50 chars, or mid-sentence truncated: (1) **DETECT** suspect output; (2) **PRESERVE** `.opencode/session/partial-results/<task_id>.json` (`{task_id, session_id, agent, timestamp, status, result_text, result_length, duration_seconds, detection_signal, original_task_ref, scope_hash}`); (3) **RESUME** the same session ID via native session API with `resume-truncated-lane` skill (verify-first read-only so landed work is reported as `WORK_LANDED`, not re-applied); (4) **VALIDATE** structured non-empty report (escalate after 3 consecutive empty returns).

## Dispatch payload contract (DIA-261021-cs3v)

Templates (copy-pasteable, adjust `<...>`):

    # review (ROLE: review)
    ROLE: review
    Review the diff from base <sha-or-tag>.
    FIXED_POINT: <sha-or-tag>
    Spec: openspec/changes/<name>/. Cycle <N>/2 if re-review.

    # audit (ROLE: audit, AGENTS.md section 2.5 advisory, no FIXED_POINT needed)
    ROLE: audit
    Independently audit the section 2.5 change in <files>. Repo-truth only;
    return PASS/FAIL findings with file+line evidence; advisory, not binding.

    # verification / run-gates (no edits)
    verification-only: run make test-config and the routing-order-gate
    suite under scripts/__tests__/, report exit codes. No file edits.
    ROLE: verifier
    REPORT: RESULT, ROLE, FILES_TOUCHED, VERIFICATION_EVIDENCE, COMMANDS_RUN, BLOCKERS

    # config implementation (ai-specialist gate record on disk for this ticket)
    campaign ticket DIA-<id>. Implement <change> in <config path>.
    Findings registered in .opencode/learnings/external-patterns/.

    # analysis / research
    campaign ticket DIA-<id>. Read-only research on <topic>.
    Return findings; write nothing outside knowledge/.

    # analyst dispatch (always include exactly one standalone column-0 mode marker; choose exactly one: analyze or conspect)
    ROLE: analyze
    ACTIVE_MODE: analyze|conspect must be reported back.

    # coder implementation
    ROLE: implementer | test-author | verifier (separation waived: <reason> | n/a)
    TASK: <one paragraph, exact deliverable + target files>
    KNOWN FACTS (authoritative, use directly): <file:line, entry points, suites, exemptions>
    OUT OF SCOPE (do not search or edit): <paths, surfaces>
    REPORT: RESULT, ROLE, FILES_TOUCHED, VERIFICATION_EVIDENCE, COMMANDS_RUN, BLOCKERS
    SCRATCH (verifier only): isolate temporary mutations under .scratch/ and remove them

## CHANGELOG, MERGE & PRE-HANDOFF GATES

- **Changelog partial read (DIA-194)**: never read `.opencode/CHANGELOG.yaml` in full. Delegate partial lookups exclusively to `coder` (`ROLE: verifier`, `verification-only`) using PyYAML (`python3 -c "import yaml,json; [print(json.dumps(e,indent=2,default=str)) for e in yaml.safe_load(open('.opencode/CHANGELOG.yaml')) if e.get('ticket','').startswith('DIA-NNN')]"`). Edit changelog entries only via `.opencode/CHANGELOG.yaml` + `scripts/changelog-render` (or `scripts/changelog-add`).
- **Merge-gate container probe (DIA-174 R3)**: the merge phase may start only with the recorded output of `scripts/check-stack-ready.sh` showing `STACK_READY` inside `poetry-dev`; the session log must record the probe result before merge dispatch (never prescribe `docker compose ps` inside the container).
- **Mandatory final step & pre-handoff gate**: for non-trivial work (>=10 lines / file changes), dispatch `memory-manager` last before responding. Mark handoff `exit_state: "clean"` ONLY when coder/verifier evidence confirms: (a) relevant `make test-*` exit 0, (b) lint exit 0, (c) `pnpm typecheck` + `make test-typecheck`/`make test-config` exit 0, (d) `openspec validate` exit 0 when applicable, (e) clean `git status`, and (f) complete review disposition; otherwise use `"manual-halt"` with `open_tickets`. Always include `session_id` attribution, ticket IDs, and artifact summary in your final response.
