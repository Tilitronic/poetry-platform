# DIA-261216-tcp2 - Agent-consolidation Wave A: merge analyzer and conspecter into analyst; keep researcher

---

id: DIA-261216-tcp2
title: "Agent-consolidation Wave A: merge analyzer and conspecter into analyst; keep researcher"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-16
source: inventory
date: 2026-12-16
created: 2026-12-16
updated: 2026-12-16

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

Agent-Consolidation Wave A (branch refactor/consolidate-research-analyst):
merge the retired analyzer and conspecter lanes into one two-mode analyst lane.

- `.opencode/agents/analyst.md` carries mutually exclusive modes via literal
  `ROLE: analyze` (MODE 1 reports + terminal visualization, M1 contract
  `agent: analyzer`, shelf.analyses) and `ROLE: conspect` (MODE 2 pure
  synthesis, guard gate on sources/ + .source-urls.txt, M2 contract
  `agent: conspecter`, shelf.conspects), mode error handling, ACTIVE_MODE
  reporting, deny-first tool/permission ground truth, naming/shelf invariants.
- `.opencode/agents/analyzer.md` and `.opencode/agents/conspecter.md` deleted.
- `.opencode/agents/researcher.md` updated to the Wave A contract (external
  lookup via context7/gh_grep/websearch, ai-assist-sources.yaml curation,
  Phase A single-fetch capture through fetch-source into
  knowledge/res<id>-<topic>/sources/ + .source-urls.txt, ACTIVE_MODE: research,
  PERSISTENCE_RECOMMENDED, boundaries).
- `.opencode/opencode.jsonc`: single `analyst` agent with deny-first edit
  (`*` deny then `knowledge/*` allow) and mechanical denies for shell,
  subagent, webfetch, websearch, fetch-source, ast*grep_search, context7*_,
  gh*grep*_; orchestrator subagent allow list swaps to analyst; researcher
  gains webfetch deny while keeping fetch-source allow and edit allows.
- `.opencode/oh-my-opencode-slim.jsonc`: one `analyst` seat per EBDV V1
  (deepseek-v4.1-flash variant high + glm-5.3-flash fallback, temperature 0.1,
  mermaid-diagramming, mcps: []); active agent count 14 -> 13; one short
  analyst routing string; researcher seat/MCPs unchanged.
- Lockstep surfaces updated: AGENTS.md section 9, orchestrator.md,
  orchestrator_append.md, research-pipeline skill, other live skills/docs,
  knowledge/model-registry.yaml, delegation-observer NO_TICKET_REQUIRED_LANES,
  jsonc-parse G3.6 positive invariant, validate-reviewer-sections.sh retarget +
  mode-marker check + strict knowledge artifact separation scan.

## Verification

- [x] `.opencode/agents/analyst.md` exists with both mode markers and both
      output-contract blocks; old agent definitions removed; researcher remains.
- [x] Runtime config: analyst mechanical network denial and knowledge-only edit
      scope; orchestrator subagent allows analyst + researcher only; researcher
      denies edit/shell/subagent/webfetch catch-alls and keeps fetch-source allow.
- [x] OMO preset: analyst seat with mcps: []; analyzer/conspecter seats and
      routing entries removed; researcher MCP seat unchanged.
- [x] AGENTS.md section 9 lockstep; validate-agent-names green (22 passed).
- [x] Plugin lane-gating tests green (analyst exempt; retired names fail
      closed); full bun plugin suite 256 pass / 0 fail.
- [x] scripts/**tests**/validate-reviewer-sections.bats 4/4 green;
      batch-d-infra.test.mjs 63/63 green; test-config-wiring.bats 65/65 green.
- [x] openspec validate --all --strict 60 passed / 0 failed.
- [x] pnpm typecheck --force 6/6 successful; pnpm verify:format clean.
- [x] scripts/tickets rollup --check exit 0.
- [ ] Full `make test-config` green is blocked by the strict knowledge
      artifact scan finding 8 pre-existing historical artifacts (see Fix / UPDATE
      block); all other test-config recipe steps pass.

## Fix

UPDATE block (2026-12-16, DIA-261216-tcp2):

EBDV decision - OMO analyst seat (Wave A):

- Chosen V1 (recommended): single `analyst` seat inheriting the analyzer
  primary `opencode-go/deepseek-v4.1-flash` at variant high with
  `opencode-go/glm-5.3-flash` fallback, temperature 0.1 (from the conspecter
  seat), skill `mermaid-diagramming`, and `mcps: []`. Because analyze mode
  needs variant-high reasoning and the Mermaid skill, while conspect mode
  pays a negligible delta on the same seat; no new model IDs.
