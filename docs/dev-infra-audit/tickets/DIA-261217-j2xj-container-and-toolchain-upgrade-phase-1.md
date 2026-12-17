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
evidence: []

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

Phase 2 step 1 (rebuilt container verification) and trafilatura rebuild fix.

- Rebuild fix: `TRAFILATURA_VERSION` 2.2.0 -> 2.4.0 in `Dockerfile.dev`
  and in the version assertion in `scripts/test-docker-smoke.sh`.
- Root cause: upstream `justext` 5.1.0 fails at import with
  `ImportError: cannot import name 'define_stoplist'`; trafilatura 2.4.0
  removes the justext dependency.
- Rebuilt container verification (2026-12-17): OpenCode 2.6.1,
  oh-my-opencode-slim 3.0.9 (cache already pinned, no sync needed),
  Bun 1.4.5, GNU parallel 20240222, trafilatura 2.4.0, STACK_READY.
- Gates: `scripts/audit-agent-tool-coverage.sh` exit 0 (11 agents,
  0 gaps); `make test-config` exit 0; `make test-shell` exit 0;
  plugin `bun test` 276 pass / 0 fail (18 files).
- Host-side evidence from user: `COMPOSE_ENGINE=podman make test-infra`
  passed on the rebuilt `poetry-platform-dev:2.6.1` image.

## Re-verify

> To be filled at re-verify time.
