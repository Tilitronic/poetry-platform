# DIA-261203-j8zz - OMO-Slim prompt surface: reviewer desync, missing per-agent body files, and 56 KB orchestrator routing duplication

---

id: DIA-261203-j8zz
title: "OMO-Slim prompt surface: reviewer desync, missing per-agent body files, and 56 KB orchestrator routing duplication"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-03
source: inventory
date: 2026-12-03
created: 2026-12-03
updated: 2026-12-04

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

- CLOSED 2026-12-04 at e467731e on migration/DIA-261112-exon (commits 73c27eeb cycle 1, 8da45cad cycle 2, e467731e closeout): drift gate bats 38 ok; omo-version-sync bats 18 ok; make test-config exit 0; make test-shell exit 0 (746 ok); two-axis review cycle 1 plus re-review cycle 2/2 with all 12 prior findings resolved or explicitly accepted; ai-auditor CONFORMANT-WITH-NOTES, advisory hold closed by the A3f dual-body guard in e467731e; deferred hardening items filed as DIA-261204-mymx. Known manual follow-up: the ## Verification checkbox line still carries superseded no-lane-behavior-change wording because scripts/tickets update has no --verification-file; the real amendment is recorded in ## Fix. Routing-layer residual (one-line role blurbs alongside the DELEGATION DIRECTORY) is accepted with an EBDV record, not eliminated.

---

## Description

The OMO-Slim prompt surface is split across `.opencode/oh-my-opencode-slim/<agent>.md`,
the auto-loaded `.opencode/agents/<agent>.md` bodies, and per-agent `orchestratorPrompt`
strings in `.opencode/oh-my-opencode-slim.jsonc`, with no single source of truth. Two
lanes (architector, openspec-plan) keep their only body inside `orchestratorPrompt`; the
reviewer prompt exists in two desynchronized copies; 9 routing strings totaling 23.2 KiB
are injected into every orchestrator session alongside a DELEGATION DIRECTORY that already
routes the same 13 lanes; and the drift gate cannot see that layer.

Full verified inventory, per-defect detail with file:line anchors, corrections applied to
the originating draft, and remediation order: see `## Problem` onward below.

Note: the frontmatter title says "56 KB". Measured total is 23.2 KiB (see Defect 3); the
title is retained because `scripts/tickets update` cannot rewrite it and this ticket file
is CLI-created.

## Verification

- [ ] A single authoritative source per lane: every lane's body exists in exactly one
      place, and `orchestratorPrompt` carries routing lines only.
- [ ] architector and openspec-plan bodies were MOVED to per-lane files before any
      `orchestratorPrompt` trim (no content lost in the reorder).
- [ ] The reviewer lane receives `RE-REVIEW MODE` at runtime, and no reviewer prompt copy
      contains the git-blame instruction the reviewer forbids itself.
- [ ] Every `orchestratorPrompt` is routing-only (2-3 lines per lane).
- [ ] `scripts/check-orchestrator-prompt-drift.sh` fails when the `agents` block
      `orchestratorPrompt` layer and the hoisted `orchestrator.md` disagree; bats coverage
      added under `scripts/__tests__/check-orchestrator-prompt-drift.bats`.
- [ ] Stale `2.2.19` references corrected to `3.0.7` (REFERENCE-ONLY.md:6,20,
      analyzer_append.md:8, coder.md:2, opencode.jsonc:177).
- [ ] `make test-config` green; output-contract markers in `.opencode/agents/analyzer.md`
      and `.opencode/agents/conspecter.md` preserved.
- [ ] No lane's behavior changes except the deliberate reviewer merge.

## Fix

SPEC WAIVER (developer-approved, fast path): no openspec artifacts:
prompt-surface deduplication and drift-gate hardening fully specified in the
ticket.

