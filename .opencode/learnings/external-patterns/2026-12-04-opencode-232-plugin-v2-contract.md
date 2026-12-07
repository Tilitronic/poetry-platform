# OpenCode 2.3.2 V2 plugin contract: loader schema, live ctx, hook mapping
Ticket: DIA-261112-exon, DIA-261119-ui01
Source: ai-specialist
Date: 2026-12-04
Scope: DIA-261119-ui01 port basis (delegation-observer, permission-ask-watchdog, needs-input-observer)

Status: reference record only. The port described here LANDED on 2026-12-04
(the live tree implements the V2 { id, setup } contract; see the Outcome
section at the end of this record).

## 1. Loader contract (compiled into opencode 2.3.2 bin/opencode.exe)

- Schema: the default export must be an object matching the union of
  `{id, effect: function}` or `{id, setup: function}`.
- A bare-function default export fails with:
  `SchemaError(Expected object at ["default"])`.
- `{id, server}` with no setup/effect fails with:
  `Missing key at ["default"]["effect"]` / `Missing key at ["default"]["setup"]`.
- The adapter copies only `id` and wraps `setup` into `effect`. There is NO
  `server` key in the schema: `server` is a V1-compat key kept by OMO 3.0.7 and
  envsitter-guard 0.1.1 only. Under the 2026-12-04 V2-only directive, drop
  `server`.
- Plugin discovery: a `plugins` entry must be a DIRECTORY (a file path errors:
  "configured plugin path must be a directory"). Loading is LAZY: setup runs on
  the first HTTP request, not at listen. The file watcher HOT-RELOADS and
  re-runs setup on edit.
- Discovery is NON-RECURSIVE, top-level `*.ts` only. Live-tested with a fixture:
  `plugins/lib/*.ts`, `plugins/__tests__/*.test.ts`, `plugins/nested/deep/*.ts`
  and `plugins/*.mjs` were all ignored.

## 2. Types package

- The V2 authoring SDK is `@opencode/plugin` (npm 2.x line, version tracks the
  host; 2.3.2 exists). Its `Context` declares all 26 live members 1:1.
- `@opencode-ai/plugin` and its `./v2/*` subpaths are a 1.x beta compat bridge:
  they declare 9 of the 26 live members plus a phantom `catalog`. Authoring
  against them means authoring against types that do not describe the runtime.
- `@opencode-ai/plugin` 1.18.32 and 1.19.6 have BYTE-IDENTICAL dist trees
  (`diff -rq` exit 0), so the 1.18.32-vs-1.19.6 choice is settled by CONSUMER
  RANGES only: envsitter-guard 0.1.1 declares `^1.19.3`; OMO 3.0.7 pins exact
  1.18.32 as a nested dep unaffected by our root.
- Declaring `@opencode/plugin` is not needed for plugins to LOAD (untyped
  default objects load fine) but is needed for the `make test-config`
  plugin-surface typecheck to validate real shapes.

## 3. Live ctx on 2.3.2 (load-time object, 26 own keys)

```
app, location, options, agent, aisdk, command, credential, event, experimental,
generate, model, provider, integration, mcp, permission, plugin, reference, rpc,
skill, storage, tool, vcs, websearch, worktree, session, shell
```

- `event` = `{ subscribe }`; `tool` = `{ reload, list, transform, hook }`;
  `permission` = `{ hook, list, get, reply, assert }`
- `location` = `{ directory, workspaceID, project{id,directory,canonical} }`
- ABSENT: `permission.ask`, `tool.execute.*`, `client`, top-level `directory`,
  `sessionID`, `catalog`.

## 4. Hook mapping (V1 -> 2.3.2)

- `"tool.execute.before"` -> `ctx.tool.hook("execute.before", fn)`; the event
  carries a TOP-LEVEL `sessionID` and `input` = tool args; block by throwing.
- `"tool.execute.after"` -> `ctx.tool.hook("execute.after", fn)`; the event adds
  `status` (`completed`|`error`) plus `result`/`error` (`result` is mutable in
  place).
- event hook -> `ctx.event.subscribe({types})` returning an AsyncIterable;
  payload nesting is `event.data.X` (V1 was `event.properties.X`).
- tool map -> `ctx.tool.transform(editor => editor.add/update({name, description,
  input, options, execute}))`.
