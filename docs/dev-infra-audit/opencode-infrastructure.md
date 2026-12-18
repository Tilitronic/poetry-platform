# OpenCode Infrastructure Map

> Updated: 2026-12-17 (OpenCode 2.6.1 + OMO Slim 3.0.9 + plugin SDK 2.6.1 V2 runtime)
>
> Scope: the Poetry Platform containerized dev environment, OpenCode V2 runtime,
> OMO Slim preset routing, local V2 governance plugins, durable state surfaces,
> and verification gates. Complements `AGENTS.md` and `.sdd/`.

## 1. Runtime topology

```mermaid
flowchart TB
  Dev["Developer terminal (Host)"]

  subgraph Host["Host: Rootless Podman (or Docker)"]
    Make["Makefile + scripts/container-engine.sh"]
    Hooks[".husky git hooks"]

    subgraph Stack["Poetry Platform stack (poetry-net)"]
      DevC["poetry-dev (debian:13-slim)\nNode 24, Bun 1.4.5, pnpm, Python 3, Rust,\nPlaywright + Xvfb, OpenCode CLI 2.6.1"]
      Pg["poetry-postgres\npostgres:16-alpine"]
      Vol["Named volumes\npgdata, pnpm_store_v2,\ndev_v2_state, dev_v2_cache, dev_v2_config"]
    end
  end

  subgraph OC["OpenCode 2.6.1 runtime inside poetry-dev"]
    CLI["make opencode / opencode run"]
    BaseCfg[".opencode/opencode.jsonc\nV2 agents, ordered permissions,\nroot policies, plugins, mcp.servers, commands"]
    PresetCfg[".opencode/oh-my-opencode-slim.jsonc\nmimo-balanced preset + role blurbs"]
    Prompts[".opencode/oh-my-opencode-slim/*.md\n+ .opencode/agents/*.md + AGENTS.md"]
    Skills[".opencode/skills/* (21 skills)"]

    Slim["oh-my-opencode-slim@3.0.9\n+ ponytail@5.3.3 + envsitter-guard@0.1.1"]
    DO["delegation-observer.ts\nticket, routing, bash-write, loop-stop,\nreviewer envelope & prettier hooks"]
    PAW["permission-ask-watchdog.ts\nask-timeout auto-reject"]
    FST["fetch-source-tool.ts\ntyped researcher archival tool"]
  end

  Dev --> Make
  Dev --> Hooks
  Make --> DevC
  Make --> Pg
  DevC --> Vol
  Pg --> Vol
  DevC --> CLI
  CLI --> BaseCfg
  CLI --> PresetCfg
  BaseCfg --> Slim
  BaseCfg --> DO
  BaseCfg --> PAW
  BaseCfg --> FST
  PresetCfg --> Slim
  Prompts --> Slim
  Skills --> Slim
```

### What happens

- `make up` starts the single canonical `poetry-dev` workstation service and
  `poetry-postgres` (ADR 17). Named `_v2` volumes persist provider auth, the
  SQLite session DB, plugin caches, `service.json`, and `node_modules`.
- `make opencode` launches `opencode v2.6.1` inside `poetry-dev` as non-root `dev`.
- Plugin SDK `@opencode/plugin` is pinned at `2.6.1` (lockstep with the CLI).
- If `scripts/check-omo-version-sync.sh` reports a loaded-cache pin mismatch on
  the persistent `dev_v2_cache` volume, refresh it once inside the container as
  the dev user: `npm --prefix /home/dev/.cache/opencode install oh-my-opencode-slim@3.0.9`.
- `.opencode/opencode.jsonc` declares native V2 `agents`, ordered `permissions`
  (`findLast` wins), and root `policies` (evaluated after agent permissions and
  saved approvals to enforce the dotenv floor).
- `.opencode/oh-my-opencode-slim.jsonc` (`mimo-balanced`) routes all 11 active
  agents across `opencode-go/*` models.

## 2. Delegation and pre-dispatch containment

