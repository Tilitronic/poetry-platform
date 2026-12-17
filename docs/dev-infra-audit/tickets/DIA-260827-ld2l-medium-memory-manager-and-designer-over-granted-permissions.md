# DIA-260827-ld2l - [MEDIUM] Memory-manager and designer over-granted permissions

---

id: DIA-260827-ld2l
title: "[MEDIUM] Memory-manager and designer over-granted permissions"
area: opencode-config
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-08-27
source: inventory
date: 2026-08-27
created: 2026-08-27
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

- .opencode/opencode.jsonc:503-506,518-528

---

## Description

Reaudit (DIA-260827-wfcx, 2026-08-31; W-M2) confirms designer has no permission block (opencode.jsonc:503-506); memory-manager restricts only edit (:518-528) and inherits global capabilities. Impact: artifact boundaries are prompt-only and shell can bypass edit scoping. Correct fix: explicit deny-first permission blocks for both roles.

## Verification

designer and memory-manager have explicit deny-first blocks; neither can write outside its ownership.

## Fix

Detail: memory-manager lacks bash/task denies; designer has no permission block. Both inherit broad global capabilities. Impact: artifact boundaries are prompt-only and shell can bypass edit scoping.

Fix: add explicit denies / permission block.

## Re-verify

> To be filled at re-verify time.

## UPDATE (2026-12-17, CLOSED - resolved by DIA-261217-2fgk Wave C)

Both halves of this ticket are resolved on disk:

- memory-manager: `.opencode/opencode.jsonc` carries a deny-first shell map
  (global shell deny, then read-only git plus the shelf validator grants) and
  deny-first edit scope, verified under DIA-260827-ft3z design D6. No
  over-granted shell or edit path remains.
- designer: retired by DIA-261217-2fgk (Wave C). The `designer` agent block
  and orchestrator subagent allow were removed from `.opencode/opencode.jsonc`,
  the `mimo-balanced.designer` preset was deleted,
  `.opencode/oh-my-opencode-slim.jsonc` adds `designer` to `disabled_agents`,
  and the lane was removed from `NO_TICKET_REQUIRED_LANES`, AGENTS.md routing
  prose, the model registry, and active docs. UI craft moved to the coder
  `ui-craft` skill (`.opencode/skills/ui-craft/SKILL.md`).

Evidence (captured 2026-12-17; all gates exit 0):

- `node scripts/__tests__/dia261217-2fgk-retire-designer.test.mjs` -> exit 0
  -> tests 16, pass 16, fail 0.
- `make test-config` -> exit 0 -> deny-first doc contract 10 in-scope agents;
  config gate clean.
- `bun test` root -> exit 0 -> 285 pass, 0 fail, 14230 expect calls, 12 files.
- `cd .opencode/plugins/__tests__ && bun test` -> exit 0 -> 276 pass, 0 fail,
  580 expect calls, 18 files.
- `make test-shell` -> exit 0 -> 804 ok, 0 not ok.
- `bash scripts/check-stack-ready.sh` -> exit 0 -> STACK_READY.
- `opencode debug agents` -> exit 0 -> 14 entries; designer absent; observer
  present (mode subagent, model qwen3.8-flash, color #A855F7).
- `opencode debug config` -> exit 0 -> effective agents block 16 keys;
  designer absent; observer present with 3 permission rules.
- `.opencode/plugins/__tests__/dia261204-k6mf-lane-gating.test.mjs` passes in
  the plugin suite (retired designer lane fails closed).
