# DIA-261119-tnx5 - B4 (group 9): repair four V1-shaped validators and two vacuous readers; test-config checkpoint

---

id: DIA-261119-tnx5
title: "B4 (group 9): repair four V1-shaped validators and two vacuous readers; test-config checkpoint"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [DIA-261119-km3j] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-19
source: inventory
date: 2026-11-19
created: 2026-11-19
updated: 2026-12-10

# --- Session Attribution (v2 schema, optional) ---

session_id: ""
lane_id: ""
agent: ""
model: ""
parent_session_id: ""
attempts: 0
lease_expires_at: "" # ISO-8601; set on DISPATCHED, cleared on COMPLETE
files_touched: ["scripts/test-builtin-containment.sh", "scripts/audit-agent-tool-coverage.sh", "scripts/validate-observer-dedupe.sh", "scripts/__tests__/batch-d-infra.test.mjs", ".opencode/scripts/lib/jsonc-parse.js", ".opencode/scripts/validate-opencode-config.sh", ".opencode/scripts/validate-skills.sh"]
artifacts: ["docs/dev-infra-audit/tickets/DIA-261119-tnx5-b4-group-9-repair-four-v1-shaped-validators-and-two-vacuous-readers-test-config-checkpoint.md", "scripts/test-builtin-containment.sh", "scripts/audit-agent-tool-coverage.sh", "scripts/validate-observer-dedupe.sh", "scripts/__tests__/batch-d-infra.test.mjs", ".opencode/scripts/lib/jsonc-parse.js", ".opencode/scripts/validate-opencode-config.sh", ".opencode/scripts/validate-skills.sh"]
evidence: ["9.1 test-builtin-containment.sh:93-94 derives disabled from the native V2 flag, :96 no V1 permission.task fallback (F-08), :19 and :200-202 N3 absent by design", "9.2 audit-agent-tool-coverage.sh:204-206 agents-then-agent, :212-215 permissions-then-permission, :90-92 both generations documented, :505-511 and :367-368 refuse a vacuous pass", "9.2 jsonc-parse.js --v1-keys :641-695 wired at validate-opencode-config.sh:60-69, reachable from Makefile:286-288 under test-config", "9.2 v1-keys probe on a scratch copy: injected root permission -> FAIL 1 leftover V1 config key(s) exit 1; pristine -> ok no leftover V1 keys exit 0", "9.3 validate-skills.sh:440-441 rejects V1 root command, :442 commands, :450 agents, :158 declaration key set", "9.4 batch-d-infra.test.mjs:152-153,161 dual-read, :222-234 V2-native shape and no V1 agent/permission return", "9.5 validate-observer-dedupe.sh:102 plugins-then-plugin and :118 unwraps package/options; jsonc-parse.js:286-289 agents-then-agent plus hard fail on a vacuous pass", "9.6 make test-config exit 0 with 51 PASS lines at HEAD dddd18c on 2026-12-10", "syntax sanity: bash -n exit 0 on test-builtin-containment.sh, audit-agent-tool-coverage.sh, validate-observer-dedupe.sh, validate-opencode-config.sh; node --check jsonc-parse.js exit 0"]

---

## Description

Group 9 (B4) repairs the four validators still shaped for the V1 config schema
and the two readers that could pass vacuously, then records the full
`make test-config` checkpoint. Criteria source:
`openspec/changes/opencode-v2-migration/tasks.md` section 9 (tasks 9.1-9.6).
The ticket was batch-created from the inventory with an unfilled body (no
description, no evidence); the work it names landed across the Wave 3 commits,
so this block reconstructs the criteria from the task list and closes the
ticket against a read-only audit of HEAD `dddd18c`.

## Verification

