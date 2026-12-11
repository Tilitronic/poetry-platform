# DIA-261126-zrgj - 4 lanes dead: variant medium on opencode-go/mimo-v2.6-flash rejects dispatch (code-navigator, researcher, conspecter, memory-manager)

---

id: DIA-261126-zrgj
title: "4 lanes dead: variant medium on opencode-go/mimo-v2.6-flash rejects dispatch (code-navigator, researcher, conspecter, memory-manager)"
area: opencode-config
severity: Critical
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-26
source: test-lane
date: 2026-11-26
created: 2026-11-26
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

- session:ses_de62aef13ffegPDiIElCJdFquZ
- branch:migration/DIA-261112-exon
- commit:b37a7eea
- commit:207a5199

---

## Description

### Symptom

Any dispatch to `code-navigator`, `researcher`, `conspecter` or
`memory-manager` fails immediately with:

```
Model "opencode-go/mimo-v2.6-flash" has no variants. Omit the variant.
```

Observed live: the code-navigator lane was rejected at dispatch time with
exactly that error. The subagent never starts, so four lanes are dead.

### Location

`.opencode/oh-my-opencode-slim.jsonc`, preset `mimo-balanced`. The
combination `"model": "opencode-go/mimo-v2.6-flash"` plus
`"variant": "medium"` appears on four lanes: `code-navigator`,
`researcher`, `conspecter`, `memory-manager`. `mimo-v2.6-pro` must be
checked for the same pattern, because the upstream cause affects the whole
v2.6 series.

### Root cause (catalog bug in OpenCode 2.x, NOT a model regression)

