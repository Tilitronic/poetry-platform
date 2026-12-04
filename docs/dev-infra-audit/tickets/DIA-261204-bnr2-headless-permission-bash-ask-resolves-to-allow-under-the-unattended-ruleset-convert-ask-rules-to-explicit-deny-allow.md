# DIA-261204-bnr2 - headless permission: bash ask resolves to allow under the unattended ruleset - convert ask rules to explicit deny/allow

---

id: DIA-261204-bnr2
title: "headless permission: bash ask resolves to allow under the unattended ruleset - convert ask rules to explicit deny/allow"
area: plugins
severity: Critical
status: CLOSED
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

CLOSED 2026-12-04 with captured gate evidence. Converted in d5347050, with the
tracked truth-corrections in f7ec5e65.

Captured evidence, one entry each:

- Before: 5 `ask` values, all in the global shell map. After: 0 `ask` values
  anywhere in the jsonc surface.
- Merged runtime config proof: all five rules resolve with effect `deny`, and
  the merged document contains zero `effect: ask` entries.
- Guard proof: temporarily reverting one rule to `ask` makes the new assertion
  fail; restoring it passes - the guard bites.
- Overnight profile: its own rules already denied the same five; comment-only
  corrections applied, no rule changed.
- `make test-config` exit 0, `make test-shell` exit 0, `make test-typecheck`
  exit 0.
- Documentation truth-corrections: the git-permissions skill, the overnight
  script header, and the gate working set. The two ai-specialist research
  records are tracked in git.

Task (b), the retain-constraint for the bash write gate module, was recorded on
DIA-261119-kq8x at 1418181 (that ticket is blocked on this one).

## Re-verify

Verified 2026-12-04: zero `ask` values remain in the jsonc surface (checked
against the merged document, not only the source files), every converted rule
carries its rationale comment, and the retain-constraint for the bash write gate
module is present on DIA-261119-kq8x.
