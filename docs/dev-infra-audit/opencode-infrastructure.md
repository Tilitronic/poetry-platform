# OpenCode Infrastructure Map

> Updated: 2026-09-16
>
> Scope: the Poetry Platform development environment, OpenCode runtime, OMO Slim,
> project observer plugins, persistent session state, and verification gates.
> This is an operational map, not a replacement for `AGENTS.md` or the `.sdd/`
> architecture records.

## 1. Runtime topology

```mermaid
flowchart TB
  Dev["Developer / terminal"]

  subgraph Host["Host: Docker or Podman"]
    Make["Makefile"]
    Compose["docker compose / engine adapter"]

    subgraph Stack["Poetry Platform stack"]
      DevC["poetry-dev\nNode, Bun, pnpm, OpenCode CLI"]
      Pg["poetry-postgres\npersistent database"]
      Vol["Named volumes\npgdata, pnpm_store,\ndev_state, dev_cache"]
    end
  end

  subgraph OC["OpenCode runtime inside poetry-dev"]
    CLI["make opencode\nOpenCode CLI"]
    BaseCfg[".opencode/opencode.jsonc\nbase agents, permissions,\nplugins, provider auth"]
    PresetCfg[".opencode/oh-my-opencode-slim.jsonc\nactive preset, model routes,\nprompts, skills"]
    Rules["AGENTS.md\nworkflow rules"]
    Skills[".opencode/skills/*\nagent skills"]
    Agents[".opencode/agents/*.md\nagent contracts"]

    Slim["OMO Slim upstream plugin\nagents, tools, MCP, hooks,\nbackground-job board"]
    DO["delegation-observer\npolicy and session lifecycle"]
    NIO["needs-input-observer\nquestions, permissions, ticker"]
  end

  Dev --> Make
  Make --> Compose
  Compose --> DevC
  Compose --> Pg
  Compose --> Vol
  DevC --> CLI
  CLI --> BaseCfg
  CLI --> PresetCfg
  BaseCfg --> Slim
  BaseCfg --> DO
  BaseCfg --> NIO
  PresetCfg --> Slim
  Rules --> Slim
  Skills --> Slim
  Agents --> Slim
```

### What happens

- `make up` creates the development stack. `poetry-dev` is the working
  environment; Postgres and the named volumes preserve state across restarts.
- `make opencode` starts OpenCode inside `poetry-dev`, so the CLI sees the same
  tools, dependencies, repository files, and credentials as the development
  environment.
- `.opencode/opencode.jsonc` controls provider authentication, global
  permissions, and plugin loading. `oh-my-opencode-slim.jsonc` adds the active
  preset: agent model chains, prompts, skills, and routing policy.
- OMO Slim provides the generic runtime integration. The two project plugins
  provide local workflow enforcement and visibility.

## 2. Delegation and session lifecycle

```mermaid
flowchart LR
  User["Developer request"]
  Orch["@orchestrator"]
  Task["OpenCode task()"]

  Ticket["DIA ticket\nscripts/tickets"]
  Gate["delegation-observer\nbefore-task policy"]
  Cap["Capability grant\nmint_capability"]
  Lane["@coder / @reviewer /\n@researcher / etc."]
  Child["Child OpenCode session"]

  OMO["OMO Slim\nTaskSessionManager"]
  Board["BackgroundJobBoard\nstate and reconciliation"]
  Mux["MultiplexerSessionManager\npanes and deferred close"]

  Reg["registry.jsonl\nlifecycle rows"]
  Msg["messages.jsonl\nsemantic decisions and handoffs"]
  Tick["ticker.json\nquestions, permissions, idle"]

  User --> Orch
  Orch --> Task
  Task --> Gate
  Ticket --> Gate
  Cap --> Gate

  Gate -->|allowed| Lane
  Lane --> Child
  Child --> OMO
  OMO --> Board
  Board --> Mux

  Gate --> Reg
  Gate --> Msg

  Child --> NIO["needs-input-observer"]
  NIO --> Tick
  NIO --> Reg
  NIO --> Msg

  Reg --> Render["scripts/session-log render\nscripts/jsonl-cross-check"]
  Msg --> Render
  Tick --> TickerRender["scripts/ticker-render.sh"]
```

### What happens

1. The orchestrator selects a specialist lane and delegates with `task()`.
2. `delegation-observer` validates the work: ticket correlation, capability
   exceptions, routing restrictions, resource conditions, and workflow rules.
