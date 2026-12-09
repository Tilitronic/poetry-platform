# Native OpenCode 2.3.2 V2 config shapes for a 100% native V2 opencode.jsonc and overnight-profile retirement (DIA-261119-yuv6)
- Ticket: DIA-261119-yuv6
- Source: read-only ai-specialist (session ses_da457bffbffeVHqeGdIg2qPYJP)
- Date: 2026-12-09

Evidence base inspected (in the tasked order):

1. Installed runtime schema/type declarations: `.opencode/node_modules/@opencode/schema` version 2.3.2 (package.json:4), pulled in by `@opencode/plugin` 2.3.2 (`.opencode/node_modules/@opencode/plugin/package.json:84`), same monorepo/version as the installed CLI `/usr/local/lib/node_modules/@opencode/cli` (package.json:10 `"version": "2.3.2"`). Primary files: `dist/config.d.ts`, `dist/config/agent.{d.ts,js}`, `dist/permission.{d.ts,js}`, `dist/mcp.d.ts`, `dist/config/mcp.d.ts`, `dist/config/policy.js`, `dist/v1/permission.d.ts`.
2. Live tree: `.opencode/opencode.jsonc` (707 lines).
3. Profile to retire: `.opencode/opencode-overnight.jsonc` (248 lines).
4. Runner: `scripts/overnight.sh` (228 lines).
5. Persisted V2 schema notes: the research conspect `knowledge/res-261113-hi88-opencode-v2-native-capabilities/` with its archived sources (`config-schema.json` = the published `https://opencode.ai/config.json`, `docs-permissions.md`, `docs-migrate-v1.md`, `docs-agents.md`, `docs-cli-commands.md`), plus `.opencode/learnings/external-patterns/2026-12-03-policies-smoke-test-four-step.md` and `.opencode/CHANGELOG.md:1385`.

## A. agents

**Exact allowed key set of the V2 encoded agent object** (10 keys, all optional): `model`, `request`, `system`, `description`, `mode`, `hidden`, `color`, `steps`, `disabled`, `permissions`.

- Runtime declaration: `.opencode/node_modules/@opencode/schema/dist/config/agent.d.ts:5-40` (same key set; `model` is a string or `{providerID, model, variant}` object, `request` is `{headers, body}` per `dist/config/provider.d.ts:172-177`).
- Published JSON schema: `knowledge/res-261113-hi88-opencode-v2-native-capabilities/sources/config-schema.json:1697-1779` (`$defs/Config.AgentEncoded`), with `additionalProperties: false` at line 1778.
- V1-era keys absent from the V2 object: `temperature`, `top_p`, `prompt`, `tools`, `disable`, `permission` (singular map), `name`, `options`, `maxSteps`, `variant`. `docs-agents.md:259`: "Do not use legacy top-level fields such as `temperature`, `top_p`, `prompt`, `permission`, `tools`, `disable`, or `maxSteps` in new V2 agent configuration."
- Per-entry format detection: an agent entry using any of `permissions`, `request`, `system`, or `disabled` is read as V2, and V1 fields in it "are ignored with a warning in the log" (`docs-migrate-v1.md:414-417`).

**color**: hex is the only accepted form in V2. Exact regex, declared twice:

- Runtime: `dist/config/agent.js:7` - `export const Color = Schema.String.check(Schema.isPattern(/^#[0-9a-fA-F]{6}$/u));`
- Published schema: `config-schema.json:1762-1765` - `"color": { "type": "string", "pattern": "^#[0-9a-fA-F]{6}$" }`.
- Non-hex values are NOT fatal: `agent.js:15-16` wraps color in `Schema.catchDecoding(() => Effect.succeedNone)` with the comment "An unsupported color, such as a V1 theme name, should not drop the whole agent" - the color is silently dropped. Theme names (`primary`, `secondary`, `accent`, `success`, `warning`, `error`, `info`) survive only in the DEPRECATED V1 `AgentConfig` def (`config-schema.json:1094-1113`) and the binary's V1-compat layer. Live-config hit: `.opencode/opencode.jsonc:592` uses `"color": "info"` on ai-specialist - V1-form; on the V2 path it resolves to no color, not an error.

