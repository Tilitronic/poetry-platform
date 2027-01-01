# Sec. 2.5 ai-specialist gate record: DIA-261231-dls1 zero-config-warnings
Date: 2026-12-31
Ticket: DIA-261231-dls1
Source: ai-specialist
Gate: read-only section 2.5 gate for zero-config-warnings least-privilege permission matrix
BASELINE: 11 agents audited, 0 gaps, 198 warnings, exit 0
TARGET:   11 agents audited, 0 gaps, 0 warnings, exit 0

FINDING 1 (coverage semantics): a tool is covered iff its id appears in the
global UNION agent action names, ANY effect (scripts/audit-agent-tool-
coverage.sh:167-198, :493-504). Blanket WARN fires only on action "*" AND
resource "*" (:194) - so the census wildcard id "*" is covered by a global
rule with a reserved placeholder resource and effect allow; the row is inert
under the documented findLast resolver (learnings/external-patterns/
2026-11-01-opencode-permission-resolver-findlast-and-deny-first-maps.md:9).

FINDING 2 (safe global spine): question, skill, todowrite, task_report,
task_reply, task_status, task_cancel are default-allow today on every lane;
explicit global allows are behavior-preserving and silence 6 of the 12
universally uncovered ids. skill MUST be global: reviewer's own allow
surface is test-pinned to read/glob/grep/ast_grep_search
(batch-d-infra.test.mjs:1361-1366) while reviewer uses the review-re-verify
skill, so it can never self-allow.

FINDING 3 (fleet denies): external_directory defaults to ASK (memory/
repo.md:29) which auto-approves headless (DIA-261204-bnr2 class); deny *
plus allow /tmp/opencode/* closes the hole and keeps the approved scratch
dir. marketplace_inspect/manage denied fleet-wide; no lane contract
includes them.

FINDING 4 (network monopoly): researcher is the only lane with context7/
gh_grep MCP seats (oh-my-opencode-slim.jsonc:177-180); allow context7_* /
gh_grep_* there, deny on every other lane. ai-specialist allowed
declaratively per campaign brief (preset mcps [] today). The orchestrator
preset's "*" mcp grant becomes dead for gh_grep under its new deny -
consistent with delegation-only; optional follow-up to trim the preset.

FINDING 5 (reviewer forced denies): the pinned reviewer allow surface means
reviewer's ONLY 0-WARN path is deny for codesearch, list, lsp,
interview_submit_state and all four task_* tools. Consequence to accept:
reviewer loses mid-task task_report; its report channel is the final
response.

FINDING 6 (semantics): explicit allows on default-allow tools change no
verdict (last-match over built-in base `* * allow`); the real tightening
is the per-agent denies, which also hide tools from lane schemas. lsp is
not a permission action per archived docs (docs-permissions.md:112) - its
rules are declarative; codesearch/list/task_*/interview_submit_state/
marketplace_* enforcement on the 2.6.x runtime is UNVERIFIED against the
archived 2.3.2 action list (action is an open schema string, so the rules
are schema-valid and audit-counted either way).

RESIDUAL RISK: (a) interview_submit_state ownership is inference - assigned
to openspec-plan (the spec-interview role, AGENTS.md section 5) and
architector (domain-grilling); move the allow if the Phase 5 probe shows a
different lane. (b) Do not flip the "*" placeholder row to deny without a
live probe of resource-less tool matching. (c) analyst loses default-allow
grep and codebase-wide glob (glob scoped to knowledge/*) - deliberate
tightening; revert to flat allow if analyst conspect work regresses.
VALIDATION: make test-config; bash scripts/audit-agent-tool-coverage.sh
.opencode/opencode.jsonc (expect 0 warnings); restart + opencode debug
agent diff for reviewer/researcher/coder.
INVARIANTS PRESERVED: zero ask rules; reviewer pinned allow surface +
network invariant; analyst network/edit contract; researcher fetch-source
+ knowledge edit; code-navigator/observer shell deny; orchestrator
subagent allow-list (test-builtin-containment.sh N2); V2-only shapes;
deny-baseline/doc-drift/v1-keys/policies gates.
OUTCOME: implemented and verified on branch chore/zero-config-warnings (initial commit ff927889; zero warnings on all three live validators and all config/skills/model gates green). Accepted review fixes applied in the same-session fix pass (DIA-175 waiver): M1 analyst.md permission map sync; M2 orchestrator MCP deny declarative-only/unverified caveat; F2 bare /tmp/opencode exact-path companion allow after /tmp/opencode/*; F3 field-order-independent and nested-list-safe documentation_only parser with Bats coverage. Section 2.5 step 6 review+audit retained; step 7 changelog registration completed at closure via scripts/changelog-add plus derived view render.

## Chosen least-privilege matrix (ai-specialist recommendation)

Global additions (append at end of global permissions array):
- allow: question, skill, todowrite, task_report, task_reply, task_status, task_cancel (resource "*")
- deny: external_directory "*" then allow external_directory "/tmp/opencode/*"
- deny: marketplace_inspect, marketplace_manage (resource "*")
- allow: action "*", resource "__dia_census_wildcard__" (census wildcard placeholder, inert)

Per-agent additions (append at end of each agent permissions array):
- orchestrator: deny codesearch, list, lsp, context7_*, gh_grep_*, interview_submit_state
- architector: allow glob, grep, codesearch, list, interview_submit_state; deny lsp, context7_*, gh_grep_*
- analyst: deny codesearch, grep, list, lsp, interview_submit_state; deny glob "*" then allow glob "knowledge/*"
- reviewer: deny codesearch, list, lsp, interview_submit_state, task_report, task_reply, task_status, task_cancel
- coder: allow glob, grep, codesearch, list, lsp; deny context7_*, gh_grep_*, interview_submit_state
- code-navigator: allow glob, grep, codesearch, list, lsp; deny context7_*, gh_grep_*, interview_submit_state
- researcher: allow glob, grep, list, context7_*, gh_grep_*; deny codesearch, lsp, interview_submit_state
- observer: allow glob, list; deny grep, codesearch, lsp, context7_*, gh_grep_*, interview_submit_state
- memory-manager: allow glob, grep, list; deny codesearch, lsp, context7_*, gh_grep_*, interview_submit_state
- openspec-plan: allow glob, grep, list, interview_submit_state; deny codesearch, lsp, context7_*, gh_grep_*
- ai-specialist: allow glob, grep, list, context7_*, gh_grep_*; deny codesearch, lsp, interview_submit_state
