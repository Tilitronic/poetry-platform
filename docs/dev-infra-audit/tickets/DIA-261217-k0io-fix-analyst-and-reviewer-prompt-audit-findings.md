# DIA-261217-k0io - Fix analyst and reviewer prompt audit findings

---

id: DIA-261217-k0io
title: "Fix analyst and reviewer prompt audit findings"
area: scripts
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
files_touched: []
artifacts: []
evidence:

- commit:2c1246ff
- commit:bd6166e3
- commit:53858265
- commit:0690c4a0
- commit:507d07ee
- final-gates:all-exit-0

---

## Description

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

Closure record (2026-12-17, DIA-261217-k0io):

Commits:

- 2c1246ff docs(prompts): fix analyst and reviewer prompt audit findings
- bd6166e3 docs(prompts): apply auditor and reviewer prompt audit follow-ups
- 53858265 docs(learnings): register ai-specialist gate for FIXED_POINT parser strictness
- 0690c4a0 fix(plugins): enforce standalone column-0 FIXED_POINT parser
- 507d07ee fix(plugins): reject malformed FIXED_POINT lines fail-closed

Summary of fixes:

- Analyst/reviewer prompts and contracts: removed retired clean-termination
  mode from review-re-verify skill; reviewer delegation now forbids subagents;
  analyst ID/path mapping (ana/res allocate-id), mode-marker contract and
  envsitter deny; orchestrator/research-pipeline paths swept; reviewer.md
  ASCII-only templates and audit output contract; lessons.md superseded
  pipe-placeholder guidance; model-registry reviewer-seat comments fixed;
  AIHero baseline wording removed from AGENTS.md section 2.5 item 6.
- Strict fail-closed FIXED_POINT parser: collects standalone column-0 lines
  outside fences, rejects any malformed column-0 line first (even alongside a
  valid marker), then missing standalone, then duplicate; inline/indented/
  fenced mentions inert; ROLE: audit inert; docs synced; edge tests added.

Final gates (all exit 0):

- make test-config: EXIT=0 (All checks passed; 22/0, 21/0, 6/0, 1/0 x2, 34/0
  validators; node suites 78/0, 40/0, 5/0, 7/0, 6/0; plugin typecheck clean;
  validate-plugin-structure all structural gates PASS)
- make test-shell: EXIT=0 (TAP 1..804, 804 ok, 0 not ok)
- bun test (.opencode/plugins/**tests**): EXIT=0 (275 pass, 0 fail, 579
  expect() calls, 18 files)
- pnpm typecheck --force: EXIT=0 (Tasks: 6 successful, 6 total)
- pnpm verify:format run 1: EXIT=0 (All matched files use Prettier code style!)
- pnpm verify:format run 2: EXIT=0 (All matched files use Prettier code style!)
- openspec validate --all --strict: EXIT=0 (Totals: 60 passed, 0 failed (60 items))
- bash scripts/check-stack-ready.sh: EXIT=0 (STACK_READY)
- bash scripts/validate-memory-shelf.sh: EXIT=0 (1 passed, 0 failed)
- scripts/changelog-add: EXIT=0 (entry appended; validate 1 passed, 0 failed;
  render wrote 216 entries)

## Re-verify

- Manual restart-verify remains pending on the developer: restart OpenCode
  after this campaign and confirm the live plugin load / functional dispatch
  smoke (the implementer lane cannot restart the live OpenCode TUI session).
- After restart, run a reviewer dispatch smoke to confirm the strict
  FIXED_POINT parser behavior (standalone column-0 marker accepted; malformed
  column-0 line rejected).
- Automated final gates are green (see Fix); ticket closed on that evidence.
