# DIA-261119-yuv6 - S7 (group 10): permission conversion - V2 baseline, four critical agents, overnight profile

---

id: DIA-261119-yuv6
title: "S7 (group 10): permission conversion - V2 baseline, four critical agents, overnight profile"
area: opencode-config
severity: Major
status: CLOSED
blocked_by: [DIA-261119-tnx5, DIA-261119-xy1n] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-19
source: inventory
date: 2026-11-19
created: 2026-11-19
updated: 2026-12-09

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

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.

## UPDATE (2026-12-09)

The residual config items left outside the S7 permission conversion are assigned
to **Wave 3, the V2-schema conversion**. They are listed here so S7 can close its
permission scope without silently absorbing schema work:

- `ai-specialist.temperature: 0.3` - agent-level schema field
- the flat `mcp` map -> `mcp.servers`
- `color: "info"` - must become a hex-only color
- `apply_patch` - V2 tool-inventory item
- the 23 `envsitter_*` permission keys - V2 tool-name conversion
- `scout` - the built-in scout guard is disabled under V2

No config file is edited by this section; it records the assignment and the wave
that owns it.

## UPDATE (2026-12-09) - Wave 3 implementation (W3-B), commit `chore(config): native V2 opencode config and overnight retirement (W3-B)`

Every residual item listed above is closed in one atomic commit. Evidence in
this commit body (four gate logs); this section records the mapping.

### V1 -> V2 key mapping (runtime config)

| V1                                   | V2                                    | Notes                                                                                                                                                                                                                                                                                                                                                                                   |
| ------------------------------------ | ------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `agent`                              | `agents`                              | 19 entries; `explore`/`general`/`build`/`plan`/`scout` disables are now EFFECTIVE (the V1 block spelled the key `disable`, so `disabled` was silently ignored and all five native agents were live).                                                                                                                                                                                    |
| `permission` (top level + per agent) | `permissions` ordered array           | `bash` -> action `shell` + command pattern as `resource`; `task` -> `subagent`; `write`/`patch` -> `edit`; `*` catch-all -> `{action:"*",resource:"*"}`. Source order preserved (last match wins). `git branch -d`/`--delete` denies are also re-declared inside the coder map after its `git branch *` allow, otherwise the appended agent rule would out-rank the merged global deny. |
| `apply_patch`                        | (removed)                             | V1 tool id; the 2.3.2 runtime resolves no such action (verified: it never appeared in `opencode debug agents`, pre or post).                                                                                                                                                                                                                                                            |
| `envsitter_*` (23 keys)              | same names as V2 actions              | KEPT, not dropped: envsitter-guard 0.1.1 is loaded and registers all 15 tools, so dropping the denies would fall through to the base `* * allow` policy and hand write tools to the orchestrator/ai-auditor.                                                                                                                                                                            |
| `todowrite`                          | `{action:"todowrite", resource:"*"}`  | KEPT: the 2.3.2 runtime declares the experimental todowrite tool (`ConfigFlag.registry.todo`) and the resolved config already emitted the action.                                                                                                                                                                                                                                       |
| `ai-specialist.temperature: 0.3`     | (removed)                             | V1-only agent key.                                                                                                                                                                                                                                                                                                                                                                      |
| `ai-specialist.color: "info"`        | `"#38bdf8"`                           | V2 colors are `^#[0-9a-fA-F]{6}$`; the theme name resolved to the silent-drop default `#aaaaaa`.                                                                                                                                                                                                                                                                                        |
| flat `mcp.{context7,gh_grep}`        | `mcp.servers.*` with `type: "remote"` | `description` dropped (rejected by both schema generations), `timeout: 15000` -> `{catalog:15000,execution:15000}`, `enabled: true` dropped (inverse `disabled` polarity; both servers stay ACTIVE).                                                                                                                                                                                    |

### Overnight profile retirement

- Merged the 7 genuinely-missing container denies, the `.worktrees/*` read+edit
  allows, `git branch -d`/`--delete` (short and bare), the three distinct
  `--force-with-lease=<value>` equals forms and `git push --force*` into the
  unified `permissions` array (the fourth equals form cited by the old profile
  is the space-separated `git push * --force-with-lease` already denied there).
- `git rm .opencode/opencode-overnight.jsonc`.
- `scripts/overnight.sh`: duplicate JSONC tokenizer, `OPENCODE_PERMISSION`
  extraction/export and the payload-shape validator deleted (2.3.2 does not read
  that variable - zero occurrences in all three shipped binaries); it now
  launches the unified config with `--auto` only, still failing closed on a
  missing config or missing `opencode`.

### Equivalence proof (pre/post `opencode debug config` + `opencode debug agents`)

- Config source: 0 permission entries REMOVED; 17 added (exactly the merged
  overnight rules); `ai-specialist` request.body.temperature gone and color
  hex; `mcp.context7.timeout.startup` now defaults instead of 15000.
