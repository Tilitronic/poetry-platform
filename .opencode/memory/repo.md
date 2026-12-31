Repository facts (irrecoverable pointers)

- Dev orchestration helpers live under scripts/ and are the canonical place for host-level orchestration wrappers (scripts/dev-stack.sh, scripts/test-docker-smoke.sh).
- Dev-infra tests are in scripts/__tests__/ and vendorised bats-core is pinned into scripts/__tests__/vendor/.
- Python API tests are under apps/api-server/tests/ with pytest configuration in pyproject.toml.
- Makefile targets: test-shell, test-python, test-infra, test-config are the developer entrypoints for dev-infra verification.
- Opencode config validators live in .opencode/scripts/validate-opencode-config.sh

Note: These are navigational facts to help future humans find the infra/test artifacts quickly; they do not duplicate commit history or diffs.

- Context7 API host facts (2026-08-02): api.context7.com is dead (NXDOMAIN). The live REST base used by the implemented pipeline is https://context7.com/api (v2 endpoints such as /api/v2/libs/search and /api/v2/context). Do NOT reintroduce api.context7.com; prefer the canonical base and verify via DNS before use. This is an operational repo fact recorded because DNS/host state is not recoverable from the repository commits.

- Ledger status convention (campaign-specific, 2026-08-03): during the dev-infra audit the owner chose a campaign-level ledger convention that is NOT fully recoverable from git because session logs are gitignored. The rule applied in this run: DEFERRED tickets remain listed with status OPEN in the canonical tickets index (docs/dev-infra-audit/tickets/README.md) with disposition explained in the ticket body/overview; IMPLEMENTED tickets are synced into the ledger index (OPEN -> IMPLEMENTED + rollup recount) only after the owner-authorized registration step. This convention and the owner-driven atomic-commit-after-restart pattern are session-scoped operational facts and should be consulted when reconciling the tickets ledger vs session messages.

- OTel GenAI JSONL sidecar pin (irrecoverable location): during the §10 campaign we adopted the OpenTelemetry GenAI semantic conventions and pinned the schema reference to open-telemetry/semantic-conventions-genai v1.42.0. The pin was written into the session-scoped file `.opencode/session/README.md` (gitignored). Because the session/ directory is not tracked, the pin and the fact that the orchestrator now emits a JSONL sidecar with gen_ai.* attributes (Development status) would be lost on a fresh clone. Record: semconv attributes remain "Development"/unstable — treat schema changes as potentially breaking and verify the pinned version when re-running orchestration.

- Model context-window authoritative source (2026-08-03): do NOT rely on NEXT-RUN.md's static table as a primary source for model context windows. During the "dia-redispatch-cycle" campaign we discovered that the NEXT-RUN.md lookup listed `deepseek-v4-flash` as 64,000 tokens (this was the V3 value). The correct, upstream context window for deepseek-v4-flash is 1,000,000 tokens (verified via models.dev, DeepSeek official docs, HF model card, and arXiv:2606.19348). Models.dev should be consulted as the authoritative catalog for model context limits when making operational handoff/threshold decisions. Record: the repository's docs table is a convenience copy and can silently drift from live model metadata.

- Permission model fact (DIA-055, 2026-08-08; SUPERSEDED 2026-08-26): opencode.jsonc
  previously included per-agent `token_*": "deny"` entries for a total of 13 token_*
  deny records (7 pre-existing + 6 newly-added). The token_* tools were removed with
  the telemetry plugin stack (opencode-telemetry / opencode-token-monitor no longer in
  the project plugin array); the deny model is moot and current opencode.jsonc has zero
  token_* keys. See adr.md DIA-055 supersession note. Historical record: DIA-066 was
  opened as a follow-up ticket to implement a tool-coverage audit script.

- Debug-agent permission surface & tool-registry facts (res003 / DIA-066 context):
  - Key facts:
    1. `opencode debug agent <name>` shows per-tool enabled booleans and the agent's permission ruleset. Unlisted tools default to allow in some runtimes (behaviour varies by version); certain high-sensitivity tools (doom_loop, external_directory) default to ask while `.env` access is denied by default.
    2. There is a runtime divergence between v1 and v2 permission semantics; plugins currently lack a registry-enumeration API (tool presence is observable only by runtime tool.execute.* events). An undocumented `/experimental/tool/ids` endpoint exists in some deployments.
  - Why record: res003 (conspecter) was PAUSED due to missing trafilatura CLI and the research lane could not finish. Since res003 is paused, capture these debug-agent facts now because they materially informed the DIA-066 tool-coverage audit design and are not yet fully recorded elsewhere.
  - Tracking: res003 remains paused; further research should be resumed under the res003 ticket when the trafilatura/docker host blocker is resolved (tracked as DIA-067).

- Telemetry command docs portability note (2026-08-08):
  - Observation: runtime plugin behaviour was observed to rewrite `.opencode/commands/telemetry-report.md` and `telemetry-inspect.md`, injecting a literal `/home/qualt/...` path rather than preserving the `$HOME` placeholder. Because this rewrite happens at plugin load time, it reintroduced portability regressions into working trees and tripped the pre-commit guard_no_home_qualt intermittently.
  - Why stored here: commit history recorded the repeated reverts but did not explain the runtime source; this repo-level pointer records the provenance and that the long-term fix belongs in the plugin registerCommands() implementation.


- DIA-070 telemetry DB & cache facts (2026-08-08):
  - Telemetry DB path observed at runtime: `~/.local/share/opencode-telemetry/data.db` (session-local; verify on host). The telemetry plugin stores schema_version in a `_meta` key/value table (key `schema_version`) — PRAGMA user_version remained 0 in observed runs.
  - Runtime caches observed: `~/.cache/opencode/packages/` (pnpm-style per-package cache) and `~/.config/opencode/node_modules/` (user-installed node_modules). Vendored patches must consider both paths and any pnpm/volta store aliases.
  - Why irrecoverable: exact DB path, live schema_version value, and runtime cache resolutions are environment-state observations from the campaign and are not reconstructible from git or plugin source alone.