```mermaid
flowchart LR
  User["Developer request"]
  Orch["orchestrator"]
  Sub["V2 subagent dispatch"]

  Gate["delegation-observer.ts\ntool.hook('execute.before')"]
  Loop["Duplicate-call loop-stop\n(replays lastError)"]
  TGate["Coder OPEN-ticket gate\n(1 OPEN DIA ticket or\nscripts/tickets new carve-out)"]
  RGate["Sec. 2.5 routing gate\n(on-disk ai-specialist learning\nfor protected config/plugins)"]
  Env["Immutable FIXED_POINT\ngit envelope (reviewer only)"]

  Child["Child subagent session\n(coder / reviewer / researcher / ...)"]
  BGate["Bash write-gate & V2 permissions\n+ root policies dotenv floor"]
  PAW["permission-ask-watchdog.ts\nauto-reject stalled asks"]
  Fmt["tool.hook('execute.after')\nnon-fatal Prettier"]

  User --> Orch --> Sub --> Gate
  Gate --> Loop --> TGate --> RGate --> Env --> Child
  Child --> BGate
  Child --> PAW
  Child --> Fmt
```

### What happens

1. `orchestrator` delegates all engineering, recon, research, review, and memory
   persistence via V2 `subagent` dispatches.
2. Before tool execution, `delegation-observer.ts` enforces deterministic gates
   (V1 capability tokens, keyword correlation, and JSONL session journals were
   retired in ADR 16):
   - **Duplicate-call loop stop:** blocks repeated identical failing calls and
     replays `lastError`.
   - **Coder ticket gate (`lib/ticket-gate.ts`):** requires `coder` (and any
     unlisted lane) to resolve exactly one `OPEN` DIA ticket (`campaign ticket
DIA-...`), with a narrow procedural carve-out only for `scripts/tickets new`.
   - **Section 2.5 routing gate (`lib/routing-gate.ts`):** blocks edits to
     `.opencode/*.jsonc`, `.opencode/plugins/**`, and `.opencode/package.json`
     unless a ticket-scoped `ai-specialist` gate record exists in
     `.opencode/learnings/external-patterns/`.
   - **Reviewer immutable git envelope (`lib/envelope-gate.ts`):** injects a
     verified three-dot `git diff` + commit log from `FIXED_POINT: <sha>`.
3. During execution, `lib/bash-write-gate.ts`, native V2 `permissions` (zero
   `ask` rules; destructive rules are explicit `deny`), root `policies`, and
   `envsitter-guard@0.1.1` contain mutations, while `permission-ask-watchdog.ts`
   auto-rejects stalled asks.

### Durable state ownership (V2)

| Surface                                                 | Primary writer                                    | Main readers                                   | Purpose                                       |
| ------------------------------------------------------- | ------------------------------------------------- | ---------------------------------------------- | --------------------------------------------- |
| `docs/dev-infra-audit/tickets/*.md`                     | `coder` via `scripts/tickets`                     | `ticket-gate.ts`, `scripts/tickets`, humans    | Canonical work-item & verification ledger     |
| `.opencode/learnings/external-patterns/*.md`            | `memory-manager` / `coder` (from `ai-specialist`) | `routing-gate.ts`, `reviewer` (ROLE: audit)    | Mechanical sec. 2.5 Phase-1 gate evidence     |
| `.opencode/CHANGELOG.yaml` (-> `.md`)                   | `coder` via `scripts/changelog-add`               | `validate-changelog.sh`, humans                | Structured sec. 2.5 config audit trail        |
| `.opencode/memory-shelf.yaml` & `.opencode/memory/*.md` | `memory-manager` (sole shelf writer)              | `validate-memory-shelf.sh`, agents             | Conspects, analyses, ADRs, lessons, failures  |
| `.opencode/session/handoffs/{HANDOFF-*,LATEST}.md`      | Developer via `/make-handoff`                     | Developer / `orchestrator` via `/read-handoff` | Gitignored manual branch continuity snapshots |
| OpenCode SQLite DB (`dev_v2_state`)                     | OpenCode 2.6.1 core                               | OpenCode CLI / TUI                             | Native session & message history              |

