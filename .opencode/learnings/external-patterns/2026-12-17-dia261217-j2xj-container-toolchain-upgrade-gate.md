# Section 2.5 ai-specialist gate record: DIA-261217-j2xj container and toolchain upgrade phase 1

Date: 2026-12-17
Ticket: DIA-261217-j2xj
Source: ai-specialist section 2.5 gate research (read-only)
Gate: ai-specialist, project section 2.5 step 1 (read-only)

Registered per project section 2.5 step 1 for campaign ticket DIA-261217-j2xj.
Scope: lockstep version bumps for OpenCode CLI and plugin SDK, oh-my-opencode-slim, and Bun, plus GNU parallel in the dev image.

## Live version facts (npm registry and GitHub releases verified 2026-12-17)

- @opencode/cli npm latest is 2.6.1 (published 2026-12-17); 2.5.1 also available (published 2026-12-09).
- @opencode/plugin npm latest is 2.6.2 (SDK-only patch, no matching CLI 2.6.2); 2.6.1 and 2.5.1 are both available. Lockstep convention pins plugin SDK 2.6.1 with CLI 2.6.1.
- oh-my-opencode-slim npm latest is 3.0.9; engines require OpenCode >= 2.4.3; runtime deps remain V1 SDK 1.18.32.
- Bun GitHub latest and npm dist-tag latest are both 1.4.5.
- pnpm latest in major 10 is 10.34.10; intentionally left unchanged at 10.33.0 to avoid lockfile churn.
- GNU parallel package is not present in the current dev image definition.

## Compatibility findings

- OMO 3.0.9 cannot load on current OpenCode 2.3.2 (engines floor 2.4.3), so the CLI bump is coupled to the OMO bump; both 2.5.1 and 2.6.1 satisfy the floor.
- OpenCode 2.6.0 breaking changes include desktop/web Rune migration, @opencode/ai SDK error/removal changes, plugin-host and OpenTUI changes, subagent depth default 1 to 2, MCP server skills default-on, and automation timeout changes. 2.6.1 is a same-day Web UI fix follow-up.
- This repo's plugin code imports only the Plugin type and uses server/tui hook shapes; plugin specs are npm-only; per-lane deny-first permission maps contain nested-spawn exposure; OMO 3.0.9 adds autoinvoke_skills control. Residual risks must be verified at Phase 2 runtime.
- Phase 2 runtime checks: opencode --version, opencode debug agents, audit-agent-tool-coverage.sh for new 2.4+ permissions, OMO sync gate inside the rebuilt container, parallel --version, MCP/skill inventory posture, prompt-override drift gate, subagent-depth deny behavior, auto-compaction policy, reviewer ROLE: review plus ROLE: audit, changelog, ticket closure.

## EBDV recommendation (section 2.5 policy-class change)

- Variant A: OpenCode CLI and plugin SDK 2.5.1, OMO 3.0.9, Bun 1.4.5. Pros: one-week-old stable line, lowest behavior delta, no subagent-depth or MCP-skills default changes. Cons: misses 2.6.0 prompt-cache preservation for the primary DeepSeek model and native subagent lifecycle alignment; likely forces a second lockstep bump soon. Effort: same pin edits. Section 2.5 routing: gated config/plugin change.
- Variant B (RECOMMENDED): OpenCode CLI and plugin SDK 2.6.1, OMO 3.0.9, Bun 1.4.5. Pros: latest npm CLI stable, repo insulated from 2.6.0 breaking surfaces per gate research, includes prompt-cache preservation for the repo primary model and native subagent lifecycle alignment with OMO 3.0.8+. Cons: same-day release maturity; residual risks require Phase 2 runtime verification. Effort: same pin edits plus Phase 2 checks. Section 2.5 routing: gated config/plugin change.
- Variant C (abort/status quo): keep OpenCode 2.3.2 and OMO 3.0.7. Pros: zero change. Cons: OMO 3.0.9 cannot load on 2.3.2, leaves known stale fixes missing. Not recommended.
- Recommendation: Variant B because 2.6.1 is now npm-latest and installable, lockstep with plugin SDK 2.6.1, and the gate identifies the repo as insulated from the breaking surfaces while Phase 2 runtime verification covers the residual risks.

