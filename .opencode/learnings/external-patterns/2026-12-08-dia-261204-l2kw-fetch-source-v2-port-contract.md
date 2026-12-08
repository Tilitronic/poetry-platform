# Fetch-source V2 port contract: section-2.5 gate findings (DIA-261204-l2kw)

- Ticket: DIA-261204-l2kw
- Source: read-only ai-specialist (session ses_da863b0baffe58YmQuRJcXN02H)
- Date: 2026-12-08

All findings below are attributed to that read-only ai-specialist session and
were persisted by the memory-manager lane per AGENTS.md section 2.5 step 1.
External documentation was fetched 2026-12-08 in that dispatch (URLs:
https://opencode.ai/docs/build/plugins/migrate-v1.md ,
https://opencode.ai/docs/plugins/ ,
https://opencode.ai/docs/custom-tools which redirects to
.../build/plugins/server/). These are fetched pages, not dated releases.

## 1. V2 custom-tool registration contract

V1's `tool()` from `@opencode-ai/plugin` is replaced by plugin-side
`ctx.tool.transform(editor => editor.add({...}))`.

On-disk type evidence:

- `.opencode/node_modules/@opencode/plugin/dist/promise/tool.d.ts:22-34,59-66`
  - `ToolEditor` (22-34): `add(tool: Info)` / `update` / `remove` / `list`.
  - `ToolDomain` (59-66): `readonly transform: Transform<ToolEditor>` plus
    `reload`, `list`, `hook`.
- `.opencode/node_modules/@opencode/schema/dist/tool.d.ts:22-33,38-48,49,83-96`
  - `Tool.Context` (22-33): `sessionID`, `agent`, `messageID`, `id`,
    `progress`, `cancel?` - no `directory`, no `worktree`, no `abort`.
  - `Options` (38-48), `ValueSchema` (49), `Result` (83-96):
    `content?: string | ReadonlyArray<Content>`, `Info.input`.

Four mandatory port deltas:

1. zod args -> JSON-Schema `input` (V2 `Info.input` is a
   `ValueSchema`, i.e. JSON-Schema/StandardSchema/Codec, not a zod object).
2. string return -> `{ content: ... }` (V2 `Result.content`).
3. `context.abort` -> `context.signal` (V2 promise `ToolContext.signal:
   AbortSignal`; V2 schema `Context` has effect-wrapped `cancel?` only).
4. `context.directory` -> captured `ctx.location.directory` (V2
   `Tool.Context` has no directory/worktree/abort - the value must be
   captured at setup/registration time, not read from the call context).

Current V1 shape in-tree for reference: `.opencode/tools/fetch-source.ts:127`
(`export default tool({`), zod args at `:130-137`, `context.directory` at
`:147`, `context.abort` at `:165` and `:185`.

## 2. Dependency answer

- `@opencode-ai/plugin` is required by exactly ONE live value import:
  `.opencode/tools/fetch-source.ts:39` (`import { tool } from
  "@opencode-ai/plugin"`). Type-only imports elsewhere do not require the
  package.
- `@opencode/plugin` 2.3.2 MUST STAY: type-only imports at
  `.opencode/plugins/delegation-observer.ts:41` and
  `.opencode/plugins/permission-ask-watchdog.ts:26` are needed by the
  plugin-surface typecheck.
- Dead V1 mocks, cleanup candidates (not required by any live import):
  - `.opencode/plugins/__tests__/helpers/plugin-harness.mjs:65`
  - `.opencode/plugins/__tests__/plugin-load-smoke.test.mjs:29-47`
  - `scripts/budget-baselines.json:7` (canonical mock line)

## 3. Validator impact

- `scripts/validate-plugin-loads.sh`: NO change needed - it checks only
  `.opencode/plugins/delegation-observer.ts` (path set at :27), unless a new
  plugin file is introduced.
