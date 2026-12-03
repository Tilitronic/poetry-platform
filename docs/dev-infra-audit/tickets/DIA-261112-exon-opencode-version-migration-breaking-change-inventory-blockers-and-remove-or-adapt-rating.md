# DIA-261112-exon - OpenCode version migration: breaking-change inventory, blockers, and remove-or-adapt rating

---

id: DIA-261112-exon
title: "OpenCode version migration: breaking-change inventory, blockers, and remove-or-adapt rating"
area: scripts
severity: Medium
status: OPEN
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-12
source: inventory
date: 2026-11-12
created: 2026-11-12
updated: 2026-11-26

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

- commit:5b9118c
- file:.opencode/learnings/external-patterns/2026-11-26-dia-261112-exon-plugin-vs-plugins-key.md
- gate:make-test-config-exit-0
- gate:validate-model-ids-exit-0

---

## Description

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

Task 1.4 (ponytail) closed 2026-11-26 as a no-op: keep @dietrichgebert/ponytail as-is, no code or config change. The ruleset plugin imposes no V2 key or API constraint.

Canonical plugin-key work (dispatch label 1.5; the actual tasks.md entries are 8.3 and 9.5) applied 2026-11-26:

- 8.3 partial: .opencode/opencode.jsonc now uses the canonical OpenCode 2.x `plugins` key with the existing string entries preserved. The `skills.urls` and `mcp.servers` conversions remain pending.
- 9.5 partial: scripts/validate-observer-dedupe.sh reads `cfg.plugins ?? cfg.plugin` and handles V2 `{package, options}` entries (plus V1 tuple entries); the jsonc-parse.js --doc-drift agents reader remains pending.
- The same vacuous-read fix was applied to scripts/**tests**/batch-d-infra.test.mjs:641.

Numbering note: tasks.md entry 1.5 is the envsitter provisional-removal task, not the plugin-key work; it was left unchanged.

Rename commit: 5b9118c (fix(opencode-config): use the canonical plugins key on the V2 tree).

Boundary constraint: after this change the migration tree is V2-only for plugin loading. Running a V1 1.18.32 container against this tree would silently load no plugins because V1 knows only the `plugin` key. V1 work must happen on omo-slim-changes.

## Re-verify

> To be filled at re-verify time.

## 2026-11-26 - Group 6 pre-edit evidence (session 2)

### 1. V2 plugin load failure (measured, not inferred)

On OpenCode V2 three plugins never load, from
`~/.local/share/opencode/log/opencode.log`: `delegation-observer.ts` 51 load
attempts / 51 failures, `needs-input-observer.ts` 51/51,
`permission-ask-watchdog.ts` 9/9, `preset-model-guard.ts` 51 attempts / 0
failures. Verbatim error:
`PluginModule.LoadError: Plugin must export a default definition with an id and an effect or setup function. (cause: SchemaError(Expected object at ["default"]))`.
Consequence: on a V2 host there is currently ZERO ask-timeout protection, so
Group 4b ranks strictly after a working `Plugin.define` watchdog.

### 2. Routing-gate re-point ruling = option (B), needs a different on-disk signal

Reason: `routing-gate.ts:86-89` matches four row fields (`session_id`,
`agent === "ai-specialist"`, `event_type === "paracrine"`,
`signal_type === "dispatch.started"`); none of those fields exist in
`docs/dev-infra-audit/tickets/` or `.opencode/learnings/` (learnings headers
carry `Ticket:`/`Source:` and no session id), so session-scoped correlation is
unobtainable; but the evidence already exists on disk so no new state is
needed. New correlation key = DIA ticket id extracted from the dispatch text
via `TICKET_ID_FIND_RE` (`ticket-gate.ts:104`). Edit set:
`routing-gate.ts:67-95`, `routing-gate.ts:97-102` (input shape),
`delegation-observer.ts:2368-2373` (call site), AND delete the deny-path
registry writes at `delegation-observer.ts:2375-2404` in the same commit or
they throw TypeError once `registry.ts` is gone. Fail-closed consequence if
the scan target disappears: `routing-gate.ts:73` returns false,
`routing-gate.ts:136` sets violation true, and every coder config-work
dispatch is denied with no visible cause.

### 3. Test split - routing-order-gate.test.mjs

Split point `:393` but dependence is NON-CONTIGUOUS. Keep `:1-126` and
`:228-239` and `:394-417`; delete `:128-226` (11 cases); rewrite `:241-392`
(12 cases); drop `hasPriorAiSpecialistDispatch` from the import at `:32`.

