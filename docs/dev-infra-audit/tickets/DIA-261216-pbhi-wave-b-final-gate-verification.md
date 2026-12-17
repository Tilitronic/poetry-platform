# DIA-261216-pbhi - Wave B final gate verification

---

id: DIA-261216-pbhi
title: "Wave B final gate verification"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-16
source: inventory
date: 2026-12-16
created: 2026-12-16
updated: 2026-12-16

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
evidence: []

---

## Description

Verification umbrella for the final gates of Agent-Consolidation Wave B
(DIA-261216-lird) on branch `refactor/consolidate-reviewer-auditor`. Closes
before gate execution so the gates run on the resulting final HEAD.

Final gate list:

- make test-config
- make test-shell
- root bun test
- plugin tests bun test (run from plugin tests directory)
- pnpm typecheck --force
- pnpm verify:format (twice)
- openspec validate --all --strict
- bash scripts/check-stack-ready.sh
- bash scripts/validate-memory-shelf.sh
- scripts/tickets rollup --check
- opencode debug agents / opencode debug config

## Verification

- [ ] All final gates above exit 0 on FINAL_HEAD_SHA (evidence captured)
- [ ] opencode debug config shows reviewer read-only permissions and empty mcps, ai-auditor absent
- [ ] git status --porcelain clean after gates
- [ ] FINAL_HEAD_SHA recorded

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.
