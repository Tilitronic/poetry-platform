# DIA-261119-xy1n - S6 (group 2): probe matrix on dev-v2 - OMO, Ponytail, envsitter pins, permission surfaces, path API

---

id: DIA-261119-xy1n
title: "S6 (group 2): probe matrix on dev-v2 - OMO, Ponytail, envsitter pins, permission surfaces, path API"
area: opencode-config
severity: Medium
status: CLOSED
blocked_by: [DIA-261119-vioa] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-19
source: inventory
date: 2026-11-19
created: 2026-11-19
updated: 2026-12-07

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

Probe matrix group 2 (tasks 2.1-2.6 of
`openspec/changes/opencode-v2-migration/tasks.md:104-129`) on the dev-v2
container: runtime identity and plugin load (2.1), the 9 conspect probes of
`knowledge/res-261113-hi88-opencode-v2-native-capabilities/res-261113-hi88-opencode-v2-native-capabilities-conspect.md:499-541`
(2.2), the pin and plugin probes - OMO 3.0.7 compatibility, Ponytail V2
release, the `envsitter-guard@0.0.4` gap, `--auto` acceptance, and whether OMO
3.0.7 registers `cancel_task` / `wait_for_user` (2.3), the in-plugin permission
surfaces (2.4), the `context.directory` vs `ctx.location.directory` path API
(2.5), and applying the pin outcomes (2.6).

Created from the migration inventory with an empty template. The Description and
Verification sections were filled at close time (2026-12-07) from the evidence
recorded in the UPDATE block. The two live consumers, DIA-261119-kq8x and
DIA-261119-km3j, needed the ANSWERS below, not the mutating probe matrix.

## Verification

Run 2026-12-07 on the dev-v2 service. Each box names the anchor that carries the
evidence; a box is ticked only where that evidence exists.

- [x] 2.1 Runtime identity: `hostname` = `poetry-dev-v2`; `opencode --version` =
      `opencode v2.3.2`.
- [x] 2.1 OMO 3.0.7 present and loaded from the npm cache:
      `msg="loading plugin" id=oh-my-opencode-slim@3.0.7
    entrypoint=file:///home/dev/.cache/opencode/npm/oh-my-opencode-slim@3.0.7/1795196519910/node_modules/oh-my-opencode-slim/dist/server/index.js`
      in `/home/dev/.local/share/opencode/log/opencode.log`; the OMO log
      `/home/dev/.local/share/opencode/log/oh-my-opencode-slim.20261207T173740-953325.log`
      carries `[v2] build info {"version":"3.0.7","buildTime":"2026-11-04T19:10:20.044Z"}`
      and `health check passed {"agents":14,"tools":10,"mcps":2}`.
- [x] 2.1 Plugin load clean for the whole server run `run=be13b533`: 0
      `failed to load plugin` rows, 0 `PluginModule.LoadError` rows, all five
      plugins load (delegation-observer.ts, permission-ask-watchdog.ts,
      @dietrichgebert/ponytail, envsitter-guard@0.1.1,
      oh-my-opencode-slim@3.0.7), and the hot reload is visible as the second
      full load of all five at `2026-12-07T19:40:51.441Z`.
- [x] 2.2 Brief probe P2 answered by source, no live probe run:
      `permission.assert` is called INSIDE the subagent tool body
      (`knowledge/res-261113-hi88-opencode-v2-native-capabilities/sources/gh-tool-subagent.ts:138-146`;
      `openspec/changes/opencode-v2-migration/design.md:156`).
- [x] 2.2 Brief probe P4 answered: plugin discovery is NON-RECURSIVE and
      top-level `*.ts` only, so `.opencode/plugins/lib/**` and
      `.opencode/plugins/__tests__/**` are NOT probed as plugin packages
      (`.opencode/learnings/external-patterns/2026-12-04-opencode-232-plugin-v2-contract.md:27-30`).
- [x] 2.2 Conspect gap 7 (permission-ask timeout at runtime) answered: the host
      does NOT expire an ask - a server left the identical ask pending past
      145 s, so expiry is the plugin's job
      (`.opencode/learnings/external-patterns/2026-12-04-opencode-232-plugin-v2-contract.md:183-186`).
- [x] 2.3 OMO 3.0.7 is V2-compatible: recorded 3.x compatibility plus the live
      load and `[v2]` health check above
      (`.opencode/learnings/external-patterns/2026-11-20-omo-3x-config-compatibility.md:9,31-34`).
      No fallback to 2.2.19 is needed.
- [x] 2.3 `envsitter-guard@0.0.4` gap: 0.0.4 implemented the V1 plugin contract
      only (function export, built against `@opencode-ai/plugin ^1.1.14`) and
      loaded inert with zero tools on the 2.x host; V2 support starts at 0.1.0
      and 0.1.1 is the V2-contract replacement
      (`.opencode/learnings/external-patterns/2026-11-26-dia-261112-exon-envsitter-guard-v2-capability-gaps.md:9-19`).