### 4. validate-plugin-structure.sh edit set

Hard-fail lines `:33`, `:34`, `:39`, `:132-137` (Gate C positive check:
replace the `createRegistry` grep with `createTicketGate`). Dead manifest
`:67`, `:68`. MUST NOT change `:95-98` and `:108` - bats cases at
`validate-plugin-structure.bats:162-191` and `:241-257` assert the gate FAILS
on stall symbols; deleting them breaks `make test-shell`. Coupled same-commit
bats edit: `validate-plugin-structure.bats:94-101`.

### 5. Measured pre-edit baselines at HEAD b37a7eea (the ADR 16 baselines a prior static recon could not measure)

- `scripts/validate-plugin-structure.sh` exit 0, all gates PASS, 0 FAIL lines.
- `make eval-lite` exit 2 with 12 passed / 1 failed / 5 skipped; the ONLY
  failing row is DIA-068 -> `make jsonl-cross-check`, observed exit 2, root
  cause `.opencode/scripts/jsonl-cross-check.sh:381: /usr/bin/jq: Argument list too long`
  (ARG_MAX), i.e. a pre-existing tooling limit, and NOTE that
  `jsonl-cross-check` is itself one of the four Makefile targets Group 6
  deletes, so this row disappears with the deletion rather than needing a jq
  fix.
- The 5 skips are container-bound (`pytest-api-server`,
  `pytest-analytics-pipeline`, `make-test-python`, `ruff-api-server`,
  `ruff-analytics-pipeline`) because the dev container is not running.
- `scripts/validate-changelog.sh` exit 0, 1 passed.

## 2026-12-03 - Group 6 landed: journal retirement and the re-pointed gate

### 1. Journal retirement - accepted consequences

The JSONL journal (registry.jsonl / messages.jsonl) is deleted, so two
protections are RETIRED, not ported: (a) empty-result detection, (b) the
failureCap / failure_cap_reached mechanism. Both wrote only to the journal and
had no other output channel, and no speculative code should outlive its
consumer - their two test suites were deleted whole rather than left passing
vacuously. If either protection is wanted later it must be re-introduced
cleanly on a native signal inside the consolidated V2 plugin; do not resurrect
these files.

### 2. Orchestrator prompt corrected to reality

A1-A5 were re-stated as self-discipline where their logging died: A1 batch
safety check still runs and warns in the app log but writes nothing; A2 is
in-memory only; A3 dangling-dispatch detection is gone (operator owns
reconciliation); A4 records no artifacts[]; A5 is no gate.

### 3. Final gates (at the Group 6 commit)

make test-config 0, make test-shell 0 (726 ok), make test-typecheck 0,
bun test 359 pass / 0 fail / 0 skip across 22 files, validate-plugin-structure.sh 0,
validate-changelog.sh 0.

Correction (2026-12-03): this block previously quoted "368 pass / 1 skip". The
measured post-retirement figure at commit A is 359 pass / 0 fail / 0 skip across
22 files; the 13 active tests retired with the two vacuous suites, offset by
four passes added in the same commit, account for that difference exactly.

Measured split (counted on the pre-retirement revision, `4b250404^`, with a
non-line-anchored count so describe-inline declarations are caught:
`git show 4b250404^:<path> | grep -o "test("`): the two suites carry 13 active
tests plus the single skip - `empty-result-detection.test.mjs` 10 active (one
declared inline after `describe(`, at :115) + 1 `test.skip`, and
`failure-cap.test.mjs` 3 active (one declared inline after `describe(`, at
:131). Removing them leaves 368 - 13 = 355, while the post-retirement tree
reports 359, so four further passes were added in the same commit.

Correction (2026-12-03, re-review cycle 1 P5): the earlier "11 passes" came
from a line-anchored count, which misses the two declarations that share a line
with `describe(`. The arithmetic that followed (368 - 11 = 357, two further
passes) was therefore built on a wrong count. Correct figures: 13 active + 1
skip retired, 368 - 13 = 355, four further passes added.

Scope of the earlier 368 figure: the same command and scope as the 359 figure
(`bun test` run from `.opencode/plugins` over the plugin test tree). No commit
sha was recorded with that figure, so its exact tree state is inferred from the
arithmetic above, not from a captured measurement.

## 2026-12-03 - Reviewer envelope gate inert on V2 (Group 6 review)

1. FACT: reviewer dispatches block on OpenCode V2 - the lane refused to review
   without an injected envelope, rightly; injection lives in
   delegation-observer.ts, which fails to load on V2 (51/51 PluginModule.LoadError),
   so the gate is RETAINED IN CODE BUT INERT AT RUNTIME.
