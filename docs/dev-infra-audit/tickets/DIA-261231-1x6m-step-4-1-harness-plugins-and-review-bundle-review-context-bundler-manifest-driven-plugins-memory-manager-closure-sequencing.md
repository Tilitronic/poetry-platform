# DIA-261231-1x6m - Step 4.1 harness plugins and review bundle: review-context bundler, manifest-driven plugins, memory-manager closure sequencing

---

id: DIA-261231-1x6m
title: "Step 4.1 harness plugins and review bundle: review-context bundler, manifest-driven plugins, memory-manager closure sequencing"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "waived" # grilled | waived | bypassed | partial | skipped
gate_triggers: [new-module, cross-boundary, cross-cutting] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [incremental-to-grilled-module] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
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
files_touched: []
artifacts: []
evidence:

- commit c533962cd1feb733154adef2616681f5de90dedc
- commit 7109458944d08f30b8ac4e1f21fded16f0ce309d
- .opencode/learnings/external-patterns/2026-12-31-dia261231-1x6m-harness-plugins-and-review-bundle-gate.md
- .opencode/CHANGELOG.yaml#DIA-261231-1x6m
- make test-config exit 0 (21 passed); make test-shell exit 0 (926 tests/62 files); bun test 288 pass; make verify-fast exit 0

---

## Description

Step 4.1 harness plugins and review bundle (three parts, one ticket).

Part A - deterministic review-context bundler:

- Add scripts/review-bundle.mjs (Node 22+/Bun 1.3+, zero dependencies) that writes .opencode/.tmp/review-bundle.md from --base plus optional --ticket, --out, --max-file-lines.
- Bundle contains header metadata, ticket body, log, diff --stat, changed-file TOC with bundle line numbers, unified diff -U12 excluding .opencode/.tmp, bounded truncation, and exits non-zero on invalid base.
- Wire the bundle into orchestrator, coder, and reviewer prompts.
- Add a Makefile review-bundle target.
- Add .opencode/.tmp/ to .gitignore.

Part B - manifest-driven plugin tree:

- Decouple hardcoded repo/ticket/protected-path literals in the plugin TS tree (.opencode/plugins) onto .harness.yaml via a cached synchronous plugin-local lib helper (statSync mtimeMs cache, HARNESS_MANIFEST override, per-key tolerant defaults, no child_process).
- Extend scripts/check-harness-portability.sh to scan that plugin tree.

Part C - closure sequencing:

- Update orchestrator.md so memory-manager is dispatched BEFORE coder final closure/changelog commit, staging durable memory updates with the closure commit to leave a clean tree.

Section 2.5 workflow record:

- ai-specialist gate (CONDITIONAL-GO; record at .opencode/learnings/external-patterns/2026-12-31-dia261231-1x6m-harness-plugins-and-review-bundle-gate.md)
- coder RED (test-author)
- coder GREEN (implementer, different instance)
- reviewer ROLE: review + reviewer ROLE: audit
- changelog-add
- memory-manager before closure commit
- ticket closure

OpenSpec waiver:

- gate_state: waived (gate_waivers: incremental-to-grilled-module); developer pre-approved OpenSpec waiver for internal harness optimization and .harness.yaml plugin wiring, an incremental extension of existing harness tooling without a fresh grill.

Alternatives considered (EBDV):

1. Plugin-local lib helper (recommended) vs refactor scripts/harness-config.mjs for side-effect-free import (rejected: wider blast radius, no benefit; importing triggers top-level main/process.exit).
2. Bundle as supplemental input subordinate to the immutable envelope (recommended) vs replacing the clipboard/file-read workflow (rejected: the immutable envelope stays the pinned git truth).

Deferred / Notes (cycle-1 review dispositions, no code change this cycle):

- Shared parser extraction: .opencode/plugins/lib/harness.ts keeps its own minimal YAML parser instead of extracting a shared parser module; revisit when a third parser consumer exists.
- Defaults-vs-.harness.yaml drift test: no automated parity test compares FALLBACK_DEFAULTS against .harness.yaml; tracked as a follow-up.
- bash-write-gate union-param note: classifyBashWrite accepts string | HarnessConfig as its optional third argument; the union seam is documented, revisit if more call shapes appear.

## Verification

Cycle-1 evidence (commit c533962cd1feb733154adef2616681f5de90dedc):

- [x] bats review-bundle.bats + check-harness-portability.bats -> exit 0, 14/14 passed
- [x] `cd .opencode/plugins/__tests__ && bun test` -> exit 0, 283 pass / 0 fail
- [x] npx --no-install tsc --noEmit -p .opencode/plugins/tsconfig.json -> exit 0
- [x] make verify-fast -> exit 0 (Prettier clean, turbo typecheck 6/6)
- [x] make test-config -> exit 0 (21 passed, 0 failed)
- [x] make test-shell -> exit 0 (922 tests passed, 62 files)
- [x] Dogfood bundle at BASE_MAIN e492e8a7b4f161311eef2783f2aba3d5c9788053 -> exit 0; git status clean

Cycle-2 evidence (accepted review/audit fixes):

- [x] bats `scripts/__tests__/review-bundle.bats` `scripts/__tests__/check-harness-portability.bats` -> exit 0, 18/18 passed
- [x] `cd .opencode/plugins/__tests__ && bun test` -> exit 0, 288 pass / 0 fail (19 files)
- [x] npx --no-install tsc --noEmit -p .opencode/plugins/tsconfig.json -> exit 0
- [x] make verify-fast -> exit 0 (Prettier clean, turbo typecheck 6/6)
- [x] make test-config -> exit 0 (21 passed, 0 failed; includes validate-plugin-structure.sh)
- [x] make test-shell -> exit 0 (926 tests passed, 62 files)
- [x] Dogfood bundle refreshed at BASE_MAIN e492e8a7b4f161311eef2783f2aba3d5c9788053 -> exit 0; git status clean

Final closure evidence (cycle 3):

- [x] Re-review cycle 1/2: all 9 review/audit findings verified-closed.
- [x] Final implementation commit: 7109458944d08f30b8ac4e1f21fded16f0ce309d; gate/implementation baseline c533962cd1feb733154adef2616681f5de90dedc.
- [x] Memory persistence included in closure commit: `.opencode/memory/repo.md`, `.opencode/memory/adr.md`, `.opencode/memory/lessons.md`, `.opencode/memory-shelf.yaml`; `scripts/validate-memory-shelf.sh` -> exit 0 (1 passed, 0 failed).
- [x] Changelog entry registered via `scripts/changelog-add` and rendered to `.opencode/CHANGELOG.md`; validate-changelog exit 0.
- [x] `scripts/tickets rollup --check` -> exit 0; final gates re-run after closure commit (see closure report).

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.
