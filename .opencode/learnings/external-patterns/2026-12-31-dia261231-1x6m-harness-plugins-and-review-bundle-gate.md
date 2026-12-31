# Section 2.5 ai-specialist gate record: DIA-261231-1x6m harness plugins and review bundle

Date: 2026-12-31
Ticket: DIA-261231-1x6m
Source: ai-specialist section 2.5 gate research (read-only)
Gate: ai-specialist, project section 2.5 step 1 (read-only)
Verdict: CONDITIONAL-GO

## Conditions
1. Do NOT import scripts/harness-config.mjs from plugin code: it runs main(process.argv) at module top level and calls process.exit. Write a plugin-local tolerant helper module in the plugin lib dir instead.
2. Portability gate extension to the plugin tree and literal decoupling must land atomically (the current plugin tree hardcodes the forbidden tickets-dir literal).
3. The review bundle is supplemental input subordinate to the IMMUTABLE_GIT_ENVELOPE; it must never claim to be the git source.
4. Prompt edits must preserve every pinned invariant in check-orchestrator-prompt-drift.sh, validate-reviewer-sections.sh, batch-d-infra.test.mjs, validate-plugin-structure.sh, and validate-plugin-loads.sh.
5. Gate record must exist before any coder dispatch naming config-work paths.

## Risk answers
- Prompt-cache stability: place new text at file tails and in existing indented templates; no new headings or fenced blocks; no second Dispatch payload contract header.
- Reviewer containment: no gap; reviewer already has read/glob/grep/ast_grep_search only and the bundle is inside the workspace; prompt-only remedy; no config change.
- Plugin hot-path: statSync mtimeMs cache keyed by resolved manifest path, HARNESS_MANIFEST override resolved against ctx.location.directory, no child_process; missing manifest -> cloned fallback defaults; parse error -> fallback defaults + one stderr warn; per-key tolerant resolution; plugin-local helper in lib/ not top-level; do not break fail-closed scanTickets behavior.
- Bundle security: git diff covers tracked committed content only; restrict --ticket to the manifest tickets dir; add an overall byte cap; add .opencode/.tmp/ to .gitignore.
- Portability gate exclusions for the plugin tree scan: plugin tests, scratch dir, non-ts files, and the single designated fallback-defaults module using the existing HARNESS-FALLBACK-DEFAULTS-BEGIN/END marked-region convention.

## Evidence
- scripts/harness-config.mjs top-level main/exit; marked region; strict validateConfig; HARNESS_MANIFEST resolution.
- scripts/check-harness-portability.sh literal list and marked-region skip.
- plugin lib and delegation observer hook flow, routing gate attribution predicate, reviewer permissions read-only allow surface.
- prompt pinned markers/headings/A1 NEVER clause/A6 phrase and S3/S4 phrases.
- .gitignore does not yet ignore .opencode/.tmp/.