2. DECISION: this review only uses a lane-captured envelope pinned to base
   270cf854 / head 4b250404; the reviewer asserts head_oid equals the fixed point
   before reading, and states the procedural caveat in the output.
3. ACCEPTANCE (Group 7): live runtime envelope injection on V2 is an explicit
   Group 7 criterion; retained-but-inert gates must be proven to execute, not exist.

## 2026-12-03 - Group 6 review follow-ups (F1/F2/S1-S5/P1/P5/P6)

### 1. Routing-gate false positive closed (F1)

`learningsRecordSatisfiesGate` matched the ticket id and a Source:/Gate: line
naming ai-specialist on INDEPENDENT header lines, so any learnings file that
merely cited the gate satisfied it (including a reviewer-findings record). It
now requires identity positions: the ticket in the title or a Ticket: field,
and the lane in a heading line, a Source: value, or - only when the record
declares no Source at all - a Gate: value that OPENS with the lane. Both the
Source: and Gate: fallbacks are ATTRIBUTION positions, not substrings:
`Gate: ai-specialist, ...` attributes, `Gate: confirms the ai-specialist
record` merely cites. The grammar was narrowed in `d3a59826`; the real
constant is

```ts
const AI_SPECIALIST_ATTRIBUTION_RE = new RegExp(
  `^(?:read-?only\\s+)?(?:[\\w-]+\\s*\\+\\s*)*${AI_SPECIALIST_LANE_RE.source}`,
  'i',
);
```

so the accepted lead-ins are an optional `read-only` scope qualifier and
co-authors joined by `+` (`Source: architector + ai-specialist`), both of which
are still part of the attribution itself and neither of which can carry a
citing clause. There is no qualifier-word list. A dedicated regression test
covers the citation shape
(`scripts/__tests__/routing-order-gate.test.mjs`: "VIOLATION: a Gate: line that
CITES the lane is not an attribution (F1 citation shape)"; RED against the
previous predicate, GREEN after).

Corpus compatibility check over `.opencode/learnings/external-patterns/*.md`
(183 files), run through the REAL predicate with one probe directory per file
(old module extracted verbatim from `fbd6e134^`, new module from HEAD; ids
enumerated per file with `TICKET_ID_FIND_RE`):

| predicate                                     | files | (file,ticket) pairs |
| --------------------------------------------- | ----- | ------------------- |
| old: id on ANY header line + Source/Gate lane | 60    | 100                 |
| new: identity positions, segment split        | 73    | 82                  |
| new + attribution anchor (this cycle)         | 73    | 82                  |

57 files satisfy both, 3 satisfy old only, 16 satisfy new only: 57 + 3 = 60 and
57 + 16 = 73, so 60 - 3 + 16 = 73. The previous report's "60 / 73 / 3 dropped /
13 newly-satisfied" did not close (60 - 3 + 13 = 70) because 13 is the NET file
delta (73 - 60), not the gross newly-satisfied count; the gross count is 16. The
previous "99 old pairs" is off by one against the measured 100 - the pair counts
are emergent and were never enumerated, and the file-level figures reproduce
exactly. The anchor is corpus-neutral: 73 files / 82 pairs before and after, so
no genuine gate record regressed.

Old-but-not-new, all three true negatives:

- `2026-08-12-ticket-reference-format.md`: DIA-110/DIA-100 appear only in body
  prose inside the header block, not in the title or a Ticket: field; the file
  is generic ticket-format research, not a gate record for either ticket.
- `2026-10-13-dia-260827-5blh-handoff-path-containment.md` and
  `2026-10-13-dia-260831-n9o0-command-reference-validator.md`: both state
  "Gate: inline read-only research, explicitly approved by developer because
  the ai-specialist lane is unavailable" - gate-equivalent records that are
  explicitly NOT ai-specialist gates, so a later coder dispatch on those
  tickets needs a fresh ai-specialist gate.

