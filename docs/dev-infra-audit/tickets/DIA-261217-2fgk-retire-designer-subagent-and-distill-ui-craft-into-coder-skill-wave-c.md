# DIA-261217-2fgk - Retire designer subagent and distill UI craft into coder skill (Wave C)

---

id: DIA-261217-2fgk
title: "Retire designer subagent and distill UI craft into coder skill (Wave C)"
area: opencode-config
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-17
source: inventory
date: 2026-12-17
created: 2026-12-17
updated: 2026-12-17

# --- Session Attribution (v2 schema, optional) ---

session_id: ""
lane_id: ""
agent: ""
model: ""
parent_session_id: ""
attempts: 0
lease_expires_at: "" # ISO-8601; set on DISPATCHED, cleared on COMPLETE
files_touched: [".opencode/oh-my-opencode-slim.jsonc", ".opencode/opencode.jsonc", ".opencode/plugins/lib/routing-gate.ts", ".opencode/plugins/delegation-observer.ts", ".opencode/scripts/lib/jsonc-parse.js", ".opencode/oh-my-opencode-slim/orchestrator.md", ".opencode/oh-my-opencode-slim/knowledge/ai-assist-sources.yaml", ".opencode/skills/ui-craft/SKILL.md", ".opencode/skills/README.md", ".opencode/practice-protected.md", "AGENTS.md", "knowledge/model-registry.yaml", "scripts/check-orchestrator-prompt-drift.sh", "scripts/__tests__/check-orchestrator-prompt-drift.bats", "scripts/__tests__/test-config-wiring.bats", "scripts/__tests__/dia261217-2fgk-retire-designer.test.mjs", "Makefile", "README.md", "docs/onboarding.md", "docs/dev-infra-audit/NEXT-RUN.md", "docs/dev-infra-audit/opencode-infrastructure.md", "docs/dev-infra-audit/tickets/DIA-260827-ld2l-medium-memory-manager-and-designer-over-granted-permissions.md", ".opencode/learnings/external-patterns/2026-12-17-dia261217-2fgk-retire-designer-ui-craft.md", ".opencode/CHANGELOG.yaml"]
artifacts: [".opencode/learnings/external-patterns/2026-12-17-dia261217-2fgk-retire-designer-ui-craft.md", ".opencode/skills/ui-craft/SKILL.md", "scripts/__tests__/dia261217-2fgk-retire-designer.test.mjs", ".opencode/plugins/__tests__/dia261204-k6mf-lane-gating.test.mjs", ".opencode/CHANGELOG.yaml"]
evidence: ["RED commit 0f807e3101ec7774fcedb1a245c7455e4311dfe2", "GREEN commit f55dac5f444c7fb54308a5659a200a724faaaca8", "fix commit 34c38bf781492de9685dae8fc156728588d5ce76", "audit metadata commit bea859cd64657ac055102eaa69e6776f3c19e637", "memory commit 09f1fc114f8b300c70f99b43ceb5e079a1167181", "branch refactor/retire-designer-ui-skill", "opencode debug agents: 14 entries, designer absent, observer present", "opencode debug config: 16 effective agents, designer absent, observer present"]

---

## Description

Wave C retires the built-in OMO `designer` subagent and moves its useful UI
craft guidance into a project skill for `coder`:

- Mechanically disable `designer` in `.opencode/oh-my-opencode-slim.jsonc`
  (`disabled_agents` includes `designer` while `observer` stays active), delete
  the `mimo-balanced.designer` preset, and wire `ui-craft` into
  `presets.mimo-balanced.coder.skills`.
- Remove the `designer` agent block and orchestrator subagent allow from
  `.opencode/opencode.jsonc`; retain `observer` and its orchestrator allow.
- Author `.opencode/skills/ui-craft/SKILL.md` for `coder`: respect the repo's
  Quasar 2 + Vue 3 design system and tokens/components, apply intentional
  typography/color/spacing/layout/accessibility/motion craft, report concrete
  UX issues, and verify visually via the existing `playwright-browser` skill
  with the container fallback `playwright cli` (DIA-260827-jtvl caveat).
- Sweep the active fleet lockstep surfaces: orchestrator routing directory,
  AGENTS.md section 9 (designer row retained as disabled for agent-name
  lockstep), model registry lane arrays and quota notes, ai-assist role map,
  practice-protected executor row, delegation-observer lane gate,
  check-orchestrator-prompt-drift exemptions, jsonc-parse tracked-debt comment,
  active docs, root README fleet count/diagram, and skills README count/list.
- Clean stale `orchestrator_append.md` references in `opencode.jsonc` and
  `routing-gate.ts` comments.
