# DIA-261204-bnr2 - headless permission: bash ask resolves to allow under the unattended ruleset - convert ask rules to explicit deny/allow

---

id: DIA-261204-bnr2
title: "headless permission: bash ask resolves to allow under the unattended ruleset - convert ask rules to explicit deny/allow"
area: plugins
severity: Critical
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

In headless (overnight) operation the host's unattended permission ruleset
resolves a shell `ask` verdict to `allow`, so any `bash: "ask"` entry in the
opencode jsonc config is effectively a silent allow. That silently defeats the
config-work guard: the write-gate plugin is the real guard, not the ask rule.

Tasks:

- (a) audit every `bash: "ask"` rule in the jsonc config and convert each to an
  explicit `deny` or `allow` decision, with no interactive prompts and no
  timeouts (they would stall unattended runs);
- (b) record a hard blocking constraint on existing ticket DIA-261119-kq8x to
  RETAIN the bash write gate module - the ask rule is not a guard and must not
  be treated as a substitute for it.

Note on ledger vocabulary: the dispatch brief rated this High; the ledger has
no High level, so it is filed as Critical (the next level above Major).

## Verification

- [ ] No `bash: "ask"` entries remain in the opencode jsonc config.
- [ ] Each converted rule carries a stated rationale.
- [ ] The retain-constraint for the bash write gate module is present on
      DIA-261119-kq8x.
- [ ] Config validation (`make test-config`) exits 0.

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.