**temperature**: gone as a per-agent key. It exists only in the deprecated V1 `AgentConfig` def (`config-schema.json:1056-1058`). The V2 replacement is either a model-variant `body.temperature` (`docs-migrate-v1.md:139-158` - "V1 `temperature`, `top_p`, and `options` have no effect there. Set them on a model variant instead") or a per-agent `request.body.temperature` overlay (`docs-agents.md:245-258`). These two doc passages conflict on whether `request.body` is sent to the model - see Residual risk. Live-config hit: `.opencode/opencode.jsonc:591` (`"temperature": 0.3` on ai-specialist) is V1-form.

**permission key**: the per-agent key is `permissions` (plural), an ordered `Permission.Ruleset` array - `dist/config/agent.d.ts:31-39`, `config-schema.json:1774-1776`, `docs-agents.md:187`. The singular V1 `permission` map survives only as a deprecated top-level/agent key (`config-schema.json:862-865` top-level `"permission"` marked `"deprecated": true`; `docs-migrate-v1.md:410` "Rename ... `permission` to `permissions`").

## B. permissions

**Item shape**: `{ action: string, resource: string, effect: "allow" | "deny" | "ask" }`, all three fields required, `additionalProperties: false`.

- `dist/permission.d.ts:288-301` (`Effect`, `Rule`, `Ruleset`); `dist/permission.js:40-46`; top-level declaration `dist/config.d.ts:48-56` / `dist/config.js:56-58` ("Ordered tool permission rules applied to agent tool use"); published schema `config-schema.json:1671-1695` (`Permission.Rule`, required at 1684-1688, `additionalProperties: false` at 1689).

**Effect vocabulary**: `allow`, `deny`, `ask` (`config-schema.json:1663-1670`). A separate `policies` array exists with a CLOSED action enum (`provider.use`, `tool.use`, `integration.connect`, `integration.use`, `mcp.use`, `skill.use`, `plugin.use`, `websearch.use`) and effects limited to `allow`/`deny` (`config-schema.json:90-127`; `dist/config/policy.js:14-23`).

**Action vocabulary**: `action` is an OPEN string in the schema (`Schema.String`, `permission.js:42`; `config-schema.json:1674-1676`) - "V2 action names are strings, so plugins may define more actions" (`docs-permissions.md:81`). Built-in actions enumerated at `docs-permissions.md:83-100`: `read`, `edit`, `glob`, `grep`, `shell`, `subagent`, `skill`, `question`, `webfetch`, `websearch`, `experimental_image_generate`, `external_directory`, `<server>_<tool>` (MCP-derived), `opencode_list_mcp_resources`, `opencode_read_mcp_resource`, `execute`. Explicitly NOT actions: `doom_loop` and `lsp` (`docs-permissions.md:112`). V1-to-V2 renames: "`bash` is now `shell`, `task` is now `subagent`, and `write` and `patch` are now `edit`" (`docs-migrate-v1.md:92`).

**Shell commands use their own action name, not the tool name**: the action is `shell`; the command pattern is the `resource` - "Scanner-produced command string" (`docs-permissions.md:89`). Canonical example (`docs-permissions.md:12-15`): `{ "action": "shell", "resource": "git push *", "effect": "deny" }`, and the V1-equivalent conversion at `docs-migrate-v1.md:71-90` maps `permission.bash["git push *"] = "ask"` to exactly that rule. A shell resource ending in `*` also matches the bare command without arguments (`docs-permissions.md:62-65`). Wildcards: `*` = zero or more characters including `/`; `?` = exactly one (`docs-permissions.md:45-51`). Shell resources are raw command text and are not home-expanded (`docs-permissions.md:143-147`).

**Resolution semantics**:

- Last matching rule wins: "The last matching rule wins, so the specific exceptions follow the broad rule" (`docs-permissions.md:19`).
- Composition order: "Lower-priority configuration is loaded first, global rules are appended next, and agent rules are appended last" (`docs-permissions.md:67`); "Agent rules are appended after global rules; they do not replace the global array" (`docs-permissions.md:217`). Same statement for config merging: "Later scalar values replace earlier values, request maps merge by key, and permission rules append" (`docs-agents.md:131`).
- Default when nothing matches: `ask` (`docs-permissions.md:43`). Every agent starts from an ordered base policy - `* * allow`, plus `.env` read asks and the `.env.example` allow (`docs-permissions.md:168-177`).
- Multi-resource operations: "Any `deny` denies the operation; otherwise any `ask` asks; otherwise the operation is allowed" (`docs-permissions.md:77-79`).
- Saved "Allow always" approvals are durable project-scoped allow rules that "never override a configured `deny`" (`docs-permissions.md:231-232`).
- A configured `deny` is final and skips the plugin evaluate hook (conspect section 3.3, `res-261113-hi88-...-conspect.md:153-159`, from `docs-build-plugins-server.md`).
- `policies` apply AFTER agent rules and saved approvals and can only tighten (`docs-permissions.md:239-240`; `docs-policies.md` per the conspect at `conspect.md:134-151`); empirically validated on this tree's 2.3.2 runtime by the four-step smoke test (`2026-12-03-policies-smoke-test-four-step.md:19-34, 43-59`).
- V1/V2 coexistence trap (load-bearing for the conversion): "When both forms set the same canonical value, a valid native V2 value takes precedence regardless of JSON key order" (`docs-migrate-v1.md:61`). Repo-measured consequence: a top-level `permissions` array SHADOWS and discards the entire top-level V1 `permission` block (`.opencode/CHANGELOG.md:1385`) - the two forms must not be mixed at the top level during migration.

**Runtime V1-compat confirmation**: the 2.3.2 binary still carries the full V1 `permission` map schema in its minified chunk code - `PermissionActionConfig` = `["ask","allow","deny"]`, `PermissionObjectConfig`, `PermissionRuleConfig`, `PermissionConfig` with a flat-string restriction on `question`/`websearch`/`doom_loop` (ripgrep hit in `/usr/local/lib/node_modules/@opencode/cli/bin/opencode.exe` at rg-line 963342, chunk text `var DH=Q(["ask","allow","deny"]).annotate({identifier:"PermissionActionConfig"}),...`). So the current V1-shaped config parses, but the top-level `permission` key is schema-deprecated (`config-schema.json:862-865`).

## C. mcp.servers

**Native entry shape**: `mcp` is an object with exactly two native keys - `timeout` (global default) and `servers` (record of named servers) - `dist/config/mcp.d.ts:15-18`; `config-schema.json:249-285`. Each server is a tagged union discriminated by `type`:

- Local (`config-schema.json:1849-1911`; `dist/mcp.d.ts:12-24`): `type: "local"` (required), `command: string[]` (required), `cwd`, `environment` (string record), `disabled: boolean`, `codemode: boolean`, `timeout` (object, see below), `protocol` (`"legacy" | "auto" | "2026-07-28"`, `config-schema.json:1840-1847`), `pool: boolean`.
- Remote (`config-schema.json:1939-2009`; `dist/mcp.d.ts:35-47`): `type: "remote"` (required), `url` (required), `headers` (string record), `oauth` (object with snake_case `client_id`/`client_secret`/`scope`/`callback_port`/`redirect_uri`/`auth_server_metadata_url`, or literal `false`), `disabled`, `codemode`, `timeout`, `protocol`, `pool`.

**Disabling polarity**: `disabled: true`. The migration doc says V2 "replaces `enabled` with the inverse `disabled`" (`docs-migrate-v1.md:177`, example at 179-207). `enabled` exists only in the DEPRECATED forms: the legacy root-level server defs `McpLocalConfig`/`McpRemoteConfig` (`config-schema.json:1483-1486`, `1542-1545`) and the deprecated `mcp`-root `{enabled: boolean}` toggle entry (`config-schema.json:287-313`, marked `"deprecated": true`). Note the deprecated mcp-root placement is still schema-accepted (additionalProperties at the `mcp` level, `config-schema.json:287-313`) - which is why the live config's root-level `mcp.context7` parses today.

