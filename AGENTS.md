# Poetry Platform — Project Engineering Standards

## 1. Architectural Integrity

- Respect established architecture (see `architecture.md`). Prioritize decoupling, single responsibility, high cohesion.
- Avoid global state, inline `new` in business logic, hardcoded dependencies — use DI.
- Every component must be testable in isolation.

## 2. Feature Workflow Chain

Architecture → Specification → Implementation:

### 2.1 System Architecture (RARE — only when architecture evolves)

1. **Trigger**: New module, cross-cutting technology decision, or module boundary change
2. **Dispatch** `architector` — produces `.sdd/<module>/architecture.md` with ADRs
3. **Frequency**: Not per-feature. Architecture is stable; features work within it.

### 2.2 Feature Specification (per feature)

1. **Pre-flight**: Read relevant `.sdd/` documents for governing constraints
2. **Dispatch** `openspec-plan` — guides Socratic authoring of `proposal.md`, `design.md`, `tasks.md` under `openspec/changes/<name>/`
3. **Constraint**: `design.md` references `.sdd/` but never overrides it. Practice-protected: agent guides, user writes.
4. **Escalation**: If the feature discovers an architecture gap (new module boundary needed, technology decision not yet made), PAUSE spec flow, dispatch `architector` to create the `.sdd/` document, then resume.

### 2.3 Implementation (per feature)

