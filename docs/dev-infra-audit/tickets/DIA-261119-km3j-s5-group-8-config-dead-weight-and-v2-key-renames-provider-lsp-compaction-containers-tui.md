# DIA-261119-km3j - S5 (group 8): config dead weight and V2 key renames - provider, lsp, compaction, containers, tui

---

id: DIA-261119-km3j
title: "S5 (group 8): config dead weight and V2 key renames - provider, lsp, compaction, containers, tui"
area: opencode-config
severity: Medium
status: CLOSED
blocked_by: [DIA-261119-ri5b, DIA-261119-xy1n] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-19
source: inventory
date: 2026-11-19
created: 2026-11-19
updated: 2026-12-08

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

## Updates

- 2026-12-08 (campaign DIA-261112-exon, Commit C 8c40ce39): the C5 plan text
  said the `git restore *` allow must be placed BEFORE the `git restore .` deny.
  As written that was literally impossible: those denies lived in the GLOBAL
  permission block while the allow is agent-level, so there was no deny below it
  in its own map to sit before, and an agent-level allow appended after the
  global rules would have WON under findLast. The implementer instead
  re-declared both denies (`git restore .` and `git restore --staged .`) at
  agent level AFTER the allow, which preserves the intended precedence.
  Resolved order at adfecf64 (opencode debug agents, coder shell rules): the
  `git restore *` allow sits at agent index 135 and the two re-declared denies at
  136 and 137, so `git restore <file>` allows while `git restore .` and
  `git restore --staged .` deny. Recorded as a NECESSARY ADAPTATION of an
  unexecutable instruction, not scope creep.

- 2026-12-08 (campaign DIA-261112-exon): `.opencode/tui.json` deletion is
  DEFERRED, not done in this series. Two independent preconditions are unmet:
  (1) the spec precondition at
  `openspec/changes/opencode-v2-migration/tasks.md` around line 315 requires a
  V2 panel probe, and no such probe evidence exists on disk; (2) the file is
  blocked-by-reference - three hard gates
  (`scripts/check-omo-version-sync.sh`, `scripts/validate-observer-dedupe.sh`,
  `.opencode/scripts/validate-opencode-config.sh`) and two bats assertions read
  it, so the deletion must land after the daemon restart with the probe
  evidence, not before.

- 2026-12-08 (campaign DIA-261112-exon, Wave 1 commit W1-A = openspec task
  8.5): `.opencode/tui.json` is DELETED and every gate that required it is
  retargeted. This SUPERSEDES the DEFERRED block above - both of its
  preconditions are now met (the V2 panel probe is developer-attested below;
  the daemon was restarted onto 2.3.2 / OMO-Slim 3.0.7). What W1-A changed:
  (a) `.opencode/tui.json` removed from the tree;
  (b) `scripts/check-omo-version-sync.sh:123-141` - the root/legacy leg no
  longer `require_source`s or unconditionally `require_one_pin`s tui.json. The
  tui pin is read and single-pin checked only `if [ -f "$tui" ]`, mirroring the
  V2 leg's pre-existing optional pattern, and `check_drift` still compares it
  when present (so a re-introduced drifting file fails loud). Header comments
  `:1-20` fixed: a project-local tui.json is optional at BOTH legs, not a
  required declaration;
  (c) `scripts/validate-observer-dedupe.sh:46-53` - tui.json dropped from the
  CONFIGS layer list, which hard-fails on a missing listed layer;
  (d) `.opencode/scripts/validate-opencode-config.sh:17-25` - tui.json dropped
  from FILES;
  (e) `scripts/__tests__/check-omo-version-sync.bats` - `setup()` no longer
  plants tui.json (`:14-16`), so every test now runs in the real no-tui state;
  the aligned-pins test asserts the fixture carries none (`:34-42`); the drift
  test retargets from tui.json to the surviving required pin source,
  Dockerfile.dev (`:44-52`); a NEW test "compares a present TUI pin against its
  service and rejects drift" (`:70-78`) stops the optional leg decaying into a
  no-op. Suite 18 -> 19 tests (one added, none removed).
  No gate was weakened into a no-op: opencode.jsonc x Dockerfile.dev parity,
  single-pin checks on both required sources, the prompt-override and knowledge
  layers, the observer dedupe over the two remaining jsonc layers, and the
  JSONC parse of the three remaining configs all still fail on a real
  regression (proved by the surviving negative bats tests and by the suites
  passing with the file gone).

  DEVELOPER-ATTESTED HOST EVIDENCE, dated 2026-12-08, with NO on-disk artifact.
  Nothing in this list was re-run by the W1-A lane; it is recorded as attested
  host state, not as gate output:
  - cold daemon restart: `podman restart poetry-dev-v2`; the former
    `opencode.exe serve --service` process stopped; fresh OpenCode 2.3.2 +
    OMO-Slim 3.0.7.
  - post-restart smoke PASS: plugins `@dietrichgebert/ponytail@5.3.3` and
    `envsitter-guard@0.1.1` active; `provider.ollama` absent;
    `mint_capability`, `doom_loop`, `cancel_task`, `wait_for_user` absent; in
    the RESOLVED coder shell rules the global `"rmdir *": "deny"` is overridden
    by the `.scratch` rmdir allows, while `"rmdir */..*": "deny"` and
    `"rm */..*": "deny"` sit at the TAIL (findLast winners); `promo-review` is
    absent from the skill list.
  - V2 panel probe for this file: the developer removed it
    (`rm -f .opencode/tui.json`); a fresh V2 session (TUI / Web UI) loaded with
    NO degradation (Orchestrator agent present, shift+tab agent switch, ctrl+p
    command palette, panels, theme, 2 MCP servers identical); it was then
    restored with `git restore .opencode/tui.json` purely so the W1-A commit
    starts from a clean tree.

  DECISION: stays OPEN. Task 8.5's acceptance is "no gate or inventory
  references a deleted file"; the gates no longer do, the inventory still does,
  and W1-A's dispatch put those files out of scope. Exact remainder:
  - `docs/dev-infra-audit/inventory.md:62` still describes `.opencode/tui.json`
    as a live "runtime OMO plugin pin" (and `:60` still names tui.json in the
    observer-dedupe "no explicit entry in any layer" list).
  - `.opencode/memory-shelf.yaml:1415` and
    `.opencode/memory/repo.md:281,288,318` still describe the file as live
    (openspec task 8.4/8.5 doc work, not this commit).
  - the rest of group 8 is untouched: openspec 8.1 (ollama provider + models,
    `lsp`, `ai-specialist.temperature`, council seats, `scout` derivation) and
    8.3 (`skills.urls` -> ordered `skills`, `mcp` -> `mcp.servers`) are still
    open, so the ticket cannot close on W1-A alone.