- [x] 2.3 `--auto` is ACCEPTED in BOTH forms on 2.3.2: `opencode --help` lists
      `--auto  Auto-approve permissions that are not explicitly denied` and
      `opencode run --help` lists the same flag. Real anchors:
      `scripts/overnight.sh:228` is the TUI form (`exec opencode --auto "$@"`)
      and `scripts/overnight.sh:225` is the headless form
      (`exec opencode run --auto --title ...`). The
      `scripts/overnight.sh:230` anchor carried by `tasks.md:114`,
      `design.md:170` and audit register row AUD-M4 is STALE by two lines; the
      flag answer itself is unaffected.
- [x] 2.3 `cancel_task` / `wait_for_user` are NEITHER registered by OMO 3.0.7 on
      a v2 host. Evidence class: decisive BUNDLE evidence plus a runtime
      CONSISTENCY datum - NOT a runtime tool-name list. Bundle read of
      `/home/dev/.cache/opencode/npm/oh-my-opencode-slim@3.0.7/1795196519910/node_modules/oh-my-opencode-slim/dist/server/index.js`:
      `cancel_task` has 0 hits; the task tools are `task_cancel` / `task_status`
      (`NATIVE_MODE_TASK_TOOL_NAMES = new Set(["task_cancel", "task_status"])`,
      65 / 104 hits); `wait_for_user` exists (50 hits) but its registration is
      explicitly v1-gated - `hostFlavor !== "v2" ? waitForUserTools : {}` and
      `V1_ONLY_BASELINE_TOOL_NAMES = new Set(["task_revive", "task_message", "wait_for_user"])`.
      Runtime consistency: `tools:10` in the health check, and every OMO log
      line of this run carries the `[v2]` prefix. The runtime tool-NAME list is
      not obtainable read-only on 2.3.2 (`opencode debug` exposes only agents,
      config, heap-dump and paths; `/api/tool*` returns 404), so nothing
      stronger is claimed.
- [x] 2.4 In-plugin permission surfaces confirmed:
      `permission = { hook, list, get, reply, assert }`, and there is NO
      `ctx.form` domain and NO `ctx.permission.request.list`
      (`.opencode/learnings/external-patterns/2026-12-04-opencode-232-plugin-v2-contract.md:50-52,107-115`;
      `design.md:141`; source
      `knowledge/res-261113-hi88-opencode-v2-native-capabilities/sources/gh-plugin-host-core.ts:447-460`).
- [x] 2.5 Path API settled: `ctx.location.directory` in setup,
      `context.sessionID` / `context.agent` in execute
      (`knowledge/res-261113-hi88-opencode-v2-native-capabilities/sources/docs-build-plugins-server.md:41`
      and `:597-598`; `design.md:195`). `tasks.md:122` cites
      `gh-tool-subagent.ts:108-200` for this, but that archived source contains
      no `directory` token at all (0 hits), so the docs page is the anchor.
- [x] 2.6 `envsitter-guard` re-add decision applied: exact-pinned as
      `envsitter-guard@0.1.1` (`.opencode/opencode.jsonc:685`), the
      V2-contract replacement, after 0.0.4 was found inert on 2.x.
- [ ] 2.6 Ponytail is NOT yet exact-pinned: the plugin array carries the
      unversioned `"@dietrichgebert/ponytail"` (`.opencode/opencode.jsonc:684`).
      The cached resolved artifact on this host is version 5.3.3 at
      `/home/dev/.cache/opencode/npm/@dietrichgebert/ponytail@latest/1795196516526/node_modules/@dietrichgebert/ponytail/package.json`.
      The exact pin lands in follow-up commit C under campaign DIA-261112-exon,
      so this ticket does not stay open on it.
- [ ] 2.2 The seven remaining MUTATING conspect gaps (gaps 1, 2, 3, 4, 5, 8 and
      9 of `NAT:503-541`) have NO observed result. Each needs a mutating call
      (`POST /api/session`, `POST /api/worktree`, a two-session KV race, a
      scratch plugin exercising `agent.transform`), so no read-only lane can
      close them. Developer ruling 2026-12-07 put them OUT of the critical path
      and split them into DIA-261207-ipx7 (see the UPDATE block). Not ticked on
      assertion.
- [ ] 2.2 Conspect gap 6 (V1 event spellings) was not run either: it is a
      read-only `rg` over the installed V1 package and needs no mutation, so
      DIA-261207-ipx7 records it as closable by any read-only lane. Not ticked
      on assertion.

## Fix

> To be filled at fix time.

## UPDATE 2026-12-07 (DIA-261112-exon)

Developer ruling on the S6 group 2 probe matrix, and the stale anchors found
while running it.

