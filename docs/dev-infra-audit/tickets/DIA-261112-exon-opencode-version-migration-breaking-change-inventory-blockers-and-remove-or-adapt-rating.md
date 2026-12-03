# DIA-261112-exon - OpenCode version migration: breaking-change inventory, blockers, and remove-or-adapt rating

---

id: DIA-261112-exon
title: "OpenCode version migration: breaking-change inventory, blockers, and remove-or-adapt rating"
area: scripts
severity: Medium
status: OPEN
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-12
source: inventory
date: 2026-11-12
created: 2026-11-12
updated: 2026-11-26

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

- commit:5b9118c
- file:.opencode/learnings/external-patterns/2026-11-26-dia-261112-exon-plugin-vs-plugins-key.md
- gate:make-test-config-exit-0
- gate:validate-model-ids-exit-0

---

## Description

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

Task 1.4 (ponytail) closed 2026-11-26 as a no-op: keep @dietrichgebert/ponytail as-is, no code or config change. The ruleset plugin imposes no V2 key or API constraint.

Canonical plugin-key work (dispatch label 1.5; the actual tasks.md entries are 8.3 and 9.5) applied 2026-11-26:

- 8.3 partial: .opencode/opencode.jsonc now uses the canonical OpenCode 2.x `plugins` key with the existing string entries preserved. The `skills.urls` and `mcp.servers` conversions remain pending.
- 9.5 partial: scripts/validate-observer-dedupe.sh reads `cfg.plugins ?? cfg.plugin` and handles V2 `{package, options}` entries (plus V1 tuple entries); the jsonc-parse.js --doc-drift agents reader remains pending.
- The same vacuous-read fix was applied to scripts/**tests**/batch-d-infra.test.mjs:641.

Numbering note: tasks.md entry 1.5 is the envsitter provisional-removal task, not the plugin-key work; it was left unchanged.

Rename commit: 5b9118c (fix(opencode-config): use the canonical plugins key on the V2 tree).

Boundary constraint: after this change the migration tree is V2-only for plugin loading. Running a V1 1.18.32 container against this tree would silently load no plugins because V1 knows only the `plugin` key. V1 work must happen on omo-slim-changes.

## Re-verify

> To be filled at re-verify time.

## 2026-11-26 - Group 6 pre-edit evidence (session 2)

### 1. V2 plugin load failure (measured, not inferred)

On OpenCode V2 three plugins never load, from
`~/.local/share/opencode/log/opencode.log`: `delegation-observer.ts` 51 load
attempts / 51 failures, `needs-input-observer.ts` 51/51,
`permission-ask-watchdog.ts` 9/9, `preset-model-guard.ts` 51 attempts / 0
failures. Verbatim error:
`PluginModule.LoadError: Plugin must export a default definition with an id and an effect or setup function. (cause: SchemaError(Expected object at ["default"]))`.
Consequence: on a V2 host there is currently ZERO ask-timeout protection, so
Group 4b ranks strictly after a working `Plugin.define` watchdog.

### 2. Routing-gate re-point ruling = option (B), needs a different on-disk signal

Reason: `routing-gate.ts:86-89` matches four row fields (`session_id`,
`agent === "ai-specialist"`, `event_type === "paracrine"`,
`signal_type === "dispatch.started"`); none of those fields exist in
`docs/dev-infra-audit/tickets/` or `.opencode/learnings/` (learnings headers
carry `Ticket:`/`Source:` and no session id), so session-scoped correlation is
unobtainable; but the evidence already exists on disk so no new state is
needed. New correlation key = DIA ticket id extracted from the dispatch text
via `TICKET_ID_FIND_RE` (`ticket-gate.ts:104`). Edit set:
`routing-gate.ts:67-95`, `routing-gate.ts:97-102` (input shape),
`delegation-observer.ts:2368-2373` (call site), AND delete the deny-path
registry writes at `delegation-observer.ts:2375-2404` in the same commit or
they throw TypeError once `registry.ts` is gone. Fail-closed consequence if
the scan target disappears: `routing-gate.ts:73` returns false,
`routing-gate.ts:136` sets violation true, and every coder config-work
dispatch is denied with no visible cause.

### 3. Test split - routing-order-gate.test.mjs

Split point `:393` but dependence is NON-CONTIGUOUS. Keep `:1-126` and
`:228-239` and `:394-417`; delete `:128-226` (11 cases); rewrite `:241-392`
(12 cases); drop `hasPriorAiSpecialistDispatch` from the import at `:32`.

### 4. validate-plugin-structure.sh edit set

Hard-fail lines `:33`, `:34`, `:39`, `:132-137` (Gate C positive check:
replace the `createRegistry` grep with `createTicketGate`). Dead manifest
`:67`, `:68`. MUST NOT change `:95-98` and `:108` - bats cases at
`validate-plugin-structure.bats:162-191` and `:241-257` assert the gate FAILS
on stall symbols; deleting them breaks `make test-shell`. Coupled same-commit
bats edit: `validate-plugin-structure.bats:94-101`.

### 5. Measured pre-edit baselines at HEAD b37a7eea (the ADR 16 baselines a prior static recon could not measure)

- `scripts/validate-plugin-structure.sh` exit 0, all gates PASS, 0 FAIL lines.
- `make eval-lite` exit 2 with 12 passed / 1 failed / 5 skipped; the ONLY
  failing row is DIA-068 -> `make jsonl-cross-check`, observed exit 2, root
  cause `.opencode/scripts/jsonl-cross-check.sh:381: /usr/bin/jq: Argument list too long`
  (ARG_MAX), i.e. a pre-existing tooling limit, and NOTE that
  `jsonl-cross-check` is itself one of the four Makefile targets Group 6
  deletes, so this row disappears with the deletion rather than needing a jq
  fix.
- The 5 skips are container-bound (`pytest-api-server`,
  `pytest-analytics-pipeline`, `make-test-python`, `ruff-api-server`,
  `ruff-analytics-pipeline`) because the dev container is not running.
- `scripts/validate-changelog.sh` exit 0, 1 passed.

## 2026-12-03 - Group 6 landed: journal retirement and the re-pointed gate

### 1. Journal retirement - accepted consequences

The JSONL journal (registry.jsonl / messages.jsonl) is deleted, so two
protections are RETIRED, not ported: (a) empty-result detection, (b) the
failureCap / failure_cap_reached mechanism. Both wrote only to the journal and
had no other output channel, and no speculative code should outlive its
consumer - their two test suites were deleted whole rather than left passing
vacuously. If either protection is wanted later it must be re-introduced
cleanly on a native signal inside the consolidated V2 plugin; do not resurrect
these files.

### 2. Orchestrator prompt corrected to reality

A1-A5 were re-stated as self-discipline where their logging died: A1 batch
safety check still runs and warns in the app log but writes nothing; A2 is
in-memory only; A3 dangling-dispatch detection is gone (operator owns
reconciliation); A4 records no artifacts[]; A5 is no gate.

### 3. Final gates (at the Group 6 commit)

make test-config 0, make test-shell 0 (726 ok), make test-typecheck 0,
bun test 368 pass / 1 skip, validate-plugin-structure.sh 0,
validate-changelog.sh 0.