New-but-not-old (16), all because the lane sits in a position the old predicate
never inspected: a heading line (11 files -
`2026-08-03-dia007-ai-specialist-split.md`,
`2026-08-10-dia078-snip-deny-gate.md`,
`2026-08-15-session-title-notification-cyrillic.md`,
`2026-08-24-dia-260824-1c3e-cebula-ox-alpha-preset-findings.md`,
`2026-08-25-dia-260825-lro1-gate-findings.md`,
`2026-08-30-omo-slim-2-2-17-update.md`,
`2026-08-30-session-name-format-plugin-control.md`,
`2026-09-01-qwen3-8-flash-preset-swap.md`,
`2026-09-11-dia-260827-95fv-return-channel-gate-findings.md`,
`2026-09-11-dia-260827-95fv-task-return-channel-lifecycle.md`,
`DIA-260916-7jek-preset-gate.md`) or an ai--N alias on a Source:/Gate: line the
old lane regex (`ai-?specialist` only) could not match (5 files:
`2026-09-17-deepseek-v41-flash-naming-gate.md`,
`2026-09-26-mimo-v26-flash-preset-gate.md`,
`2026-09-27-permission-asks-unattended-gate.md` on Source;
`2026-09-10-dia-260909-cryptons-gate.md` and
`2026-09-21-preset-model-guard.md` on Gate).

Pair arithmetic closes the same way: the old predicate matches 100 pairs, the new
one 82, so 18 pairs net left; 34 pairs are old-only (30 inside files that still
satisfy for another ticket, 4 inside the three files above) and 16 are new-only
(one in each newly-satisfied file): 100 - 34 + 16 = 82. The 30 old-only pairs
inside still-satisfying files are references, not records for the referenced
ticket (for example `2026-08-26-pending-gate-clear-gate-findings.md` is a record
for DIA-260825-fjnc, not for DIA-183); the previous "33 old-only pairs" figure
was a net-count artefact, not an enumeration.

### 2. Dead parameter deleted (P1)

`RoutingGateInput.ticketsDir` and the `hasPriorAiSpecialistGate` ticketsDir
parameter were accepted and immediately voided; both are deleted. The reason is
NOT that "code and ADR agree" - they do not. ADR 16
(`.sdd/dev-infra/architecture.md:167`) re-points this gate to read BOTH
`docs/dev-infra-audit/tickets/` and `.opencode/learnings/external-patterns/`;
the code reads the learnings tree only. The tickets-directory half is
INTENTIONALLY NOT IMPLEMENTED in this gate, for a substantive reason: a ticket
file existing is what the gate is protecting, not proof that the section-2.5
gate research ran, so a ticket match would let every OPEN ticket satisfy the
gate and destroy its discriminating power. The deviation is tracked as item 3
of the "OPEN items from ADR 16 not yet ticketed" list below. The in-suite
assertion that a ticket FILE alone does not satisfy the gate is kept and still
holds.

### 3. Restored gate tests: discrimination honesty (S1/F2)

Every restored ALLOW case in `dia217-ticket-gate.test.mjs` now pairs its
dispatch with a control dispatch from the same harness that removes the one
signal under test and must block. Without the control, `error === null` is
produced equally by the intended carve-out, a resolved ticket, a
weak-correlation allow, or a hook that never ran - i.e. a liveness check, not
branch discrimination. The file header now states this: only BLOCKED assertions
discriminate a branch (the thrown message names it).

### 4. Vacuous journal assertions removed (S2/S3)

The two `reviewer_envelope_*` row assertions and four `bash_write_denied`
row-count assertions were vacuously true with the journal retired, plus three
`permission_*` row absence assertions in
`needs-input-observer.fast-resolve.test.mjs`. All removed; the surviving
signals (error shape, prompt equality, SDK call counts, timer store, ticker
state) remain. The now-unused journal-read plumbing was deleted with them.

### 5. Agent-count evidence (S4)

Producer evidence for the 14 -> 13 in-scope agent count, from the config drift
parser on the current tree:

`node .opencode/scripts/lib/jsonc-parse.js --doc-drift .opencode/opencode.jsonc`
-> exit 0, `ok: deny-first doc contract (13 in-scope agents: orchestrator,
architector, analyzer, reviewer, code-navigator, researcher, designer, observer,
memory-manager, conspecter, openspec-plan, ai-specialist, ai-auditor, no
flat-allow claims)`.

### 6. Gate C positive check verified (S5/F3)

`scripts/validate-plugin-structure.sh:131` greps TEST_GLOB
(`.opencode/plugins/__tests__`) for the literal `createTicketGate`.
`.opencode/plugins/__tests__/ticket-gate.test.mjs:41` contains it
(`return mod.createTicketGate(fakes)`), so the Gate C positive check can pass.

### 7. Stale scenario replay retired (RO-1)

`scripts/__tests__/harness-scenario-replay.bats` replayed
`harness-scenarios/empty-result-silent-failure.scenario.mjs`, which asserts an
`empty_result_detected` row in `registry.jsonl`. Group 6 deleted
`registry.jsonl`, so the row can never be written; the case only reported green
because `run_scenario` skips when the container engine is unreachable (observed:
`1..0` skip line, `ok 1`). End state after `d3a59826` (the last Group 6 commit), replacing the earlier
"zero-test anchor kept" plan:

