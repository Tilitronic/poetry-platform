# DIA-261119-9fua - S4 (group 5): simplify registry journal, stall sweep, and fetch-source

---

id: DIA-261119-9fua
title: "S4 (group 5): simplify registry journal, stall sweep, and fetch-source"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [DIA-261119-ud0v] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-19
source: inventory
date: 2026-11-19
created: 2026-11-19
updated: 2026-12-04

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

- 4b250404 (journal retirement, routing-gate repoint)
- .sdd/dev-infra/architecture.md:168 (ADR 16 cancels stall-sweep)
- .sdd/dev-infra/architecture.md:172 (ADR 16 retains fetch-source as-is)

---

## Description

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

Closed 2026-12-04 as landed in substance (campaign DIA-261112-exon).

Journal half - LANDED:

- .opencode/plugins/lib/registry.ts, journal-persistence.ts and stall-sweep.ts are ABSENT (`ls .opencode/plugins/lib/`). Retired by commit 4b250404 "refactor(plugins): retire the JSONL journal, re-point the routing gate, and land Group 6".
- The two journal-only protections were retired with their suites, not ported: empty-result detection and failureCap. `.opencode/plugins/__tests__/empty-result-detection.test.mjs` and `failure-cap.test.mjs` are ABSENT.
- Campaign record, DIA-261112-exon section "2026-12-03 - Group 6 landed: journal retirement and the re-pointed gate" item 1, verbatim: "The JSONL journal (registry.jsonl / messages.jsonl) is deleted, so two protections are RETIRED, not ported: (a) empty-result detection, (b) the failureCap / failure_cap_reached mechanism. Both wrote only to the journal and had no other output channel, and no speculative code should outlive its consumer - their two test suites were deleted whole rather than left passing vacuously."
- Routing gate re-pointed to a ticket-id correlation key: .opencode/plugins/lib/routing-gate.ts:22 imports TICKET_ID_FIND_RE from ticket-gate.ts and :159 extracts the ticket id from the dispatch text. The only remaining journal mentions are historical comments (routing-gate.ts:145, delegation-observer.ts:5); no module imports registry/journal-persistence.
- `.opencode/session/registry.jsonl` and `messages.jsonl` still exist on disk but are gitignored runtime leftovers (.gitignore:68), with mtimes of 2026-11-26 and 2026-12-03 and no writer left in the tree.

Stall-sweep half - SUPERSEDED, not outstanding:

- .sdd/dev-infra/architecture.md:168 (ADR 16) CANCELS `.opencode/plugins/lib/stall-sweep.ts` (349 lines) and its test suites; the file is deleted. tasks.md 5.2 ("keep the stall sweep as a ~60-line tail-read") is therefore superseded by ADR 16.

Fetch-source half - SUPERSEDED, not outstanding:

- .sdd/dev-infra/architecture.md:172 (ADR 16) RETAINS fetch-source (.opencode/tools/fetch-source.ts 218 lines plus .opencode/plugins/lib/destination-policy.ts 103 lines, including the 4-tier capture chain) AS-IS. tasks.md 5.3's line-count simplification target no longer governs.

Residual, tracked elsewhere and not part of this closure: the in-plugin tool port of fetch-source (tasks.md 6.8, DIA-261119-ui01).

## Re-verify

> To be filled at re-verify time.