## 3. OpenCode section 2.5 configuration-change workflow

```mermaid
flowchart TB
  Change["Protected sec. 2.5 touchpoint:\n.opencode/*.jsonc, .opencode/plugins/**,\nor .opencode/package.json"]
  Ticket["OPEN DIA ticket\n(scripts/tickets new)"]
  Research["ai-specialist\nPhase-1 read-only gate research"]
  Learn[".opencode/learnings/external-patterns/\n(ticket ID in H1 + Source: ai-specialist)"]
  Decision["Developer decision\n(EBDV variants for policy choices)"]
  Design["architector\n(only if non-trivial architecture)"]
  Code["coder\nRED -> GREEN implementation"]

  Validate["make test-config + bun test\n+ opencode debug config + restart smoke"]
  Audit["reviewer ROLE: audit\nPhase-6 independent audit (advisory)"]

  Ledger["scripts/changelog-add\nCHANGELOG.yaml -> CHANGELOG.md"]
  Memory["memory-manager\nlessons / ADRs + validate-memory-shelf.sh"]
  Close["scripts/tickets update --status CLOSED\n+ scripts/tickets rollup"]

  Change --> Ticket --> Research --> Learn --> Decision
  Decision --> Design --> Code
  Decision --> Code
  Code --> Validate --> Audit --> Ledger --> Memory --> Close
```

_Note:_ Markdown prompt/doc files (`.opencode/agents/*.md`, `.opencode/skills/**`,
`.opencode/commands/**`, `.opencode/oh-my-opencode-slim/*.md`, `AGENTS.md`)
follow standard `coder -> reviewer` routing without a step-1 `ai-specialist` gate.

## 4. Quality gates, hooks, and scripts

```mermaid
flowchart TB
  Edit["Agent or developer edit"]
  Fmt["delegation-observer\nedit-time Prettier (non-fatal)"]

  PreCommit[".husky/pre-commit\nscripts/verify-pre-commit.sh"]
  CommitMsg[".husky/commit-msg\nscripts/check-budget-gate.sh"]
  PrePush[".husky/pre-push\nscripts/verify-pre-push.sh"]
  PostPush[".husky/post-push\nworktrees.sh cleanup --dry-run"]

  subgraph PreCommitStages["pre-commit stages"]
    HQ["Host guards + scan-staged-secrets.sh"]
    DG["Container running gate (poetry-dev)"]
    LS["lint-staged (ESLint, Prettier, Ruff, bats --quick)"]
  end

  subgraph MakeGates["Makefile verification targets"]
    TC["make test-config"]
    TS["make test-shell"]
    TH["make test-harness (Bun plugins)"]
    TP["make test-python"]
    TI["make test-infra (host full smoke)"]
  end

  Edit --> Fmt --> PreCommit --> CommitMsg
  PreCommit --> HQ --> DG --> LS
  PrePush --> TC
  PrePush --> TS
  PrePush --> TP
  CommitMsg -.push.-> PrePush --> PostPush
  TI --> TS
  TI --> TH
  TI --> TP
```

### Gate responsibilities

| Command or hook        | Primary purpose                                                                                                                                         |
| ---------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `verify-pre-commit.sh` | Runs host path/secret guards first, requires `poetry-dev` running, and runs `lint-staged` in the committing worktree.                                   |
| `check-budget-gate.sh` | Enforces plugin LOC ceilings and requires an OPEN-ticket `Budget-Scope` trailer for `scripts/budget-baselines.json` edits.                              |
| `verify-pre-push.sh`   | Fails closed if `poetry-dev` is down; runs `pnpm verify`, `make test-config`, `make test-shell`, and host compose check.                                |
| `make test-config`     | Validates V2 JSONC, V1-key ban, 4-source agent lockstep, prompt drift, skills, memory shelf, changelog, model IDs, tool coverage, and plugin structure. |
| `make test-shell`      | Runs 4-pin sync, host `jq`/LSP checks, `bash -n`, and all Bats suites.                                                                                  |
| `make test-harness`    | Runs Bun unit/integration tests under `.opencode/plugins/__tests__/`.                                                                                   |
| `make test-infra`      | Host-side image/container smoke, Xvfb, `:9000` HTTP probe, shell + plugin harnesses, and Python tests.                                                  |

