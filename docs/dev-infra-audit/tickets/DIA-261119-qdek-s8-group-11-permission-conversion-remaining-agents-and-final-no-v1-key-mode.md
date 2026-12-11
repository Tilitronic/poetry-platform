# DIA-261119-qdek - S8 (group 11): permission conversion - remaining agents and final no-V1-key mode

---

id: DIA-261119-qdek
title: "S8 (group 11): permission conversion - remaining agents and final no-V1-key mode"
area: opencode-config
severity: Major
status: CLOSED
blocked_by: [DIA-261119-yuv6] # DIA-NNN refs, or empty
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
files_touched: [".opencode/opencode.jsonc", ".opencode/scripts/lib/jsonc-parse.js", ".opencode/scripts/validate-opencode-config.sh", "scripts/audit-agent-tool-coverage.sh", "scripts/__tests__/batch-d-infra.test.mjs", ".opencode/agents/"]
artifacts: ["docs/dev-infra-audit/tickets/DIA-261119-qdek-s8-group-11-permission-conversion-remaining-agents-and-final-no-v1-key-mode.md", ".opencode/opencode.jsonc", ".opencode/scripts/lib/jsonc-parse.js", ".opencode/scripts/validate-opencode-config.sh", "scripts/audit-agent-tool-coverage.sh", "scripts/__tests__/batch-d-infra.test.mjs"]
evidence: ["11.1 opencode.jsonc root keys: permissions:40, policies:199, agents:211, plus references/plugins/mcp/commands; no V1 root agent/permission/command", "11.1 per-entry V1 siblings all zero (permission, disable, maxSteps, prompt, tools, temperature) and a grep for top-level V1 frontmatter keys under .opencode/agents/ returns no files", "11.1 node .opencode/scripts/lib/jsonc-parse.js --doc-drift .opencode/opencode.jsonc exit 0, 13 in-scope agents resolved by name", "11.1 roster-wide equivalence carried by CLOSED DIA-261119-yuv6: 19 agent entries, 17-agent resolved roster, per-agent rule counts", "11.2 injected root permission on a scratch copy -> FAIL 1 leftover V1 config key(s) exit 1; pristine -> ok no leftover V1 keys exit 0", "11.2 accepted deviation: V1 readers remain (audit-agent-tool-coverage.sh:204-215, jsonc-parse.js:286) and the V1-key ban is enforced by --v1-keys instead", "11.3 opencode debug agents --standalone exit 0, 17 agents: ai-auditor ai-specialist analyzer architector code-navigator coder compaction conspecter designer memory-manager observer openspec-plan orchestrator researcher reviewer summary title", "11.3 opencode debug config exit 0, 59682 bytes, no error or warn lines in the output"]

---

## Description

Group 11 (S8) converts the remaining agents to the V2 permission schema and
reaches the final no-V1-key mode, where any reintroduced V1 key must fail
`make test-config`. Criteria source:
`openspec/changes/opencode-v2-migration/tasks.md` section 11 (tasks 11.1-11.3).
The ticket was batch-created from the inventory with an unfilled body; the
conversion landed in earlier waves, so this block reconstructs the criteria and
closes the ticket against a read-only audit plus a live config load at HEAD
`dddd18c`.

## Verification

- [x] 11.1 V2-native root shape: `.opencode/opencode.jsonc` carries `permissions` (`:40`), `policies` (`:199`), `agents` (`:211`, 19 entries) plus `references` / `plugins` / `mcp` / `commands`; there is no V1 root `agent`, `permission`, or `command`.
- [x] 11.1 zero per-entry V1 siblings: counts for `"permission":`, `"disable":`, `"maxSteps":`, `"prompt":`, `"tools":`, `"temperature":` are all 0, and `grep -rl '^permission:\|^disable:\|^maxSteps:\|^prompt:\|^tools:\|^temperature:' .opencode/agents/` returns no files (exit 1).
- [x] 11.1 roster equivalence: `node .opencode/scripts/lib/jsonc-parse.js --doc-drift .opencode/opencode.jsonc` exits 0 resolving 13 in-scope agents by name; the roster-wide equivalence proof (19 agent entries, 17-agent resolved roster, per-agent rule counts) lives in CLOSED DIA-261119-yuv6 and is cited rather than duplicated.
- [x] 11.2 behavioural ban: injecting a root `"permission": {}` into a scratch copy makes `--v1-keys` fail with `FAIL ... 1 leftover V1 config key(s)` exit 1, while the pristine tree reports `ok: ... no leftover V1 keys` exit 0; `--v1-keys` also covers a per-agent `permission` map and V1 action names (`bash` / `task` / `write` / `patch` / `apply_patch`).
- [x] 11.3 live load: `opencode debug agents --standalone` exits 0 with a 17-agent roster, and `opencode debug config` exits 0 with no config load warnings (verbatim roster in the closure UPDATE).

