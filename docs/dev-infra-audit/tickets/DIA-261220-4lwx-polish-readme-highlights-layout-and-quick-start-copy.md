# DIA-261220-4lwx - Polish README highlights layout and quick start copy

---

id: DIA-261220-4lwx
title: "Polish README highlights layout and quick start copy"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-20
source: inventory
date: 2026-12-20
created: 2026-12-20
updated: 2026-12-20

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

- README.md
- a03f0fe3d211dfe83c7de0d21024fc00916288cf
- npx --no-install prettier --check README.md exit 0
- make verify-fast exit 0
- make test-config exit 0
- make test-shell exit 0 (828 tests)

---

## Description

Apply developer-directed README polish: exact 52% plugin-code metric with
corrected rounding, 1,100+ check wording without About, dot-opencode directory
entry in the layout tree, and Quick Start comments separating the interactive
TUI from verification gates. Scope is README.md plus ticket and changelog
bookkeeping only; no config or plugin files touched.

## Verification

- [x] README first bullet states 52% of V1 custom plugin code deleted or simplified in V2 (5,353 of 10,321 LOC), 38.5% deleted and 13.4% simplified.
- [x] Second bullet opens "1,100+ automated checks in under 30 seconds."
- [x] Repository Layout tree includes dot-opencode entry with agent configs, TypeScript runtime plugins, and skills comment.
- [x] Quick Start bash block separates TUI launch from verification gates with comments.
- [x] README is 145 lines (<=170) with ASCII-only content and no banned jargon or raw ticket IDs.
- [x] npx --no-install prettier --check README.md exit 0; make verify-fast exit 0; make test-config exit 0; make test-shell exit 0 (828 tests).
- [x] scripts/tickets rollup --check exit 0; changelog validation and render exit 0.

## Fix

Applied the four README edits in commit
a03f0fe3d211dfe83c7de0d21024fc00916288cf: exact 52% metric with corrected
rounding, 1,100+ opening phrase, dot-opencode tree entry, and Quick Start
comments separating the TUI from verification gates.

## Re-verify

Prettier check exit 0; make verify-fast exit 0; make test-config exit 0;
make test-shell exit 0 (828 tests); scripts/tickets rollup --check exit 0.
Developer-directed 3-point wording and layout polish; no separate reviewer
dispatch required.
