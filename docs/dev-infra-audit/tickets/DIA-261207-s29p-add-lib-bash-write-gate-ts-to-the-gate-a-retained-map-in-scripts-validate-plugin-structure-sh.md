# DIA-261207-s29p - add lib/bash-write-gate.ts to the Gate A retained map in scripts/validate-plugin-structure.sh

---

id: DIA-261207-s29p
title: "add lib/bash-write-gate.ts to the Gate A retained map in scripts/validate-plugin-structure.sh"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-07
source: fix-lane
date: 2026-12-07
created: 2026-12-07
updated: 2026-12-07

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

`.opencode/plugins/lib/bash-write-gate.ts` (289 lines) is HARD-RETAINED by
standing policy, yet it is absent from the Gate A retained map in
`scripts/validate-plugin-structure.sh:35-42` (`gateA_symbols` and the
`retained` array), which lists only capability, ticket-gate, formatter,
circuit-breaker and errors.

Why the retention is hard, not advisory: the permission `ask` rule is NOT a
substitute for this module, because headless unattended resolution turns `ask`
into allow (DIA-261204-bnr2). The bash write gate is the real guard for writes.

Why that matters structurally: Gate A is what makes a silent deletion visible.
Every module in the map fails the gate when its production importer or a
canonical symbol reference disappears. `bash-write-gate.ts` has neither entry,
so nothing structural prevents its deletion, shrink, re-point or replacement -
a policy that lives only in prose and in a developer waiver.

Scope: add the module to that map only. One `gateA_symbols` entry plus its
name in the `retained` array, with a canonical symbol that `delegation-observer.ts`
really uses outside the import (`classifyBashWrite`, imported at `:83`).
No behaviour change, no new gate, no symbol added to `prohibited_symbols`.

## Verification

- [ ] `gateA_symbols` in `scripts/validate-plugin-structure.sh:35-42` has a `["bash-write-gate"]` entry naming `classifyBashWrite`, and `retained` includes `bash-write-gate`.
- [ ] `make test-config` passes with the module present (Gate A green, no new failure).
- [ ] Negative check: removing the `classifyBashWrite` usage from `delegation-observer.ts`, or deleting the module, makes the gate FAIL with a message naming bash-write-gate - proving the entry is load-bearing rather than vacuous.
- [ ] No other gate list changes: `prohibited_symbols` and the Gate B manifest stay untouched.

## Fix

> MERGED into DIA-261023-fuvx on 2026-12-07 - do not implement here; the Gate A manifests change (envelope-gate, routing-gate, bash-write-gate) is tracked under DIA-261023-fuvx.

## Re-verify

MERGED (duplicate) on 2026-12-07 by developer ruling, into DIA-261023-fuvx
"validate-plugin-structure Gate A does not enumerate newer lib helpers".

DIA-261023-fuvx now enumerates envelope-gate, routing-gate AND
bash-write-gate: its Description carries this ticket's rationale (the module
is HARD-RETAINED because headless unattended resolution turns the permission
ask into allow, DIA-261204-bnr2) and its Verification gained the matching
acceptance criterion for the `classifyBashWrite` entry in `gateA_symbols` /
`retained` plus the clean-plugin fixture import.

No work was performed under this id and none is lost - the scope text lives
in DIA-261023-fuvx. A future worker must implement the Gate A manifests
change under DIA-261023-fuvx, not under this id. This file is kept as the
audit trail for the merge.