- `scripts/__tests__/harness-scenario-replay.bats` - DELETED.
- `.opencode/plugins/__tests__/harness-scenarios/scenario-runner.mjs` - DELETED
  (it lost its only consumer with the scenario script).
- `.opencode/plugins/__tests__/harness-scenarios/empty-result-silent-failure.scenario.mjs`
  - DELETED.
- The `bash scripts/__tests__/bats-wrapper.sh --filter harness-scenario-replay`
  step was REMOVED from the `test-harness` target, which no longer selects bats
  at all, so the filter-needs-a-file problem (bats-wrapper.sh exits 1 when a
  filter matches nothing) is gone rather than worked around.
- The `test-harness` (Makefile:358) and `test-infra` (Makefile:201) TARGETS were
  deliberately RETAINED. `test-harness` still carries the in-container bun
  plugin gate (`.opencode/plugins/__tests__` under `bun test`), and `test-infra`
  recurses into it; deleting either target to remove an already-removed bats
  step would have dropped a gate nobody asked to drop.

No part of this item remains open.

## 2026-12-03 - Accepted residual: the routing gate's trust-model limit

Re-review cycle 2/2 escalated one finding that cannot be closed inside this
lane, and the developer ACCEPTED it as a documented trust-model limit rather
than open a corpus migration. The gate verifies that a qualifying ai-specialist
gate RECORD exists on disk for the ticket (a learnings file whose header names
the ticket and attributes it to the lane, or a matching index row); it does not
and cannot verify that the research itself occurred. A forged or stale record
would satisfy it - the mitigation is visibility, not prevention: such a record
is a committed file, so it shows up in git history and in review. The structural
option NOT taken now is a machine-checkable frontmatter field (a `gate:` /
`ticket:` pair parsed from the record instead of matched from prose), which
would reduce accidental prose matches but still would not prevent deliberate
forgery, so it does not buy enough to justify re-authoring the 183-file corpus.
Stated in code as a three-line comment above
`AI_SPECIALIST_ATTRIBUTION_RE` in `.opencode/plugins/lib/routing-gate.ts`.

Registration caveat for the Group 6 changelog entry:
`scripts/changelog-add` exposes no flag for the schema's `verification` field
and hardcodes `verification: manual`, so the entry reads `manual` even though
the automated gates for this commit ran to exit 0 (`validate-changelog.sh`,
`make test-config`, `make test-shell`, `make test-typecheck`, `bun test`). The
one-call path gives no way to state that in the ledger, and a hand edit of the
string is not supported, so the caveat lives here rather than as an inflated
`verification` value.

## 2026-12-03 - OPEN items from ADR 16 not yet ticketed (P6)

ADR 16 lines 166-167 cancel machinery that is still in the tree, and line 167
also mandates a tickets-directory read that this gate deliberately does not
perform; neither has a governing ticket. Searched the ledger (`scripts/tickets
search` for capability / "capability token" / mint_capability / bypass /
migration; plus `scripts/tickets list --status OPEN`): no open ticket covers any
of the three items. All three are recorded here so the ADR 16 end state is not
lost.

1. `.opencode/plugins/lib/capability.ts` (136 lines) and the capability-token
   bypass: NOT deleted. Live surfaces: `mint_capability` tool
   (`delegation-observer.ts:2261-2282`), the capability check in the ticket-gate
   path, and AGENTS.md:29 (the two-escape-hatch paragraph). ADR 16:166 cancels
   it outright.
2. The ticket-gate bypass machinery named at ADR 16:167: `isMetaTaskBypass`
   (`lib/ticket-gate.ts:279`, called from `delegation-observer.ts:1341`), the
   lane-0 checksum exemption, and no-ID weak/keyword correlation. All still
   present; ADR 16 replaces the gate with a ~40-line explicit-ID check.
3. ADR 16:167's tickets-directory half of the routing-order gate evidence read:
   NOT implemented. `lib/routing-gate.ts` reads
   `.opencode/learnings/external-patterns/` only, and `hasPriorAiSpecialistGate`
   takes no tickets directory. Deliberate, not an oversight: a ticket file
   existing does not prove the section-2.5 gate research ran, and accepting it
   would make every OPEN ticket satisfy the gate. Resolution is either an ADR
   16:167 amendment naming the learnings corpus as the sole evidence source, or
   a separate design for ticket-side gate provenance. Until one of those lands,
   the code intentionally deviates from the ADR text.
