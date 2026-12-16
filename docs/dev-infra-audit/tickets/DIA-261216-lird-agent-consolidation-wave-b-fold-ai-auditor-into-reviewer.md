# DIA-261216-lird - Agent-Consolidation Wave B fold ai-auditor into reviewer

---

id: DIA-261216-lird
title: "Agent-Consolidation Wave B fold ai-auditor into reviewer"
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

Agent-Consolidation Wave B (DIA-261216-lird): fold the retired ai-auditor lane
into reviewer as a strict two-mode lane selected by one standalone ROLE marker
line in every reviewer dispatch:

- `ROLE: review` selects the existing two-axis code review (Standards + Spec
  fidelity reported separately, never merged; existing Falsification and
  re-review semantics unchanged; FIXED_POINT git envelope required).
- `ROLE: audit` selects the independent advisory AGENTS.md section 2.5
  config/plugin/agent/model audit replacing standalone ai-auditor (repo-truth
  only, structured PASS/FAIL findings with file+line evidence, advisory not
  binding; no FIXED_POINT envelope).

Lockstep surface: delete `.opencode/agents/ai-auditor.md`; extend
`.opencode/oh-my-opencode-slim/reviewer.md`; remove ai-auditor from
`.opencode/opencode.jsonc` and `.opencode/oh-my-opencode-slim.jsonc`; give
reviewer a deny-first least-privilege read-only permission map
(read/glob/grep/ast_grep_search only; explicit websearch deny resolves
DIA-260929-yanz); update the plugin ROLE gate and lane lists, AGENTS.md
sections 2.5 and 9, orchestrator prompts/skills/docs, model registry,
validators, changelog, and tickets.

Chosen EBDV Variant A model seat: reviewer primary `opencode-go/step-5`,
fallback `opencode-go/minimax-m3.1-flash`, no variant key (step-5 declares no
variants), temperature 0.1, existing reviewer skills, `mcps: []`. Reviewer
stays distinct from coder (DeepSeek) and from ai-specialist (GLM), which
retains Phases 1-5 research/gate authority as a separate lane.

DIA-260929-yanz resolution: ai-auditor lane deleted, reviewer explicitly
denies websearch (and webfetch/fetch-source/context7*\*/gh_grep*\*), reviewer
preset mcps empty, and `scripts/audit-agent-tool-coverage.sh` enforces the
invariant including the root policies layer.

## Verification

- [x] RED tests from 7feb8324 pass (batch-d-infra 77 pass; plugin bun suite
      265 pass; targeted plugin mode/envelope 37 pass; targeted bats 44 pass).
- [x] `make test-config` exit 0 (validators + plugin typecheck;
      validate-reviewer-sections 6 passed; audit 12 agents, 0 gaps, reviewer
      network invariant ok).
- [x] `make test-shell` exit 0 (804 bats tests).
- [x] Targeted bats (audit-agent-tool-coverage, validate-reviewer-sections,
      test-config-wiring) pass.
- [x] `pnpm verify:format` exit 0.
- [x] `bash scripts/validate-memory-shelf.sh` exit 0.
- [x] `scripts/changelog-add` appended DIA-261216-lird entry; validation and
      render succeeded.
- [x] DIA-260929-yanz closed; campaign ticket stays OPEN pending independent
      re-review.

## Fix

Implemented on branch `refactor/consolidate-reviewer-auditor` in commit
c9804ee0 (GREEN implementation) plus the reviewer fix-loop commit on the same
branch: strict standalone-line ROLE marker parsing, policies-layer network
invariant, OMO config resolution hardening, reviewer ast_grep_search allow,
ticket fill-in, memory annotations, and lessons.md supersession included.

## Re-verify

Run `make test-config`, `make test-shell`, `bun test .opencode/plugins/__tests__`,
`pnpm verify:format`, and `bash scripts/validate-memory-shelf.sh`; confirm the
targeted mode/envelope, network-invariant, reviewer-sections, and batch-d-infra
tests pass. Campaign remains OPEN until reviewer re-review cycle 2/2.

## UPDATE (2026-12-16, GREEN implementation)

- Chosen EBDV Variant A reviewer seat: primary `opencode-go/step-5`, fallback
  `opencode-go/minimax-m3.1-flash`, no variant key (step-5 declares no
  variants). Independence preserved from coder (DeepSeek) and from
  ai-specialist (GLM, unchanged separate Phase 1-5 gate).
- RED tests from 7feb8324 green; `make test-config` exit 0; plugin bun suite
  green; changelog entry added via `scripts/changelog-add`.
- DIA-260929-yanz resolved (explicit websearch deny, ai-auditor lane deleted,
  reviewer mcps empty, validator invariant added) and closed.
- Campaign ticket remains OPEN pending independent review.

## UPDATE (2026-12-16, CLOSED - reviewer re-review cycle 1/2 PASS)

Final closure record:

- Commits: implementation c9804ee0, fix-loop 694dd4e0, memory outcome
  691af58 (gate record + lessons.md updates).
- Review history: reviewer cycle 1/2 found 3 Major + 6 Minor + 1 Suggestion;
  the developer accepted all 3 Major + 6 Minor and rejected the Suggestion.
  Re-review cycle 1/2 PASS: all 9 accepted findings verified-closed.
- Chosen EBDV Variant A: reviewer primary `opencode-go/step-5`, fallback
  `opencode-go/minimax-m3.1-flash`, no variant key; ai-specialist remains the
  separate Phases 1-5 gate lane.
- DIA-260929-yanz closed by this consolidation (explicit websearch/network
  denies, ai-auditor lane retired, reviewer preset mcps empty, root policies
  layer network invariant).
- Verification evidence to date: targeted plugin mode tests 37 pass;
  targeted bats 44 ok; batch-d-infra 77 pass; full plugin suite 265 pass;
  `make test-config` exit 0; `make test-shell` exit 0 (804 bats);
  `pnpm verify:format` exit 0; `validate-memory-shelf.sh` exit 0;
  `validate-changelog.sh` exit 0. Final full gates run after closure.
- Ticket status set CLOSED; `scripts/tickets rollup --check` verified clean.