- Rejected V2: single seat on variant low with temperature 0.1 and no Mermaid
  skill; weaker analysis output on the analyze mode.
- Rejected V0: keep three lanes (analyzer + conspecter + researcher); fails
  the consolidation campaign goal and duplicates the no-network synthesis
  surface.

Other decisions:

- Strict artifact validation chosen because the Wave A brief requires an
  explicit cross-contamination check: each knowledge/ana*/*-report.md must
  carry only ANALYZER-OUTPUT-CONTRACT and each knowledge/res*/*-conspect.md
  must carry only CONSPECTER-OUTPUT-CONTRACT.
- Websearch capability narrowing on analyst ratified per brief: analyst has
  no network retrieval (websearch MCP dropped, all network tools denied);
  researcher remains the sole external-lookup lane and keeps its
  websearch/context7/gh_grep MCP seat.

Implementation evidence:

- make test-config: FAIL at scripts/validate-reviewer-sections.sh exit 1
  after 4 passed / 1 failed; all earlier steps (test-interview, test-skills
  22/0, validate-opencode-config 12 in-scope agents, check-omo-version-sync,
  validate-agent-names 22/0) passed. Failure output lists 8 pre-existing
  knowledge artifacts:
  - missing ANALYZER-OUTPUT-CONTRACT (3):
    knowledge/ana-260831-6w4y-full-repository-four-lane-reaudit/ana-260831-6w4y-full-repository-four-lane-reaudit-report.md
    knowledge/ana007-session-log-silencing/ana007-session-log-silencing-report.md
    knowledge/ana011-parallel-sessions-coordination/ana011-parallel-sessions-coordination-report.md
  - contaminated with CONSPECTER-OUTPUT-CONTRACT (1):
    knowledge/ana-260929-lw7b-knowledge-lane-trio-argument-c/ana-260929-lw7b-knowledge-lane-trio-argument-c-report.md
    (prose mention in a list of contracts, no actual conspect contract block)
  - missing CONSPECTER-OUTPUT-CONTRACT (4):
    knowledge/res002-silent-session-logging/res002-silent-session-logging-conspect.md
    knowledge/res004-tool-enumeration/res004-tool-enumeration-conspect.md
    knowledge/res008-source-archival-fallbacks/res008-source-archival-fallbacks-conspect.md
    knowledge/res012-scientific-methodology/res012-scientific-methodology-conspect.md
    Recommendation: do NOT weaken the strict scan and do not mass-edit history
    silently; developer decision needed on whether to backfill contract headers
    into the 7 historical artifacts and reword the 1 prose mention, or add an
    explicit grandfathering policy. (Brief allows minimal fix only when <=3
    artifacts; 8 > 3 so this is escalated as a BLOCKER.)
- Other gates: batch-d-infra.test.mjs 63 pass / 0 fail; plugin bun suite 256
  pass / 0 fail; validate-reviewer-sections.bats 4/4; test-config-wiring.bats
  65/65; openspec validate --all --strict 60 passed / 0 failed; pnpm
  typecheck --force 6/6; pnpm verify:format clean; tickets rollup --check
  exit 0.
- Live probes: `opencode debug agents` lists 13 active custom agents
  (analyst/researcher present; analyzer/conspecter absent); effective
  permissions resolve analyst webfetch/websearch/fetch-source/shell/subagent/
  ast_grep_search/context7_x/gh_grep_x = deny; researcher keeps fetch-source
  and MCP retrieval allows; `opencode debug config` resolves the merged
  project config with analyst only.

## Re-verify

Re-verify (2026-12-16, cycle 2/2, DIA-261216-tcp2):

- Reviewer re-review cycle 2/2: all prior findings verified-closed.
- ai-auditor advisory verdict recorded (advisory FAIL: 1 Major, 1 Minor,
  1 INFO); all three dispositions applied in commit 3c148a5f (single
  placeholder ROLE marker in the analyst dispatch template, analyst seat-pin
  test, explicit envsitter\_\* wildcard deny on analyst).
- Memory lesson persisted: .opencode/memory/lessons.md entry
  L20261216-tcp2-001, committed in fa76607c; memory-shelf validation exit 0
  (1 passed, 0 failed).

Gate evidence from commits c48af8a5 / 3c148a5f (all exit 0):

- make test-config: 0
- make test-shell: 0
- plugin bun test suite: 256 pass, 0 fail
- pnpm typecheck --force: 0 (6/6 successful)
- pnpm verify:format: 0
- openspec validate --all --strict: 0 (60 passed, 0 failed)
- scripts/tickets rollup --check: 0
- opencode debug agents / config: 0 (analyst deny map confirmed:
  network, shell, subagent, envsitter\_\* denies resolve as expected)