- **Ticket-ID token (DIA-174):** every dispatch AND every resume prompt MUST carry the literal ticket ID (e.g. "DIA-174") as best practice across all lanes. Label the governing ID in the dispatch text as `campaign ticket DIA-NNN` (or the datetime DIA form); the DIA-217 hook materializes it before validation. The DIA-217 ticket gate applies to the coder lane; every other registered lane is exempt from any ticket requirement, and an absent, empty or unrecognised lane is gated (fail closed). A gated dispatch MUST resolve exactly ONE governing id, and that id MUST name an OPEN ticket in the ledger. There is no weak-correlation pass and no warn-and-allow - that keyword-correlation family is retired and gone. The only escapes are the procedural carve-out and the no-ticket-required lanes (`.opencode/plugins/delegation-observer.ts:87-100 and :472-506`).
- **DIA-217 ticket gate procedural carve-out (DIA-260820-jlu0, narrowed DIA-260831-h3i4 F3/F5):** the DIA-217 hook hard-blocks any gated dispatch - the coder lane, plus any unlisted or unknown lane - that cannot resolve to an unambiguous governing DIA ticket ID. Exactly ONE no-ticket-ID escape hatch exists, emitting a TUI warn: a procedural-only carve-out that fires ONLY when the dispatch text carries the literal `scripts/tickets new` invocation (or the verified bookkeeping + closed-ticket pair) AND contains no engineering/config-work signals outside quoted `--title` spans - mixed engineering + procedural text hard-blocks. The carve-out removes the chicken-and-egg deadlock (a fresh ticket's ID is unknown at creation time) and returns BEFORE ticket_id resolution so a stray literal DIA id in the text is never attributed. Natural-language substrings (`create ticket`, `procedural authorization`) are NOT bypass signals - they occur inside ordinary engineering text. Bootstrap and ai-infra-application work therefore go through a normal OPEN DIA ticket created first with `scripts/tickets new`, then dispatched citing it. Legitimate ticket-gated work is unchanged.
- **Architector design persistence (DIA-174):** after each architector design dispatch, persist the design text into the DIA ticket (or a `.sdd` draft) before implementation starts, so reviewers can diff verbatim claims.
- **Instance separation (DIA-175):** RED test-writing and GREEN implementation for the same slice MUST be dispatched to DIFFERENT coder instances; the test-author never implements the slice it tested.

1. **Pre-flight**: Check `.sdd/` and `openspec/` for governing constraints before touching code
2. **Dispatch** `coder` — implements against `tasks.md`, within architectural constraints
   - Optionally run `to-tickets` first to publish the tasks as DIA tickets in `docs/dev-infra-audit/tickets/` — use `scripts/tickets new` (not raw writes) to create each ticket (DIA-229)
   - **Ticket reference format:** when referencing DIA tickets in any user-facing output (session summaries, handoff prognoses, batch approvals), ALWAYS quote ID + human-readable slug from the filename (e.g., "DIA-100 'git worktrees for parallel dev sessions'"), not bare ID alone. Derive the slug from DIA-NNN-<descriptor>.md filenames or the README index.

   #### DIA Ticket ID Formats (DIA-234)

   Two ID formats coexist in the ledger:

   | Format     | Example           | Allocation                                      |
   | ---------- | ----------------- | ----------------------------------------------- |
   | Sequential | `DIA-190`         | Grandfathered (DIA-001 through DIA-234)         |
   | Datetime   | `DIA-260819-a1b2` | All new tickets (YYMMDD + 4-char random suffix) |

   When referencing DIA tickets in prose, always use `DIA-NNN 'slug'` or `DIA-YYMMDD-XXXX 'slug'` with the human-readable slug from the filename. Never use bare IDs without the slug.

3. **Post-flight**: Run dev build, lint, typecheck, tests before handing off. Coder MUST include verification evidence (exit codes + summary lines) — see §2.3.1
4. **Review**: Dispatch `reviewer` with `ROLE: review` (two-axis: Standards + Spec fidelity) - the dispatch carries exactly one `ROLE: review` marker and exactly one `FIXED_POINT` line across description + prompt combined (see orchestrator.md dispatch payload contract)
5. **Fix → Re-review loop** (§2.3.1): after developer disposition and coder fixes, re-dispatch `reviewer` with `ROLE: review` for targeted re-verification (max 2 cycles)
6. **Persist**: After feature completion or ≥2 failed loops, dispatch `memory-manager` to capture ADRs, lessons, and failure patterns in `.opencode/memory/`

#### 2.3.1 Re-Review Loop (fix → re-verify → re-review)

After the developer disposes review findings (accept/reject per practice-protected §4) and `coder` applies accepted fixes:

1. **Coder handoff** must include verification evidence: test/lint/typecheck exit codes + summary lines for each fix applied (`pnpm typecheck` for packages and apps, `make test-typecheck` for the plugin surface, plus `make test-config` which now includes it).
2. **Orchestrator re-dispatches `reviewer`** with:
   - Same fixed point (commit/branch/tag): the re-review dispatch carries exactly one `ROLE: review` marker and exactly one `FIXED_POINT` line across description + prompt combined, reusing cycle 1's base ref (the envelope gate fires on every `ROLE: review` dispatch, cycle N/2 included)
   - Prior findings list (only the developer-accepted ones)
   - Coder's fixes-applied summary + verification evidence
   - Cycle counter: `re-review cycle N/2`
3. **Reviewer conducts targeted re-review** (see `review-re-verify` skill):
   - For each prior finding: `verified-closed` | `still-open` | `partial` + evidence
   - No full re-review; only confirms resolution of prior findings
   - New observations (e.g., fix introduced regressions) noted separately as "re-review observations" — these enter the normal practice-protected §4 disposition flow
4. **All findings verified-closed** → proceed to step 6 (Persist)
5. **Any still-open or partial** → present findings-resolution table to developer for disposition (practice-protected §4 applies)
6. **Cycle cap**: max 2 fix→re-review cycles. If findings persist after cycle 2 → escalate to developer with full findings-resolution history. Developer decides: accept residual risk, manual fix, or abort.

`openspec-plan` is blocked from editing implementation code.

- **Merge-gate container evidence (DIA-174):** the merge phase may start only with recorded `scripts/check-stack-ready.sh` output showing STACK_READY, committed into the merge report, and the session log must record the probe result before merge dispatch.
- **Same-session fixes (DIA-175):** fix-loop dispatches MUST resume the SAME coder session that wrote the code (resume by task_id/session_id per A2), never a fresh instance - fixes need the implementer's context.

### 2.4 Dev-Infrastructure Changes (scripts/, Docker, Makefile, CI)

- **Scope**: shell scripts (`scripts/*.sh`), Docker (`docker-compose.yml`, `Dockerfile.dev`, `dev-entrypoint.sh`), Makefile, `.devcontainer/`, CI config.
- **Workflow**: same chain as features:
  1. **Spec** — for changes >~20 lines dispatch `openspec-plan` to author `openspec/changes/<name>/{proposal,design,tasks}.md`; `design.md` must include test strategy + rollback plan. Practice-protected: user writes substance.
  2. **Implement** — dispatch `coder`, tests written alongside (tdd-craftsman), test infra created if missing for the artifact type (bats for shell, pytest for python, smoke-test for docker).
  3. **Test gate** — tests must exist and pass (`make test-shell` / `make test-infra` / `make test-config`).
  4. **Review** — dispatch `reviewer` (two-axis: Standards + Spec fidelity).
  5. **Persist** — `memory-manager`.
- **Escalation**: if change reveals an architecture gap, dispatch `architector` and pause.

### 2.5 OpenCode Configuration Changes

- **Scope**: the mandatory `ai-specialist` gate covers runtime configs and plugin code only — any `.jsonc` file directly under `.opencode/` (the glob is the contract, not a filename list: a new runtime config there is gated automatically), `.opencode/plugins/**`, and `.opencode/package.json`. Markdown prompts and docs (`.opencode/agents/*.md`, `skills/**`, `commands/**`, `orchestrator.md`), AGENTS.md itself, and practice-protected.md follow the standard coder -> reviewer route and do NOT require a step-1 `ai-specialist` gate.
- **Workflow**: routed through the AI Devtools Modernization Workflow (AGENTS.md section 2.5):
  1. **Gate** — for the gated scope above, dispatch `ai-specialist` (read-only research); the orchestrator registers its findings in `.opencode/learnings/external-patterns/`. The mechanical routing gate (`.opencode/plugins/lib/routing-gate.ts`) keys on exactly the same three path classes, so directive and gate agree.
  2. **User reviews & decides** (practice-protected — orchestrator does not silently apply).
  3. **Design** — if non-trivial, `architector`; every decision traces to a best-practice rule.
  4. **Implement** — `coder` applies approved design.
  5. **Validate** — config validation (`make test-config`), schema/JSONC validity, restart OpenCode + functional smoke test. The config gate now includes the plugin-surface typecheck (already a prerequisite), so no separate command is needed.
  6. **Independent review** — dispatch `reviewer` with `ROLE: audit` to review the implemented change against best practices + repo-truth only (advisory, never binding). `ai-specialist` retains Phases 1-5 research/gate authority and stays separate from the audit role.
  7. **Register** — append the changelog entry to `.opencode/CHANGELOG.yaml`
     (the YAML ledger is the source of truth; `.opencode/CHANGELOG.md` is the
     derived view). One-call path: `scripts/changelog-add --ticket DIA-NNN --summary "..." [--scope s] [--area a] [--files f1,f2]`
     appends via PyYAML, then validates and renders automatically. Manual
     fallback: a text
     edit adding one schema-valid entry (see
     `scripts/schemas/changelog.schema.json`; the settled YAML stack is
     PyYAML — yq is rejected by DIA-137 and not installed), then validate with
     `scripts/validate-changelog.sh`, regenerate the derived MD with
     `scripts/changelog-render`, and update the learnings outcome field.
     Partial reads only, e.g. the per-DIA query
     `python3 -c "import yaml,json,sys; [print(json.dumps(e,indent=2,default=str)) for e in yaml.safe_load(open('.opencode/CHANGELOG.yaml')) if e.get('ticket')=='DIA-NNN']"`
     (DIA-194).
- **Review matrix**: dev-infra → `reviewer` (`ROLE: review`); opencode config → `reviewer` (`ROLE: audit`, independent advisory audit; `ai-specialist` stays the separate Phases 1-5 gate).

### Evidence-Backed Decision Variants (EBDV, DIA-115)

When presenting decision variants for POLICY-CLASS decisions (section 2.5 AI-devtools changes, AGENTS.md/prompt changes, agent-policy changes, model/tool selection with >=2 candidates), present >=2 genuine options, each carrying evidence (Tier-1 committed/conspec pointer or Tier-2 dated URL; Tier-3 must be labeled [INFERENCE] and never the sole basis), pros/cons, effort, and a section 2.5 routing flag. Always include an abort/status-quo variant. Give an explicit recommendation with a 'because' justification. Record the chosen variant in the ticket UPDATE block (or '## Alternatives considered' in specs).

## 3. Design Authority

Before any code change, check these files for governing constraints (in order):

1. `architecture.md` — authoritative system architecture and data flow
2. `.sdd/` — software design documents (module-level)
3. `.tss/` — technical specifications (planned future layer — not yet created)
4. `openspec/` — OpenSpec artifacts (if present)
5. `CONTEXT.md` — domain glossary (the domain-vocabulary layer; maintained by `domain-grilling`)

**Key principle:** Design drives code, not the reverse. If no design document exists for a module, flag it as a gap before implementing.

## 4. Practice-Protected Zones

See `.opencode/practice-protected.md` for zones where agents must ask guiding questions and wait for user input rather than silently implementing:

- OpenSpec proposal.md / design.md authoring
- TDD edge-case identification
- Architectural decisions flagged by architector

## 5. Skill Integration

- When writing tests: invoke the `tdd-craftsman` skill at the start of the workflow.
- For new features: dispatch `openspec-plan` to gather specs and author the OpenSpec change (`openspec/changes/<name>/{proposal,design,tasks}.md`). It is the spec-interview role.

### 5.1 Ponytail convention (DIA-183)

- **What**: `@dietrichgebert/ponytail` (project plugin array) is a YAGNI /
  simplicity-enforcement ruleset. It steers agents to write only the code that
  is needed and to reuse what already exists before writing anything new.
- **The ladder** (stop at the first rung that holds): skip speculative need
  (YAGNI); reuse an existing helper in this repo; use the standard library;
  use a native platform feature; use an already-installed dependency; write
  one line; only then write the minimum code that works.
- **Command family**: `/ponytail lite|full|ultra|off` (intensity),
  `/ponytail-review` (over-engineering review of a diff),
  `/ponytail-audit` (whole-repo over-engineering scan),
  `/ponytail-debt` (harvest `ponytail:` comments into a ledger),
  `/ponytail-gain` (measured impact), `/ponytail-help` (reference card).
- **`ponytail:` comment convention**: when you deliberately cut a real corner
  with a known ceiling (global lock, naive heuristic, O(n^2) scan, deferred
  validation), leave a `ponytail: <ceiling>, <upgrade path>` comment naming
  the ceiling and the trigger that should revisit it. This is a shortcut
  marker, not prose: the ledger harvest greps for it, and a marker with no
  upgrade path is flagged as rot risk.
- **When to run `/ponytail-debt`**: at the end of a feature or when a
  `ponytail:` marker's upgrade trigger fires. The ledger lives at
  `docs/PONYTAIL-DEBT.md`.

## 6. Project Ops Quick Reference

The project runs inside a container engine (Docker or Podman). One dev workstation container
(`poetry-dev`) + one stateful postgres container (`poetry-postgres`).
Full setup docs: `docs/docker-dev.md`.

### Bring-up (host commands)

    cp .env.example .env          # first run only
    make up                       # docker compose up -d (dev + postgres)
    make shell                    # bash into the dev container
    make install                  # pnpm install (first time / dep changes)
    make dev                      # pnpm dev -> turbo (author-studio on :9000)
    make opencode                 # run opencode inside the dev container
    make down                     # stop containers (keep data)
    make clean                    # stop containers + wipe volumes

### Gates that require the container running (detect by hostname)

| Gate            | Command                        | Notes                                                      |
| --------------- | ------------------------------ | ---------------------------------------------------------- |
| Pre-commit hook | `scripts/verify-pre-commit.sh` | HARD-FAILS when container is down (DIA-094)                |
| Python tests    | `make test-python`             | pytest inside dev container                                |
| Full infra test | `make test-infra`              | host-run; needs a live container engine (Docker or Podman) |

### Gates that run on the host (no container needed)

| Gate              | Command                                                                                                                |
| ----------------- | ---------------------------------------------------------------------------------------------------------------------- |
| Config validation | `make test-config` (needs `node_modules` present - typescript/esbuild; a bare host checkout must `make install` first) |
| Shell unit tests  | `make test-shell` (bats, docker mocked)                                                                                |

### Pre-work gates (MANDATORY)

1. **Docker gate (DIA-094):** implementation work AND commits MUST NOT
   proceed without a running dev container. Detection: the hostname must
   be `poetry-dev` (see `scripts/in-container.sh`); never start a
   container or probe a daemon/socket from inside. Ask the developer to
   run host-side commands and paste output. Commits still route through
   the husky pre-commit autofix gate, never `--no-verify`.
2. **Ticket gate (DIA-063):** no engineering work starts without a DIA
   ticket. The requirement binds the coder lane; every other registered
   lane is exempt from any ticket requirement (section 2.3).
3. **ASCII-only protocol (DIA-079):** all lane dispatch payloads and
   reports use ASCII-only text (no em-dashes, no smart quotes, no
   non-ASCII punctuation) to prevent JSON serialization failures.
4. **Dispatch-payload mention hygiene (DIA-261006-y72h):** never write
   a literal agent mention - an at-sign immediately followed by an
   agent name - in a dispatch payload or brief. OpenCode core appends
   a synthetic "call the task tool with subagent: <name>" part to the
   child prompt, and historically caused a task: deny child to bail at
   step 1 (in the 2026-10-06 study such lanes ignored it and
   completed). Refer to lanes descriptively or by internal name
   without the at-sign.
5. **Dispatch payload contract (DIA-261021-cs3v):** every reviewer dispatch
   carries exactly one standalone column-0 ROLE marker line (`ROLE: review` or
   `ROLE: audit`, unquoted and outside fenced code) across description +
   prompt combined; only a `ROLE: review` dispatch carries
   exactly one `FIXED_POINT: <ref>` line (ROLE: audit skips the fixed-point
   envelope); a coder verification lane carries the verification-only marker
   (canonical contract: orchestrator.md dispatch payload contract).

### Session handoff (manual)

- Handoffs are written and read only by two slash commands: `/make-handoff` writes
  `.opencode/session/handoffs/HANDOFF-<date>-<branch>.md` and `/read-handoff` reads the
  newest matching file back on developer request. The directory is gitignored.
- There is no plugin enforcement, no checksum, and no lane-0 verification: nothing about
  a handoff is verified automatically, and the orchestrator does not auto-present a
  prognosis at session start (the developer invokes `/read-handoff` when they want it).

### Ticket queries via scripts (DIA-260820-y268)

When querying ticket status, **use `scripts/tickets` subcommands**. **Do NOT** read the `docs/dev-infra-audit/tickets/` directory directly. **Do NOT** rely on `README.md` for status.

The `README.md` rollup in the tickets directory is a static snapshot that can drift from actual state. Scripts provide live, filtered, structured output on demand.

| Query                                          | Command                                                                        |
| ---------------------------------------------- | ------------------------------------------------------------------------------ |
| Tickets with no blockers (what can I work on?) | `scripts/tickets frontier`                                                     |
| Conversational frontier view                   | `/frontier` (runs `scripts/tickets frontier`, summarizes ID + slug + severity) |
| Ticket count by status                         | `scripts/tickets stats`                                                        |
| List tickets by status                         | `scripts/tickets list --status OPEN`                                           |
| Show single ticket                             | `scripts/tickets show <id>`                                                    |
| Create new ticket                              | `scripts/tickets new "<title>"`                                                |
| Search tickets by keyword                      | `scripts/tickets search <query>`                                               |
| Recompute README rollup                        | `scripts/tickets rollup`                                                       |
| Show help/usage                                | `scripts/tickets help`                                                         |

### Edit-time formatting (DIA-105)

- The delegation-observer plugin runs prettier (local, --no-install) on
  agent-edited files right after edit/write/apply_patch (edit-time scope is
  PRETTIER-ONLY; eslint --fix stays commit-time per DIA-094 lint-staged).
  Formatting is NON-FATAL: a formatter failure never blocks the edit - it
  emits a non-fatal TUI warning and the edit continues. Ignored paths: .opencode/session/,
  knowledge/, docs/dev-infra-audit/tickets/, openspec/changes/archive/. Full
  behavior + acceptance amendment:
  docs/dev-infra-audit/tickets/DIA-105-edit-time-formatter-hooks.md.

## 9. Agent Naming Convention

Canonical agent-name mapping for every agent the project declares (mention form -> internal name). This table is S1 of the 4-source agent-name lockstep contract (`scripts/validate-agent-names.sh`): the "Internal name" column must stay in equality with the `.opencode/opencode.jsonc` `agents` block keys, the `.opencode/oh-my-opencode-slim.jsonc` `agents`/preset/`disabled_agents` keys, and the `.opencode/agents/*.md` filename stems.

| Mention form               | Internal name    | Lane                                                                                                    |
| -------------------------- | ---------------- | ------------------------------------------------------------------------------------------------------- |
| at-sign + `orchestrator`   | `orchestrator`   | Orchestrator (OMO primary)                                                                              |
| at-sign + `architector`    | `architector`    | Architecture & strategy                                                                                 |
| at-sign + `analyst`        | `analyst`        | Analysis and conspect authoring (ROLE: analyze / ROLE: conspect)                                        |
| at-sign + `reviewer`       | `reviewer`       | Two-mode: code review & QA (ROLE: review) / section 2.5 config audit (ROLE: audit)                      |
| at-sign + `coder`          | `coder`          | Bounded implementation                                                                                  |
| at-sign + `code-navigator` | `code-navigator` | Fast codebase recon                                                                                     |
| at-sign + `researcher`     | `researcher`     | External research                                                                                       |
| at-sign + `openspec-plan`  | `openspec-plan`  | Spec authoring (Socratic, practice-protected)                                                           |
| at-sign + `ai-specialist`  | `ai-specialist`  | OpenCode system research & config (read-only)                                                           |
| at-sign + `designer`       | `designer`       | UI/UX craft retired (Wave C; disabled in `disabled_agents`, UI craft moved to coder's `ui-craft` skill) |
| at-sign + `observer`       | `observer`       | Visual/media analysis                                                                                   |
| at-sign + `memory-manager` | `memory-manager` | Knowledge persistence                                                                                   |
| at-sign + `explore`        | `explore`        | Built-in OpenCode explorer (disabled)                                                                   |
| at-sign + `general`        | `general`        | Built-in OpenCode general agent (disabled)                                                              |
| at-sign + `build`          | `build`          | Built-in OpenCode builder (disabled, DIA-260831-h3i4)                                                   |
| at-sign + `plan`           | `plan`           | Built-in OpenCode planner (disabled, DIA-260831-h3i4)                                                   |
| at-sign + `scout`          | `scout`          | Native scout guard (disabled, DIA-260831-h3i4)                                                          |
| at-sign + `oracle`         | `oracle`         | OMO native alias (disabled)                                                                             |
| at-sign + `fixer`          | `fixer`          | OMO native alias (disabled)                                                                             |
| at-sign + `explorer`       | `explorer`       | OMO native alias (disabled)                                                                             |
| at-sign + `librarian`      | `librarian`      | OMO native alias (disabled)                                                                             |

Runtime mention form: an at-sign immediately followed by the internal name.

> **Contract note:** the Internal name column of this table is Source-1 of the agent-name cross-reference contract enforced by `scripts/validate-agent-names.sh` (the Mention form column is documentation only and is not validated) - S2: `.opencode/opencode.jsonc` `agents` block keys; S3: `.opencode/oh-my-opencode-slim.jsonc` `agents`/preset/`disabled_agents` keys; S4: `.opencode/agents/*.md` filename stems. Every internal name in this table must resolve in at least one of S2/S3/S4 - or be exempt (`explore`, `general`, `oracle`, `fixer`, `explorer`, `librarian`, whose S4 absence is correct) - and every name declared in S2/S3 must appear in this table. Containment, not set-equality: a config-defined agent need not have a `.opencode/agents/*.md` file. Drift fails `make test-config`. Disabled entries are intentionally listed: disabled agents are still validated (Q2 ruling) so re-enabling one never breaks dispatch by name drift. `explore`/`general`/`build`/`plan`/`scout` are OpenCode built-ins disabled in `.opencode/opencode.jsonc` (build/plan/scout per DIA-260831-h3i4); `oracle`/`fixer`/`explorer`/`librarian` are OMO native aliases renamed in the C4 pass and disabled via `disabled_agents`.