VERIFICATION CLAIM AMENDMENT (manual follow-up): the Verification box line
"No lane's behavior changes except the deliberate reviewer merge" is
superseded. The change deliberately ACTIVATES two lanes: architector and
openspec-plan previously ran on the generic fallback sentence and now receive
their own bodies - which is the ticket's own Defect 2 intent ("instruction
bodies live in the wrong place"). No other lane's behavior changes.
`scripts/tickets update` has no CLI path that amends the `## Verification`
section without clobbering it (`--fix-file` replaces `## Fix` only), so the
amendment is recorded here and the box edit is a manual follow-up.

CYCLE 2 (review fixes on commit 73c27eeb):

- DOUBLE-ESCAPE DEFECT (shipped): openspec-plan.md carried 6 literal \n
  sequences - the jsonc source was double-escaped, so the cycle-1
  "byte-identical" check faithfully copied corruption that had been reaching
  the live orchestrator prompt. All 6 decoded to real newlines; the DIA-104
  Gate Check and Depth Mode Selection headings now sit on their own lines with
  no reflow or rewording. architector.md and reviewer.md had zero such
  sequences. Re-verified against base 432552cc: equal after \n -> newline
  normalization (8555 B).
- reviewer.md D1: the missing-verification-evidence check moved OUT of
  `## Falsification` (where it contradicted exactly-3, claim+severity-only and
  no-Falsification-on-re-review) into a new `### Verification evidence`
  subsection of `## Standards`, live in FULL reviews AND RE-REVIEW MODE.
- reviewer.md D2: `## INPUTS` reconciled - the envelope is the sole source for
  git and git-derived state (diff, log, stat, shas); spec text,
  dispatch-supplied coder verification summaries and prior-cycle findings are
  explicit admissible supplemental inputs. FRESH-CONTEXT EVALUATION aligned
  with the same list.
- Routing strings reduced to ONE role line per lane (9 lanes, 1030 B total,
  was 2764 B): the Delegate when / Do not delegate lines duplicated both each
  body's own DELEGATION section and the DELEGATION DIRECTORY. The DELEGATION
  DIRECTORY in orchestrator.md is now the single routing table.
- Drift gate hardened: A2e routing byte cap (1200 B, documented in the script
  header), A3e whitespace-only body rejected (strip before measuring), A4e
  FIXED_POINT must survive HTML-comment and fenced-block stripping (the real
  file keeps its markers in prose bullets and has zero fenced blocks), A5c
  preset-scoped inline prompt on a non-orchestrator lane rejected. 37/37 bats
  tests green.
- V2-only version sweep (V1 container support dropped): stale 2.2.19 corrected
  to 3.0.7 and V1/dual-runtime commentary deleted in
  scripts/check-omo-version-sync.sh, Makefile, Dockerfile.dev (COMMENTS only -
  the live ARG values were already OMO_VERSION=3.0.7 and
  OPENCODE_VERSION=2.3.2 and were NOT touched) and
  .sdd/dev-infra/architecture.md (analyzer_append.md marked deleted).
- The misapplied "host fields per-field merge" note added in cycle 1 was
  REMOVED from REFERENCE-ONLY.md, coder.md and .opencode/opencode.jsonc:177:
  it described the native agent channel, while those files are governed by the
  OMO prompt-file channel (winner-take-all: inline beats file beats default).
  The version numbers stay 3.0.7.

CYCLE 1 (original fix, amended above where cycle 2 superseded it):

- Source of truth: lane BODIES in `.opencode/oh-my-opencode-slim/<lane>.md` or
  `.opencode/agents/<lane>.md`; the jsonc `agents.<lane>.orchestratorPrompt`
  carries ROUTING text only (what the ORCHESTRATOR needs); the DELEGATION
  DIRECTORY in orchestrator.md is the single routing table.
- PROBE CORRECTION (campaign probe, byte-exact `opencode debug agents`): the
  ticket's line-121 correction is CONFIRMED, not refuted. `.opencode/agents/*.md`
  is live for analyzer, researcher, conspecter, memory-manager, ai-specialist
  and ai-auditor, so no extra body moves are needed for those lanes.