## Chosen version delta

- OpenCode CLI: 2.3.2 -> 2.6.1
- Plugin SDK @opencode/plugin: 2.3.2 -> 2.6.1
- oh-my-opencode-slim: 3.0.7 -> 3.0.9
- Bun: 1.4.2 -> 1.4.5
- pnpm: unchanged 10.33.0
- Dev image apt packages: add GNU parallel

## Lockstep surfaces to update

- Container build file ARGs and apt package list
- Compose build-arg defaults and dev image tag
- Host tool pin file bun version
- OpenCode project runtime config plugin pin and current-pin comments
- OpenCode plugin manifest, its lockfile, and refreshed installed plugin dependency tree
- omo-slim reference-only marker documentation
- Pin-sync, OMO-sync, compose-config, plugin-deps durability, and plugin-load validator scripts and bats fixtures carrying active pin literals
- Ticket alternatives-considered record

## Pre-rebuild verification commands

- make test-config
- make test-shell
- plugin bun test
- npx prettier --check on touched files

## Phase 2 runtime verification addendum (2026-12-17)

Developer disposition fixes applied under this gate record (branch
chore/upgrade-container-opencode):

- OMO websearch MCP warning fix: removed unresolved "websearch" entries from
  the researcher and ai-specialist mcps lists in the OMO Slim config. Fresh
  standalone startup (`opencode --standalone debug agents`) produced a new OMO
  log with 0 occurrences of "MCP not found in Slim agent registry"
  (`oh-my-opencode-slim.20261217T234342-112382.log`; prior log had 2).
- OpenSpec requirement waived by the developer for this campaign (2026-12-17),
  referencing this gate record; no retro OpenSpec artifacts authored.
- One-time persistent OMO cache refresh documented in
  `docs/dev-infra-audit/opencode-infrastructure.md`; `scripts/check-omo-version-sync.sh`
  now prints the exact `npm --prefix /home/dev/.cache/opencode install
  oh-my-opencode-slim@<pin>` remediation hint on pin mismatch, with a bats
  assertion in `scripts/__tests__/check-omo-version-sync.bats`.
- Trafilatura smoke probe now runs as `--user dev` and keeps the exact 2.4.0
  assertion.
- Runtime config subagent_depth rationale updated for the 2.6.x default of 2.

Runtime probes recorded (commands run inside the rebuilt poetry-dev container):

- Subagent-depth deny behavior: `opencode --standalone debug agents` resolved
  10 subagent-mode agents (ai-specialist, analyst, architector, code-navigator,
  coder, memory-manager, observer, openspec-plan, researcher, reviewer), all 10
  with a `subagent` `*` deny rule; orchestrator has deny `*` followed by allow
  rules for exactly those 10 management targets; designer absent. With the
  2.6.x default subagent_depth of 2, the explicit deny is the active runtime
  guard against nested spawns.
- Auto-compaction policy: `opencode --standalone debug config` resolved
  `compaction = {"auto":false,"buffer":16000}` (manual-only).
- MCP/skill inventory posture: `opencode mcp list` -> context7 connected,
  gh_grep connected (2 MCPs); `opencode plugin list` -> 6 plugins including
  oh-my-opencode-slim@3.0.9, ponytail@5.3.3, envsitter-guard@0.1.1, and the 3
  local governance plugins; OMO health check -> agents 11, tools 10, mcps 2;
  bundled skills registered in-process -> count 11, disabled 0; project skills
  -> 21 SKILL.md directories.

Merge evidence (STACK_READY, binaries, gates) captured at
`.opencode/session/DIA-261217-j2xj-merge-evidence.txt` (gitignored session
artifact): `bash scripts/check-stack-ready.sh` -> STACK_READY exit 0;
`opencode --version` -> 2.6.1; `bun --version` -> 1.4.5; `parallel --version`
-> GNU parallel 20240222; `trafilatura --version` -> 2.4.0; `pnpm typecheck`,
`make test-typecheck`, `make test-config`, `make test-shell`,
`bash scripts/audit-agent-tool-coverage.sh`, `bash scripts/check-omo-version-sync.sh`
all exit 0; plugin `bun test` -> 276 pass / 0 fail across 18 files.