**timeout field**: an OBJECT in V2, `{ startup, catalog, execution }`, each a positive integer (`dist/mcp.d.ts:3-7` - `TimeoutConfig` with `startup`/`catalog`/`execution` `Schema.Int`; `config-schema.json:252-271` global, `1879-1898` per-local-server, `1976-1996` per-remote-server). Unit: milliseconds - proven for the V1 integer field ("Timeout in ms for MCP server requests. Defaults to 5000 (5 seconds)", `config-schema.json:1491` and `:1571`) and carried over by the documented mapping where a V1 `timeout: 30000` becomes `{catalog: 30000, execution: 30000}` (`docs-migrate-v1.md:199-210`). The archived V2 docs do not print a unit string next to the object fields themselves - ms is a high-confidence inference from the migration mapping, not a verbatim quote.

**remote (url) vs local (command)**: a local server is declared with `type: "local"` + `command` array; a remote server with `type: "remote"` + `url` (`config-schema.json:1907-1910`, `2004-2008`). Both forms require the `type` discriminator.

**Unknown extra keys**: rejected by the published schema - `additionalProperties: false` on both encoded defs (`config-schema.json:1911`, `:2008`) and on the root config (`:879`). Live-config defects this exposes: `mcp.context7` carries `description` (`.opencode/opencode.jsonc:677`, also `:682` for gh_grep) which is not a property of either the V2 encoded defs or the deprecated `McpRemoteConfig` (`config-schema.json:1528-1578`, `additionalProperties: false` at 1578) - invalid in BOTH generations; `timeout: 15000` (`.opencode/opencode.jsonc:672`) is the deprecated V1 integer form; `enabled: true` (line 676) is the deprecated V1 toggle. Runtime tolerance (warn-and-drop vs hard-fail for these keys) is not proven on disk - see Residual risk; the analogous policies behavior is documented warn-and-drop (`2026-12-03-policies-smoke-test-four-step.md:50-53`).

## D. Overnight profile: rules genuinely NOT in the main config

Diff of `.opencode/opencode-overnight.jsonc` against `.opencode/opencode.jsonc`:

(i) Destructive docker/podman volume/system denies - NOT in the main config (main's global bash map has zero docker/podman rules; its only container rules are the coder agent's `docker exec *`/`docker logs *` allows at `.opencode/opencode.jsonc:344-345`):

- `docker volume rm *` (overnight:147)
- `docker system prune *` (overnight:148)
- `docker system prune -af*` (overnight:149)
- `podman volume rm *` (overnight:150)
- `podman system prune *` (overnight:151)
- `podman system prune -af*` (overnight:152)
- `podman compose down -v` (overnight:205; would be swallowed by the overnight `podman compose *` allow at 166, hence its guard-deny position)

Main config coverage: NONE. These 7 are the only baseline rules the main config lacks outright. The other 8 of the 15-rule deny baseline ARE covered in main: `rm *`/`rm -rf *`/`rmdir *`/`chmod *`/`chown *` (main:136-140), `git reset --hard *` (main:58-59), `git clean -fd*` (covered by the broader `git clean *` deny, main:64), `git push --force*` (covered by the spaced force-push family, main:89-100).

(ii) `.worktrees/*` operational allows - not present in main as explicit rules:

- `read: {".worktrees/*": "allow"}` (overnight:241-243) and `edit: {".worktrees/*": "allow"}` (overnight:244-246): main has NO read map at global level and edit is globally `"allow"` (main:30); for coder, read/edit are undeclared and resolve via the default-allow baseline. So main covers them only by default, not by rule.
- The 19-entry DIA-186 bash allow list (overnight:164-182: docker/podman compose+ps, make, git worktree add/remove/list, git commit/push/add/status/diff/log/branch, pnpm, npm, node, prettier): none of these appears in main as an explicit global rule EXCEPT `"git push *": "allow"` (main:48); all are functionally covered by the global `"*": "allow"` catch-all (main:47) subject to main's later denies. They exist in the overnight payload to sit as last-match entries ahead of the guard denies, not because main forbids them.

