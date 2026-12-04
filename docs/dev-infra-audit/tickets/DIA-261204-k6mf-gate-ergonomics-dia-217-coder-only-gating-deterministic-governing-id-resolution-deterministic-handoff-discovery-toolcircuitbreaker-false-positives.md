# DIA-261204-k6mf - gate ergonomics: DIA-217 coder-only gating, deterministic governing-ID resolution, deterministic handoff discovery, ToolCircuitBreaker false positives

---

id: DIA-261204-k6mf
title: "gate ergonomics: DIA-217 coder-only gating, deterministic governing-ID resolution, deterministic handoff discovery, ToolCircuitBreaker false positives"
area: opencode-config
severity: Medium
status: OPEN
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-04
source: inventory
date: 2026-12-04
created: 2026-12-04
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
evidence: []

---

## Description

Three gate-ergonomics defects in the delegation-observer plugin, all measured
live during the 2026-12-04 ledger closeout session. All three parts must land.

### Part A - relax and deduplicate the ticket gates in the ticket-gate module

- Exempt read-only lanes from DIA-217: code-navigator, researcher,
  ai-specialist, ai-auditor, reviewer, observer, architector. ALSO exempt the
  artifact writers memory-manager, conspecter, analyzer and openspec-plan,
  because research persistence, analysis, spec drafting and end-of-session
  memory writes legitimately run before an engineering ticket exists, or after
  tickets close. Concurrent-write safety for writer lanes already lives
  separately in the A1 batch predicate (isSafeTaskBatch), so it is not the
  ticket gate's job.
- Only a `coder` dispatch requires an OPEN DIA ticket. KEEP isMetaTaskBypass
  intact.
- Stop penalizing detailed briefs: resolve one explicit
  `Governing ticket: DIA-...` marker deterministically, and ignore incidental
  or historical DIA ids quoted for context. Today a brief containing several
  phrase-marked ids is rejected as ambiguous and cost two dispatches.
- Consolidate or retire the redundant downstream section-10 TICKET GATE
  (DIA-063) block alongside DIA-261203-uwmi, so a single gate owns the rule.

Acceptance A: a read-only lane dispatch with no DIA id is accepted; a coder
dispatch with no OPEN id is still refused; a brief with one `Governing ticket:`
line plus several incidental ids resolves to the marked one; the plugin suite
is green.

### Part B - deterministic handoff discovery with no glob and no bash

- Keep writing the dated handoff file for human history AND write/update a
  deterministic dateless mirror at the session handoffs directory named
  LATEST.md (either the full mirrored handoff or a branch-to-exact-path index),
  so the read-handoff command resolves with a single direct read call.
- Root cause this fixes: the handoff directory is gitignored, so glob returns
  nothing for it, and the dated filename also rolls over at midnight.
- Grant an explicit read allow on the session subtree in the opencode jsonc
  config, and update the make-handoff and read-handoff command files to the new
  resolution order.

Acceptance B: on a fresh checkout where the session directory is untracked,
read-handoff succeeds using only a read, with zero glob and zero bash;
make-handoff still writes the dated file and refreshes LATEST.md.

### Part C - ToolCircuitBreaker false positives and state eviction

- Today the breaker treats any non-subagent tool returning an empty trimmed
  result (for example an empty glob or grep search, which is a legitimate
  no-match) or a permission-rejected read probe as a tool crash, and after 3
  such empty probes it locks out subagent dispatches for 5 minutes. This
  blocked a real Step 0 verification attempt this session.
- Scope the breaker so empty search results and read-scope denials do not trip
  session lockout. Only genuine tool failures should count.
- Also close the eviction gap: add a clear(sessionID) method to
  ToolCircuitBreaker and call it from the session.deleted eviction pass, and
  clean up the pendingAdaptiveDispatches map (keyed by call id) on session
  deletion. The current eviction covers 7 containers but not the breaker, and
  the V2 contract names state-lifetime inversion as the core risk because
  plugin setup runs once per location on a long-lived host.

Acceptance C: an empty search result does not advance the breaker; three empty
probes do not lock out dispatch; a genuine tool failure still opens the
circuit; session deletion clears the breaker entry for that session; the plugin
suite is green.

Evidence context: the Step 0 verification attempt in the 2026-12-04 session was
blocked by exactly this breaker after permission-rejected read probes, and the
plugin's own state-lifecycle test documents that the breaker exposes no delete.

## Verification

- [ ] Acceptance A: read-only lane dispatch with no DIA id accepted; coder
      dispatch with no OPEN id refused; one `Governing ticket:` line plus
      incidental ids resolves to the marked id.
- [ ] Acceptance B: from a fresh checkout with an untracked session directory,
      read-handoff resolves with one read call, zero glob, zero bash.
- [ ] Acceptance C: empty search result does not advance the breaker; three
      empty probes do not lock out dispatch; a genuine failure still opens the
      circuit; session.deleted clears the breaker entry.
- [ ] `make test-config` exits 0.
- [ ] The delegation-observer plugin suite is green.

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.