1. Scope ruling. The seven remaining MUTATING conspect probes (gaps 1, 2, 3, 4,
   5, 8 and 9 of `NAT:503-541`) are ruled OUT of the migration critical path and
   were split into a new deferred ticket, DIA-261207-ipx7 ("Deferred (S6 group
   2): V2 conspect mutating probe matrix", severity Low, status OPEN). Most of
   them exercised the `ctx.storage` cross-session KV surface, which ADR 16
   CANCELS (`.sdd/dev-infra/architecture.md:170`), together with the JSONL
   journal/replay split it cancels at `:168`; their answers would describe a
   design this tree no longer ships, so they must be re-scoped against current
   design before anyone spends a live session on them. They are deliberately OFF
   the critical path and must not be added as a blocker to any ticket.

2. Closure. This ticket is CLOSED as satisfied for every LIVE V2 consumer:
   runtime identity and clean plugin load (2.1), OMO 3.0.7 compatibility, the
   envsitter-guard gap, `--auto` in both forms, and `cancel_task` /
   `wait_for_user` registration (2.3), the permission surfaces (2.4), the path
   API (2.5), and `envsitter-guard` pinned exactly (2.6). Ponytail is the one
   open pin: it lands in follow-up commit C of the same campaign, not here.

3. Blocker edges. Closure REMOVES the blocker edge for DIA-261119-kq8x and
   DIA-261119-km3j WITHOUT adding any waiver - the edge is SATISFIED by the
   closure, not overridden. Neither their `blocked_by` lists nor this ticket's
   own `blocked_by` were edited: the frontier resolver filters a closed blocker,
   so the edges resolve on their own. The DIA-261119-xy1n waiver recorded earlier
   in kq8x's Update blocks (2026-12-07 cycle) is superseded by this
   satisfaction, and the assertions there that the edge is "OVERRIDDEN, not
   satisfied" are now stale prose - not edited under this ticket.

4. Stale anchors found during the probe (recorded here; their citing documents
   were not rewritten, because `design.md` is practice-protected and the others
   are out of this dispatch's scope):
   - `scripts/overnight.sh:230`: `--auto` is launched at `:228` (TUI form,
     `exec opencode --auto "$@"`) and `:225` (headless form,
     `exec opencode run --auto --title ...`). The `:230` anchor is stale by two
     lines in `tasks.md:114`, `design.md:170` and audit register row AUD-M4.
   - `tasks.md:122` cites `gh-tool-subagent.ts:108-200` for the path API, but
     that archived source contains no `directory` token at all (0 hits over the
     whole file). The path contract is settled by
     `docs-build-plugins-server.md:41` (setup) and `:597-598` (execute
     identity), not by the tool source.
   - The fuvx manifest enumeration: handoff, registry and stall-sweep were never
     in the manifest at all (`scripts/validate-plugin-structure.sh` carries no
     such symbol mapping; its only mention is the stale fail message at `:106`),
     so no manifest row can be closed for them.

## Re-verify

CLOSED 2026-12-07 for all LIVE V2 consumers (DIA-261112-exon). Re-verified from
four evidence classes, each recorded in the Verification section with its
anchor:

1. RUNTIME (read back on the dev-v2 host): `hostname` = `poetry-dev-v2`,
   `opencode --version` = `opencode v2.3.2`, `--auto` present in both
   `opencode --help` and `opencode run --help`; `/home/dev/.local/share/opencode/log/opencode.log`
   at `run=be13b533` shows all five plugins loading with 0
   `failed to load plugin` and 0 `PluginModule.LoadError` rows, plus a hot
   reload of all five at `2026-12-07T19:40:51.441Z`; the OMO log shows
   `[v2] build info {"version":"3.0.7"}` and
   `health check passed {"agents":14,"tools":10,"mcps":2}`.
2. DISK LEARNINGS (committed research records):
   `2026-12-04-opencode-232-plugin-v2-contract.md:27-30,50-52,107-115,183-186`,
   `2026-11-20-omo-3x-config-compatibility.md:9,31-34` and
   `2026-11-26-dia-261112-exon-envsitter-guard-v2-capability-gaps.md:9-19`.
3. SOURCE READ (archived V2 authoring sources):
   `gh-tool-subagent.ts:138-146` (permission.assert inside the subagent body),
   `gh-plugin-host-core.ts:447-460` (permission surface shape) and
   `docs-build-plugins-server.md:41,597-598` (path API).
4. BUNDLE (cached OMO 3.0.7 artifact, read-only):
   `cancel_task` has 0 hits, the task tools are `task_cancel` / `task_status`
   (`NATIVE_MODE_TASK_TOOL_NAMES`), and `wait_for_user` registration is v1-gated
   (`hostFlavor !== "v2" ? waitForUserTools : {}` plus
   `V1_ONLY_BASELINE_TOOL_NAMES`).

Two items are recorded as NOT done and are not part of this closure: the
Ponytail exact pin (lands in follow-up commit C under the same campaign) and the
seven MUTATING conspect probes, deferred to DIA-261207-ipx7 (severity Low, OFF
the critical path, not a blocker for anything). This closure satisfies the
DIA-261119-xy1n blocker edge for DIA-261119-kq8x and DIA-261119-km3j with no new
waiver.