- SCOPE ADDED (developer-approved): analyzer_append.md `## OWNERSHIP TRACKING`
  folded into `.opencode/agents/analyzer.md` and the dead file deleted; the
  dead 2991 B inline ai-specialist `prompt` key deleted from the jsonc.
- SCOPE EXCLUDED: code-navigator (143 B generic fallback), plus designer and
  observer (OMO package built-ins), stay out of j8zz.
- DISPOSITIONS:
  - `## Falsification` stayed CANONICAL; `## VERIFICATION EVIDENCE` was
    coalesced into it (superseded in cycle 2 by D1: it became a Standards
    subsection instead).
  - `## RE-REVIEW MODE` reconciled against reviewer.md:37 - the section-scoped
    protocol and the cycle N/2 dispatch contract were added without repeating
    the verified-closed / still-open / partial semantics line 37 already states.
  - OWNERSHIP keeps reviewer.md's "Do not run git blame"; the jsonc copy's
    "Check git blame / CODEOWNERS" instruction was NOT imported.
  - FIXED_POINT: the jsonc reviewer wording was diffed against the existing
    `## Dispatch payload contract (DIA-261021-cs3v)` section in
    orchestrator_append.md BEFORE the trim. Every constraint it carried was
    already covered - in that section, or (the missing/malformed-envelope stop
    rule) in reviewer.md INPUTS - so NOTHING was merged and no second block was
    added. The jsonc now carries zero FIXED_POINT occurrences and the header
    appears exactly once across orchestrator.md + orchestrator_append.md.
  - researcher hoisted to top-level `agents.researcher.orchestratorPrompt`;
    only the preset-scoped `presets.mimo-balanced.researcher.orchestratorPrompt`
    key was deleted (model/temperature/skills/mcps untouched).
- BODY MOVE ORDER: the architector (3055 B) and openspec-plan (8561 B) bodies
  were extracted from the jsonc and byte-compared BEFORE any trim ran, so no
  lane body was destroyed (the double-escape defect above was in the SOURCE,
  not the move).
- scripts/check-omo-version-sync.sh required-override set updated
  (analyzer_append.md out; architector.md + openspec-plan.md in) and its bats
  fixtures follow the new set.

VERIFICATION (measured, cycle 2): check-orchestrator-prompt-drift.bats 37 ok /
0 not ok; check-omo-version-sync.bats 18 ok / 0; make test-config exit 0;
make test-shell exit 0. Raw, unedited output:
`.opencode/session/envelopes/DIA-261203-j8zz-cycle2-gates.txt`.

CLOSEOUT (post-cycle-2, developer-adjudicated; no further review cycle):

- ROUTING-TABLE CLAIM CORRECTED: the earlier bullets' "the DELEGATION
  DIRECTORY in orchestrator.md is the single routing table" OVERSTATES the
  shipped state. Accurate wording: the DELEGATION DIRECTORY in orchestrator.md
  is the CANONICAL routing table, alongside minimal one-line role blurbs in
  agents.<lane>.orchestratorPrompt; the conflict-prone delegate-when /
  do-not-delegate rules were removed from the 9 strings.