3. If allowed, the child session starts. OMO Slim tracks the task and maintains
   its `BackgroundJobBoard` state; the multiplexer owns its terminal pane.
4. A terminal result is not treated as fully complete until it is reconciled.
   This avoids closing a pane or marking a lane done merely because an abort or
   incomplete return channel claimed that it ended.
5. The project observers write durable records. JSONL is the event history;
   Markdown views are derived from it and must not become alternate sources of
   truth.

### Persistent state ownership

| State                   | Primary writer                                   | Main readers                       | Purpose                                    |
| ----------------------- | ------------------------------------------------ | ---------------------------------- | ------------------------------------------ |
| `registry.jsonl`        | `delegation-observer` through registry library   | observer tools, validation scripts | lifecycle and delegation evidence          |
| `messages.jsonl`        | `delegation-observer`; selected observer signals | session-log renderer               | decisions, handoffs, semantic events       |
| `ticker.json`           | `needs-input-observer`                           | ticker renderer, developer         | waiting questions, permissions, idle state |
| `handoffs/HANDOFF-*.md` | `/make-handoff` slash command (developer)        | developer via `/read-handoff`      | per-branch manual session snapshot         |
| `memory-shelf.yaml`     | memory workflow                                  | validation and agents              | durable project knowledge index            |

## 3. OpenCode configuration-change workflow

```mermaid
flowchart TB
  Change["Change .opencode/*, AGENTS.md,\nor agent policy"]
  Ticket["OPEN DIA ticket"]
  Research["@ai-specialist\nread-only research"]
  Learn[".opencode/learnings/\nexternal-patterns"]
  Decision["Developer decision\nEBDV for policy choices"]
  Design["@architector\nonly for non-trivial design"]
  Code["@coder\napproved implementation"]

  Validate["Validation"]
  Config["make test-config"]
  Restart["Restart OpenCode\nfunctional smoke"]
  Audit["@ai-auditor\nindependent review"]

  Ledger["scripts/changelog-add\nCHANGELOG.yaml -> CHANGELOG.md"]
  Memory["@memory-manager\nlessons, failures, repo facts"]
  Close["Ticket closure"]

  Change --> Ticket
  Ticket --> Research
  Research --> Learn
  Learn --> Decision
  Decision --> Design
  Decision --> Code
  Design --> Code

  Code --> Validate
  Validate --> Config
  Config --> Restart
  Restart --> Audit
  Audit --> Ledger
  Ledger --> Memory
  Memory --> Close
```

### Why this is deliberately long

Configuration can change the behavior, permissions, models, and tools of every
future agent. The workflow separates research, developer authority,
implementation, runtime validation, and independent review so a model or prompt
change is not silently accepted as correct merely because JSONC parses.

## 4. Quality gates, hooks, and scripts

```mermaid
flowchart TB
  Edit["Agent or developer edit"]

  Format["delegation-observer\nedit-time Prettier\nnon-fatal"]
  PreCommit[".husky pre-commit\nscripts/verify-pre-commit.sh"]
  PrePush[".husky pre-push\nscripts/verify-pre-push.sh"]

  subgraph Make["Makefile gates"]
    TC["make test-config"]
    TS["make test-shell"]
    TI["make test-infra"]
    TP["make test-python"]
    TH["test-harness / plugin suites"]
  end

  subgraph ConfigChecks["test-config checks"]
    Jsonc["validate-opencode-config.sh\nJSONC and config"]
    Names["validate-agent-names.sh\n4-source name lockstep"]
    Output["validate-output-contracts.sh"]
    Review["validate-reviewer-sections.sh"]
    EBDV["validate-decision-variants.sh"]
    Shelf["validate-memory-shelf.sh"]
    Changelog["validate-changelog.sh"]
    Dia["validate-dia-mentions.sh"]
    Structure["validate-plugin-structure.sh"]
  end

  subgraph ShellChecks["test-shell checks"]
    Pins["check-pin-sync"]
    Host["check-host-jq / check-host-lsp"]
    Bats["Bats suites for scripts,\nworktrees, tickets, hooks"]
  end

  subgraph InfraChecks["test-infra checks"]
    Compose["Docker or Podman compose smoke"]
    Harness["Plugin behavioral harness"]
    Python["Python tests"]
  end

  Edit --> Format
  Format --> PreCommit
  PreCommit --> TC
  PreCommit --> TS
  PrePush --> TC
  PrePush --> TS
  PrePush --> TP

  TC --> Jsonc
  TC --> Names
  TC --> Output
  TC --> Review
  TC --> EBDV
  TC --> Shelf
  TC --> Changelog
  TC --> Dia
  TC --> Structure

  TS --> Pins
  TS --> Host
  TS --> Legacy
  TS --> Bats

  TI --> TS
  TI --> TH
  TI --> Compose
  TI --> Python
  TH --> Harness
```