- Local dev host Python/YAML fact (2026-08-03): this developer host has PyYAML 6.0.3 installed for the system python3 interpreter. During the DIA-037 work that exercised .opencode/scripts/validate-skills.sh the primary PyYAML code path ran (the script's optional fallback parser was NOT exercised on this host). The fallback parser path is still relevant for CI/containers that lack PyYAML; the fallback behavior (extra nested-skip WARN messages) was validated by forcing a PYTHONPATH stub on this host. Record this host-level environment fact because the presence/absence of PyYAML on a developer/CI machine is not recoverable from repository commits.

- Agent naming runtime semantics (irrecoverable repo fact):
  - Creating a file under `.opencode/agents/` (an agent .md) auto-registers/auto-loads that agent at OpenCode startup; this directory is an active runtime source (S4) and is not merely documentation. In practice this means adding/removing .md files can enable or disable agent names at runtime.
  - The top-level `council` block in oh-my-opencode-slim.jsonc contains model-seat identifiers (example: deepseek, gemini-3.1-pro, gpt-5.3-codex, claude-sonnet-4.5, qwen3.7-plus) and is not a source of canonical agent names. Treat council entries as model/preset seats, not agent name declarations.
  - Store: AGENTS.md §9 remains the human-canonical list (S1). The enforced contract chosen for this campaign is containment (each canonical name must resolve in at least one of the runtime sources) rather than strict 4-way equality. Record this runtime semantic because it is not obvious from diffs alone and will prevent future re-discovery.

- Delegation-observer sidecar location (2026-08-10): the delegation-observer plugin writes runtime sidecars to `.opencode/session/` including `registry.jsonl` (append-only dispatch/start/finish rows) and `messages.jsonl` (session message sidecar). These files are gitignored and therefore invisible to default ripgrep/glob queries that respect .gitignore. Operational tip: if a search reports "not found", check the session directory directly (`ls -la .opencode/session/`) or use the read tool to inspect these files; do not assume absence from a glob search implies files are missing. Record this here because the earlier campaign confusion (session-level "not found" glob result) was caused by this visibility property and is not reconstructible from repo diffs. RETIRED in V2 (ADR 16 / OpenCode 2.3.2): the registry.jsonl / messages.jsonl session journal was deleted in the V2 cutover; the sidecar-writer behavior described above no longer exists.

- pnpm named-volume staleness (2026-08-04): observed staleness in a named pnpm store Docker volume produced MODULE_NOT_FOUND errors after dependency changes (example: author-studio @quasar/app-vite). Root cause: lockfile/host working-tree `pnpm install` updates were not reflected inside the long-lived pnpm_store Docker volume. Remediation used during the campaign: `docker compose run --rm dev pnpm install` (refreshes the store inside the container). Notes:
  - The test-docker-smoke.sh smoke skip-guard checks binary presence but does not guard for volume freshness; consider enhancing smoke checks to validate pnpm store freshness or run `pnpm install` in CI when lockfile changed.
  - If this is tracked in DIA-048, reference the ticket and avoid duplicate action here.

- OpenCode LSP host-state (2026-08-06, research c-20260804-0900): repo + global opencode.jsonc enable the built-in LSP client ("lsp": true) and the orchestrator has "lsp": "allow" permission, but the language server binaries are not present on the developer host PATH. Typescript and Rust language servers are installed only inside the project's Docker dev container (Dockerfile.dev installs typescript-language-server/typescript and rust-analyzer via rustup); the host lacks typescript-language-server and rust-analyzer and .mise.toml only pins node/pnpm. Net effect: OpenCode's native LSP on the host is effectively non-functional despite lsp: true. This is a cross-file, operational repo fact (config + Dockerfile + host PATH) not recoverable from a single commit or file. Remediation options: install the language-server binaries on host PATH, define a project `lsp` object that points to containerized servers, or rely on VS Code's devcontainer / remote LSP in the dev container. Record this here to help future devs avoid assuming host LSP is available.

- RUST_ANALYZER_VERSION rationale (2026-08-06): the pinned `RUST_ANALYZER_VERSION=1.83.0` in `scripts/lsp-versions.env` was chosen to match the project's Dockerfile.dev `RUST_VERSION=1.83.0` pin and because rust-analyzer is installed inside the dev image via `rustup component add rust-analyzer` on that toolchain. The selection is an intentional alignment with the container toolchain rather than a live host stable-channel probe; on hosts with a different active rustup toolchain the owner should either update the env pin or set `SKIP_RUST=1` as described in docs/dev-infra/host-lsp-setup.md. The env value itself is stored in repo files; this short rationale (why the pin matches the container toolchain) is an operational decision not captured elsewhere in the repository.

- Ticket ledger drift: DIA-063 README/Index mismatch (2026-08-08):
  - Observation: the ticket file `docs/dev-infra-audit/tickets/DIA-063.md` exists but is not listed in the tickets README index/count. This ledger-index drift was noticed during the campaign and indicates a bookkeeping mismatch between ticket files and the canonical index.
  - Recommendation: reconcile the tickets README index with the tickets directory; prefer a scripted index regeneration in `scripts/` to avoid manual drift. Record this repo fact because ticket inventory and README sync state is not always reconstructible from git alone when working-tree edits are in-flight.

- Gate-script layout (2026-08-12): the pre-push hook gate lives at `scripts/verify-pre-push.sh` and runs the full dev-infra gate suite (`make test-shell` + `make test-config` + pnpm gates). Its bats coverage is `scripts/__tests__/verify-pre-push.bats` (9 tests). Because the script invokes the full suite, it must carry a re-entrancy env-flag guard (VERIFY_PRE_PUSH_RUNNING) to prevent recursion when run inside the dev container — see the DIA-161 fork-bomb ADR in adr.md. Navigational pointer only; mechanics recoverable from the files.

- Git worktrees parallel-dev (DIA-100, 2026-08-12): the worktree lifecycle CLI
  lives at `scripts/worktrees.sh` (`create` / `remove` / `list`); bats coverage
  is `scripts/__tests__/worktrees.bats` (T1-T16). The authoritative design
  conventions (branch naming, path mapping, squash-merge strategy, DIA-096
  safe/destructive mapping, cleanup, conflict escalation, session isolation,
  orchestrator dispatch templates) are in
  `docs/dev-infra-audit/worktree-conventions.md`. Worktrees materialize under
  `.worktrees/` at the repo root (git-ignored). The `tools/` directory is
  empty; `tools/opencode-docker/` was retired in PHASE 3 (commit 63d6478).
  This is a navigational pointer only; the mechanics themselves are
  recoverable from those tracked files.

- Executable-bit management (DIA-118, 2026-08-12; RECURRENCE 2026-09-22): the repo sets
  `core.filemode=false` in `.git/config` (repo-local, not committed), so plain
  `chmod +x` on a tracked file is silently dropped at commit time. Any new
  executable script (e.g. scripts/worktrees.sh, which must stay 100755) must be
  staged with `git update-index --chmod=+x <file>` and verified via
  `git ls-files -s <file>`. This config value is not recoverable from the repo
  tree, so future authors must know it is set. This is the 3rd recorded
  instance; detection method: read the COMMIT MODE (`git ls-files -s`), not
  the working-tree `ls -la` (which shows the correct bit on disk regardless).
  Cross-reference: lessons.md S18 core.filemode=false chmod trap,
  lessons.md L20260922-cp0m-003.

- Bats hermetic-sandbox seeding pattern (DIA-162, 2026-08-12): bats cases in
  `scripts/__tests__/verify-pre-push.bats` and `verify-pre-commit.bats` that fake
  pnpm/npx seed a sandbox `package.json` importer manifest (with the four
  `verify:*` scripts for pre-push) and a `node_modules/.bin/<cmd>` executable
  stub (for pre-commit's lint-staged). Real npx resolves from node_modules/.bin,
  not package.json scripts, so the stub location is the fix. These two files are
  the canonical reference implementation for the resolution-independent sandbox
  pattern. Recoverable from code; listed as a navigational pointer only.

- Bats vendored-version drift (DIA-121, CLOSED 2026-08-12): resolved by
  re-pinning. `scripts/__tests__/bats-wrapper.sh` now holds
  `BATS_VENDOR_VERSION="1.14.0"` as the SINGLE source of truth for the pinned
  bats-core version (package.json format, no leading "v"); the clone uses
  `--branch "v${BATS_VENDOR_VERSION}"`. The git-ignored vendor dir
  `scripts/__tests__/vendor/bats-core` had drifted to v1.14.0 while the old pin
  claimed v1.11.0; the wrapper now runs
  `scripts/__tests__/check-bats-vendor-drift.sh "$BATS_VENDOR_VERSION" "$VENDOR_DIR"`
  on every run to close the gap. The drift check extracts the TOP-LEVEL
  package.json version with an awk brace-depth state machine (string-aware;
  deliberately not a naive first-match sed because a nested object can carry its
  own "version" key). On mismatch the check warns to stderr and exits 1, but the
  wrapper does NOT propagate the exit (warn-and-continue: not re-clone, not
  hard-fail) to avoid destructive/network-dependent behavior and developer
  lockout. Bats coverage: `scripts/__tests__/check-bats-vendor-drift.bats`
  (10 tests). Navigational pointer only; the design rationale is documented
  in-code and in the DIA-121 ticket. See lessons.md S19 for the prettier
  frontmatter workaround that bit this ticket's fix twice.

- Needs-input ticker runtime artifacts (DIA-122, 2026-08-13):
  RETIRED in V2 (ADR 16 / OpenCode 2.3.2): ticker.json, ticker.md,
  needs-input-observer.ts and ticker-render.sh were all deleted in the V2
  cutover; the detail below is historical only.
  - `.opencode/session/ticker.json` is the plugin-written state (JSON schema:
    `version` number, `updated_at` timestamp, `waiting` list, `errors` list;
    entries carry session_id/title/agent/reason/detail/since). It is GITIGNORED
    and written atomically by `.opencode/plugins/needs-input-observer.ts`.
  - `.opencode/session/ticker.md` is a DERIVED VIEW (markdown table of waiting
    sessions oldest-first, plus an `## Errors` section) regenerated by
    `scripts/ticker-render.sh` - never edit ticker.md by hand.
  - `scripts/ticker-render.sh` honors the env seams `TICKER_FILE` (default
    `.opencode/session/ticker.json`) and `TICKER_OUTPUT` (default
    `.opencode/session/ticker.md`); requires jq; exits 0 always (missing/malformed
    ticker.json renders the empty state). Both session artifacts are gitignored, so
    a glob/ripgrep that respects .gitignore will not find them - check the
    `.opencode/session/` dir directly (same visibility caveat as registry.jsonl,
    see the 2026-08-10 delegation-observer sidecar entry).

- Knowledge-base additions (2026-08-13, DIA-125 + DIA-123):
  - `knowledge/res018-ticket-management-automation/` holds the DIA-125
    decision-support conspect (22 archived sources). Its durable recommendation:
    a HYBRID - keep the git-backed markdown ledger
    (`docs/dev-infra-audit/tickets/`) and add a THIN local CLI/MCP writer, with
    Tier 1/2/3 implementation options. Brief pointer: consult res018 before
    re-researching ticket-automation options.
  - `.opencode/learnings/external-patterns/2026-08-13-deterministic-restart-detection.md`
    is the DIA-123 section-10 Phase-1 gate research on deterministic restart
    detection.
  - The conspects are tracked in git; this entry records only the one-line
    recommendation pointer so a future session does not re-research the same
    decision space.

- Research-lane tool-gap recurrence (2026-08-13, DIA-067 class):
  - The conspecter lane this night-run had NO shell/exec primitive and used its
    webfetch tool instead of the mandated trafilatura/curl/crawl4ai CLI chain
    (Phase A), yet still satisfied archive-before-claim (22/22 archived, claims
    traced). This is a recurrence of the DIA-067-class tool-gap (res003 paused on
    missing trafilatura CLI).
  - Observation for orchestrator: this recurrence may warrant a NEW ticket when
    DIA-067 is resolved/closed (recorded here; no ticket created this run). The
    webfetch-substitution path is a viable fallback but should not become the
    permanent research-archive mechanism.

- Repo-root branch lineage (2026-08-15, DIA-177 worktree campaign):
  - The repo-root working branch is `omo-slim-changes`, NOT `main`. `main` points at
    an OLDER lineage (head 75b0f81 "Refactor architecture and specification
    processes") and is not the active development lineage. Feature/worktree branches
    (e.g. `omos/dia-*`) fork from and squash-merge back into `omo-slim-changes`.
  - Consequence: commits and worktree merges target `omo-slim-changes`. Pushing to /
    diffing against `main` would compare against a stale, divergent lineage. This
    pointer is recorded because a fresh clone's default checkout may suggest `main`,
    which is not where the active work lives.

- Parallel-handoff-slots mechanism (DIA-085, 2026-08-15; ACTIVATED as of 2026-08-26):
  the mechanism is MERGED (commit c966b8d) and is now ACTIVATED and MANDATORY -
  AGENTS.md DIA-124 requires the per-session handoff slot
  (.opencode/session/handoffs/<session-id>.json) plus the active.json pointer to be
  written via log_decision(handoff) BEFORE the final session summary. The legacy
  current-handoff.json survives only as a boot-gate fallback. The DIA-085 review
  falsifications F-1/F-3 are FIXED (see failures.md RESOLUTION NOTEs, 2026-08-26).
  RETIRED in V2 (ADR 16 / OpenCode 2.3.2): the log_decision(handoff) flow, the
  per-session handoff slot files and current-handoff.json are gone - handoffs are
  strictly manual (slash commands) on V2.

- origin/omo-slim-changes HEAD (2026-08-15): origin/omo-slim-changes advanced from
  3364518 (at session start) to 80a148b. Local omo-slim-changes is in sync with
  origin at 80a148b. The origin move reflects DIA-190/192/193 config fixes + DIA-192
  ticket prettier-stable fix + DIA-182 live-smoke skip (commits 80a148b/41b33d2/
  6d1013d/f43f2e0 on top of the session-start base). Recorded because a fresh session
  reading only commit messages cannot reconstruct the before/after origin delta of
  the session window.

- CHANGELOG format (DIA-194/196, 2026-08-16, commit 8cade8c + ef0154a): the
  changelog source of truth is now the YAML ledger `.opencode/CHANGELOG.yaml`
  (96 entries as of 2026-08-17, reverse-chronological; count grows with each
  registration - verify via the ledger). `.opencode/CHANGELOG.md` is a DERIVED VIEW
  regenerated by `scripts/changelog-render` - never edit the MD by hand. New
  entries are appended to the YAML via a text edit (the settled PyYAML path, NOT
  `yq -i` - yq was rejected by DIA-137 and is not installed; the dead yq branch
  was removed from AGENTS.md 2.5 Phase 7). Partial reads use
  `python3 -c "import yaml,json,sys; [print(json.dumps(e,indent=2,default=str)) for e in yaml.safe_load(open('.opencode/CHANGELOG.yaml')) if e.get('ticket')=='DIA-NNN']"`
  (prefix/startswith form also valid for multi-ticket entries); the orchestrator
  (bash: deny) delegates such lookups to a coder lane rather than pasting the
  full ~238 KB file. Schema + validation: `scripts/schemas/changelog.schema.json`
  + `scripts/validate-changelog.sh`, wired into `make test-config`. This format
  change is cross-file operational state (prompt instructions + render tooling +
  YAML ledger) not reconstructible from any single commit.

- knowledge/ana026-artifact-format-substrate/ is the DIA-194 analysis
  (report `ana026-artifact-format-substrate-report.md`), RENUMBERED from an
  earlier `knowledge/ana022-artifact-format-substrate/` untracked dir because a
  concurrent DIA-180 lane had already claimed `knowledge/ana022-worktree-mechanism-analysis/`
  as canonical (knowledge-ID collision, resolved 2026-08-16, commit afd6315). The
  DIA-180 sibling analysis lives at `knowledge/ana022-worktree-mechanism-analysis/`.
  The ana022 numeric slot now belongs to DIA-180; DIA-194 is ana026. Recorded
  because the renumber rationale (concurrent canonical-claim collision) is a
  session-time event not reconstructible from the renamed directory alone.

- context_usage tool semantics (DIA-191, 2026-08-17): the delegation-observer
  context_usage tool now performs a DIRECT LIVE IN-CONTEXT READ via the plugin
  SDK - the same computation the TUI indicator performs (last completed
  assistant message's tokens input+output+reasoning+cache.read+cache.write
  divided by model limit.context), compaction-aware by construction. The V1
  proxy formula (ana025 reweight) remains as the fallback for fresh sessions /
  client failure. The implementation is in
  .opencode/plugins/delegation-observer.ts (recoverable from code); this
  pointer records the tool's semantics and the proxy-fallback split so future
  context-usage work starts from the runtime surface. Restart-verify (F8)
  pending - requires an OpenCode restart to activate.
  RETIRED in V2 (ADR 16 / OpenCode 2.3.2): the context_usage tool was deleted
  in the V2 cutover (a retirement-guard test asserts it is not registered).

- delegation-observer.ts hook consolidation headers (DIA-211, 2026-08-17):
  The plugin now has self-descriptive namespace section headers (JUXTACRINE,
  PARACRINE, ENDOCRINE) organizing the hook consolidation. An autocrine gate at
  ~line 1844 warns on researcher dispatch without a pre-allocated res ID (soft
  gate: warn+allow, no hard block). The isPhaseA exception was removed;
  appendRow is the standard writer. Three ai-auditor findings fixed: isPhaseA
  exception removal, appendRow standardization, header accuracy. Biological
  mechanism names (chemotaxis, hysteresis, etc.) were renamed to self-descriptive
  terms per DIA-211 (e.g. "adaptive performance routing", "circuit breaker
  recovery").

- delegation-observer active.json stigmergic state (DIA-211 Phase 2, 2026-08-17):
  - delegation-observer.ts now writes `.opencode/session/active.json` on
    terminal handoff (event_type='handoff', resolution_status in terminal set).
  - Schema: `{ schema_version: number, workflow_state: string, next_agent:
    string, next_action: string, context: string, updated_at: string,
    updated_by: string }`. Schema versioned (currently 1) for future evolution.
  - Atomic write pattern: temp file + fsync + rename (prevents race conditions
    from concurrent writes).
  - Action map: review, implement, plan, research, analyze, investigate,
    continue, escalate. Unknown actions treated as "continue" by consumers.
  - active.json is a WORKFLOW STATE HINT, not a command. The handoff remains
    authoritative; active.json is derived. Must be written INSIDE the handoff
    success path (L20260817-010) to prevent split-brain state.
  - File is gitignored (session-scoped ephemeral state).
  - RETIRED in V2 (ADR 16 / OpenCode 2.3.2): active.json and its writer are
    gone; the V2 plugin keeps no on-disk state.

- delegation-observer.ts ADAPTIVE ROUTING MODULE (DIA-211 Phase 3b, 2026-08-17):
  - Adaptive performance routing: epsilon-greedy selection over agent alternatives
    based on EMA (exponential moving average) dispatch duration tracking.
    Dispatch durations measured via pendingAdaptiveDispatches map (start timestamp
    on dispatch, elapsed computed on completion).
  - Circuit breaker recovery: per-agent circuit breaker with active/isolated
    states. Recovery requires recovery_streak >= 3 consecutive successes. Recovery
    probe cooldown 5 minutes, anchored to OPEN transition time (failure time).
  - State files: `.opencode/session/adaptive-routing-state.json` (circuit breaker
    + routing state) and `.opencode/session/adaptive-performance.json` (EMA
    duration data). Backup: `.bak` files. All gitignored.
  RETIRED in V2 (ADR 16 / OpenCode 2.3.2): the ADAPTIVE ROUTING module and its
  state files (adaptive-routing-state.json, adaptive-performance.json) were
  deleted in the V2 cutover.

- delegation-observer.ts RESOURCE PRESSURE ADAPTATION (DIA-211 Phase 3c, 2026-08-17):
  - Three context_usage thresholds: 50% (append YAGNI constraint to dispatch
    payload), 80% (block non-critical dispatches), 95% (block all dispatches).
  - YAGNI constraint propagates to args.prompt (the dispatch payload that reaches
    the agent), not a local variable. Local-only copies are invisible to agents.
  - Critical dispatches (review, handoff) are never blocked; non-critical
    dispatches (research, analysis) are blocked first under pressure.

- DIA-231 ID allocation: `DIA-231` is allocated to
  `handoff-prognosis-json-stringify-detection` (status: CLOSED). Future cleanup
  ticket authors should check existing IDs before allocating to avoid collisions.
  The ticket file is at docs/dev-infra-audit/tickets/DIA-231-handoff-prognosis-
  json-stringify-detection.md. Recorded because ID allocation is a one-time
  allocation event not always visible in the active ticket index.

- DCP removal timeline (CORRECTED 2026-08-21, DIA-260821-8kpc): the
  dual-compaction-pipeline (DCP) plugin was NOT fully removed on 2026-08-17.
  DIA-197 (commit 69dcdaf, 2026-08-17) removed DCP from the PROJECT config
  only. The GLOBAL config (in /app/.config/opencode/: opencode.json plugin
  array, tui.json [retired: .opencode/tui.json deleted in bec4e9e8; V2 client
  configuration is global rather than project-local], dcp.jsonc) kept DCP
  ENABLED until 2026-08-21, when
  DIA-260821-8kpc removed it from both project and global config. As of
  2026-08-21 DCP is fully removed from project + global config. The earlier
  "fully removed Aug 17" claim was false and caused repeated re-investigation.

- OMO slim upgraded to 2.2.15 (DIA-187, 2026-08-17): oh-my-opencode-slim
  upgraded from 2.2.14 to 2.2.15 in global config. Two files changed:
  ~/.config/opencode/tui.json [global user file: LIVE; PROJECT file
  .opencode/tui.json RETIRED in V2 (ADR 16 / OpenCode 2.3.2) - deleted in
  bec4e9e8; V2 client configuration is global rather than project-local] (pin updated)
  and opencode.jsonc (pin updated).
  No breaking changes; release includes task lifecycle hardening and new
  task_status/task_nudge tools.

- DIA-126a READ-SCOPE is an 18-path set matching orchestrator permissions (DIA-235,
  2026-08-19): the orchestrator prompt references READ-SCOPE as the set of paths the
  orchestrator is allowed to read. The 18 paths are: .opencode/session/*,
  docs/dev-infra-audit/NEXT-RUN.md, docs/dev-infra-audit/tickets/*,
  docs/dev-infra-audit/tickets/archive/*, .opencode/practice-protected.md, AGENTS.md,
  knowledge/*, .opencode/learnings/*, .opencode/plugins/*, scripts/*, docs/*, .sdd/*,
  openspec/*, .opencode/skills/*, .opencode/memory-shelf.yaml,
  .opencode/oh-my-opencode-slim.jsonc, architecture.md, CONTEXT.md. This matches the
  orchestrator's actual read permissions in opencode.jsonc. Recorded because the
  READ-SCOPE reference was previously incorrect (DIA-235 ai-specialist gate review
  found it referencing files outside allowed scope) and the corrected 18-path set is
  the authoritative enumeration.

- DIA-085 chain replaced stale current-handoff.json references (DIA-235, 2026-08-19):
  the orchestrator prompt (3 presets: orchestrator, coder, reviewer) and
  orchestrator_append.md previously referenced .opencode/session/current-handoff.json
  for handoff checksum verification and batch-approval boot gates. DIA-235's
  restructure replaced these stale references with the DIA-085 chain (per-session
  handoff slots under .opencode/session/handoffs/<session-id>.json). One intentional
  fallback reference to current-handoff.json was preserved in orchestrator_append.md
  line 243 (documents the DIA-085 legacy fallback path). The three presets were
  confirmed byte-identical after restructure.

- DCP plugin config surface (CORRECTED 2026-08-21, DIA-260821-8kpc): the
  earlier DIA-260819-9oxi entry claimed global ~/.config/opencode/dcp.jsonc
  was set to `enabled: false`. That was FALSE. DCP was ENABLED globally (in
  /app/.config/opencode/opencode.json plugin array, tui.json [retired:
  .opencode/tui.json deleted in bec4e9e8; V2 client configuration is global
  rather than project-local], and dcp.jsonc)
  until removed 2026-08-21 as part of DIA-260821-8kpc. As of 2026-08-21 DCP
  is fully removed from both project and global config; no dcp.jsonc remains
  anywhere. The "enabled:false" belief was misinformation that caused repeated
  re-investigation. See adr.md DIA-260821-8kpc ADR.

- Todowrite discipline surfaces (DIA-260819-880v, 2026-08-19): todowrite tool
  guidance was added to 3 surfaces in the same change:
  1. A7 section in orchestrator_append.md (todowrite discipline rules)
  2. oh-my-opencode-slim.jsonc x3 presets (orchestrator, coder, reviewer --
     byte-identical rule blocks)
  3. Drift-checker marker #9 (prevents prompt-surface regression)
  Record: permitted-but-undocumented tools are invisible bugs. When adding a
  tool to permission allow-list, MUST add corresponding prompt guidance +
  drift-checker marker in the same change. See adr.md DIA-260819-880v ADR.

- delegation-observer.ts capability token system (DIA-260820-jlu0, 2026-08-20):
  The plugin now implements HMAC stateless capability tokens for meta-task
  authorization. Token format: `CAP-<tokenId>:<timestamp>:<hmacSignature>`.
  Signed with HMAC-SHA256 using an in-memory server secret. 5-minute TTL.
  The gate accepts valid capability tokens as an alternative to ticket
  correlation for meta-tasks (ticket creation, bootstrap operations). The
  CAP- prefix is stripped before HMAC verification. Architecture reference:
  .sdd/capability-authorization/architecture.md. Lessons: base64url decode
  gotcha (L20260820-001), test-first bug discovery (L20260820-002),
  chicken-and-egg solution (L20260820-003), HMAC over UCAN/JWT rationale
  (L20260820-004).
  RETIRED in V2 (ADR 16 / OpenCode 2.3.2): HMAC stateless capability tokens
  (CAP-<id>) and lib/capability.ts were deleted in the V2 cutover; the
  meta-task escape is now the procedural carve-out only.

- ai-auditor model retarget (DIA-260909-uv53, 2026-09-09): the ai-auditor
  agent in oh-my-opencode-slim.jsonc (ai-auditor block ~L840-846) now uses
  openai/gpt-5.6-sol as primary with variant medium, replacing
  github-copilot/gpt-5.3-codex high. Fallbacks unchanged (gemini-3.1-pro,
  big-pickle). Model-registry.yaml has the Sol entry (L92-101) with
  corrected pricing: direct OpenAI short-context $4.00/$20.00 per 1M,
  over-272K long-context $8.00/$30.00 per 1M (2x in, 1.5x out). NOTE:
  gpt-5.6 is the model alias; -medium is the OMO variant (not model ID).
  Same flagship reasoning family as Terra (ai-specialist) -- provider
  overlap, gemini fallback kept for 429-degrade.
- `.prettierignore` covers `.opencode/` (DIA-260909-9c9x, 2026-09-09): the
  `.prettierignore` at the repo root excludes the entire `.opencode/` directory
  from prettier formatting. Consequence: `prettier --write` on the repo will NOT
  touch any files under `.opencode/plugins/`, `.opencode/agents/`, `.opencode/skills/`,
  or any other `.opencode/` subtree. Whitespace or formatting fixes in `.opencode/`
  plugin test/lib files require manual targeted edits. Do NOT run
  `prettier --no-ignore` to fix these files -- that would reformat unrelated
  `.opencode` sources and pollute the diff. Cross-reference: L20260909-001
  (lessons.md), DIA-260909-9c9x learnings file.

- Temp-index commit technique for isolated hunks (DIA-260910-30sz, 2026-09-10):
  when only specific file hunks from a multi-file change should be committed
  (e.g. separating uv53-only content from concurrent sazr changes in the same
  working tree), use `GIT_INDEX_FILE=/tmp/<name>-index git add <paths>` to
  stage into a temporary index, then commit from that index. The real index
  remains untouched. The temp index file (e.g. /tmp/uv53-index) can be
  inspected with `GIT_INDEX_FILE=/tmp/uv53-index git diff --cached` before
  committing. This technique isolates specific hunks without affecting the
  main index or requiring stash/commit sequencing. The uv53 run produced
  commit a4e54a3 (6 files, 342+/2-) using this technique; added-lines grep
  for sazr = 0 confirmed isolation. Operational pattern for parallel-lane
  commits when concurrent changes share the working tree.

- Stash ref ownership outage (2026-09-11, supersedes the earlier 2026-09-10
  observation): lint-staged's pre-commit hook failed three times with zero
  tasks executed. Root cause was root-owned Git stash refs blocking
  `git stash store` with `Permission denied`. The developer chowned exactly
  five affected paths on the host; the retry then succeeded. When this exact
  failure repeats, inspect ownership of the stash-related paths before
  retrying. No bypass was used.

- test-helper.bash budget-fixture boundary (DIA-260909-9i1o, 2026-09-10):
  `scripts/__tests__/test-helper.bash` lines 367-444 is the canonical location
  for shared budget-gate fixture primitives. The boundary (design D2): only
  byte-equivalent setup lives here -- manifest writing with an explicit
  baseline count (`budget_write_manifest`), campaign-ticket seeding
  (`budget_seed_campaign_ticket`), git repo init (`budget_git_init`), and
  hook/range invocation wrappers (`budget_run_hook`, `budget_run_hook_in_repo`,
  `budget_run_range`, `budget_run_range_in_repo`). Tree shapes, commits,
  scenario data, and assertions stay suite-local. Callers needing a non-default
  tickets directory pass `TICKETS_DIR=<dir>` as an extra env assignment; GNU
  env last-wins applies (see L20260909-9i1o-001). Falsification probes
  F1 (TICKETS_DIR override), F2 (in-repo manifest), F3 (range scoping) all
  confirmed with targeted bats evidence. Before/after parity: 40/40 tests,
  full suite 638 ok, exit 0.

- Workspace preset runtime boundary (DIA-260916-gv9i, 2026-09-16): the shared
  selector implementation is `.opencode/oh-my-opencode-slim/src/config/workspace-preset.ts`;
  its CLI adapter is `workspace-preset-cli.ts`. The host `Makefile` resolves
  before invoking `dev-entrypoint.sh`, then bridges stored state with
  `OPENCODE_WORKSPACE_PRESET` because the container does not mount the host
  user config. The effective preset registry remains
  `.opencode/oh-my-opencode-slim.jsonc`.
  RETIRED in V2 (ADR 16 / OpenCode 2.3.2): the selector
  `.opencode/oh-my-opencode-slim/src/config/workspace-preset.ts` and the
  `OPENCODE_WORKSPACE_PRESET` bridge are gone from the V2 tree.

- Union Alpha preview window (DIA-260917-s95f, 2026-09-17): union-alpha
  resolved to a SINGLE live variant at research time
  (opencode/union-alpha on Zen = opencode-go/union-alpha on Go, no family);
  preview expiry circa 2026-09-23. Variant liveness is external catalog
  state that rots: re-verify against the live catalog (verify-on-use)
  before the next promo touch, do not trust this date. Full enumeration
  (8 sources) is tracked in the DIA-260917-s95f ticket and its learnings
  file; this entry records only the single-variant outcome + expiry pointer.

- Project-local preset store (DIA-260918-yug6, 2026-09-18): workspace preset
  selection now lives at `.opencode/state/workspace-preset.json` (schema v2;
  `.opencode/state/` is a gitignored machine-written dir), replacing the
  user-owned realpath-keyed map from the DIA-260916-gv9i entry above. Selector
  stays at `.opencode/oh-my-opencode-slim/src/config/workspace-preset.ts`
  (CLI adapter `workspace-preset-cli.ts`, loader hook in `loader.ts`,
  next-launch scheduling in `src/tools/preset-manager.ts`, startup report in
  `src/cli/doctor.ts`). Amends the gv9i entry; rationale in the adr.md yug6
  ADR. Shipped 2026-09-18 as bcb6f26 plus 9cd078f plus e50c1de (narrow
  diff: single changelog entry scope oh-my-opencode-slim, rendered MD).
  RETIRED in V2 (ADR 16 / OpenCode 2.3.2): the selector
  `.opencode/oh-my-opencode-slim/src/config/workspace-preset.ts` no longer
  exists on the V2 tree (superseded by the single-path entry below).

- Single-path preset launch (DIA-260918-vsq8, 2026-09-18; SUPERSEDES both
  preset-store entries above): no store file exists and nothing writes one.
  Runtime surface is `scripts/presets.py` (list plus resolve, stdlib only;
  preset names via `scripts/jsonc_strip.py` so commented JSONC parses) plus
  `Makefile` targets `presets` (list), `opencode PRESET=<name>` (validate,
  forward, forget), and `preset` (deprecated stub, writes nothing, exits 2).
  Bare `make opencode` falls back to the runtime preset field in
  `.opencode/oh-my-opencode-slim.jsonc` (muse-balanced at ship time) and
  reports no override. Slash preset unchanged by design; warning only in
  `docs/dev-infra/preset-single-path.md` (source of truth). Tests:
  `scripts/__tests__/preset-single-path.bats` plus narrowed
  `scripts/__tests__/workspace-preset-selection.bats`. Archived spec:
  `openspec/changes/archive/2026-09-18-workspace-preset-selection/`
  (ARCHIVE-NOTE.md; sync skipped; prior 0/6 will-not-do).

- Forward fix root cause (DIA-260918-vsq8, f2656c6, 2026-09-18): runtime
  dist inspection of oh-my-opencode-slim 2.2.19 proved zero reads of
  `PRESET` and `OPENCODE_WORKSPACE_PRESET`. The sole preset env var the dist
  honors is `OH_MY_OPENCODE_SLIM_PRESET` (dist index 19865), plus TUI and
  server clones overriding `config.preset` at load. The single-path commit
  (fe29b95d) forwarded `-e PRESET` which never reached the runtime -- wrong
  env var name. f2656c6 changed Makefile to `-e OH_MY_OPENCODE_SLIM_PRESET`
  with user syntax unchanged; bats and docs updated. Gates: test-shell 724
  ok, test-config exit 0, pre-commit clean, tree clean. Live smoke confirmed
  by developer: `make opencode PRESET=free` switches, slash presets shows
  active. Full chain: 793d40b revert, fe29b95d single-path, 8690921 rev-3,
  d59e9fc slash warning, 84b58f4 artifacts, 8903970 shelf fix, f2656c6
  forward fix. No fork; clean npm track.

- Agent inventory is 26 names; resource-manager retired; researcher is the
  knowledge-writer (DIA-260929-3ydp, 2026-10-06): `scripts/validate-agent-names.sh`
  reports 26 passed (S1 = AGENTS.md table, baseline was 27) and the
  .opencode/opencode.jsonc `agent` block holds 22 config-defined keys. The
  `resource-manager` lane was retired this date: it resolves in NO source now
  (grep finds zero matches in opencode.jsonc, oh-my-opencode-slim.jsonc, AGENTS.md
  table, practice-protected.md, knowledge/model-registry.yaml) - do not
  dispatch it or add it back to any S1-S4 surface. The writer of
  `.opencode/oh-my-opencode-slim/knowledge/*` is now @researcher (edit
  allow-list at .opencode/agents/researcher.md, alongside `knowledge/*`);
  @ai-specialist remains read-only analyst and holds the curation methodology
  (ai-assist-sources.yaml evaluation_rules). Rationale + rule: adr.md
  "resource-manager lane retired ... reversal of the DIA-007 split".

- SECURITY: resolved-config read-only gap (opencode debug agent sweep,
  2026-10-06, DIA-260929-nc6w / ana-261006-63z3): runtime-RESOLVED tools show
  `ast_grep_replace: True` on 6 of 7 read-only-ish lanes - code-navigator,
  observer, reviewer, ai-specialist, architector, conspecter (only @ai-auditor
  is tight) - plus `task: True` on code-navigator and observer. These lanes are
  advertised read-only yet expose a mutation escape-hatch (`ast_grep_replace`
  rewrites files; `task` spawns subagents). Persisted because it is a
  runtime-resolved property NOT recoverable from declared config (the deny
  blocks in .opencode/opencode.jsonc do not cover these tools) or from git.
  Fleet-wide fix scope: deny `task` + `ast_grep_replace` across those six
  lanes; @ai-auditor is the tight template. Authority: knowledge/
  ana-261006-63z3-code-navigator-necessity/ section 5.1 + 10 (Gap 3).

- oh-my-opencode-slim.jsonc is a RUNTIME-LOADED orchestrator instruction
  surface (2026-10-06, DIA-261006-y72h): the per-agent `orchestratorPrompt`
  values and the inline orchestrator prompt inside
  `.opencode/oh-my-opencode-slim.jsonc` are injected into the orchestrator
  context at runtime - their string content appears verbatim in the
  orchestrator prompt. The project also ships `orchestrator_append.md` as a
  separate prompt file. The dispatch-payload mention-hygiene rule (no literal
  at-sign agent mentions; see lessons.md DIA-261006-y72h) is deliberately
  present in BOTH the .jsonc and orchestrator_append.md so the rule loads
  regardless of inline-vs-file precedence. The two-axis review of this change
  flagged the .jsonc as the previously MISSED prompt surface - config edits
  that touch orchestrator instructions must sweep both carriers, not just
  orchestrator_append.md.

- `docs/dev-infra-audit/tickets/` is ignored ONLY by the edit-time formatter,
  NOT by prettier or the format gate (2026-12-10, DIA-261112-exon): the
  AGENTS.md "Edit-time formatting (DIA-105)" list (.opencode/session/,
  knowledge/, docs/dev-infra-audit/tickets/, openspec/changes/archive/)
  scopes the delegation-observer plugin's on-edit prettier pass, not the
  repo prettier config. Ticket .md edits therefore escape edit-time
  formatting and are still checked by `pnpm verify:format`, so a docs-only
  ticket commit can turn the format gate red. Verify the EFFECTIVE ignore
  list (prettier config plus .prettierignore) before trusting a doc claim
  about which paths are ignored. Cross-reference: L20261210-exon-003
  (lessons.md), repo.md `.prettierignore covers .opencode/` entry, DIA-105.

- `scripts/tickets rollup` refreshes only the count tables, never the index
  row cells (2026-12-10, DIA-261112-exon): a ticket whose status or area
  changes after creation keeps a stale `OPEN` / `scripts` cell in
  docs/dev-infra-audit/tickets/README.md, and `rollup --check` does not
  compare those columns, so the drift is invisible to the gate. Fixing it
  needs a deliberate one-cell edit; do not assume a rollup run repaired it.

- Three gates are host-bound by design (2026-12-10, DIA-261112-exon): inside
  the poetry-dev container there is no `docker`/`podman` binary and no
  /var/run/docker.sock, so `make test-infra`, `make test-harness` and
  `scripts/test-docker-smoke.sh` cannot run there (`make test-harness` exits 2
  with `docker: command not found`). In-container green never attests to
  Docker/compose/harness behaviour; those verdicts must come from the host.
  Cross-reference: scripts/in-container.sh (host detection), dev-entrypoint.sh,
  DIA-261119-tnx5, DIA-261119-qdek.

- `scripts/tickets` evidence parser only recognises INDENTED (`  - `) evidence
  items (scripts/tickets:1718-1760), while prettier normalises frontmatter YAML
  lists to column 0; a later `--evidence` run therefore silently drops
  column-0 entries. Keep evidence items indented or re-check after any prettier
  pass over ticket frontmatter (2026-12-16, DIA-261126-igip).

- Prompt files merged single-file (DIA-261217-1xvb, 2026-12-17):
  `.opencode/oh-my-opencode-slim/orchestrator_append.md` is folded into
  `orchestrator.md` and `coder_append.md` into `coder.md`; both append files
  are deleted. OMO resolves `<agent>.md` and `<agent>_append.md` by filename,
  so a deleted append file silently drops its rules if not folded first.
  Deliberate out-of-scope residual: comment/doc mentions of the old append
  filenames inside gated config/plugin files were left untouched; historical
  CHANGELOG/knowledge references remain as history, not live contracts.

- OMO built-in designer retired (DIA-261217-2fgk Wave C, 2026-12-17):
  `.opencode/oh-my-opencode-slim.jsonc` `disabled_agents` now lists
  `designer` with `oracle`, `fixer`, `explorer`, `librarian`; `observer`
  stays active. The OMO plugin re-materializes built-in agents such as
  `designer` from `SUBAGENT_FACTORIES` on every load, so deleting the
  `.opencode/opencode.jsonc` agent block does NOT retire one; the
  `disabled_agents` entry is the mechanical kill switch (factory filter
  `!disabled.has(name)`). The project `disabled_agents` array REPLACES the
  OMO default `["observer"]`, so never add `observer` there to keep or
  restore it. A disabled built-in stays in AGENTS.md section 9 marked
  disabled for validate-agent-names S3 lockstep. UI craft for coder now
  lives in `.opencode/skills/ui-craft/SKILL.md`; the Quasar 2 + Vue 3
  design system is authoritative over Tailwind defaults, and visual
  verification documents the working container `playwright cli` fallback
  with the DIA-260827-jtvl caveat (do not mandate the nonexistent
  `playwright-cli` binary). DIA-260827-ld2l is CLOSED: memory-manager
  deny-first maps were verified on disk under DIA-260827-ft3z D6 and the
  designer edit over-grant was resolved by this retirement.

- Version premise (DIA-261217-2fgk, 2026-12-17): this repo pins
  oh-my-opencode-slim@3.0.7 on OpenCode 2.3.2. oh-my-opencode-slim 3.0.9
  requires OpenCode >= 2.4.3 (MINIMUM_OPENCODE_VERSION guard), so do not
  assume 3.0.9 is installed or cite its dist as the running runtime here.
  SUPERSEDED (2026-12-18, DIA-261217-j2xj): the premise above is historic
  only. DIA-261217-j2xj 'container and toolchain upgrade phase 1' upgraded
  the stack and verified the current pins at runtime: OpenCode 2.6.1,
  OMO Slim 3.0.9, Bun 1.4.5, plugin SDK 2.6.1, Trafilatura 2.4.0, and GNU
  parallel 20240222. Runtime evidence is captured in the gitignored
  artifact .opencode/session/DIA-261217-j2xj-merge-evidence.txt. Do not
  reuse the old 3.0.7 / 2.3.2 premise.

- Ticket frontmatter parser constraint (DIA-261217-2fgk, 2026-12-17):
  `scripts/tickets` `fm_field` extracts a field with `grep -m1 "^field:"`,
  so ticket frontmatter KEYS must stay at column 0. Separate existing rule
  for evidence list ITEMS: keep them indented per the scripts/tickets
  evidence parser entry above.

- OpenCode 2.6.1 local SQLite token semantics (DIA-261230-jk6q, 2026-12-30):
  `session_message` rows store `tokens.input` EXCLUDING cache.read and
  `tokens.output` EXCLUDING reasoning (reasoning can exceed output); record
  `cost` fields can be 0/absent, so USD cost must be derived from per-1M token
  rates. No `opencode.allowance` structured key was present in local 2.6.1
  rows (prose mentions only). Encoded in the harness-telemetry CLI contract
  (scripts/__tests__/harness-telemetry.bats header) as the canonical reference.

- Live Go plan caps differ from initial plan-banner assumptions (DIA-261230-jk6q,
  2026-12-30): go step-5 cap is $15 (go-plus $60), not the $10 plan price
  banner. Per-model quota burn divides model cost by that model's per-model
  cap, never by the plan price; pricing sync parsing must scope to model rows
  (pricing-banner/plan rows must not leak in). Bundled caps/ranges live in
  scripts/harness-telemetry.mjs + its bats contract.

- Plugin manifest decoupling (DIA-261231-1x6m, 2026-12-31): OpenCode
  auto-discovers TOP-LEVEL .ts files under .opencode/plugins/ as plugins, so
  shared plugin helpers MUST live under .opencode/plugins/lib/. Never import
  scripts/harness-config.mjs from plugin code: it runs main(process.argv) and
  process.exit at module top level. Plugins call
  .opencode/plugins/lib/harness.ts loadHarnessConfig(baseDir) instead:
  statSync mtimeMs cache keyed by resolved manifest path, HARNESS_MANIFEST
  override resolved against baseDir, cloned fallback defaults, per-key
  tolerant merge with deduped stderr warnings, no child_process, erasable TS
  syntax (node:fs/node:path only).

- Portability gate fallback-defaults convention (DIA-261231-1x6m, 2026-12-31):
  scripts/check-harness-portability.sh scans scripts/, .husky/,
  .github/workflows/, Makefile AND .opencode/plugins/**/*.ts (excludes plugin
  tests, .scratch, non-.ts). Exactly three sanctioned marked-region
  fallback-defaults modules exist: scripts/harness-config.mjs,
  scripts/review-bundle.mjs, .opencode/plugins/lib/harness.ts
  (HARNESS-FALLBACK-DEFAULTS-BEGIN/END).

- Review bundle contract (DIA-261231-1x6m, 2026-12-31):
  scripts/review-bundle.mjs generates .opencode/.tmp/review-bundle.md
  (gitignored) as SUPPLEMENTAL context subordinate to the hook-injected
  IMMUTABLE_GIT_ENVELOPE (the sole git truth). --ticket is confined to the
  manifest tickets.dir. Makefile target: review-bundle BASE=<sha>
  [TICKET=<id|path>]. The orchestrator passes BUNDLE_PATH; the reviewer reads
  the bundle first, then targeted read/grep for cross-file invariants and
  truncated hunks.

- DIA-261231-1x6m process record (2026-12-31): section 2.5 gate record at
  .opencode/learnings/external-patterns/2026-12-31-dia261231-1x6m-harness-plugins-and-review-bundle-gate.md;
  review cycle 1 re-review verified 9/9 closed; commits f0cec02
  (ticket/gate), c533962 (implementation), 7109458 (cycle-1 fixes), base
  main e492e8a.

- Zero-config-warnings validator semantics (DIA-261231-dls1, 2026-12-31):
  audit-agent-tool-coverage.sh coverage is VALUE-BLIND: a tool is covered iff
  its id appears as an action name in the global UNION, with any allow OR deny
  effect; the blanket WARN fires only on action "*" AND resource "*", so the
  census wildcard id "*" is covered by an inert literal placeholder resource
  row (resource "__dia_census_wildcard__"). validate-skills.sh warns on a
  missing global skills dir only when GLOBAL_SKILLS_ROOT is explicitly set
  (default-missing is silent ok); the activation phrase must be the first
  non-blank body line; fenced code blocks are excluded from @/slash scans.
  validate-model-ids.sh registry documentation_only: true opt-in is
  field-order-independent and nested-list-safe; unmarked absent IDs still warn,
  while config IDs keep hard-fail behaviour. Reviewer's allow surface is
  test-pinned (batch-d-infra.test.mjs ~1361-1366), so reviewer cannot
  self-allow and loses task_* tools (consequence accepted);
  interview_submit_state ownership is inference. Enforcement of
  codesearch/list/lsp/interview_submit_state/task_* on OpenCode 2.6.x is
  UNVERIFIED against the archived 2.3.2 action list. Full detail + residual
  risk: .opencode/learnings/external-patterns/
  2026-12-31-dia261231-dls1-zero-config-warnings-gate.md.