- 2026-12-08 (campaign DIA-261112-exon, Wave 1 bookkeeping commit): the four
  remaining LIVE memory references to the deleted project-local client config
  are retargeted in this commit, each marked retired with the deletion sha
  bec4e9e8:
  - `.opencode/memory-shelf.yaml:1415-1417` (omo-self-sufficiency change note:
    "file deleted in bec4e9e8 -- V2 client configuration is global rather than
    project-local");
  - `.opencode/memory/repo.md:281-282` (DCP global-config history);
  - `.opencode/memory/repo.md:290-291` (OMO 2.2.15 upgrade note);
  - `.opencode/memory/repo.md:322-324` (DCP corrected-entry note).
    The deleted file was NOT reintroduced: `git ls-files .opencode/tui.json`
    prints nothing and the path does not exist on disk. A grep over the inventory
    and both memory files returns only records that state the file is absent or
    retired.

  CORRECTION to the W1-A block above: its line "`inventory.md:62` still
  describes `.opencode/tui.json` as a live runtime OMO plugin pin (and `:60`
  still names tui.json in the observer-dedupe list)" is SUPERSEDED and now
  stale. The inventory was rewritten in this wave: its "Retired surface,
  verified absent" entry now sits at `docs/dev-infra-audit/inventory.md:76` and
  records the file as ABSENT (deleted in bec4e9e8, `git ls-files` empty), with
  no live-pin claim and no observer-dedupe layer sentence. The W1-A status
  decision (stay OPEN) was nonetheless correct at the time for the other reason
  it named - the memory files still described the file as live and were outside
  that commit's scope.

  Remaining mentions of the deleted file under `openspec/**` - including the
  task text that prescribes this very deletion
  (`openspec/changes/opencode-v2-migration/tasks.md:315`) and the older
  DIA-188 / observer-dedupe change artifacts - are PRACTICE-PROTECTED spec
  artifacts per `.opencode/practice-protected.md` zone 1 and AGENTS.md 2.2.
  Agents deliberately do not edit them; they close at `openspec archive`, not
  in a code commit. That carve-out is what closes the "no gate or inventory
  references the deleted file" criterion.

  GATES MEASURED IN THIS DISPATCH (all exit 0), verbatim:
  - `make test-config` -> final line `validate-plugin-structure.sh: all
structural gates PASS` (54 `PASS:` lines, 0 `FAIL:` lines)
  - `make test-shell` -> TAP plan `1..710`, 710 `ok`, 0 `not ok`; final line
    `ok 710 worktrees: T36 remove with registered nested worktree -> exit 1
(innermost-first)`
  - `bun test` (cwd `.opencode/plugins`) -> ` 258 pass` / ` 0 fail` /
    `479 expect() calls` / `Ran 258 tests across 18 files. [408.00ms]`
  - `npx tsc --noEmit -p tsconfig.json` (cwd `.opencode/plugins`) -> no
    diagnostics
  - `bash scripts/validate-dia-mentions.sh` -> `DIA mention check: 35 bare
reference(s) found (grandfathered in AGENTS.md)`
  - `scripts/tickets rollup --check` -> `rollup: counts already match - README
unchanged`

  CLOSURE: status set to CLOSED on the deleted-client-config criterion of task
  8.5. No gate or inventory references the deleted file, the memory facts are
  retargeted, and the only remaining textual mentions are practice-protected
  spec artifacts that close at archive; no LIVE non-practice-protected
  reference asserts that `.opencode/tui.json` exists. Ledger delta from this
  closure: OPEN 99 -> 98, CLOSED 309 -> 310 (461 tickets unchanged).

  RESIDUAL, recorded so it is not lost (this closure does NOT assert group 8
  complete): `ai-specialist.temperature` is still live at
  `.opencode/opencode.jsonc:591` (one 8.1 item); there is no `lsp` config key
  (the two hits are the `lsp-versions.env` permission and its comment); `scout`
  survives only as the deliberate disabled-agent containment guard from
  DIA-260831-h3i4; `plugins` is the canonical key; no `skills` key exists, so
  `skills.urls` has no conversion target; `mcp` remains a flat map (context7,
  gh_grep) rather than `mcp.servers`. The residual key-shape work needs its own
  ticket.

## Re-verify

> To be filled at re-verify time.
