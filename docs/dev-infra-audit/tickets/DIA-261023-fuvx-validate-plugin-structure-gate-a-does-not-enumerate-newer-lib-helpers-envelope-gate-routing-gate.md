# DIA-261023-fuvx - validate-plugin-structure Gate A does not enumerate newer lib helpers (envelope-gate, routing-gate)

---

id: DIA-261023-fuvx
title: "validate-plugin-structure Gate A does not enumerate newer lib helpers (envelope-gate, routing-gate)"
area: scripts
severity: Minor
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: DIA-261023-d6b9
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-10-23
source: fix-lane
date: 2026-10-23
created: 2026-10-23
updated: 2026-12-08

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

`scripts/validate-plugin-structure.sh:35-42` hardcodes the `gateA_symbols`
association array and the `retained` array. None of `envelope-gate`,
`routing-gate` or `bash-write-gate` appears in either manifest (the
enumerated libs are capability, ticket-gate, formatter, circuit-breaker,
errors).

Consequence: Gate A's "retained symbol referenced outside its import"
property is not enforced for `evaluateEnvelopeDuplication`. A future edit
that keeps the import but drops the call site at
`.opencode/plugins/delegation-observer.ts:1862-1867` still passes the
structural gate. The behaviour test would catch it, but the structural
invariant would silently rot.

Fix shape: add both libs to the manifests and update the clean-plugin
fixture in `scripts/__tests__/validate-plugin-structure.bats:52-70`, which
hardcodes the imports required to pass Gate A in Gate C negative tests.

Merged scope (developer ruling, 2026-12-07): `bash-write-gate` is a special
case of this defect and is folded in here. `.opencode/plugins/lib/bash-write-gate.ts`
(289 lines, exports `classifyBashWrite`, used at
`.opencode/plugins/delegation-observer.ts:1373`) is HARD-RETAINED by standing
policy - the permission `ask` rule is not a guard, because headless unattended
resolution turns `ask` into allow (DIA-261204-bnr2) - yet it is absent from
both the `gateA_symbols` map and the `retained` array, so nothing structural
prevents its deletion, shrink, re-point or replacement. Its scope text was
carried here from DIA-261207-s29p, which is closed as a duplicate: implement
the manifest change under this id, never under that one.

Origin: ai-auditor condition 3 of DIA-261023-d6b9 (Suggestion severity).
Routing: `scripts/` is section 2.4 dev-infra, not section 2.5 config.

## Verification

- [ ] `scripts/validate-plugin-structure.sh:30-40` manifests list
      `envelope-gate` and `routing-gate` in both `gateA_symbols` and
      `retained`.
- [ ] `scripts/__tests__/validate-plugin-structure.bats:52-70`
      clean-plugin fixture imports the new libs' symbols so Gate C
      negative tests still pass.
- [ ] `make test-shell` (or the validate-plugin-structure bats target)
      exits 0.
- [ ] `scripts/validate-plugin-structure.sh:35-42` manifests list
      `bash-write-gate` with its `classifyBashWrite` symbol in both
      `gateA_symbols` and `retained`, and the clean-plugin fixture in
      `scripts/__tests__/validate-plugin-structure.bats` imports that symbol
      too so Gate C negative tests keep passing.

## Fix

> To be filled at fix time.

## Re-verify

Verified 2026-12-08 under campaign DIA-261112-exon (Commit A), on the tree that
also deletes `lib/capability.ts` and `lib/circuit-breaker.ts`.

Manifest: `scripts/validate-plugin-structure.sh` now enumerates exactly the six
live lib modules, in BOTH the `gateA_symbols` map and the `retained` array:

    errors          -> errorMessage
    ticket-gate     -> scanTickets isMetaTaskBypass
    routing-gate    -> evaluateRoutingGate
    envelope-gate   -> evaluateEnvelopeDuplication
    bash-write-gate -> classifyBashWrite
    formatter       -> runEditTimeFormatter

That closes the original defect (`evaluateEnvelopeDuplication` was unenforced)
and the merged `bash-write-gate` half: `classifyBashWrite` now sits in both
manifests, so the DIA-261204-bnr2 hard-retain decision is structurally enforced
and an edit that keeps the import while dropping the call site fails Gate A.

Gate B is deliberately unchanged: the deleted modules' symbols
(`ToolCircuitBreaker`, `CB_WINDOW_SIZE`, `CB_ERROR_THRESHOLD`,
`CB_COOLDOWN_MS`, `mintCapabilityToken`, `verifyCapabilityToken`,
`CAPABILITY_SECRET`) stay on the prohibited list as anti-resurrection guards.
The inline-HMAC guard is now unconditional - any `createHmac ... sha256` in the
shell fails - because there is no `lib/capability.ts` left to import from.

Fixture: the clean-plugin fixture and all four negative fixtures in
`scripts/__tests__/validate-plugin-structure.bats` were rewritten to the
six-module import block. Test count stays 11; the "total=2 usage=0" branch
assertion still holds for the new map.

Measured, not predicted:

- `bash scripts/validate-plugin-structure.sh` exit 0, 33 PASS / 0 FAIL, final
  line "validate-plugin-structure.sh: all structural gates PASS".
- `make test-shell` exit 0, 731 ok / 0 not ok.
- `make test-config` exit 0.