- Resolved agents: 0 permission entries removed on any agent; every added entry
  is one of the 17 merged rules (plus the coder re-declarations of the branch
  denies); the only field change is the ai-specialist color; model seats
  unchanged; the five native built-ins drop out of the resolved list because
  their disables now apply.

### Preset + registry

- `openai-first-cost-balanced` deleted (opencode-go-only provider invariant);
  `openai-first-cost-balanced` now fails `make presets`/`presets.py check` as
  unknown, and the preset-aware gates (prompt-drift, interview enforcement,
  workspace preset selection) audit `mimo-balanced` alone.
- `observer` STAYS on `opencode-go/hy4-flash`: proven vision-capable, so no
  revert. Probe:
  `curl -s https://models.dev/api.json` ->
  `providers["opencode-go"].models["hy4-flash"].modalities.input == ["text","image"]`
  (and `qwen3.8-flash` == `["text","image","video"]`).
- `knowledge/model-registry.yaml`: opencode-go lane lists now match the live
  slots (deepseek-v4.1-flash, glm-5.4, glm-5.3, glm-5.3-flash, hy4, hy4-flash,
  step-5, minimax-m3.1-flash, qwen4-max); gemini-4-argon / kimi-k3.1-pro /
  qwen3.8-flash marked retired; six live-slot rows added from the models.dev
  probe. `scripts/validate-model-ids.sh`: 39 passed, 0 failed, 11 warnings -
  the same 11 pre-existing documentation warnings, none added.

### Coupled validators (same commit)

`jsonc-parse.js` dual-reads `agents`/`agent` and resolves both `permissions`
rulesets and V1 maps (global-then-agent concatenation, last match), and now
fails closed on a config naming no agents block. The audit script evaluates
`permissions` arrays (blanket catch-all keeps its WARN path) instead of
exiting 2 on V2. `test-builtin-containment.sh`, `validate-skills.sh`,
`validate-opencode-config.sh`, `validate-agent-names.sh` (S2 empty guard),
`validate-observer-dedupe.sh` (unrecognized plugin key + at-least-one-checked
guard) and the nine coupled suites were updated; no `.ts` plugin source is
touched in this commit.

### Verification

- `make test-config` exit 0 (50 PASS, 0 FAIL; 114 node subtests; audit 19
  agents / 0 gaps).
- `make test-shell` exit 0 (TAP 1..696, 0 `not ok`).
- `bun test` in `.opencode/plugins` exit 0 (258 pass, 0 fail, 479 expect()).
- `npx --no-install tsc --noEmit -p .opencode/plugins/tsconfig.json` exit 0.
- `scripts/tickets rollup --check` exit 0.

Closure basis: this ticket's `## Verification` section was still the unfilled
creation template (no authored acceptance criteria). Closure is asserted
against the residual items listed in the previous UPDATE section - all met -
plus the gate evidence above.

## REOPEN (2026-12-09, W3-D1)

Closure was premature: the joint reviewer and the independent auditor raised accepted findings against the same V2 conversion (overnight fail-closed preflight, leftover-V1-key guard, changelog registration, vacuous zero-agent audit, builtin-containment fallback, root `command` key, observer model route). Reopened so the fix commit runs under one governing id; it closes again only when those findings verify closed.

## F-11 machine-generated proof (2026-12-09, W3-D1)

