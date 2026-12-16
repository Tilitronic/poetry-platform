# DIA-260822-medh - Research and advisory audit: session handoffs, context thresholds, auto-compaction, orchestrator-model choices

---

id: DIA-260822-medh
title: "Research and advisory audit: session handoffs, context thresholds, auto-compaction, orchestrator-model choices"
area: opencode-config
severity: Major
status: DEFERRED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-08-22
source: inventory
date: 2026-08-22
created: 2026-08-22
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

Disposition the four-topic advisory audit's open recommendations (R2/R4/R5 of
ana-session-handoff-context-audit) so the shipped work and the remaining gaps
are recorded on the ticket.

## Problem

- The audit was delivered and registered:
  `knowledge/ana-session-handoff-context-audit/ana-session-handoff-context-audit-report.md`
  (shelf entry `.opencode/memory-shelf.yaml:918`). The ticket, however, still holds
  the creation template and status OPEN, so none of this is visible from the ledger.
- Open recommendations are still open in current repo state:
  - R4/G6: benchmark debt remains - `knowledge/model-registry.yaml:58`
    (`opencode-go/hy3`, `swe_bench_verified: null / no independent
reproduction archived`) and `:98` (qwen3.8-flash, null).
  - R5: no threshold authority note exists;
    `grep -n "handoff discipline\|not alternatives" docs/dev-infra-audit/NEXT-RUN.md`
    returns 0 matches.

## Verification

- [ ] Each live recommendation (R4, R5) has a disposition line in this ticket with
      file:line evidence
- [ ] R4 and R5 are fixed or linked to a new governing ticket
- [ ] `make test-config` exit 0

## Fix

Append an R1-R7 disposition table to this ticket. For the still-open items:
R5 - add the one-paragraph handoff-versus-manual-compaction threshold note to
`docs/dev-infra-audit/NEXT-RUN.md`; R4 - open/track the benchmark-fetch work.
Touch: this ticket and `docs/dev-infra-audit/NEXT-RUN.md`.

## Re-verify

```bash
grep -n "R4\|R5" docs/dev-infra-audit/tickets/DIA-260822-medh-*.md
grep -n "handoff discipline" docs/dev-infra-audit/NEXT-RUN.md               # non-empty after R5
make test-config                                                            # exit 0
```

## References

- `knowledge/ana-session-handoff-context-audit/ana-session-handoff-context-audit-report.md:412-440` (5B gaps G1-G6, 5C recommendations R1-R7)
- `.opencode/memory-shelf.yaml:918-927` (shelf registration)
- `.opencode/learnings/external-patterns/2026-08-22-adaptive-session-compaction-policy.md` (research findings, Status: APPROVED)

## UPDATE (2026-12-09 V2 retarget)

Removed from the premise: the adaptive session-compaction policy and its
`context-warning-60` event are deleted with the V1 journal/observability tier
(ADR 16 - compaction is strictly manual on V2), and R2's
`github-copilot/gpt-5.3-codex` string is no longer present in
`.opencode/oh-my-opencode-slim.jsonc`. R1 and R2 are therefore dispositioned by
deletion/shipping, not by work.

Live remainder: R4 (benchmark debt at `knowledge/model-registry.yaml:58` and
`:98`) and R5 (the missing handoff-versus-manual-compaction threshold note in
`docs/dev-infra-audit/NEXT-RUN.md`).

## UPDATE (2026-12-16 triage)

Status set to DEFERRED: the advisory audit is delivered; the live remainder is
R4 benchmark debt (knowledge/model-registry.yaml:58,98 still carry absent or
unarchived benchmark evidence) and R5, the missing handoff threshold note in
docs/dev-infra-audit/NEXT-RUN.md (grep returned no matches). Remaining work is
advisory/docs tracking; non-urgent backlog.
