# DIA-261217-j2xj - Container and toolchain upgrade phase 1

---

id: DIA-261217-j2xj
title: "Container and toolchain upgrade phase 1"
area: scripts
severity: Medium
status: OPEN
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-17
source: inventory
date: 2026-12-17
created: 2026-12-17
updated: 2026-12-17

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
evidence:

- .opencode/session/DIA-261217-j2xj-merge-evidence.txt

---

## Description

Phase 1 prepares lockstep version bumps for OpenCode, plugin SDK,
oh-my-opencode-slim, and Bun, plus GNU parallel in the dev image. This phase
pauses at the host rebuild boundary before any runtime verification.

## Alternatives considered (EBDV)

- Variant A (OpenCode CLI and plugin SDK 2.5.1 lockstep): Pros: one-week-old stable line with lower behavior delta. Cons: misses 2.6.1 fixes and likely requires a second lockstep bump soon.
- Variant B (OpenCode CLI and plugin SDK 2.6.1 lockstep, chosen): Pros: 2.6.1 is npm latest and lockstep with plugin SDK 2.6.1; gate record confirms compatibility insulation for this repo's plugin surfaces. Cons: same-day release maturity requiring Phase 2 runtime verification.
- Variant C (abort/status quo): Pros: zero change. Cons: OMO 3.0.9 cannot load on OpenCode 2.3.2 and known stale fixes remain missing.

Chosen: Variant B because 2.6.1 is npm latest and the section 2.5 gate record at `.opencode/learnings/external-patterns/2026-12-17-dia261217-j2xj-container-toolchain-upgrade-gate.md` confirms compatibility insulation for this repo's plugin surfaces, with Phase 2 runtime checks covering residual risks.

## Verification

- [ ] Pre-rebuild checks pass
- [ ] Host rebuild commands are documented in the handoff

## Fix

Phase 2 step 1 (rebuilt container verification), trafilatura rebuild fix, and
developer-approved fix-loop follow-up.

### Rebuild fix and root cause

- `TRAFILATURA_VERSION` 2.2.0 -> 2.4.0 in `Dockerfile.dev` and in the version
  assertion in `scripts/test-docker-smoke.sh`.
- Root cause: upstream `justext` 5.1.0 fails at import with
  `ImportError: cannot import name 'define_stoplist'`; trafilatura 2.4.0
  removes the justext dependency.
- Smoke probe now runs as `--user dev` and keeps the exact 2.4.0 assertion.

### Developer-approved disposition decisions

- OpenSpec waiver: the AGENTS.md section 2.4 OpenSpec requirement is waived by
  the developer for this campaign (developer decision 2026-12-17), referencing
  the DIA-261217-j2xj section 2.5 gate record at
  `.opencode/learnings/external-patterns/2026-12-17-dia261217-j2xj-container-toolchain-upgrade-gate.md`.
  No retro OpenSpec artifacts authored.
- OMO persistent cache: one-time refresh path documented in
  `docs/dev-infra-audit/opencode-infrastructure.md`
  (`npm --prefix /home/dev/.cache/opencode install oh-my-opencode-slim@3.0.9`);
  `scripts/check-omo-version-sync.sh` now emits that exact remediation hint on
  pin mismatch, with a bats assertion in
  `scripts/__tests__/check-omo-version-sync.bats`.
- OMO websearch MCP warning: removed unresolved "websearch" entries from the
  researcher and ai-specialist mcps lists in the OMO Slim config under the
  existing gate record; fresh standalone startup log shows 0 occurrences of
  "MCP not found in Slim agent registry" (prior log had 2).
- Runtime config subagent_depth rationale comment updated (OpenCode 2.6.x
  default is 2, not 1; explicit deny is now the load-bearing guard).
- Active operator docs synced to verified pins (OpenCode 2.6.1, OMO Slim 3.0.9,
  Bun 1.4.5, plugin SDK 2.6.1): README.md, docs/onboarding.md,
  docs/runbook/bun-crash-mitigation.md,
  docs/dev-infra-audit/opencode-infrastructure.md,
  docs/dev-infra-audit/NEXT-RUN.md.

### Phase 2 runtime behavior probes

- Subagent-depth deny behavior: `opencode --standalone debug agents` -> 10
  subagent-mode agents, all 10 resolve a `subagent` `*` deny rule; orchestrator
  has deny `*` then allow rules for exactly those 10 targets; designer absent.
  With OpenCode 2.6.x default subagent_depth 2, the explicit deny is the active
  runtime guard.
- Auto-compaction policy: `opencode --standalone debug config` ->
  compaction = {auto:false, buffer:16000} (manual-only).
- MCP/skill inventory posture: `opencode mcp list` -> context7 connected,
  gh_grep connected (2 MCPs); `opencode plugin list` -> 6 plugins including
  oh-my-opencode-slim@3.0.9, ponytail@5.3.3, envsitter-guard@0.1.1, and 3
  local governance plugins; OMO health check -> agents 11, tools 10, mcps 2;
  bundled skills registered in-process -> count 11, disabled 0; project skills
  -> 21 SKILL.md directories.

### Verification evidence

- Merge evidence session artifact (gitignored):
  `.opencode/session/DIA-261217-j2xj-merge-evidence.txt`.
- `bash scripts/check-stack-ready.sh` -> exit 0 -> STACK_READY.
- Runtime binaries: opencode 2.6.1; bun 1.4.5; GNU parallel 20240222;
  Trafilatura 2.4.0 (Python 3.13.5).
- `pnpm lint` -> exit 0 (6 tasks successful).
- `pnpm typecheck` -> exit 0 (6 tasks successful).
- `make test-typecheck` -> exit 0.
- `make test-config` -> exit 0 (validate-plugin-structure.sh all gates PASS).
- `make test-shell` -> exit 0 (through ok 804; updated OMO sync hint test ok 141).
- Plugin `bun test` in `.opencode/plugins/__tests__` -> exit 0 -> 276 pass,
  0 fail, 18 files.
- `bash scripts/audit-agent-tool-coverage.sh` -> exit 0 -> 11 agents audited,
  0 gaps, 198 warnings; reviewer network invariant ok.
- `bash scripts/check-omo-version-sync.sh` -> exit 0 -> pins aligned at 3.0.9.
- Host-side evidence from user: `COMPOSE_ENGINE=podman make test-infra` passed
  on the rebuilt `poetry-platform-dev:2.6.1` image. No cache sync was performed
  by this lane (cache already held 3.0.9).

### Final mechanical doc-sync (2026-12-18)

- Commit `b08a64175e700a986f987fc845e04f146d593036`:
  - `docs/dev-infra/preset-single-path.md`: removed retired
    `openai-first-cost-balanced` references; current preset inventory is
    `mimo-balanced` only; OMO Slim dist bundle pin 3.0.7 -> 3.0.9;
    unknown-preset example lists only `mimo-balanced`.
  - `docs/onboarding.md`: 14-agent -> 11-agent system; 13 subagents -> 10
    subagents; researcher MCPs `context7` + `gh_grep` only; ai-specialist has
    no MCP; skills count 20 -> 21.
- Grep verification over active operator docs for
  `2.3.2|3.0.7|1.4.2|openai-first-cost-balanced|websearch`: zero stale active
  hits; remaining hits are permission-deny mentions of `websearch` in reviewer
  and analyst rows plus the annotated historical run line in
  `docs/dev-infra-audit/opencode-infrastructure.md:352`.
- Prettier check on both touched docs: exit 0.
- `git status --short` clean after commit.

## Re-verify

> To be filled at re-verify time.
