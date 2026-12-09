# DIA-260827-jtvl - Reviewer and playwright-browser skill contracts broken

---

id: DIA-260827-jtvl
title: "Reviewer and playwright-browser skill contracts broken"
area: opencode-config
severity: High
status: OPEN
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: DIA-260827-wfcx
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-08-27
source: test-lane
date: 2026-08-27
created: 2026-08-27
updated: 2026-08-27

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

- DIA-260827-wfcx

---

## Description

Reaudit (DIA-260827-wfcx, 2026-08-31; S-M1) confirms one live broken contract: playwright-browser/SKILL.md:34-36,58-72 recommends 'playwright-cli', which does not exist in the container; npx --no-install @playwright/cli fails, though the fallback 'playwright cli' works. Impact: the skill's primary recipes fail on the first command. Correct fix: standardize all playwright examples on the actually provisioned CLI.

## Verification

playwright examples run on the first command in the container.

## Fix

Standardize every playwright-browser example on the provisioned CLI (e.g. 'playwright cli' / 'npx playwright cli') rather than the nonexistent 'playwright-cli'.

## Re-verify

> To be filled at re-verify time.

## UPDATE (2026-12-09 V2 retarget)

Removed from the premise: findings 1 and 2 (book-rag grounding for the reviewer,
teaching's mandatory Python RAG) are obsolete - both skill directories are absent
from the V2 tree, so there is no skill contract left to break.

Live remainder: finding 3, the playwright-browser `playwright-cli` recipes
(`.opencode/skills/playwright-browser/SKILL.md:36,62-67`), which still recommend a
CLI that is not installed.