## UPDATE (2026-12-16, fix pass - legacy-grandfather validation policy)

Orchestrator decision: do NOT backfill or mass-edit historical knowledge
artifacts. The strict knowledge-artifact scan in
scripts/validate-reviewer-sections.sh was adjusted instead (same ticket, no
test weakened):

- Contract markers are now detected only as actual HTML comment block openers
  (`<!-- ANALYZER-OUTPUT-CONTRACT` / `<!-- CONSPECTER-OUTPUT-CONTRACT`), not
  bare prose mentions. This fixes the false positive on
  ana-260929-lw7b-knowledge-lane-trio-argument-c (prose mention of both
  contract names in a list; no actual conspect contract block).
- knowledge/ana*/*-report.md: if the file carries either actual marker block,
  it must carry the ANALYZER opener and must NOT carry the CONSPECTER opener
  (HARD fail on violation).
- knowledge/res*/*-conspect.md: if the file carries either actual marker
  block, it must carry the CONSPECTER opener and must NOT carry the ANALYZER
  opener (HARD fail on violation).
- A file with neither actual marker block is a legacy pre-contract artifact:
  grandfathered with a non-fatal `warn:` line (7 artifacts: 3 analysis
  reports, 4 conspects), never counted as failed. The passed/failed summary
  contract is unchanged; the warnings counter is now reported.

Gate evidence (all exit 0):

- make test-config: PASS; validate-reviewer-sections.sh now reports
  "5 passed, 0 failed, 7 warnings" (98 artifacts scanned).
- make test-shell: PASS (790 bats tests ok).
- validate-reviewer-sections.bats: 4/4 ok (contamination tests still HARD
  fail on actual marker blocks).
