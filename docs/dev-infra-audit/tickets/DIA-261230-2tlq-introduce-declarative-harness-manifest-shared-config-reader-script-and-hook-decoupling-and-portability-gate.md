# DIA-261230-2tlq - Introduce declarative harness manifest shared config reader script and hook decoupling and portability gate

---

id: DIA-261230-2tlq
title: "Introduce declarative harness manifest shared config reader script and hook decoupling and portability gate"
area: scripts
severity: Major
status: OPEN
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "developer-pre-approved OpenSpec waiver: declarative harness manifest + script portability refactoring; no openspec change required" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-30
source: inventory
date: 2026-12-30
created: 2026-12-30
updated: 2026-12-30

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

Introduce a declarative root `.harness.yaml` manifest as the single source of
harness configuration, backed by a shared zero-dependency config reader script.
Decouple non-gated scripts and hooks from hardcoded project assumptions so they
run portably, and add `scripts/check-harness-portability.sh` as a portability
gate wired into `make test-config`.

Scope summary:

- Root `.harness.yaml` declarative manifest.
- Shared zero-dependency config reader script.
- Decoupling of non-gated scripts and hooks.
- `scripts/check-harness-portability.sh` wired into `make test-config`.

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.

## Update

- OpenSpec waiver: developer pre-approved for the declarative harness manifest
  and script portability refactoring; no openspec change required.
- Scope confirmed: root `.harness.yaml`, shared zero-dependency config reader,
  decoupling of non-gated scripts/hooks, and portability gate script wired into
  `make test-config`.
