# DIA-261231-1x6m - Step 4.1 harness plugins and review bundle: review-context bundler, manifest-driven plugins, memory-manager closure sequencing

---

id: DIA-261231-1x6m
title: "Step 4.1 harness plugins and review bundle: review-context bundler, manifest-driven plugins, memory-manager closure sequencing"
area: scripts
severity: Medium
status: OPEN
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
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
evidence: []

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

- gate_state waived: developer pre-approved OpenSpec waiver for internal harness optimization and .harness.yaml plugin wiring.

Alternatives considered (EBDV):

1. Plugin-local lib helper (recommended) vs refactor scripts/harness-config.mjs for side-effect-free import (rejected: wider blast radius, no benefit; importing triggers top-level main/process.exit).
2. Bundle as supplemental input subordinate to the immutable envelope (recommended) vs replacing the clipboard/file-read workflow (rejected: the immutable envelope stays the pinned git truth).

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.