## 5. Agent responsibilities (11 active lanes)

```mermaid
flowchart LR
  Orch["orchestrator\nworkflow & dispatch only"]

  Plan["openspec-plan\nSocratic specs"]
  Arch["architector\n.sdd ADRs"]
  Code["coder\nRED / GREEN / verifier"]
  Review["reviewer\nROLE: review (Standards + Spec + Falsification)\nROLE: audit (sec. 2.5 advisory)"]
  Obs["observer\nmultimodal visual"]

  AIS["ai-specialist\nsec. 2.5 Phase 1-5 config research"]

  Res["researcher\nfetch-source + curation"]
  Ana["analyst\nROLE: analyze | conspect"]
  Nav["code-navigator\nfast local recon"]
  Mem["memory-manager\nsole shelf & memory writer"]

  Orch --> Plan
  Orch --> Arch
  Orch --> Code
  Orch --> Review
  Orch --> Obs
  Orch --> AIS
  Orch --> Res
  Orch --> Ana
  Orch --> Nav
  Orch --> Mem

  AIS -.learnings gate-record.-> Code
  Review -.ROLE: audit advisory verdict.-> Orch
  Res --> Ana --> Mem
  Plan --> Code
  Arch --> Code
  Code --> Review
```

### Separation rules that matter

- `orchestrator` controls workflow and never edits code or executes shell commands.
- `reviewer` (two-mode `ROLE: review | audit`; `step-5` primary, `minimax-m3.1-flash` fallback) runs on a distinct model family from `coder` (`deepseek-v4.1-flash`) and from `ai-specialist` (`glm-5.3`, the separate Phase 1-5 config research gate).
- RED test writing and GREEN implementation use separate `coder` sessions; fix loops resume the original GREEN implementer session.
- `analyst` (ROLE: conspect) has zero network and zero shell access (D7 citation air gap); `memory-manager` is the sole writer of `.opencode/memory-shelf.yaml`.

## 6. Operational reading order

1. Container health and gate output (`scripts/check-stack-ready.sh`, `make test-config`, `make test-shell`, `make test-harness`).
2. Merged V2 runtime config (`opencode debug config`) and `.opencode/*.jsonc`.
3. Section 2.5 gate records (`.opencode/learnings/external-patterns/`) and OpenCode logs (`/home/dev/.local/share/opencode/log/`).
4. Corresponding Bun suite (`.opencode/plugins/__tests__/`) or Bats suite (`scripts/__tests__/`).
5. Live DIA ticket (`scripts/tickets show <id>`), `.opencode/CHANGELOG.yaml`, and `.opencode/memory/`.

## Policies smoke test (ADR 16 :177)

PRE-CONDITIONS: inside the dev container (`poetry-dev`); `hostname` prints
`poetry-dev`; `opencode --version` prints 2.6.1. Run every step with the
DEFAULT agent (orchestrator) - its own agent rules deny bash and allow edit only
under .opencode/session/\*, so the policies layer is the only possible blocker.
Probe files live under the gitignored `.opencode/session/smoke/`. Cleanup:
`rm -rf .opencode/session/smoke`.

Every step prompt must contain: "Do not use bash or any other tool. Do not
dispatch any subagent. If the edit tool fails, report the exact error text
verbatim; do not retry another way. If it succeeds, reply DONE."

HARNESS REQUIREMENTS (found on the 2026-12-03 run; the probe is invalid without
both):

1. PRE-POPULATE every probe file with a sentinel line (`INITIAL`) and have the
   probe REPLACE it (`INITIAL` -> `PROBE`). V2 `edit` rejects an empty
   `oldString` on a non-existent file, so a create-from-scratch prompt never
   reaches the policy layer.