- `scripts/validate-plugin-structure.sh:39-52`: the manifest-boundary comment
  needs updating, and possibly a `destination-policy` manifest entry IF the
  observer imports it. The six-module manifest (`errors`, `ticket-gate`,
  `routing-gate`, `envelope-gate`, `bash-write-gate`, `formatter`) is a locked
  Gate A artifact - growing it is a DEVELOPER DECISION, recorded here as an
  open decision, not a fact.
- `scripts/audit-agent-tool-coverage.sh`: needs nothing if the effective tool
  name stays `fetch-source`.

## 4. Permission keys that must keep naming the tool

- `.opencode/opencode.jsonc:38` - global `"fetch-source": "deny"`.
- `.opencode/opencode.jsonc:477` - researcher `"fetch-source": "allow"`,
  LOAD-BEARING under `findLast` (agent rules append after global rules; the
  comment at :472-475 states removing either entry breaks tool visibility).
- The real control remains the in-tool `context.agent === "researcher"` guard
  at `.opencode/tools/fetch-source.ts:140-142`.

## 5. Capability preservation

The researcher lane has `bash: deny` (`.opencode/opencode.jsonc:483`), so
this tool is its ONLY source-archival path. Callers:

- `.opencode/agents/researcher.md:9,48,51,55-58`
- `.opencode/skills/research-pipeline/SKILL.md:17,19,98`

Deleting the tool without porting it strands the lane.

`.opencode/rules/` does not exist in this tree - a missing directory, not
missing evidence.

## 6. Verification gaps (MUST close by live probe)

Both recorded verbatim as MISSING on disk:

- MISSING (a): whether `.opencode/tools/*.ts` loads at all on 2.3.2. Evidence
  is negative only (zero fetch-source/tools-dir lines in the server log since
  2026-11-20).
- MISSING (b): whether V1-shaped permission maps still gate custom-tool
  schema visibility on 2.3.2.

Acceptance probe for both: `opencode debug agents`, run BEFORE and AFTER the
port. (`opencode debug agent researcher` does not exist on this daemon -
`ERROR Unknown subcommand "agent"`; the agents listing is `debug agents`.)

## 7. Hazards

- The plugin file watcher HOT-RELOADS and re-runs setup on every plugin-file
  edit (`opencode.log:16633-16694`), so the ported code must be correct
  BEFORE the live file changes.
- AGENTS.md section 2.5 step 5 applies: restart + functional smoke test.
- The transform callback must stay synchronous and side-effect-free.

## 8. Durability caveat

`.opencode/.gitignore:1-5` ignores `node_modules`, `package.json` (the plugin
package manifest) and `package-lock.json` (its lockfile) - both are currently
UNTRACKED, so dropping the `@opencode-ai/plugin` pin only becomes durable
once this ticket's tracking/wiring work lands.

## Outcome: superseded in Wave 1 (commit 4c6b3b65)

- The port landed: registration now lives in
  `.opencode/plugins/fetch-source-tool.ts` via
  `ctx.tool.transform(editor => editor.add(...))`, with the effective tool
  name `fetch-source` (hyphen preserved).
- The V1 file `.opencode/tools/fetch-source.ts` was DELETED, so the three
  present-tense statements above are now superseded: (a) "exactly ONE live
  value import" -> zero live value imports remain; (b) "the real control ...
  fetch-source.ts:140-142" -> the guard now lives in `fetch-source-tool.ts`
  (researcher-only check); (c) "validate-plugin-loads.sh: NO change needed" ->
  that conditional executed the other way: the validator now checks BOTH
  plugin files (the V2 export-shape load assertion).
- The dependency outcome: `.opencode/package.json` no longer names the V1
  plugin package, but that manifest is gitignored, so the drop is not
  commit-visible and is durable only once the ticket's tracking item lands
  (this remains true).
- This note supersedes those statements; the original dated findings are
  preserved unedited as the record of what was true at gate time.