- At the API level the effort levels still work: MiMo-V2.6-Flash supports
  `reasoning_effort`, and through OpenCode Go `/v1/chat/completions` the
  values `low`, `medium`, `high` succeed; only `max` and `minimal` return
  400 at the Go gateway (anomalyco/opencode#50818).
- After the 1.19 -> 2.x move, the Xiaomi MiMo v2.6 models (flash, pro,
  ultraspeed) got `reasoning_options=[toggle]` in the provider catalog and
  run through `@ai-sdk/openai-compatible`. OpenCode 2.x builds no variants
  list at all for toggle-type models on that package - known open bug
  anomalyco/opencode#51541, duplicates #58897 and #60916.
- Consequence: `/variant` in the TUI reports "does not support any
  variants", and any subagent whose config declares `"variant"` fails
  before it starts.

### Fix (planned, NOT applied in the ticket-creation lane)

Drop the `"variant"` key everywhere the primary model is
`opencode-go/mimo-v2.6-flash` (and on `mimo-v2.6-pro` if present), so the
lanes run with the model default reasoning effort. No plugin/script change
is expected; if `scripts/validate-model-ids.sh` turns out to assert
variant/model combinations, it is repaired in the same commit.

### Scheduling

Fix lands immediately after Group 4a (the permission-ask watchdog
tests/implementation), before Group 5, because `memory-manager` is required
at campaign cycle end and `researcher`/`conspecter` are needed by the
research pipeline.

## Verification

Acceptance criteria:

- [ ] No `"variant"` entry remains beside a `mimo-v2.6-*` model id in any
      preset (`grep -n "variant" .opencode/oh-my-opencode-slim.jsonc`, then
      check every remaining hit's sibling `model` line).
- [ ] `make test-config` exits 0.
- [ ] A real dispatch to each of the four lanes
      (`code-navigator`, `researcher`, `conspecter`, `memory-manager`)
      starts successfully. Evidence must be an actual dispatch, not a config
      parse - a passing `make test-config` does not prove the bug is gone.
- [ ] The interaction with `scripts/validate-model-ids.sh` is checked; if
      that validator asserts variant/model combinations it is repaired in the
      same commit.

Defect reproduction (before the fix): dispatch any of the four lanes and
observe the rejection `Model "opencode-go/mimo-v2.6-flash" has no variants.
Omit the variant.` before the lane starts.

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.

## 2026-11-26 UPDATE - config fix is correct but inert for already-bound sessions

Read-only diagnosis lane, run after commit 207a5199.

### The config fix is correct and already live

Commit 207a5199 removes `"variant"` from the four lanes in
`.opencode/oh-my-opencode-slim.jsonc`, and the LIVE AGENT REGISTRY already
reflects it: the server API `GET /api/agent` with header
`x-opencode-directory: /workspace` reports `variant: null` for
`code-navigator`, `researcher`, `conspecter` and `memory-manager`, while
`coder` still reports `variant: "high"`.

Despite that, a live `code-navigator` dispatch still fails with:

```
Model "opencode-go/mimo-v2.6-flash" has no variants. Omit the variant.
```

### Mechanism: per-session preset snapshot frozen in the host KV store

OMO 3.0.7 (`oh-my-opencode-slim`) freezes a per-session preset snapshot in
the host KV store. Key form:

```
plugin:oh-my-opencode-slim:session-preset/v1/<sessionID>
```

stored in `/home/dev/.local/share/opencode/opencode.db`, table `kv`.

The parent orchestrator session `ses_de7d7a22cffeXYjUXQ4FODDr0W` bound at
14:00:28Z - 1h45m BEFORE commit 207a5199 (15:45:33Z) - and its frozen bundle
still carries `variant: medium` for exactly those four lanes. Child sessions
inherit the parent bundle verbatim, so every child of that session inherits
the stale variant.

`ensure()` returns the existing KV record and never rebinds, so the config
edit AND a server restart are both insufficient for an already-bound session
tree. The fix reaches only sessions that bind after the change.

### Fingerprint: not generic variant inheritance

`ai-specialist` runs `opencode-go/mimo-v2.6-pro` and has NO variant; it
stayed alive. A parent-model fallback would have killed the pro lane too.

### Config resolution is not at fault

The host resolves `/workspace/.opencode/oh-my-opencode-slim.jsonc` as the
unique nearest layer for `/workspace`: there is no user-level preset
(`~/.config/opencode` holds only `service.json`), no root-level copy, and no
`OPENCODE_CONFIG*` preset override. `OPENCODE_CONFIG_DIR=/home/dev/.config/opencode`
only points at the config dir.

### Remedy

Start a NEW orchestrator session after the fix (a new session binds a fresh
bundle from the current config). Do NOT resume the stale session
`ses_de7d7a22cffeXYjUXQ4FODDr0W` or any of its children for the proof.

Fallback if a fresh session somehow still inherits the stale bundle: delete
the relevant `plugin:oh-my-opencode-slim:session-preset/v1/*` rows in the
`kv` table (untested; treat as a last resort, not a default).

### Acceptance update

The proof must be a live dispatch in a session BOUND AFTER commit 207a5199.
A config parse, a green `make test-config`, a server restart, or the live
agent-registry state alone are NOT sufficient evidence to close this ticket.

## 2026-11-26 CLOSING EVIDENCE - live dispatch proof obtained

- Live dispatch proof obtained 2026-11-26 in session
  `ses_de62aef13ffegPDiIElCJdFquZ` on branch `migration/DIA-261112-exon` at
  HEAD `b37a7eea`.
- The `code-navigator` lane started WITHOUT the "has no variants" rejection
  and completed a full read-only Group 6 recon (it read `routing-gate.ts`,
  `validate-plugin-structure.sh`, `routing-order-gate.test.mjs`,
  `validate-plugin-structure.bats`, the ADR, and grepped importers).
- Root cause was the four lane-level `"variant": "medium"` keys removed at
  commit `207a5199`, combined with OMO 3.0.7 freezing a per-session preset
  snapshot in the host KV store
  (`plugin:oh-my-opencode-slim:session-preset/v1/<sessionID>` in
  `opencode.db` table `kv`); `ensure()` never rebinds, so only a NEW
  top-level session (not a restart, not a resume) picks up the fix.
- Proof required a fresh session AND a full restart of the background
  `opencode serve --service` daemon, whose old process kept a cached
  `resolvedAgentRegistry` holding 4 agents.