- ALTERNATIVES CONSIDERED (EBDV record required by AGENTS.md for policy-class
  choices - the prose-similarity / embedding drift gate between the role
  blurbs and the DELEGATION DIRECTORY was CONSIDERED and REJECTED: it is
  false-positive prone and non-deterministic, with no stable threshold
  separating a legitimate wording tweak from real drift. CHOSEN: the
  structural trim to role-only one-line blurbs, whose shape the A2 line/byte
  cap already gates. ACCEPTED residual seam: a stale duplicate role line
  cannot actively misroute, because routing blurbs gate no tools and the
  directory remains the dispatch source of truth.
- DUAL-DIRECTORY SHADOW GUARD ADDED: the drift gate now fails when a
  non-exempt DELEGATION DIRECTORY lane has a non-blank body file in BOTH
  .opencode/oh-my-opencode-slim/<lane>.md and .opencode/agents/<lane>.md.
  Under OMO 3.0.7 host fields the native agents body wins, so the other copy
  is dead prompt text that every prior check passed. The auditor's advisory
  hold on this seam is now closed in code (bats case A3f; 38/38 green).
- MANUAL FOLLOW-UP (not an oversight): scripts/tickets update has no
  --verification-file, so the ## Verification box line "No lane's behavior
  changes except the deliberate reviewer merge" keeps its superseded wording;
  the VERIFICATION CLAIM AMENDMENT above remains its record.

## Re-verify

> To be filled at re-verify time.

## Problem

The OMO-Slim prompt surface is split across two competing locations with no single source of truth: `.opencode/oh-my-opencode-slim/<agent>.md` files and the per-agent `orchestratorPrompt` strings in `.opencode/oh-my-opencode-slim.jsonc`. The result is partial duplication, silent desynchronization, and a large per-session context cost for the orchestrator.

## Verified inventory (spot-check 2026-12-03, recorded by the ticket-creation lane)

Measured facts, replacing the draft's first-pass table. Bytes are on-disk sizes; `orchestratorPrompt` sizes are decoded string bytes.

| lane                               | `.opencode/oh-my-opencode-slim/`                                     | `.opencode/agents/<lane>.md` | jsonc `prompt` field      | `orchestratorPrompt`                        |
| ---------------------------------- | -------------------------------------------------------------------- | ---------------------------- | ------------------------- | ------------------------------------------- |
| orchestrator                       | orchestrator.md (6296 B, 58 lines), orchestrator_append.md (32657 B) | none                         | none                      | none - hoisted to file                      |
| coder                              | coder.md (3835 B), coder_append.md (1880 B)                          | none                         | none                      | none - `"coder": {}` at jsonc:263           |
| reviewer                           | reviewer.md (4865 B)                                                 | none                         | none                      | 4268 B / 60 lines (jsonc:284)               |
| analyzer                           | analyzer_append.md (1335 B, OWNERSHIP TRACKING only)                 | analyzer.md (3137 B)         | none                      | 1819 B / 10 lines (jsonc:271)               |
| researcher                         | none                                                                 | researcher.md (6629 B)       | none                      | 3442 B / 22 lines (jsonc:205)               |
| conspecter                         | none                                                                 | conspecter.md (4113 B)       | none                      | 1061 B / 12 lines (jsonc:268)               |
| memory-manager                     | none                                                                 | memory-manager.md (2058 B)   | none                      | 672 B / 7 lines (jsonc:287)                 |
| ai-specialist                      | none                                                                 | ai-specialist.md (3100 B)    | prompt 2991 B (jsonc:277) | 492 B / 4 lines (jsonc:278)                 |
| ai-auditor                         | none                                                                 | ai-auditor.md (2201 B)       | none                      | 422 B / 5 lines (jsonc:281)                 |
| architector                        | none                                                                 | none                         | none                      | 3055 B / 39 lines (jsonc:265)               |
| openspec-plan                      | none                                                                 | none                         | none                      | 8561 B / 60 lines (jsonc:274)               |
| designer, observer, code-navigator | none                                                                 | none                         | none                      | none - DELEGATION DIRECTORY one-liners only |

`REFERENCE-ONLY.md` (1713 B) is directory documentation, not a lane prompt. `.opencode/agents/` (plural) is the auto-loaded agent-definition directory per `scripts/validate-agent-names.sh:23`, so the six files in that column are real per-lane bodies, not stubs.

## Defect 1 - reviewer.md and orchestratorPrompt have drifted apart

Confirmed. Section-by-section comparison of the two copies:

- `reviewer.md` carries `## Falsification` (line 28); the jsonc copy has no Falsification section.
- The jsonc copy carries `## VERIFICATION EVIDENCE` (line 53), `## RE-REVIEW MODE` (line 56) and `## FRESH-CONTEXT EVALUATION` (line 59); `reviewer.md` has none of those three headers.
- `reviewer.md:57` says "Check CODEOWNERS by file read if available ... Do not run git blame"; jsonc:284 OWNERSHIP still says "Check git blame / CODEOWNERS if available" - a stale instruction the reviewer file now forbids.

Precision note on the first draft's wording: the output gap is the missing `## RE-REVIEW MODE` protocol section, not total absence of re-review semantics. `reviewer.md:37` already carries re-review semantics inside the Falsification section (triad on full reviews only, `review-re-verify` SKILL.md tracks prior findings). The jsonc copy is the only place that states the section-level protocol and the cycle-N/2 dispatch contract.

Note on mechanism: reviewer.md is an OMO project-level override resolved by filename convention (see the DIA-128 header note at the top of `analyzer_append.md`), so both copies can reach the lane at different times - this is desync, not dead text.

## Defect 2 - instruction bodies live in the wrong place (partially corrected)

Confirmed only for architector and openspec-plan. Those two lanes have no `.opencode/agents/<lane>.md` file and no jsonc `prompt` field, so their full instruction bodies exist ONLY in `orchestratorPrompt` (architector 3055 B / 39 lines, openspec-plan 8561 B / 60 lines). For them the order is mandatory: move the body into a per-lane file first, then reduce `orchestratorPrompt` to routing lines. Trimming first would delete the only copy.

Corrected for the other lanes the draft named: conspecter (conspecter.md, 4113 B), memory-manager (memory-manager.md, 2058 B) and analyzer (analyzer.md, 3137 B) already have their own body files. Their `orchestratorPrompt` strings are compressed duplicates of those bodies, so they can be reduced to routing lines without any body move.

Corrected omission: researcher was missing from the draft table and from this defect. It owns `researcher.md` (6629 B) AND the second-largest `orchestratorPrompt` (3442 B / 22 lines), so it is the biggest pure duplication after openspec-plan.

Out-of-scope observation: designer, observer and code-navigator have no body file, no `prompt` field and no `orchestratorPrompt`. Their existing instruction surface is the DELEGATION DIRECTORY one-liner. Nothing to trim; whether they need bodies is a separate question and is not part of this ticket.

## Defect 3 - double routing costs ~23.2 KiB per orchestrator session (draft said ~56 KB; corrected)

`orchestrator.md` already contains a compact `## DELEGATION DIRECTORY` listing all 13 subagents (lines 44-58). OMO additionally injects the per-agent `orchestratorPrompt` strings into the live orchestrator system prompt.

Measured, not estimated:

- all 9 `orchestratorPrompt` strings together: 23792 B decoded = 23.2 KiB (24063 B as escaped JSON source);
- hoisted layer: orchestrator.md 6296 B + orchestrator_append.md 32657 B = 38953 B = 38.0 KiB;
- combined orchestrator-layer text: 62745 B = 61.3 KiB.

The draft's "roughly 56 KB of orchestratorPrompt text" is not reproducible from the working tree; no combination of the measured layers yields 56 KB. This body supersedes that figure; the frontmatter title still carries the original wording because `scripts/tickets update` cannot rewrite titles, and hand-editing the CLI-created ticket is not allowed.

Largest routing strings: openspec-plan 8561 B, reviewer 4268 B, researcher 3442 B, architector 3055 B, analyzer 1819 B. The bottom four (conspecter 1061, memory-manager 672, ai-specialist 492, ai-auditor 422) are already close to routing-only.

Drift-gate visibility: confirmed that `scripts/check-orchestrator-prompt-drift.sh` never reads `agents.*.orchestratorPrompt`. Precision note - the script is not solely a reader of the 58-line file: it also asserts that the `mimo-balanced` and `openai-first-cost-balanced` presets carry no inline `orchestrator.prompt` (header comment, PRESETS at script:71). So the ungated layer is specifically the `agents` block `orchestratorPrompt` strings, not all appended text.

## Defect 4 - minor version debt

Partially confirmed with one addition. Stale `2.2.19` references:

- `REFERENCE-ONLY.md:6` and `REFERENCE-ONLY.md:20`;
- `analyzer_append.md:8`;
- `coder.md:2`;
- ADDED: `.opencode/opencode.jsonc:177` (comment describing the orchestrator plugin pin).

Runtime pin confirmed: `.opencode/opencode.jsonc:674` lists `oh-my-opencode-slim@3.0.7`.

`orchestrator_append.md` references confirmed: `registry.jsonl` (lines 184, 197, 208), `scripts/lane-resume` (line 279), `messages.jsonl` (line 293). Per the draft these are removed by Group 6 (B2) of the current migration and are NOT part of this ticket.

## Corrections applied to the draft (explicit)

1. Defect 2 lane set: conspecter, memory-manager and analyzer already have body files under `.opencode/agents/` - no body move needed for them, only routing-line reduction.
2. Added researcher to the inventory and to the duplication list (body file 6629 B, routing string 3442 B).
3. ai-specialist/ai-auditor row: the jsonc `prompt` field exists for ai-specialist only (2991 B at jsonc:277); ai-auditor has no `prompt` field and its body is `.opencode/agents/ai-auditor.md`.
4. Defect 3 size: 56 KB is unreproducible; measured total is 23.2 KiB for the 9 routing strings (61.3 KiB for the whole orchestrator layer).
5. Defect 4: added `.opencode/opencode.jsonc:177` to the stale-version list.
6. Defect 1 wording: narrowed to the missing `## RE-REVIEW MODE` section, since `reviewer.md:37` already carries re-review semantics.
7. Defect 3 gate wording: narrowed to the `agents` `orchestratorPrompt` layer, since the drift script also has an inline-preset guard.
8. Added designer / observer / code-navigator as an explicit no-body, nothing-to-trim observation.

## Proposed remediation

1. Merge the missing sections (`RE-REVIEW MODE`, `FRESH-CONTEXT EVALUATION`, `VERIFICATION EVIDENCE`) into `reviewer.md` and delete the stale `git blame` / CODEOWNERS line from the `reviewer` `orchestratorPrompt`. Decide explicitly whether `Falsification` supersedes `VERIFICATION EVIDENCE` rather than carrying both.
2. Move the two bodies that exist only in `orchestratorPrompt` (architector, openspec-plan) into their own per-lane files first. For conspecter, memory-manager, analyzer, researcher and ai-specialist the body already exists - reduce those `orchestratorPrompt` strings to 2-3 routing lines directly.
3. Compress all `orchestratorPrompt` strings to routing-only content, so the orchestrator's DELEGATION DIRECTORY is the single routing table.
4. Correct the stale `2.2.19` references to `3.0.7`, including `.opencode/opencode.jsonc:177`.
5. Extend `scripts/check-orchestrator-prompt-drift.sh` to cover the `agents.*.orchestratorPrompt` layer, not just the hoisted file plus the inline-preset guard - otherwise this entire class of drift stays invisible. Reuse the existing hermetic fixture pattern: `SLIM_JSONC` / `ORCH_PROMPT_MD` / `PRESETS` env overrides and `scripts/__tests__/check-orchestrator-prompt-drift.bats`.

## Constraints

- Do NOT start this work during Group 6 of the V2 migration; the prompt files are touched by B2 and concurrent edits would blur the commit.
- Any prompt-body move must be behavior-preserving for the affected lane: the lane's effective instructions after the move must equal what it received before, apart from the deliberate reviewer merge.
- Body moves must preserve the output-contract markers enforced by `scripts/validate-output-contracts.sh` (`<!-- ANALYZER-OUTPUT-CONTRACT` in `.opencode/agents/analyzer.md`, `<!-- CONSPECTER-OUTPUT-CONTRACT` in `.opencode/agents/conspecter.md`).
- `make test-config` must stay green; it covers the drift gate and the agent-name lockstep contract.
