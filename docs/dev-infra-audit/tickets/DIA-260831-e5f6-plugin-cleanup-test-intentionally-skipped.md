# DIA-260831-e5f6 - Plugin cleanup test intentionally skipped

---

id: DIA-260831-e5f6
title: "Plugin cleanup test intentionally skipped"
area: tests-infra
severity: Medium
status: CLOSED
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
updated: 2026-12-16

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

Reaudit (DIA-260827-wfcx, 2026-08-31; T-M7) evidence: .opencode/plugins/**tests**/empty-result-detection.test.mjs:538-555; the plugin run reports 1 skip. Impact: process-lifetime Set cleanup can regress without a signal. Correct fix: narrow the test seam or add a behavioral reuse-session test.

## Verification

Remove the skip and confirm the cleanup test exercises the process-lifetime Set; run the plugin suite green on Linux.

## Fix

Replace the skipped cleanup test with a narrowed seam test or a behavioral reuse-session test that verifies process-lifetime Set cleanup.

## Re-verify

> To be filled at re-verify time.

## UPDATE (2026-12-16 triage)

Status set to CLOSED - V1-dead/obsolete with concrete proof.

- Subject test file .opencode/plugins/**tests**/empty-result-detection.test.mjs
  is absent at HEAD (ls fails).
- Deleted in commit 4b250404b37d5abd0a6756520a0e20b826f973c0
  ("refactor(plugins): retire the JSONL journal, re-point the routing gate,
  and land Group 6 (DIA-261112-exon)"); git log --diff-filter=D reports that
  commit as the deletion. Its sibling harness scenario
  .opencode/plugins/**tests**/harness-scenarios/empty-result-silent-failure.scenario.mjs
  was deleted in 71a57d964cb7532efd208332470969f51cbfe2b3
  (DIA-261112-exon) and is also absent at HEAD.
- No live V2 remainder: the 18 live plugin **tests**/\*.test.mjs suites contain
  no skipped cleanup test (grep for test.skip/it.skip/describe.skip returns no
  test skip).
- Checkbox disposition: this ticket carries no - [ ] checklist items; the
  Verification and Fix sections concern the deleted V1 test seam and are
  moot; Re-verify is not applicable to the deleted surface.