Generated from `opencode debug config` (project document) and `opencode debug agents --standalone`
(fresh load, so the preset edit is reflected rather than the running server's cached roster).

| Check                      | Result                                                                                                                                                                                                                                                     |
| -------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| root keys                  | `$schema`, `agents`, `commands`, `compaction`, `default_agent`, `instructions`, `mcp`, `permissions`, `plugins`, `policies`, `references`                                                                                                                  |
| top-level permission rules | 90                                                                                                                                                                                                                                                         |
| agent entries              | 19                                                                                                                                                                                                                                                         |
| per-agent rule counts      | ai-auditor=23, ai-specialist=3, analyzer=4, architector=3, build=0, code-navigator=3, coder=65, conspecter=6, designer=2, explore=0, general=0, memory-manager=12, observer=3, openspec-plan=5, orchestrator=63, plan=0, researcher=6, reviewer=3, scout=0 |
| root `commands` parity     | keys `arch-check`, `code-ownership` (native key present, V1 `command` absent)                                                                                                                                                                              |
| zero-V1-key check          | `node .opencode/scripts/lib/jsonc-parse.js --v1-keys` exit 0; leftover root/per-agent keys: none; V1 action names: none                                                                                                                                    |
| mcp servers                | `context7`, `gh_grep` (both active, native `servers` shape)                                                                                                                                                                                                |
| resolved roster (17)       | ai-auditor, ai-specialist, analyzer, architector, code-navigator, coder, compaction, conspecter, designer, memory-manager, observer, openspec-plan, orchestrator, researcher, reviewer, summary, title                                                     |
| observer model             | `opencode-go/qwen3.8-flash`                                                                                                                                                                                                                                |
| reviewer model             | `opencode-go/hy4` (variant high)                                                                                                                                                                                                                           |
| coder model                | `opencode-go/deepseek-v4.1-flash` (variant high)                                                                                                                                                                                                           |

Builtin containment roster note (F-08): the five native built-ins `explore`, `general`, `build`,
`plan`, `scout` are present in the config as `agents.<name>.disabled: true` and are ABSENT from the
resolved roster above - that absence is the containment proof (the V1 `agent` block never applied
these flags, which is why they were live before W3-B).

## F-13 envsitter conversion supersedes the draft removal assumption (2026-12-09, W3-D1)

The practice-protected draft in `openspec/changes/opencode-v2-migration/design.md` lists the 23
`envsitter_*` entries under "remove orphan V1 permission keys". That removal assumption is
SUPERSEDED: envsitter-guard 0.1.1 is loaded on 2.3.2 and registers all 15 of its tools, so removing
the denies would fall through to the built-in `* * allow` policy and hand env-mutating tools to the
orchestrator (delegation-only) and ai-auditor (read-only) lanes - a least-privilege regression. The
keys are therefore CONVERTED to V2 actions and kept, with per-lane comments in
`.opencode/opencode.jsonc`. Nothing under `openspec/changes/` is edited by this commit (practice
protected); this note is the durable record of the divergence.

## CLOSE (2026-12-09, W3-D1) - accepted review findings verified closed

Fix commit `fix(config): close wave-3 review findings (W3-D1)`. One line per finding:

- F-01 (blocker) overnight fail-closed preflight restored: `scripts/overnight.sh` invokes
  `.opencode/scripts/lib/jsonc-parse.js --deny-baseline` (no second tokenizer) and refuses to
  launch unless the 15 baseline patterns resolve to `deny` under V2 last-match. Both failure
  fixtures (`permissions: []`, trailing `allow` overriding `rm *`) exit non-zero and never exec.
- F-02 retired-profile references in `docs/opencode-v2-migration-audit-register.md` lines 30 and 56
  marked retired in the commit that removed the profile (e5b29287).
- F-03 vacuous zero-agent pass killed: the audit exits 1 when 0 agents were audited (both the
  bash early-exit and the crossref summary path); the global-blanket case keeps its WARN path.
- F-04 changelog registered with `scripts/changelog-add` for W3-A (DIA-261204-l2kw), W3-B
  (DIA-261119-yuv6) and W3-C+this fix (DIA-261112-exon); schema validated and the MD view rendered.
- F-05 zero leftover V1 keys enforced by `jsonc-parse.js --v1-keys` (root `agent`/`permission`/
  `command`, per-agent `permission`, V1 action names bash/task/write/patch/apply_patch), wired into
  `validate-opencode-config.sh`; `WRITE_CAPABLE` is V2-only and a `bash` action is a WARN, not a
  write-capable HARD.
- F-06 negative tests added for `validate-observer-dedupe.sh` (unrecognized plugin key; no config
  declaring a plugin array) and `test-builtin-containment.sh` (V1 `agent` root, no agents block,
  V1 per-agent permission, malformed JSONC).
- F-07 root `command` -> native `commands` (installed 2.3.2 schema: `config.d.ts:88`; published
  schema `commands` at `config-schema.json:410`; `opencode debug config` reports `commands`), with
  `validate-skills.sh`, `test-builtin-containment.sh` and the config gate requiring the native key
  and rejecting the V1 spelling.
- F-08 builtin containment: `scout: { disabled: true }` and its four-source lockstep kept; the V1
  `agent` fallback removed so only `agents.<name>.disabled === true` satisfies containment (covered
  by the F-06 negative test). Actual `opencode debug agents --standalone` roster: ai-auditor,
  ai-specialist, analyzer, architector, code-navigator, coder, compaction, conspecter, designer,
  memory-manager, observer, openspec-plan, orchestrator, researcher, reviewer, summary, title -
  the five built-ins are absent, which is the containment proof.
- F-09 envsitter denies unchanged, one comment above each block explaining they are
  envsitter-guard plugin tool actions denied per-lane on purpose (the global ruleset deliberately
  does not deny them); tool count corrected 16 -> 15 in the W3-B mapping row and in the ticket.
- F-10 observer reverted to `opencode-go/qwen3.8-flash` (developer ruling; the proven vision
  route), the contradicting models.dev rationale comment deleted, and the registry +
  `ai-assist-sources.yaml` role mapping synced to the live seats.
- F-11 machine-generated proof recorded above (rule counts, zero-V1-key result, `commands` parity,
  resolved roster, model seats).
- F-12 `docs/dev-infra-audit/inventory.md` lines 65/69 refreshed (tracked manifest; native
  `mcp.servers` shape) and the two manual README index rows flipped to CLOSED.
- F-13 envsitter conversion supersedes the draft removal assumption in the practice-protected
  design doc (recorded above; nothing under `openspec/changes/` edited).

Deferred and non-blocking: full JSON-Schema / policies validation stays on DIA-261126-imm4, and the
practice-protected design-doc text is a separate developer-owned touchpoint.