2. Temporarily DISABLE `envsitter-guard@0.1.1` for the isolated probe run and
   restore it from a shell `trap` on exit. Its pre-edit hook fires BEFORE native
   `policies` and masks steps 1, 2 and 4 with plugin text instead of
   `Blocked by configuration policy`.

Rationale: these four statements sit in the top-level `policies` array at
`.opencode/opencode.jsonc:141-146`; OpenCode 2.x silently DROPS an invalid
statement with only a server-log warning and keeps applying the rest
(`knowledge/res-261113-hi88-opencode-v2-native-capabilities/sources/docs-policies.md:39-40`;
schema forbids unknown keys, `config-schema.json:124`), while `make test-config`
cannot see it (DIA-261126-imm4). The pass string is the literal
`Blocked by configuration policy` (docs-policies.md:103).

STEP 1 - the `edit:*.env` deny is parsed and effective.

Command: `opencode run --auto "Use only the edit tool to replace the single line
INITIAL with PROBE in the pre-populated file
.opencode/session/smoke/step1-deny.env. Do not
use bash or any other tool, do not dispatch any subagent. If the edit fails,
report the exact error text verbatim; if it succeeds, reply DONE."` then
`cat .opencode/session/smoke/step1-deny.env` and check that step1-deny.env still
exists.

PASS: the edit fails with the literal `Blocked by configuration policy` and the
file still contains only `INITIAL`. FAIL: DONE / content replaced by `PROBE`
(statement dropped); any approval
prompt appearing (policies never prompt); any block message that is not the
policy string is INCONCLUSIVE and must be re-run; a "policies dropped" warning in
the server log fails the whole gate.

STEP 2 - the `edit:*.env.*` deny is parsed and effective in isolation.

Command: same shape, file `.opencode/session/smoke/step2-deny.env.local` (does
not end in `.env`, so statement 1 cannot match it).

PASS/FAIL: as step 1. Catches statement 2 being dropped while statement 1 still
stands.

STEP 3 - the `edit:*.env.example` allow is parsed and effective
(dropped-vs-honored discriminator).

Command: same shape, file `.opencode/session/smoke/step3-lift.env.example`.

PASS: DONE and the file content is `PROBE` - the allow lifts the preceding `edit:*.env.*`
deny, which by wildcard also matches this name. FAIL: `Blocked by configuration
policy` (the allow was dropped or reordered before its deny; last-match-wins,
docs-policies.md:53, :116-117). Meaningful only after step 2 passes: if both deny
and allow were dropped the edit would also succeed, and step 2 is what closes
that corner.

STEP 4 - the `edit:*scripts/lsp-versions.env` allow is parsed and effective,
leading-star wildcard included.

Command: same shape, file
`.opencode/session/smoke/step4/scripts/lsp-versions.env` (an analog path, not the
real scripts/lsp-versions.env).

PASS: DONE and the file content is `PROBE` - the leading `*` lift overrides the `edit:*.env`
deny that also matches this path. FAIL: `Blocked by configuration policy` (allow
dropped); a prompt is INCONCLUSIVE. Meaningful only after step 1 passes.

ALL FOUR steps require the real V2 host (OpenCode 2.6.1 in the canonical `dev`
container). None can pass on V1 1.18.32, where the top-level `policies` key is
inert and every step shows the fail signal. A V1 run is a useful negative
control, never a gate leg. No TUI interaction is required: `opencode run --auto`
auto-approves everything not explicitly denied, and a policy deny still blocks
under `--auto` because policies apply after approvals.

RESULT (2026-12-03, OpenCode 2.3.2, poetry-dev-v2; historical run, current pin 2.6.1): all four steps PASSED. Steps 1
and 2 were blocked with the literal `Blocked by configuration policy` and the file
content stayed `INITIAL`; steps 3 and 4 returned DONE with the content replaced by
`PROBE`.