- Close DIA-260827-ld2l (memory-manager already fixed under DIA-260827-ft3z D6;
  designer retired here), wire the acceptance suite into `make test-config`,
  and register one changelog entry.

## Alternatives considered (EBDV, DIA-115)

Evidence base: the committed section 2.5 gate record
`.opencode/learnings/external-patterns/2026-12-17-dia261217-2fgk-retire-designer-ui-craft.md`
(Tier-1 committed pointer; its OMO 3.0.9 dist inspection records
`SUBAGENT_FACTORIES` filtering by `!disabled.has(name)` and that the
`disabled_agents` array replaces `DEFAULT_DISABLED_AGENTS=["observer"]`), plus
the checked-in configs `.opencode/oh-my-opencode-slim.jsonc` and
`.opencode/opencode.jsonc`.

### Variant A: add `designer` to `disabled_agents`, delete the preset/agent blocks, and add coder `ui-craft` skill (CHOSEN)

- Change description: add `"designer"` to `disabled_agents`; delete the
  `mimo-balanced.designer` preset block; remove the `opencode.jsonc` designer
  agent block and orchestrator subagent allow; add `ui-craft` to coder skills.
- Evidence: gate record lines 12-24 (Tier-1 committed; OMO factory filter means
  a disabled lane is never registered, and the explicit array keeps observer
  because the project array already replaces the default); existing disabled
  alias precedent (`oracle`, `fixer`, `explorer`, `librarian`) in
  `.opencode/oh-my-opencode-slim.jsonc:5`.
- Pros: mechanically prevents registration and dispatch at the factory layer;
  removes dead prompt/config/allow surfaces; matches the established
  `disabled_agents` pattern; keeps `observer` active and visible in runtime
  debug output; leaves `validate-agent-names.sh` Q2 containment valid because
  disabled names remain declared.
- Cons: touches multiple lockstep surfaces (17+ config/docs/tests/gates) and
  requires one coordinated sweep; the designer row must remain in AGENTS.md
  section 9 marked disabled.
- Effort: medium (multi-file lockstep sweep, new skill, docs, tests).
- Section 2.5 routing flag: YES - OpenCode runtime config and plugin files
  under `.opencode/*.jsonc` and `.opencode/plugins/**` require the section 2.5
  gate record, coder implementation, `make test-config`, and independent
  reviewer `ROLE: audit`.

### Variant B: set `agents.designer.disabled: true` in `.opencode/opencode.jsonc` only (rejected)

- Change description: keep the plugin factory active and rely on the native
  config `disabled: true` agent flag (the `scout` precedent) to hide designer.
- Evidence: gate record lines 20-24 (Tier-1 committed; config `disabled` is
  listed as an alternative kill switch whose plugin-agent interaction is
  inferred, while deleting the opencode block alone does not retire the
  plugin-materialized agent).
- Pros: one-line change; minimal diff; follows the documented built-in
  `scout` disable shape.
- Cons: plugin-agent interaction is inferred rather than verified for the OMO
  designer factory; leaves the designer preset, prompt, and orchestrator
  allow as dead surfaces; does not remove the retired lane from active
  docs/lockstep; incomplete resolution of the Wave C intent.
- Effort: low for the switch, but incomplete without a follow-up cleanup.
- Section 2.5 routing flag: YES - runtime config change under `.opencode/`.

### Variant C: abort / status quo - keep designer active (rejected)

- Change description: make no config change and leave designer available.
- Evidence: gate record lines 42-45 (DIA-260827-ld2l still OPEN on disk; the
  designer half of the over-granted permission audit is unresolved) and the
  section 2.5 route request to retire Wave C.
- Pros: zero implementation risk, no lockstep churn, no runtime verification
  needed.
- Cons: leaves a retired UI lane active with duplicated responsibility, keeps
  DIA-260827-ld2l open, and fails the Wave C policy intent.
- Effort: zero.
- Section 2.5 routing flag: NO change (status quo); policy decision still
  belongs to the Wave C config scope.

**Recommendation: Variant A, because** it is the only option that mechanically
removes the plugin-materialized designer at registration time, preserves the
active observer seat by keeping the existing explicit `disabled_agents` array,
matches the repository's established disabled-alias precedent, and removes the
dead preset/agent/allow surfaces in the same lockstep commit. Chosen variant:
Variant A (implemented in GREEN commit f55dac5f and this review fix-loop).

## Verification

- [x] `.opencode/oh-my-opencode-slim.jsonc`: `disabled_agents` includes
      `designer` and retains `oracle`, `fixer`, `explorer`, `librarian`;
      `observer` remains enabled in `mimo-balanced`; `mimo-balanced.designer`
      deleted; coder skills include `ui-craft`.