(iii) git force-push / branch-delete / worktree-force guards:

- Covered 1:1 in main: the full `git worktree remove --force/-f` family (overnight:212-219 == main:80-87); `git push --force`/`-f`/`--force-with-lease` space-separated forms flag-first and remote-first (overnight:220-225, 228-233 == main:89-100); `git branch -D *` (overnight:209 == main:70; the bare `-D` form is additionally in main's coder map at :392).
- Genuinely NOT in main:
  - `git branch -d *` and bare `git branch -d` (overnight:206-207) - denied nowhere in main (main denies only `-D`).
  - `git branch --delete *` and bare `git branch --delete` (overnight:210-211) - main global has no plain `--delete` deny; main's coder map covers only `git branch --delete --force *`/bare (main:403-404).
  - The equals-syntax force-with-lease forms: `git push --force-with-lease=*`, `git push --force-with-lease=* *`, `git push * --force-with-lease=*`, `git push * --force-with-lease=*` (overnight:226-227, 233-234) - main:89-100 contains only space-separated patterns, so `git push --force-with-lease=<value>` escapes every main deny (recorded in `.opencode/CHANGELOG.md:72` as the DIA-134 gap that was closed in the overnight profile only).
  - The attached-star baseline form `git push --force*` (overnight:155) - main has only the spaced pair `git push --force *`/`git push --force` (main:91-92); as literals they differ, though the spaced pair plus trailing-star semantics covers the same commands (see `docs-permissions.md:62-65` for the trailing-star rule).

(iv) Anything else: `git status` (allow, no star, overnight:175) and the remaining allows of the 19-entry list are functional duplicates of main's global catch-all; nothing else in the overnight file is absent from main. Conversely, the overnight file's OPENCODE_PERMISSION delivery channel itself is broken on 2.3.2 (see E) - meaning the whole overlay currently applies only insofar as `OPENCODE_CONFIG` (overnight.sh:213) still loads the profile file.

## E. OPENCODE_PERMISSION and --auto on 2.3.2

**OPENCODE_PERMISSION: NOT read by OpenCode 2.3.2** - as far as a static binary scan can prove. Exact probe output observed (ripgrep literal scans of the installed binaries; I could not execute the binary in this read-only lane, so the probe is a string-table scan, not a `--help` run):

- `grep "OPENCODE_PERMISSION" /usr/local/lib/node_modules/@opencode/cli/bin/opencode.exe` -> "No matches found".
- Same pattern on `@opencode/cli/node_modules/@opencode/cli-linux-x64/bin/opencode` and `.../cli-linux-x64-musl/bin/opencode` -> "No matches found" (all three platform binaries shipped by the 2.3.2 package).
- Control probe proving the method finds plaintext env-var names in the same string tables: `grep "OPENCODE_[A-Z]+" opencode.exe` -> 8+ hits including `OPENCODE_CONFIG`, `OPENCODE_CONFIG_CONTENT`, `OPENCODE_CONFIG_DIR`, `OPENCODE_CONFIG_PROJECT_DISABLE`, `OPENCODE_DISABLE_PROJECT_CONFIG`, `OPENCODE_DB`, `OPENCODE_MODELS_URL`, `OPENCODE_WORKTREE_PATH` (rg-lines 458840, 460090, 467467 of the binary).
- Corroboration: `grep "OPENCODE_PERMISSION|OPENCODE_CONFIG" knowledge/res-261113-hi88-opencode-v2-native-capabilities/sources/` -> zero hits for OPENCODE_PERMISSION; the published config schema and the archived V2 CLI docs corpus never mention it. The only on-disk references to OPENCODE_PERMISSION are repo artifacts from the V1 runtime era (`scripts/overnight.sh:214`, `.opencode/opencode-overnight.jsonc:69-78`, CHANGELOG entries dated 2026-08, all verified against the then-current V1 binary).

Accepted format: N/A on 2.3.2 - there is nothing to format. For the record, the V1-era format was the V1 `permission` map object serialized as JSON (`scripts/overnight.sh:122-160` extracts `parsed.permission` and `JSON.stringify`s it; exported at :214). Consequence for the retirement: `scripts/overnight.sh` currently exports a variable the 2.3.2 runtime ignores - the hardened overlay is inert, and only the `OPENCODE_CONFIG` export (:213) still delivers the profile file at all. A V2-native replacement channel exists on 2.3.2: `OPENCODE_CONFIG_CONTENT` (binary string table, rg-line 458840) and/or the native top-level `permissions`/`policies` arrays - design choice belongs to the orchestrator's Phase 3/4, not this lane.

**--auto: supported on BOTH `opencode` and `opencode run` in 2.3.2.** Exact probe output observed (same static-scan method plus archived docs):

- Binary run-command chunk (rg-line 956573): `auto:e.auto||e.yolo||e.dangerouslySkipPermissions` - flags `--auto`, `--yolo`, `--dangerously-skip-permissions` all alias one setting on `opencode run`.
- Binary main TUI entry (rg-line 959761): `args:{...,auto:r.auto||r.yolo||r.dangerouslySkipPermissions}` - the bare `opencode` TUI accepts the same flags.
- Binary help string table (rg-line 466508): "Auto-approve permissions that are not explicitly denied" adjacent to the `yolo` and `dangerously-skip-permissions` flag names.
- Archived docs: `docs-cli-commands.md:41-43` - "Auto-approve permissions that are not explicitly denied. `$ opencode run --auto "Fix the failing test"`".

So `scripts/overnight.sh:225` (`opencode run --auto`) and `:228` (`opencode --auto`) use flags that are valid in 2.3.2; the auto-approve semantics ("not explicitly denied") match the profile's deny-stays-enforced assumption (also conspect section 6, `conspect.md:335-337`).

## Residual risk

- Binary string-table scans are not execution proof. A live `OPENCODE_PERMISSION='{"bash":{"rm *":"deny"}}' opencode debug config` probe and an `opencode --help` / `opencode run --help` capture on the 2.3.2 binary would convert findings E (env var absence, flag surface) from static-scan-verified to runtime-verified. The container-run requirement (DIA-094) puts that probe in a host-side lane, not this one.
- V2 `mcp.timeout` unit (ms for the `{startup, catalog, execution}` object fields) is inferred from the V1 field it replaces and the documented migration mapping, not stated verbatim in the archived V2 docs (archived corpus lacks the dedicated MCP guide page).
- Runtime behavior on unknown/invalid keys in `mcp` server entries (the live `description` keys at `.opencode/opencode.jsonc:677,682`): the published schema rejects them (`additionalProperties: false`), but whether the 2.3.2 loader warn-and-drops (as it does for invalid policy statements, `2026-12-03-policies-smoke-test-four-step.md:50-53`) or hard-fails is UNVERIFIED without a restart probe.
- `request.body` reachability conflict: `docs-migrate-v1.md:139` says agent `request.body` "is kept but not sent to the model" (in the V1-migration context) while `docs-agents.md:245-258` presents `request` body overlays as a live V2 feature. Whether a V2-native agent's `request.body.temperature` actually reaches the provider is UNVERIFIED; a model-variant `body.temperature` is the documented-safe alternative (`docs-migrate-v1.md:143-158`).
- `OPENCODE_CONFIG` precedence relative to project files on 2.3.2 (V1 deep-merge order claim in `scripts/overnight.sh:26-33` was measured on V1) is UNVERIFIED; it determines whether the overnight profile file continues to have any effect after OPENCODE_PERMISSION retirement.
- Per-agent `permissions` mutation via `agent.transform` and the exact read-back of `Session.Info` remain UNVERIFIED (conspect section 8, `conspect.md:435-458`) - not needed for this conversion, but relevant if the delegation-observer is ever ported to rule rewriting.
