# DIA-261203-qw3j - Ponytail skill and AGENTS.md section 5.1 disagree on the shortcut-marker prefix, so markers written from the skill are never harvested

---

id: DIA-261203-qw3j
title: "Ponytail skill and AGENTS.md section 5.1 disagree on the shortcut-marker prefix, so markers written from the skill are never harvested"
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
evidence:

- commits 56d24696 2db1b6dc 214c3dd2; scripts/tickets evidence/rollup fixes; budget-gate merge fail-closed fix; PONYTAIL-DEBT refresh; tickets and budget-gate bats pass; make test-config exit 0

---

## Description

Two active instructions disagree about the same convention, and the disagreement is silent.

- The Ponytail skill text, injected into a session whenever ponytail mode is active, specifies the marker as `shortcut: <the limit>, <when to upgrade>`. Verified source: the external npm plugin `@dietrichgebert/ponytail@latest`, `skills/ponytail/SKILL.md:42`, resolved from the OpenCode plugin cache (`~/.cache/opencode/npm/@dietrichgebert/ponytail@latest/...`), declared in the project plugin array at `.opencode/opencode.jsonc:679`. The skill text is NOT vendored in this repo.
- `AGENTS.md` section 5.1 (`AGENTS.md:142-164`) specifies `ponytail: <ceiling>, <upgrade path>` (`AGENTS.md:158`) and states that `/ponytail-debt` harvests markers into `docs/PONYTAIL-DEBT.md` (`AGENTS.md:164`).
- Marker counts in the live tree (grep for the literal string, excluding `.worktrees/`, `.scratch/`, `node_modules`, `.pnpm-store/`): `ponytail:` = 7 occurrences across 6 files, all under `scripts/`; live `shortcut:` markers = 0.

Consequence: an agent that follows its active skill instructions literally writes a marker the harvester never sees. The debt ledger silently under-reports, and the marker's entire purpose - being findable when its upgrade trigger fires - is defeated without any error.

## Observed occurrence

During Group 6 (DIA-261112-exon), a fix lane wrote a `shortcut:` marker into a V1
plugin file, following the skill verbatim. The two-axis reviewer flagged it as
non-conformant because AGENTS.md and the harvester use `ponytail:`. That is the
conflict surfacing, not an agent mistake; the marked file was subsequently deleted
with the V1 plugin surface, so no live marker carries the wrong prefix today.

## Spot-check corrections (applied at ticket creation, 2026-12-03)

1. "None uses `shortcut:`" is true for live markers but not for the whole tree. `shortcut:` still appears in two historical diff lines (`.opencode/session/envelopes/group6-fix-fbd6e134.md:606` as an added line, `.opencode/session/envelopes/group6-cycle2-d3a59826.md:265` as a removed line), and in vendored dependency files under `.pnpm-store/`. Counts: live `ponytail:` markers 7 across 6 files; live `shortcut:` markers 0.
2. The "First thing to determine" question below is answered: the skill text is not vendored here. It comes from `@dietrichgebert/ponytail@latest` (`skills/ponytail/SKILL.md:42`), declared at `.opencode/opencode.jsonc:679`. A repo-internal edit is therefore not possible without an override or an upstream change.
3. The V1 marker that was rewritten to `ponytail:` no longer exists: its file was deleted with the V1 plugin surface, so no live marker needs reconciling (the envelope diff at `.opencode/session/envelopes/group6-cycle2-d3a59826.md:265-266` records the historical change).

## Options

1. Align the skill to `ponytail:` (per the repo standard, which is the harvester's contract). Smallest change, no harvester edit, no marker migration - but the skill text is upstream, so this needs an upstream change, a local override, or a repo note that supersedes it.
2. Teach the harvester to accept both prefixes and document the alias. Preserves both instructions but institutionalises two names for one thing.
3. Change AGENTS.md to `shortcut:` and migrate every existing marker plus the harvester. Largest change, and it makes the repo standard follow the plugin rather than the other way round.

Recommendation: option 1. The repo standard should win because the harvester is what gives the marker value; a convention the tooling does not read is decoration.

## First thing to determine

Answered at creation (kept for the record): the skill text is NOT vendored in this repo. It is contributed by the external npm plugin `@dietrichgebert/ponytail@latest`; the project declares it at `.opencode/opencode.jsonc:679`. The fix therefore needs one of: a local override of the skill instruction, an upstream issue/PR in the plugin, or an explicit repo-level note that `ponytail:` supersedes the skill's `shortcut:` wording. Determine which before choosing the mechanism.

## Verification

- [ ] One prefix, stated identically in AGENTS.md section 5.1 and in the skill text an agent actually receives.
- [ ] The harvester and `/ponytail-debt` read that one prefix.
- [ ] A lint or grep gate fails when the other prefix appears, so the drift cannot silently return.
- [x] The historical `shortcut:` marker was reconciled - rewritten to `ponytail:` under DIA-261112-exon, then deleted with its V1 file, so no live marker carries the wrong prefix.

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.

## UPDATE (2026-12-09 V2 retarget)

Removed from the premise: the `needs-input-observer.ts` example (the file that
carried the observed `shortcut:` marker) and the marker counts that included it.
The file was deleted with the V1 plugin surface, so the example cannot be
reproduced; the live tree now has 7 `ponytail:` markers across 6 files, all under
`scripts/`, and 0 `shortcut:` markers.

Live remainder: the prefix collision itself is unchanged - the external
`@dietrichgebert/ponytail@latest` skill still specifies `shortcut:` while
AGENTS.md section 5.1 and `/ponytail-debt` harvest `ponytail:`, so a marker
written from the skill text is still invisible to the harvester.