- [x] `.opencode/opencode.jsonc`: no `designer` agent block and no designer
      orchestrator subagent allow; `observer` block and allow retained;
      no `orchestrator_append.md` or `_append.md` reference remains.
- [x] `.opencode/plugins/lib/routing-gate.ts`: stale append reference reworded
      to `orchestrator.md` only; no `_append.md` reference remains.
- [x] `.opencode/skills/ui-craft/SKILL.md`: ASCII-only frontmatter/body, name
      matches directory, description non-empty, first non-blank body line
      starts with "Use when", covers tokens/components/typography/color/
      spacing/responsive/accessibility/motion/playwright visual verification,
      documents the `playwright cli` container fallback and DIA-260827-jtvl
      caveat, retains no forbidden designer copy or literal at-sign mention.
- [x] Fleet lockstep: orchestrator DELEGATION DIRECTORY drops designer and
      keeps observer; AGENTS.md section 9 keeps designer marked disabled and
      observer active; model-registry active lane arrays have no designer and
      observer remains sole vision lane; root README says 10 specialized
      subagents with observer as visual inspection; skills README says 21
      project-pinned skills and lists ui-craft; docs/onboarding,
      NEXT-RUN, opencode-infrastructure de-reference designer and use 11
      active agents / 10 subagents.
- [x] `.opencode/plugins/delegation-observer.ts` removes designer from
      `NO_TICKET_REQUIRED_LANES`; retired-lane regression test fails closed.
- [x] `scripts/check-orchestrator-prompt-drift.sh` removes designer from
      EXEMPT; its bats fixture/comment updated; jsonc-parse tracked-debt
      comment updated to reflect retirement without weakening validation.
- [x] Regression guards assert `.opencode/agents/designer.md` does not exist
      and slim top-level `agents.designer` does not exist while observer is
      active (DIA-175 separation waiver: minor structural absence assertions
      added during review fix-loop).
- [x] DIA-260827-ld2l status CLOSED with update evidence; tickets rollup
      accurate; changelog entry DIA-261217-2fgk rendered and schema-valid.
- [x] Gate evidence captured after fixes; see Verification evidence below.
- [x] Re-audit cycle 2/2 fixes applied; independent reviewer re-review satisfied
      the closure gate (AUDIT-5 and AUDIT-9 fixed, AUDIT-13 manual post-merge).

## Fix

Implemented on branch `refactor/retire-designer-ui-skill`:

- RED test commit `0f807e31` added `scripts/__tests__/dia261217-2fgk-retire-designer.test.mjs`
  and updated `.opencode/plugins/__tests__/dia261204-k6mf-lane-gating.test.mjs`
  for the retired designer lane (separate test-author instance, DIA-175).
- GREEN commit `f55dac5f` retired designer under Variant A, added the coder
  `ui-craft` skill, swept the active lockstep surfaces, updated existing
  fixtures (`check-orchestrator-prompt-drift.bats`, `test-config-wiring.bats`),
  wired the acceptance suite into `Makefile` test-config, closed
  DIA-260827-ld2l, registered the changelog entry, and updated the gate record
  outcome.
- Review fix-loop (this commit) fills this ticket and the EBDV decision record,
  expands `ui-craft` with Quasar 2 + Vue 3 design-system guidance and the
  documented `playwright cli` fallback / DIA-260827-jtvl caveat, updates root
  README fleet count/diagram and skills README count/list, adds structural
  regression guards for the absent designer definition/slim entry while
  observer stays active, cleans observer quota rationale in the model registry,
  updates DIA-260827-ld2l `updated:` and closure evidence, and replaces the
  changelog `verification: manual` field with captured gate evidence.
- Memory persistence commit `09f1fc11` records the Wave C ADR, repo facts,
  lessons L20261217-2fgk-001, and memory-shelf entry.
- Existing command: `scripts/__tests__/batch-d-infra.test.mjs` was left
  unchanged because it intentionally asserts the deleted append prompt paths
  are absent; the acceptance test and plugin lane-gating semantics were not
  weakened.

## Verification evidence

Captured on 2026-12-17 in the review fix-loop (all exit codes from the shell):

- `opencode debug agents` -> exit 0 -> 14 entries: `ai-specialist, analyst,
architector, code-navigator, coder, compaction, memory-manager, observer,
openspec-plan, orchestrator, researcher, reviewer, summary, title`;
  `designer` absent; `observer` present with mode `subagent`, model
  `qwen3.8-flash`, color `#A855F7`, system length 1595 starting
  "You are Observer - a visual analysis specialist.".
