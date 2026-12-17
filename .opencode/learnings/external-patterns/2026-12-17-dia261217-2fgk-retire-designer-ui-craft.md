# DIA-261217-2fgk section-2.5 gate: retire designer, distill UI craft into coder skill (Wave C)

Date: 2026-12-17
Ticket: DIA-261217-2fgk 'Retire designer subagent and distill UI craft into coder skill (Wave C)'
Source: read-only ai-specialist section-2.5 gate
Gate: ai-specialist, AGENTS.md section 2.5 step 1 (read-only; no files written by this lane)

Version premise corrected: repo pins oh-my-opencode-slim@3.0.7 (.opencode/opencode.jsonc:669)
on OpenCode 2.3.2; OMO 3.0.9 (unpkg, fetched 2026-12-17) requires OpenCode >= 2.4.3
(MINIMUM_OPENCODE_VERSION in dist/index.js), so 3.0.9 cannot be the installed runtime here.

Mechanism (3.0.9 dist, consistent with 3.0.7-repo evidence in
learnings/external-patterns/2026-12-04-omo-slim-prompt-channel-precedence.md):
- disabled_agents array REPLACES DEFAULT_DISABLED_AGENTS=["observer"], maps AGENT_ALIASES,
  PROTECTED_AGENTS={orchestrator,councillor}; designer is disableable, observer stays on
  because this project's array already replaces the default.
- createAgentViews filters SUBAGENT_FACTORIES by !disabled.has(name): a disabled designer is
  never registered, hence absent from `opencode debug agents` (verified repo surface,
  openspec/changes/archive/2026-12-10-opencode-v2-migration/tasks.md:395) and undispatchable.
- Deleting the opencode.jsonc designer block does NOT retire the agent: the plugin factory
  (SUBAGENT_FACTORIES.designer / ROLE_DEFINITIONS.designer, DESIGNER_PROMPT) re-materializes
  it each load. Config kill = disabled_agents entry (recommended, oracle/fixer/explorer/
  librarian precedent, validate-agent-names.sh Q2 ruling keeps the name lockstep-valid via
  S3) or agents.designer.disabled:true (scout precedent; plugin-agent interaction inferred).

Lockstep sweep (17 live surfaces): slim jsonc :5,:14,:24,:133-143; opencode.jsonc :320,:569-579;
AGENTS.md :281 (row kept, marked disabled); orchestrator.md :50; delegation-observer.ts :94;
__tests__/dia261204-k6mf-lane-gating.test.mjs :163; check-orchestrator-prompt-drift.sh :30,:484;
jsonc-parse.js :530-536; knowledge/model-registry.yaml :25,:27,:101,:103,:125,:127;
ai-assist-sources.yaml :235; practice-protected.md :60; onboarding.md :111; NEXT-RUN.md :100;
opencode-infrastructure.md :217; CHANGELOG.yaml via scripts/changelog-add; NEW
.opencode/skills/ui-craft/SKILL.md wired via presets.mimo-balanced.coder.skills (slim jsonc
:96-105), frontmatter contract per scripts/validate-skills.sh (name=dir, description, "Use
when" lead line).

Skill distillation: keep design-craft guidance compressed; STRIP "code perfection comes
second" (DESIGNER_PROMPT :3819), the appended observer-dispatch instruction
(OBSERVER_DISPATCH_ROLES includes designer, dist :1399-1408; coder is subagent-denied and
at-sign mentions violate DIA-261006-y72h; use the playwright-browser project skill for visual
verification instead), and the convention-breaking maximalism (repo design system wins).

DIA-260827-ld2l: still OPEN on disk; memory-manager half resolved (opencode.jsonc:606-618,
ft3z D6), designer half edit-grant remains (global allow at opencode.jsonc:41, tracked at
jsonc-parse.js:530-536) - RECOMMENDATION: partial UPDATE block now, status flip OPEN->CLOSED
inside the Wave C commit as resolved-by-retirement.

Stale surfaces found: opencode.jsonc:16 and routing-gate.ts:33-35 name the deleted
orchestrator_append.md (hoisted to orchestrator.md, DIA-261126-q9r9); reword in the same
commit; also verify scripts/__tests__/batch-d-infra.test.mjs:179,327 against the deleted path.

Verification commands for the coder lane: make test-config (agent-name lockstep, doc-drift,
v1-keys, skills frontmatter, orchestrator-prompt drift), make test-shell,
make test-typecheck (plugin surface + node:test suite), then restart OpenCode and run
`opencode debug agents`: EXPECTED designer absent, observer present with its live system
string, and designer dispatch-by-name rejected.

Outcome: implemented (Variant A Wave C: designer mechanically disabled, UI
craft distilled into coder ui-craft skill, 17-surface lockstep landed); gates
green pending reviewer ROLE: audit per AGENTS.md section 2.5 step 6
