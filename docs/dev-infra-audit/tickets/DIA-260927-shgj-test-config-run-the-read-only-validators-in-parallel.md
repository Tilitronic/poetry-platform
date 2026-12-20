# DIA-260927-shgj - test-config: run the read-only validators in parallel

---

id: DIA-260927-shgj
title: "test-config: run the read-only validators in parallel"
area: tests-infra
severity: Low
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: DIA-260927-k8nh
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-09-27
source: fix-lane
date: 2026-09-27
created: 2026-09-27
updated: 2026-12-18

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

- commit:d454652dd8cafc2d5be68ea06fb1264fe0fb2fc7
- commit:3fba811e1ad8c9f1ad93b95112982fef4bef1a57
- commit:ea3ed559cef348889936f848ad24f4f08319d903
- make test-config exit 0 4s/3s 2 passes baseline 6s
- cross-ref:DIA-261218-scee

---

## Description

test-config runs ~20 read-only bash validators sequentially (~1.6 s). Run them concurrently (background jobs + wait, or xargs -P). File: Makefile:235-268. [ESTIMATE] ~1.0 s saved (1.6 s -> ~0.4 s). Risk: low (validators are pure read-only, no shared state or output deps). Constraint: preserve correct exit-code propagation and non-interleaved failure output.

## Verification

- [x] `make test-config` exit 0
- [x] Record before/after wall time

## Fix

Parallelization delivered by cross-referenced DIA-261218-scee:
scripts/run-parallel-validators.sh runs the read-only bash validators and
node suites concurrently from the Makefile test-config recipe, buffers each
command's stdout+stderr, prints buffers in argv order, and propagates the
first failing exit status.

## Re-verify

make test-config exit 0 on two consecutive passes (4 s and 3 s) vs 6 s
baseline (about 1.5x-2x faster), with read-only coverage unchanged.
Cross-reference: DIA-261218-scee; code commits d454652d, 3fba811e, ea3ed559.

## UPDATE (2026-12-16 triage)

Status set to DEFERRED: Low-severity test-config validator parallelization
estimated at approx. 1 s; validators are read-only. Future performance backlog.

## UPDATE (2026-12-18 closure)

Closed as implemented by cross-referenced DIA-261218-scee. Read-only
validators are parallelized via scripts/run-parallel-validators.sh in the
test-config recipe; two consecutive make test-config passes exit 0 in 4 s
and 3 s (baseline 6 s). Verification boxes checked; linked ticket
DIA-261218-scee carries final evidence.