- `opencode debug config` -> exit 0 -> effective `agents` block has 16 keys
  (`ai-specialist, analyst, architector, build, code-navigator, coder, explore,
general, memory-manager, observer, openspec-plan, orchestrator, plan,
researcher, reviewer, scout`); `designer` absent; `observer` present with 3
  permission rules; no designer entry in root `permissions`.
- `node scripts/__tests__/dia261217-2fgk-retire-designer.test.mjs` -> exit 0 ->
  tests 16, pass 16, fail 0.
- `make test-config` -> exit 0 -> config gate clean, deny-first doc contract
  10 in-scope agents, new suite 16 pass.
- `bun test` root -> exit 0 -> 285 pass, 0 fail, 14230 expect calls, 12 files.
- `cd .opencode/plugins/__tests__ && bun test` -> exit 0 -> 276 pass, 0 fail,
  580 expect calls, 18 files.
- `make test-shell` -> exit 0 -> 804 ok, 0 not ok.
- `bash scripts/check-stack-ready.sh` -> exit 0 -> `STACK_READY`.
- `bash scripts/validate-changelog.sh` -> exit 0 -> 1 passed, 0 failed.
- `bash scripts/tickets rollup --check` -> exit 0 -> counts match, README
  index order ok.

## Final verification (2026-12-17, pre-closure HEAD 09f1fc114f8b300c70f99b43ceb5e079a1167181)

Branch: `refactor/retire-designer-ui-skill`.

Commit chain on the branch:

- `0f807e3101ec7774fcedb1a245c7455e4311dfe2` RED test commit
- `f55dac5f444c7fb54308a5659a200a724faaaca8` GREEN implementation commit
- `34c38bf781492de9685dae8fc156728588d5ce76` review fix-loop commit
- `bea859cd64657ac055102eaa69e6776f3c19e637` audit metadata/README fix commit
- `09f1fc114f8b300c70f99b43ceb5e079a1167181` memory persistence commit
- closure commit: this ticket-closure commit on the same branch

Full gate evidence captured on pre-closure HEAD (all exit codes from the
shell):

- `make test-config` -> exit 0 -> config gate clean; deny-first doc contract
  (10 in-scope agents: orchestrator, architector, analyst, reviewer,
  code-navigator, researcher, observer, memory-manager, openspec-plan,
  ai-specialist, no flat-allow claims); acceptance suite 16 pass, 0 fail.
- `make test-shell` -> exit 0 -> 804 ok, 0 not ok; last test T36 worktrees
  cleanup exit 0.
- `bun test` root -> exit 0 -> 285 pass, 0 fail, 14230 expect() calls, 12
  files.
- `cd .opencode/plugins/__tests__ && bun test` -> exit 0 -> 276 pass, 0 fail,
  580 expect() calls, 18 files.
- `pnpm typecheck --force` -> exit 0 -> Tasks: 6 successful, 6 total (Cached:
  0 cached, 6 total).
- `pnpm verify:format` run 1 -> exit 0 -> All matched files use Prettier code
  style!.
- `pnpm verify:format` run 2 -> exit 0 -> All matched files use Prettier code
  style!.
- `openspec validate --all --strict` -> exit 0 -> Totals: 60 passed, 0 failed
  (60 items).
- `bash scripts/check-stack-ready.sh` -> exit 0 -> STACK_READY.
- `bash scripts/validate-memory-shelf.sh` -> exit 0 -> 1 passed, 0 failed.
- `bash scripts/validate-changelog.sh` -> exit 0 -> 1 passed, 0 failed.
- `scripts/tickets rollup --check` -> exit 0 -> counts already match; README
  index rows in DIA ascending order.
- `opencode debug agents` -> exit 0 -> 14 entries (ai-specialist, analyst,
  architector, code-navigator, coder, compaction, memory-manager, observer,
  openspec-plan, orchestrator, researcher, reviewer, summary, title);
  designer absent; observer present (model qwen3.8-flash, system length 1595).
- `opencode debug config` -> exit 0 -> effective agents block has 16 keys;
  designer absent; observer present with 3 permission rules.

Manual post-merge note: live TUI restart plus functional smoke test remains a
manual post-merge step per the developer guardrail; the live session was not
restarted or killed. The `opencode debug agents` / `opencode debug config`
evidence above comes from an independent CLI invocation.

## Re-verify

> Re-audit cycle 2/2 fixes applied at `bea859cd64657ac055102eaa69e6776f3c19e637`;
> final gates green on `09f1fc114f8b300c70f99b43ceb5e079a1167181`; ticket
> CLOSED after the closure pass. Live TUI restart and functional smoke test
> after merge are a manual post-merge step per the developer guardrail
> (AUDIT-13 rejected); the current live session was not restarted or killed.
