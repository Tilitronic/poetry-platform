# DIA-261231-dls1 - Eliminate 248 config warnings in opencode.jsonc, SKILL.md and model-registry.yaml

---

id: DIA-261231-dls1
title: "Eliminate 248 config warnings in opencode.jsonc, SKILL.md and model-registry.yaml"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "developer-approved OpenSpec waiver: config/skill/registry warning hygiene with behavior-preserving least-privilege permissions" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-31
source: inventory
date: 2026-12-31
created: 2026-12-31
updated: 2026-12-31

# --- Session Attribution (v2 schema, optional) ---

session_id: ""
lane_id: ""
agent: ""
model: ""
parent_session_id: ""
attempts: 0
lease_expires_at: "" # ISO-8601; set on DISPATCHED, cleared on COMPLETE
files_touched: [".opencode/opencode.jsonc", ".opencode/agents/analyst.md", ".opencode/scripts/validate-skills.sh", ".opencode/skills", "knowledge/model-registry.yaml", "scripts/validate-model-ids.sh", "scripts/__tests__/zero-config-warnings.bats", ".opencode/learnings/external-patterns/2026-12-31-dia261231-dls1-zero-config-warnings-gate.md"]
artifacts: [".opencode/.tmp/review-bundle.md"]
evidence:

- "zero-config-warnings.bats: 7/7 pass"
- "validate-model-ids.bats + validate-skills.bats + audit-agent-tool-coverage.bats: 97/97 pass"
- "all four zero-config/skills/model/coverage Bats suites: 104/104 pass"
- "test-interview-enforcement.sh: all checks passed"
- "plugin bun test: 288 pass, 0 fail"
- "make verify-fast: exit 0"
- "make test-config: 21 passed, 0 failed (exit 0)"
- "VERBOSE=1 make test-config: 21 passed, 0 failed (exit 0)"
- "make test-shell: 932 tests passed (exit 0)"
- "audit-agent-tool-coverage.sh .opencode/opencode.jsonc: 11 agents audited, 0 gaps, 0 warnings"
- "env -u GLOBAL_SKILLS_ROOT validate-skills.sh: 23 passed, 0 failed, 0 warnings"
- "validate-model-ids.sh: 45 passed, 0 failed, 0 warnings"
- "re-review cycle 2/2: all findings verified-closed"

---

## Description

Eliminate configuration warnings from the three warning sources:
`.opencode/opencode.jsonc` agent tool coverage, `.opencode/skills/*/SKILL.md`
frontmatter/activation phrases, and `knowledge/model-registry.yaml` historical
catalog-absent entries checked by `scripts/validate-model-ids.sh`.

Scope boundary: only the three warning sources above. Grandfathered
`AGENTS.md` bare DIA mentions and `knowledge/` report headers are untouched.

## Verification

- [x] New `scripts/__tests__/zero-config-warnings.bats` passes (7/7).
- [x] Live audit reports 11 agents, 0 gaps, 0 warnings (exit 0).
- [x] `env -u GLOBAL_SKILLS_ROOT bash .opencode/scripts/validate-skills.sh`
      reports 0 warnings (exit 0); explicit missing `GLOBAL_SKILLS_ROOT`
      still warns (Bats).
- [x] `bash scripts/validate-model-ids.sh` reports 0 warnings (exit 0);
      unmarked absent registry entries still warn (Bats).
- [x] Existing skills/model/tool-coverage Bats suites pass.
- [x] Plugin bun test suite passes; `make verify-fast`, `make test-config`,
      `VERBOSE=1 make test-config`, and `make test-shell` pass.

## Fix

- Applied the ai-specialist-approved least-privilege permission matrix to the
  live agents and global baseline in `.opencode/opencode.jsonc` (appended at
  array ends, existing ordering preserved, no `ask` rules).
- Added `license:` frontmatter to the 14 skills missing it and a `Use when ...`
  activation phrase as the first body line of the 19 skills missing one;
  moved the `@pytest.mark.integration` example in tdd-craftsman into a fenced
  code block.
- Narrowed the missing-global-skills warning in `.opencode/scripts/validate-skills.sh`
  to an explicitly configured `GLOBAL_SKILLS_ROOT`; an absent default tree now
  logs an ok line.
- Added opt-in `documentation_only: true` support to model-ID validation and
  marked the 15 historical catalog-absent registry entries.
- Recorded gate record at `.opencode/learnings/external-patterns/2026-12-31-dia261231-dls1-zero-config-warnings-gate.md`.

## Re-verify

Final closure (2026-12-31):

- Re-review cycle 2/2: all accepted findings verified-closed (M1, M2, F2, F3);
  0 open findings.
- Final verification evidence: zero-config-warnings.bats 7/7;
  validate-model-ids.bats + validate-skills.bats +
  audit-agent-tool-coverage.bats 97/97; make verify-fast exit 0;
  make test-config 21 passed, 0 failed; VERBOSE=1 make test-config exit 0;
  direct audit 11 agents / 0 gaps / 0 warnings; direct skills 23 passed /
  0 failed / 0 warnings; direct model-ids 45 passed / 0 failed / 0 warnings;
  scripts/tickets rollup --check exit 0.
- OpenSpec waiver: developer-approved for config/skill/registry warning
  hygiene with behavior-preserving least-privilege permissions; no OpenSpec
  change required.

## Update (2026-12-31)

- Developer-approved OpenSpec waiver: this is config/skill/registry warning
  hygiene with behavior-preserving least-privilege permissions; no OpenSpec
  change required.
- Scope boundary: only the three warning sources above; grandfathered
  `AGENTS.md` bare DIA mentions and `knowledge/` report headers untouched.
- Verification evidence: see the frontmatter `evidence` list (all commands
  exited 0; zero warnings on the three live validators).

### Section 2.5 chain tracking

- Step 6 (review + audit): retained. Reviewer `ROLE: review` and config audit
  `ROLE: audit` cover this config/skill/registry change; accepted findings
  were applied in the same-session fix pass with a DIA-175 waiver for the F3
  parser hardening and its new Bats test.
- Step 7 (changelog registration): completed at closure; `.opencode/CHANGELOG.yaml`
  entry added via `scripts/changelog-add` and derived `.opencode/CHANGELOG.md`
  rendered.

### Accepted review findings applied

- M1: `.opencode/agents/analyst.md` permission map synced with the config
  change (codesearch, grep, list, lsp, interview_submit_state denies and glob
  deny `*` then allow `knowledge/*`).
- M2: `.opencode/opencode.jsonc` orchestrator MCP deny block carries an
  inline caveat that the rules are declarative only and runtime enforcement
  of these action names on 2.6.x is unverified.
- F2: `.opencode/opencode.jsonc` adds the bare `/tmp/opencode` exact-path
  companion allow after the `/tmp/opencode/*` allow.
- F3: `scripts/validate-model-ids.sh` detects `documentation_only: true`
  independent of field order and nested block-style list items; new Bats
  coverage pins flag-before-id, nested lane list, and unmarked-warning cases.