Accepted deviation from task 11.2 wording (developer-noted, deliberate, not a defect): the readers still carry their V1 fallbacks - `scripts/audit-agent-tool-coverage.sh:204-215` (`agents` then `agent`, `permissions` then `permission`) and `.opencode/scripts/lib/jsonc-parse.js:286` (`cfg.agents ?? cfg.agent`). The task text asks to "switch the readers to final V2-only mode"; instead the no-V1-key rule is enforced behaviourally by `--v1-keys`, which hard-fails on any V1 key or action name. Deleting the fallbacks would buy no behaviour (the gate already refuses V1 keys) and would break dual-generation compatibility for no gain, so the fallbacks stay.

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.

## UPDATE 2026-12-10 W4-C1 (closure)

Criteria reconstructed from `openspec/changes/opencode-v2-migration/tasks.md`
section 11 ("Permissions: remaining agents (S8)", tasks 11.1-11.3) because this
ticket was batch-created with the generator template body unfilled. The
conversion landed in the earlier permission waves; this lane is bookkeeping +
documentation only (doc-only edit: this ticket file).

Stale blocker: `blocked_by: [DIA-261119-yuv6]` is cleared in fact - that
ticket's status is `CLOSED` (verified via `scripts/tickets show`). The
`blocked_by` line is left untouched as history.

Evidence at HEAD `dddd18c`:

- 11.1 root keys and line anchors: `permissions` at `:40`, `policies` at
  `:199`, `agents` at `:211` (19 entries, matching the yuv6 machine proof),
  plus `references` / `plugins` / `mcp` / `commands`. No V1 root `agent`,
  `permission`, or `command` key.
- 11.1 per-entry V1 sibling counts in `.opencode/opencode.jsonc`: `"permission":`
  0, `"disable":` 0, `"maxSteps":` 0, `"prompt":` 0, `"tools":` 0,
  `"temperature":` 0. `grep -rl '^permission:\|^disable:\|^maxSteps:\|^prompt:\|^tools:\|^temperature:' .opencode/agents/`
  returns no files (exit 1).
- 11.1 roster equivalence: `node .opencode/scripts/lib/jsonc-parse.js --doc-drift .opencode/opencode.jsonc`
  exit 0, `ok: deny-first doc contract (13 in-scope agents: orchestrator,
architector, analyzer, reviewer, code-navigator, researcher, designer,
observer, memory-manager, conspecter, openspec-plan, ai-specialist,
ai-auditor, no flat-allow claims)`. Roster-wide equivalence (per-agent rule
  counts, 17-agent resolved roster) is carried by CLOSED DIA-261119-yuv6 and
  cited, not duplicated here.
- 11.2 behavioural negative proof (read-only, scratch copy): injecting a root
  `"permission": {}` produced

```
$ node .opencode/scripts/lib/jsonc-parse.js --v1-keys .scratch/v1key-probe.jsonc
FAIL  .scratch/v1key-probe.jsonc: 1 leftover V1 config key(s):
  - root "permission" is a V1 key (V2: "permissions")
EXIT=1
```

The pristine file reports `ok: .opencode/opencode.jsonc: no leftover V1 keys
  (root agent/permission/command, per-agent permission, V1 action names)` with
exit 0.

- 11.2 accepted deviation (deliberate, not a defect): the readers retain their
  V1 fallbacks - `scripts/audit-agent-tool-coverage.sh:204-215` and
  `.opencode/scripts/lib/jsonc-parse.js:286`. Task 11.2 words this as "switch
  the readers to final V2-only mode"; the no-V1-key rule is instead enforced
  behaviourally by `--v1-keys`, wired at
  `.opencode/scripts/validate-opencode-config.sh:60-69` and reachable from
  `Makefile:286-288` under `test-config:`. Deleting the fallbacks would buy no
  behaviour (a V1 key already fails the gate) and would break dual-generation
  compatibility for no gain. Behaviourally equivalent, textually divergent from
  the task wording; accepted as such.

- 11.3 live load, captured by this lane:

```
$ opencode debug agents --standalone
EXIT=0
count: 17
ai-auditor
ai-specialist
analyzer
architector
code-navigator
coder
compaction
conspecter
designer
memory-manager
observer
openspec-plan
orchestrator
researcher
reviewer
summary
title
```

The 17 resolved names are the 14 enabled project agents plus the built-in
`compaction` / `summary` / `title` helpers; the five disabled built-ins
(`explore`, `general`, `build`, `plan`, `scout`) correctly do not resolve.

```
$ opencode debug config
EXIT=0
first 5 lines:
[
  {
    "type": "document",
    "info": {
      "providers": {
```

Output is 59682 bytes with no `error` or `warn` matches: the config loads
with zero load warnings.

Disposition: 11.1 and 11.2 hold behaviourally at HEAD (with the accepted
textual deviation recorded above) and 11.3 holds on a live load; no code or
config change was needed and none was made. `status` set to `CLOSED`.