### Gate responsibilities

| Command or hook        | Primary purpose                                                                                                               |
| ---------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| `make test-config`     | Validates OpenCode JSONC, agent-name consistency, contracts, memory shelf, changelog, decision records, and plugin structure. |
| `make test-shell`      | Runs host and shell-script checks with Bats; includes pin and host-tool checks.                                               |
| `make test-infra`      | Runs the heavier integration path: shell gate, harness, compose smoke, and Python coverage.                                   |
| `verify-pre-commit.sh` | Requires the development container and prevents commits that bypass the project gate.                                         |
| `verify-pre-push.sh`   | Runs the selected fast gates before a push. It is not a substitute for the full infra path.                                   |

## 5. Agent responsibilities

```mermaid
flowchart LR
  Orch["@orchestrator\nworkflow and dispatch only"]
  Plan["@openspec-plan\nSocratic specification"]
  Arch["@architector\narchitecture decisions"]
  Code["@coder\nimplementation"]
  Review["@reviewer\ncode and spec review"]

  AIS["@ai-specialist\nconfig research"]
  AIA["@ai-auditor\nindependent config audit"]
  Research["@researcher\nexternal sources"]
  Conspect["@conspecter\nsource synthesis"]
  Memory["@memory-manager\nknowledge persistence"]

  Nav["@code-navigator\nlocal recon"]
  Analyzer["@analyzer\nstructured analysis"]
  Council["@council\ncrisis-only consensus"]

  Orch --> Plan
  Orch --> Arch
  Orch --> Code
  Orch --> Review
  Orch --> AIS
  Orch --> AIA
  Orch --> Research
  Orch --> Conspect
  Orch --> Memory
  Orch --> Nav
  Orch --> Analyzer
  Orch --> Council

  AIS -.config findings.-> Code
  AIA -.audit verdict.-> Orch
  Research --> Conspect
  Conspect --> Memory
  Plan --> Code
  Arch --> Code
  Code --> Review
  Review --> Code
```

### Separation rules that matter

- The orchestrator controls flow; it is not an implementation or research lane.
- `@ai-specialist` researches configuration; `@ai-auditor` independently reviews
  it after implementation.
- RED test writing and GREEN implementation use different coder instances.
- Fix loops return to the same implementation session, preserving the context
  needed to repair a reviewed change.
- `@council` is not a general planner; it is restricted to defined crisis cases.

## 6. Operational reading order

When diagnosing an issue, use this order:

1. Check the active container and `make` gate that should prove the behavior.
2. Check the OpenCode config and active preset for declared intent.
3. Check the relevant observer state file and derived renderer output.
4. Check the corresponding plugin test or Bats test.
5. Check the DIA ticket, changelog, and memory entry for the decision history.

This avoids treating a prompt, a JSON file, a rendered Markdown view, or a
stale handoff as the source of truth when the durable lifecycle evidence says
otherwise.

## Policies smoke test (ADR 16 :177)

PRE-CONDITIONS: inside the poetry-dev-v2 container; `hostname` prints
`poetry-dev-v2`; `opencode --version` prints 2.3.2. Run every step with the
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

ALL FOUR steps require the real V2 host (OpenCode 2.3.2 in poetry-dev-v2). None
can pass on V1 1.18.32, where the top-level `policies` key is inert and every step
shows the fail signal. A V1 run is a useful negative control, never a gate leg. No
TUI interaction is required: `opencode run --auto` auto-approves everything not
explicitly denied, and a policy deny still blocks under `--auto` because policies
apply after approvals.

RESULT (2026-12-03, OpenCode 2.3.2, poetry-dev-v2): all four steps PASSED. Steps 1
and 2 were blocked with the literal `Blocked by configuration policy` and the file
content stayed `INITIAL`; steps 3 and 4 returned DONE with the content replaced by
`PROBE`.
