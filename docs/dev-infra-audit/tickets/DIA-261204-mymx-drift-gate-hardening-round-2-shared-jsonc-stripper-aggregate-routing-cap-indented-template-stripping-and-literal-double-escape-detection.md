# DIA-261204-mymx - Drift-gate hardening round 2: shared JSONC stripper, aggregate routing cap, indented-template stripping, and literal double-escape detection

---

id: DIA-261204-mymx
title: "Drift-gate hardening round 2: shared JSONC stripper, aggregate routing cap, indented-template stripping, and literal double-escape detection"
area: scripts
severity: Major
status: OPEN
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-04
source: fix-lane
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

Follow-up to DIA-261203-j8zz (commits 73c27eeb cycle 1, 8da45cad cycle 2,
e467731e closeout). Raised by the cycle-1 and cycle-2 reviewer and the
ai-auditor during that ticket's two-axis review. Five deferred hardening items,
independent; each can land as its own commit.

### S1 - one shared JSONC stripper, not three

`strip_jsonc` is duplicated TWICE inside `scripts/check-orchestrator-prompt-drift.sh`:

- `:167` in the preset-scoped inline-prompt check heredoc (`PYEOF`).
- `:293` in the routing-audit heredoc (`PYROUT`).

Both are char-level, string-aware and behaviourally identical, so a JSONC
edge-case fix must land in both places or they diverge silently.

The third variant is a JS tokenizer, not a shell one:
`.opencode/scripts/lib/jsonc-parse.js` (the `--doc-drift` entry point invoked by
`.opencode/scripts/validate-opencode-config.sh:15`). Correction to the review
note that cited `scripts/validate-opencode-config.sh`: that path does not exist;
the file lives under `.opencode/scripts/` and delegates to the JS library.

A shared Python implementation ALREADY exists: `scripts/jsonc_strip.py`
(`strip_jsonc`), imported by `scripts/presets.py:26`. Reuse it instead of adding
a new `scripts/lib/jsonc.py`; the two heredocs can put the scripts dir on
`sys.path` and import it.

Context, out of scope here: five further inline copies exist
(`scripts/audit-agent-tool-coverage.sh:97`,
`scripts/test-builtin-containment.sh:44`,
`scripts/test-interview-enforcement.sh:38`,
`scripts/validate-agent-names.sh:122`,
`scripts/validate-model-ids.sh:78`). Listed so the next sweep knows the shape;
this ticket owns only the three named variants.

### S2 - aggregate routing byte cap

A2e caps a single lane at `ROUTING_MAX_BYTES = 1200`
(`scripts/check-orchestrator-prompt-drift.sh:351`, check at `:455`). Nine lanes
at 1199 B each inject roughly 10.8 KB into every orchestrator model call and
nothing fails. Add an aggregate ceiling over the sum of `routing_lanes` with a
documented, measured justification: the post-j8zz total is 1030 B across 9
lanes, so state the measured value, the headroom multiple and the command used
to measure it.

### S3 - indented-template stripping and header count on raw text

A4e's `strip_dead_text` (`:353-363`) removes HTML comments and fenced blocks but
deliberately NOT 4-space indented template blocks. A `FIXED_POINT:` marker that
exists only inside an indented template block therefore still satisfies the
contract.

Independently, `header_count` (`:526-530`) counts `## Dispatch payload contract`
on RAW file text, so a commented-out duplicate header still counts toward
"exactly one".

Fix both: strip dead text (including indented template blocks, or an explicitly
documented narrowing) before the marker check, and count the header on stripped
text. Constraint: the real append file keeps its live markers as prose bullets
and has zero fenced blocks - the change must keep it passing.

### S4 - literal double-escape detection

No gate scans prompt `.md` files for literal `\n` escape sequences. That is
exactly the defect that shipped in cycle 1: `.opencode/oh-my-opencode-slim/openspec-plan.md`
carried 6 literal `\n` sequences copied from double-escaped jsonc source, and
they reached the live orchestrator prompt before cycle 2 found them.

Add a gate over the OMO prompt surface that fails on a literal backslash-n where
a newline is intended (consider covering the other JSON escapes too). It must
not false-positive on prose that legitimately documents escape sequences; scope
and exemption must be explicit in the script header, with a bats case each way.

### S5 - A3f scope limit

A3f (`:498-515`) flags a lane that has a body file in BOTH
`.opencode/oh-my-opencode-slim/` and `.opencode/agents/`, but only iterates
lanes listed in the DELEGATION DIRECTORY. An unlisted lane with two body files
is unflagged - the exact shadowing failure A3f exists to catch.

Decide: widen A3f to the union of body-file stems from both directories, or
record the limit as accepted (and why) in the script header. Do not leave it
undocumented.

## Verification

- [ ] `grep -rn "def strip_jsonc" scripts/` returns only the shared module (plus
      any explicitly documented JS counterpart); both heredocs import it and
      drift bats stay green.
- [ ] The drift gate fails when the routing strings total exceeds the documented
      aggregate cap, and passes at the current ~1030 B; a bats case covers each.
- [ ] A `FIXED_POINT:` marker inside a 4-space indented block or an HTML comment
      does not satisfy A4e; a commented-out second `## Dispatch payload contract`
      header fails the count.
- [ ] A literal `\n` sequence in a lane body file fails the new gate; bats cases
      cover both the failure and the documented exemption.
- [ ] A3f either covers unlisted lanes or the accepted limit is recorded in the
      script header.
- [ ] `make test-shell` and `make test-config` exit 0.

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.