- `permission.ask` -> `ctx.permission.hook("evaluate", ev => { ev.effect =
  allow|deny|ask })` for decisions; `ctx.permission.assert({...})` from inside a
  tool.
- `ctx.directory` -> `ctx.location.directory`.
- `ctx.sessionID` -> does NOT exist at load time. Per-event sources: tool hooks
  `event.sessionID`; bus events `event.data.sessionID`; session hooks
  `input.sessionID`; custom tool execute `context.sessionID`.
- `session.error` DOES NOT EXIST on V2. Replacement: `session.execution.failed`
  (data `{sessionID, error}`); user stops are `session.execution.interrupted`.
- `"experimental.compaction.autocontinue"` and
  `"experimental.session.compacting"` have NO V2 hooks of those names. The
  compaction seam is `ctx.session.hook("compaction", ...)`.
- `chat.message` nearest analogue is `ctx.session.hook("prompt", ...)`
  [INFERENCE].

## 5. Registration and cleanup semantics

- Hook/transform/subscribe registrations made during setup attach to the plugin
  scope and are disposed automatically on unload/reload.
- The setup RETURN value (cleanup) is for plugin-OWNED resources: timers,
  watchers, maps, `globalThis` singleton keys, background loops. OpenCode awaits
  it on disable/reload/shutdown.
- Because setup re-runs on hot reload, state must be reset at setup entry and
  cleared in the returned cleanup (the existing DIA-260821-5r03 `globalThis`
  pattern is the model).

## 6. Recorded decisions from the gate

- `needs-input-observer.ts`: DELETE, do not port. ADR 16
  (`.sdd/dev-infra/architecture.md:171`) already decrees the needs-input tier
  deleted and keeps only a small ask-timeout watchdog. The file does not load
  today and protects nothing. Porting it would contradict an accepted ADR.
- Sequencing: port and verify `permission-ask-watchdog.ts` FIRST (it is the only
  ask-timeout protection on V2), then execute the needs-input deletion under
  DIA-261119-ud0v, so ask-timeout protection never has a gap.
- `permission-ask-watchdog` seam: `evaluate` is INSUFFICIENT for a timeout (it
  fires once, synchronously, at decision time; `PermissionHooks` has `evaluate`
  as its only member). The correct seam is event-armed, reply-expired: arm on
  `permission.asked` (data `{id, sessionID}`), disarm on `permission.replied`
  (data `{sessionID, requestID, reply}`), session-wide clear on
  `session.deleted`, expiry confirmed via `ctx.permission.list({sessionID})`
  then `ctx.permission.reply({sessionID, requestID, decision: "reject"})`. The
  existing local `PermissionApi` type already matches these shapes exactly.

## 7. Risk list for the delegation-observer port

- STATE LIFETIME INVERSION (core risk): V1 instantiated per session; V2 setup
  runs ONCE per location for the host lifetime. Every in-body per-session `Map`
  becomes process-global and none evicts today. A `session.deleted` eviction
  pass is mandatory.
- Session identity must come from payloads; any plugin-level current-session
  variable now reads `undefined` and silently widens gates.
- `session.created` payload renames: `properties.info.{id,parentID,title,agent}`
  -> `data.{sessionID,parentID,title,agent}`.
- `ctx.client` is gone entirely. Casualties: `ctx.client.app.log` (4 sites) has
  NO evidenced V2 logging seam (residual unknown); `ctx.client.session.messages`
  (the context_usage PRIMARY token read) has no V2 equivalent - the evidenced
  replacement is an event-fed cache from `session.usage.updated` (data
  `{sessionID, cost, tokens}`), else the tool silently degrades to its
  estimating proxy fallback; `ctx.client.provider.list` -> `ctx.provider.list`.
- `ctx.directory` -> `ctx.location.directory` across 17 sites; a missed rename
  writes session state into the process CWD.
- V1 SDK imports (`tool`, `Hooks`, `Plugin` from `@opencode-ai/plugin`) do not
  exist in `@opencode/plugin`; `tool()`/`tool.schema/args` become
  `editor.add({name, description, input, options, execute})`.
- Hot reload: if setup re-enters before the old cleanup completes, gates fire
  twice. Keep the `globalThis` dedup keys, reset at setup entry.
- The file's line-2319 self-default assignment must be deleted; it exists only
  to satisfy a V1 function-export check.
