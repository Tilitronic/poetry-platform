# Sec. 2.5 ai-specialist gate record: DIA-261216-lird Agent-Consolidation Wave B - reviewer/auditor merge (2026-12-16)

Date: 2026-12-16
Ticket: DIA-261216-lird
Source: ai-specialist
Gate: read-only section 2.5 gate for folding ai-auditor into reviewer as ROLE: review | audit

Registered per AGENTS.md section 2.5 step 1 (ai-specialist gate research,
read-only) for campaign ticket DIA-261216-lird.

## Summary

Merged reviewer permission map must be deny-first read-only: deny edit,
shell, subagent, ast_grep_replace, webfetch, websearch, context7_* wildcard,
gh_grep_* wildcard, envsitter_* wildcard; allow read, glob, grep; preserve
reviewer model distinct from coder and audit distinct from ai-specialist.

## Mode contract

- Every reviewer dispatch carries exactly one ROLE marker (`ROLE: review` or
  `ROLE: audit`).
- Missing/dual/unknown marker -> stop with MODE_ERROR.
- Every report includes ACTIVE_MODE.
- ROLE: review keeps two-axis Standards/Spec review and FIXED_POINT envelope.
- ROLE: audit skips the fixed-point envelope requirement and is
  advisory-not-binding.

## Plugin envelope gate

The plugin envelope gate must become ROLE-aware so ROLE: audit is not blocked
by the FIXED_POINT gate.

## Chosen model seat (EBDV Variant A)

- Reviewer primary `opencode-go/step-5`, fallback
  `opencode-go/minimax-m3.1-flash`, no variant key.
- Preserves independence from coder (DeepSeek) and from ai-specialist (GLM).

## Lockstep surface

AGENTS.md sections 2.5/9, runtime/OMO configs, agent markdown definitions,
orchestrator prompts/skills, model registry, plugin lane lists, validators,
CHANGELOG, DIA-260929-yanz resolution, tests.

## DIA-260929-yanz resolution condition

Explicit websearch deny in merged reviewer map, OMO ai-auditor seat removed,
reviewer mcps empty, validator invariant added.