- [x] 9.1 `scripts/test-builtin-containment.sh`: `disabled:<name>` is derived from the native V2 flag at `:93-94` (`(agents.get(name) or {}).get("disabled") is True`), and `:96` states there is deliberately no V1 `permission.task` fallback (F-08).
- [x] 9.1 N3: build/plan/scout expectations are absent on purpose (`:19`, `:200-202`); their AGENTS.md section 9 lockstep is owned by `scripts/validate-agent-names.sh`.
- [x] 9.2 dual-read: `scripts/audit-agent-tool-coverage.sh` reads V2 `agents` then V1 `agent` (`:204-206`) and V2 `permissions` then V1 `permission` (`:212-215`); both generations are documented at `:90-92`.
- [x] 9.2 anti-vacuity: a config with no readable agent block hard-fails instead of printing a green zero (`:505-511`), and the shell side refuses an empty first-agent probe (`:367-368`).
- [x] 9.2 leftover-V1-key mode: `.opencode/scripts/lib/jsonc-parse.js --v1-keys` (`:641-695`) is wired at `.opencode/scripts/validate-opencode-config.sh:60-69` (call at `:66`) and is reachable from `Makefile:286-288` under the `test-config:` target.
- [x] 9.2 negative probe (read-only, scratch copy): injecting a root `"permission": {}` produced `FAIL  ... 1 leftover V1 config key(s)` with exit 1, while the pristine file produced `ok: ... no leftover V1 keys` with exit 0.
- [x] 9.3 `.opencode/scripts/validate-skills.sh`: raises on a V1 root `command` (`:440-441`), reads native `commands` (`:442`) and `agents` (`:450`, documented V1 `agent` fallback at `:452`), allowed declaration key set at `:158`.
- [x] 9.4 `scripts/__tests__/batch-d-infra.test.mjs`: dual-read helpers (`:152-153`, `:161`) and V2-native shape assertions (`:222-234`), including "the V1 `agent` block must not come back" and `permission` undefined.
- [x] 9.5 vacuous reader 1: `scripts/validate-observer-dedupe.sh:102` reads `cfg.plugins ?? cfg.plugin`, unwraps `{package, options}` entries (`:118`), and fails closed on a non-array plugin key.
- [x] 9.5 vacuous reader 2: `.opencode/scripts/lib/jsonc-parse.js:286-289` reads `cfg.agents ?? cfg.agent` and hard-fails on an empty or absent block instead of a vacuous green.
- [x] 9.6 checkpoint: `make test-config` exit 0 with 51 PASS lines, run 2026-12-10 at HEAD `dddd18c` (log tail: `validate-plugin-structure.sh: all structural gates PASS`).
- [x] Syntax sanity re-run by this lane: `bash -n` exit 0 on `test-builtin-containment.sh`, `audit-agent-tool-coverage.sh`, `validate-observer-dedupe.sh`, `validate-opencode-config.sh`; `node --check` exit 0 on `jsonc-parse.js`.

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.

## UPDATE 2026-12-10 W4-C1 (closure)

Criteria reconstructed from `openspec/changes/opencode-v2-migration/tasks.md`
section 9 ("B4 validator repairs and vacuous readers", tasks 9.1-9.6) because
this ticket was batch-created with the generator template body unfilled. The
work itself landed earlier, across the Wave 3 commits; this lane is
bookkeeping + documentation only (doc-only edit: this ticket file).

Stale blocker: `blocked_by: [DIA-261119-km3j]` is cleared in fact - that
ticket's status is `CLOSED` (verified via `scripts/tickets show`). The
`blocked_by` line is left untouched as history.

Evidence list (each re-confirmed by grep/sed at HEAD `dddd18c`):

- 9.1 `scripts/test-builtin-containment.sh:93-94` disabled derivation from the
  native V2 flag; `:96` no V1 `permission.task` fallback (F-08); `:19` and
  `:200-202` N3 (build/plan/scout) deliberately removed, owned by
  `scripts/validate-agent-names.sh`.
- 9.2 `scripts/audit-agent-tool-coverage.sh:204-206` (`agents` then `agent`),
  `:212-215` (`permissions` then `permission`), `:90-92` both generations
  documented; anti-vacuity at `:505-511` (zero agents audited is a FAIL) and
  `:367-368` (empty first-agent probe refused).
- 9.2 leftover-V1-key mode: `.opencode/scripts/lib/jsonc-parse.js:641-695`
  implements `--v1-keys`, wired at
  `.opencode/scripts/validate-opencode-config.sh:60-69` and reachable from
  `Makefile:286-288` under `test-config:`.
- 9.2 negative probe: a scratch copy with an injected root `"permission": {}`
  produced `FAIL  .scratch/v1key-probe.jsonc: 1 leftover V1 config key(s):` and
  `  - root "permission" is a V1 key (V2: "permissions")`, exit 1. The pristine
  file produced `ok: .opencode/opencode.jsonc: no leftover V1 keys (...)`,
  exit 0.
- 9.3 `.opencode/scripts/validate-skills.sh:440-441` rejects a V1 root
  `command`; `:442` reads native `commands`; `:450` reads `agents` with the
  documented V1 `agent` fallback at `:452`; `:158` is the allowed key set.
- 9.4 `scripts/__tests__/batch-d-infra.test.mjs:152-153,161` dual-read;
  `:222-234` asserts the V2-native shape and that `agent` / `permission` do not
  return.
- 9.5 reader 1 `scripts/validate-observer-dedupe.sh:102`
  `const configured = cfg.plugins ?? cfg.plugin;` plus `:118` unwrapping
  `{package, options}`, failing closed on a non-array.
- 9.5 reader 2 `.opencode/scripts/lib/jsonc-parse.js:286-289`
  `cfg.agents ?? cfg.agent` plus the hard fail on an empty/absent block.
- 9.6 checkpoint run by this lane:

```
$ make test-config
EXIT=0
PASS lines: 51
tail: validate-plugin-structure.sh: all structural gates PASS
```

Syntax sanity: `bash -n` exit 0 on `test-builtin-containment.sh`,
`audit-agent-tool-coverage.sh`, `validate-observer-dedupe.sh`,
`validate-opencode-config.sh`; `node --check jsonc-parse.js` exit 0.

Disposition: all six group-9 criteria hold at HEAD; no code change was needed
and none was made. `status` set to `CLOSED`.
