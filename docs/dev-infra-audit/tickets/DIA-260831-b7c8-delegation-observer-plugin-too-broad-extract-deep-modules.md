# DIA-260831-b7c8 - Delegation observer plugin too broad extract deep modules

---

id: DIA-260831-b7c8
title: "Delegation observer plugin too broad extract deep modules"
area: opencode-config
severity: Medium
status: OPEN
blocked_by: []
parent_epic: DIA-260827-wfcx
gate_state: "skipped"
gate_triggers: []
gate_waivers: []
gate_override: ""
discovered: 2026-08-31
source: inventory
date: 2026-08-31
created: 2026-08-31
updated: 2026-08-31

# --- Session Attribution (v2 schema, optional) ---

session_id: ""
lane_id: ""
agent: ""
model: ""
parent_session_id: ""
attempts: 0
lease_expires_at: ""
files_touched: []
artifacts: []
evidence: []

---

## Description

Reaudit (DIA-260827-wfcx, 2026-08-31; C-M6) evidence: `.opencode/plugins/delegation-observer.ts`
was 4985 lines and in one closure combined ticket authorization, lifecycle,
routing policy, formatting, telemetry and tools. Impact: cross-gate control flow
was hard to prove locally; prior bugs arose exactly between gates and lifecycle
paths. Correct fix: do not split for size alone. Extract deep pure Modules on real
seams and keep the plugin an Adapter to OpenCode hooks. Design-gated: extract on
real seams (ticket authorization, routing policy, formatting).

## Verification

After extraction, confirm each extracted Module has unit tests and the plugin delegates to them; existing behavioral coverage (reload dedupe, ticket gates, formatter) still passes.

## Fix

Extract pure Modules on real seams: ticket authorization, routing policy, formatting. Keep delegation-observer a thin Adapter over OpenCode hooks. Design-gated: split only on genuine seams, not by line count.

## Re-verify

> To be filled at re-verify time.

## UPDATE (2026-12-09 V2 retarget)

Removed from the premise: the handoff-persistence, lifecycle/apoptosis and
active-registry seams are deleted with the V1 plugin surface (ADR 16), and the
plugin is now 915 lines plus seven `lib/*.ts` modules.

Live remainder: keep deepening the ticket-authorization
(`lib/ticket-gate.ts`), routing-policy (`lib/routing-gate.ts`) and formatting
(`lib/formatter.ts`) seams - the same design-gated split, without the dead seams
and without a line-count target.