- Plugin bun suite (.opencode/plugins/**tests**): 256 pass / 0 fail.
- pnpm typecheck --force: 6/6 successful.
- pnpm verify:format: clean.
- openspec validate --all --strict: 60 passed / 0 failed.
- scripts/tickets rollup --check: exit 0.
- opencode debug agents: exit 0; 16 entries (13 custom agents + built-in
  Summary/Title/Compaction); analyst and researcher present, analyzer and
  conspecter absent. Effective permissions: analyst denies webfetch,
  websearch, fetch-source, shell, subagent, ast*grep_search, context7*_,
  gh*grep*_; edit deny _ then allow knowledge/_. Researcher keeps
  fetch-source allow, context7*\*/gh_grep*_ allow, edit knowledge/_ and
  .opencode/oh-my-opencode-slim/knowledge/\*.
- opencode debug config: exit 0; merged project config resolves with the
  analyst agent only (no analyzer/conspecter seats).
- Singular `opencode debug agent analyst` / `opencode debug agent
researcher`: NOT supported by this CLI (exit 1, 'Unknown subcommand
  "agent" for "opencode debug"'; only agents/config/heap-dump/paths exist).
  The plural `opencode debug agents` output above is the cited evidence for
  analyst/researcher effective permissions.

Status stays OPEN pending Wave B (researcher consolidation follow-ups).

## UPDATE (2026-12-16, reviewer round-1 disposition)

Reviewer round-1 findings disposition (ticket remains OPEN):

- MAJOR fixed: sec-2.5 changelog entry registered with scripts/changelog-add
  for DIA-261216-tcp2. Summary covers the Wave A analyst consolidation; the
  files list names the three gated surfaces touched by this wave: runtime
  OpenCode config (.opencode/opencode.jsonc), OMO preset config
  (.opencode/oh-my-opencode-slim.jsonc), and the plugin delegation observer
  module (.opencode/plugins/delegation-observer.ts). scripts/validate-changelog.sh
  and changelog-render pass.
- MAJOR fixed: orchestrator_append.md analyst dispatch template collapsed to
  exactly one pipe-joined mode marker line carrying a pick-exactly-one
  comment (`ROLE: analyze | ROLE: conspect   # pick exactly one: analyze ->
knowledge/ana-<id>-<topic>/ | conspect -> knowledge/res-<id>-<topic>/`).
  The two separate literal ROLE lines were removed; all other template content
  and drift-gate constraints are intact.
- MAJOR scheduled next: independent ai-auditor review of the section-2.5
  config/plugin surface is scheduled as the next chain step after this fix
  commit; verdict remains advisory-not-binding.
- MINOR accepted and fixed: REFERENCE-ONLY.md historical wording now says the
  inline prompts for coder and the former analyzer lane were removed, without
  conflating this wave's lane retirement with the earlier inline-prompt
  removal.
- MINOR accepted as deliberate decision: the knowledge/model-registry.yaml
  historical lane-list rewrite is recorded as a deliberate registry-hygiene
  decision (live lane lists and routing table aligned to analyst) and is not
  reverted.
- Reviewer cutoff policy implemented in scripts/validate-reviewer-sections.sh:
  parse the artifact datetime ID from the path (ana-<id> / res-<id>);
  post-cutoff datetime ID >= 261216 with both contract marker blocks absent is
  a HARD failure; datetime ID < 261216 or legacy non-datetime ID with both
  marker blocks absent gets a non-fatal warn and passes; wrong-marker
  cross-contamination remains a HARD failure for any artifact regardless of ID
  age; correct-marker exclusivity stays enforced for contract-bearing
  artifacts. Bare prose mentions are not marker blocks.
- New RED tests pass: validate-reviewer-sections.bats 10/10;
  batch-d-infra.test.mjs 65/65.

## UPDATE (2026-12-16, ai-auditor round disposition)

ai-auditor verdict on the Wave A config/plugin surface: advisory FAIL with
one Major, one Minor, and one INFO observation (verdict remains
advisory-not-binding). Ticket remains OPEN.

Findings and disposition:

- MAJOR (template defect): the orchestrator_append.md analyst dispatch
  template carried two literal mode marker forms on the dispatch line, which
  is not a valid single-dispatch placeholder and risks ambiguity.
  FIXED: the template now uses one placeholder mode marker line,
  `ROLE: <analyze|conspect>   # pick exactly one: analyze ->
knowledge/ana-<id>-<topic>/ | conspect -> knowledge/res-<id>-<topic>/`.
  The template block contains no literal `ROLE: analyze` or `ROLE: conspect`
  markers; drift-gate constraints stay intact. analyst.md also pins the
  MODE_ERROR contract: on a missing, unknown, or dual marker (both
  `ROLE: analyze` and `ROLE: conspect`), stop immediately, write nothing,
  create no artifact, and return an error report requesting a single-marker
  re-dispatch.
- MINOR (seat-pin gap): no test pinned the approved EBDV V1 analyst seat
  shape. FIXED: the new seat-pin coverage passes against the existing OMO
  preset (model deepseek-v4.1-flash primary with glm-5.3-flash fallback,
  variant high, temperature 0.1, mermaid-diagramming skill, mcps: []); no
  seat change was needed and no ticket/config mismatch exists.
- INFO (envsitter residual): analyst inherited the envsitter mutator family
  as default-allow because the global ruleset does not deny envsitter tools.
  FIXED with explicit envsitter disposition: runtime OpenCode config now
  carries one wildcard deny `envsitter_*` on analyst (resource `*`, effect
  deny), placed after the existing denies in the deny-first map. All existing
  analyst denies remain intact and the mechanical offline knowledge-only
  boundary is closed; opencode debug agents confirms envsitter_set,
  envsitter_delete, envsitter_format, envsitter_reorder, envsitter_unset,
  envsitter_add, and envsitter_copy all resolve to deny for analyst.

OBS-1 closure - captured gate evidence covering fix commits 81ac6d10,
c48af8a5, and this ai-auditor fix commit (exact new-run codes and summary
lines):

- validate-reviewer-sections.bats: exit 0, 10/10 ok (1..10).
- test-config-wiring.bats: exit 0, 65/65 ok (final ok 65 policies wiring).
- batch-d-infra.test.mjs (run via make test-config): exit 0, tests 67,
  pass 67, fail 0.
- pnpm typecheck --force: exit 0, Tasks: 6 successful, 6 total.
- pnpm verify:format: exit 0, All matched files use Prettier code style.
- make test-config: exit 0 (validate-reviewer-sections 5 passed, 0 failed,
  7 warnings; changelog 1 passed, 0 failed; agent-name lockstep 22 passed,
  0 failed).
- make test-shell: exit 0 (bats suite completed through ok 796).
- plugin bun test suite: exit 0, 256 pass, 0 fail (18 files).
- openspec validate --all --strict: exit 0, 60 passed, 0 failed (60 items).
- scripts/tickets rollup --check: exit 0 (counts match, README rows
  ascending).
- opencode debug agents: exit 0 (16 entries; analyst/researcher present,
  analyzer/conspecter absent; analyst network/envsitter probes all deny).
- opencode debug config: exit 0 (4 entries; merged project config source
  /workspace/.opencode/opencode.jsonc resolved).