- ADR CORRECTION NEEDED: ADR 16:167 states "event.input.agent and
  event.input.sessionID"; the evidenced `ToolHooks` payload has `sessionID` at
  TOP LEVEL and `input` as tool args. Recorded here as a known ADR error for a
  later amendment; the ADR is not edited in this task.

## 8. Open unknowns (unresolved - not facts)

- Exact logging seam for V2 server plugins (`ctx.client.app.log` replacement):
  UNKNOWN; `console.warn` is the pragmatic fallback.
- `session.usage.updated` emission cadence and `TokenUsageInfo` semantics: the
  event exists, cadence is not doc-evidenced; one live probe is needed before
  trusting the context_usage cache.
- `permission.hook("evaluate")` ordering relative to ask-surfacing: INFERENCE
  only.
- Hot-reload cleanup ordering (old cleanup awaited before new setup, or
  overlapping): docs do not state sequencing.
- Whether the `ctx.event.subscribe` iterable terminates on plugin scope release
  without an explicit `break`: UNKNOWN.

## Outcome

This record satisfies the AGENTS.md section 2.5 step 1 registration gate for the
config-work coder dispatches on DIA-261112-exon / DIA-261119-ui01: the
ai-specialist findings are registered under
`.opencode/learnings/external-patterns/` so a coder lane can implement against
verified contract claims instead of inference. The port itself (the
delegation-observer, permission-ask-watchdog and needs-input-observer work) is
NOT yet implemented; nothing in this file is evidence that any plugin has been
changed.

## Live verification findings (2026-12-04, ask watchdog)

- The ported watchdog was proven to EXECUTE on a private 2.3.2 server: armed on a
  real `permission.asked` and rejected at 60,002 ms with
  PERMISSION_STALL_TIMEOUT_MINUTES=1 and 120,004 ms at 2. A plugin-less control
  server left the identical ask pending past 145 s, so the host does not expire
  asks - the plugin does.
- `PermissionRequest` carries NO timestamp: { id, sessionID, action, resources,
  save?, metadata?, source?, message? }. A deadline cannot be recomputed after a
  reload, and SessionInfo.time.created is the SESSION creation time, not the ask
  time.
- Session enumeration is available via ctx.session.list() -> { data: SessionInfo[],
  cursor } with id per item. PermissionDomain is only
  Pick<PermissionApi, "list" | "get" | "reply">, so a session walk is the only
  route to pending asks.
- DEFECT FOUND AND FIXED: OpenCode 2.3.2 re-runs setup on plugin file change. The
  globalThis take-over cleared armed timers without reconciling, so an ask
  pending at reload time hung forever (observed: no reject at 75 s with a 60 s
  threshold). Fix: reconcile on every setup - skip when the threshold is
  disabled, walk ctx.session.list(), permission.list({sessionID}) per session,
  and reject pending asks immediately. Immediate reject is the only correct
  recovery given the absent timestamp; re-arming a full threshold would silently
  extend the deadline.
- ENVIRONMENT FINDING (F2, unfiled): on 2.3.2 headless, a `shell` ask never
  pends. Permission.ask resolves it through the host's
  @opencode/Permission/Unattended ruleset to allow (and to deny with "nobody is
  present" under a deny rule), so only non-shell asks produce permission.asked.
  Any protection that assumes "the user will be asked" is void in unattended
  runs.

## Outcome (2026-12-04, port closeout)

- The contract above was exercised by the real 10-commit V2 port landed in
  `4dedbb2a..79d02814`, not by a fixture. Both ported plugins sit on the V2
  `{ id, setup }` default-export contract and load cleanly on 2.3.2.
- Envelope injection works when the reviewer-envelope step runs AFTER the
  pre-dispatch gates; that ordering is the shipped fix (e8169c36).
- BOTH pending-marker detectors remain DEAD on 2.3.2: a completed dispatch
  carries no state marker, so the conspect-pending and analysis-pending flag
  files are never written. Tracked as DIA-261204-b5we.
- This section supersedes the "NOT implemented" status stated in the Outcome
  section above.
- Outcome (2026-12-07): the :208 observation about the dead pending-marker
  detectors was CONFIRMED and RESOLVED by DIA-261204-b5we (variant c) on
  2026-12-07; see
  2026-12-07-dia-261204-b5we-v2-pending-marker-detectors.md.
