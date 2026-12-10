# Gate record: DIA-261110-03hs - tool-coverage audit warns on disabled built-in agents

Ticket: DIA-261110-03hs
Source: ai-specialist (read-only section 2.5 gate, 2026-12-10)

## Verified findings (Tier-1: file:line in this repo)

- Emitter: `scripts/audit-agent-tool-coverage.sh:473,476` (the `crossref.py` heredoc), invoked by `make test-config` at `Makefile:309`. The `{line}` in the warning is the static JSONC parse line of the agent key.
- The predicate has NO awareness of `disabled` (zero occurrences of that string in the script). Coverage is `covered = global_tools | agent-mentioned-actions` (script line 465); any census tool outside `covered` emits a per-tool WARN (line 476). A deliberate deny counts as coverage (script lines 160-191).
- All five disabled built-ins carry the byte-identical entry `{"disabled": true}` with no permissions key: `explore` line 216, `general` line 219, `build` line 229, `plan` line 232, `scout` line 235 of `.opencode/opencode.jsonc`. Their parsed coverage is identical, so the audit cannot warn for `scout` while staying silent for the other four: every disabled built-in emits the same rows.
- Why the observed line is 235: `perm_key` falls back to the V1 spelling `permission` (script lines 251-255), which occurs nowhere in the config, so `perm_line = -1` and the warning cites the agent key line (script line 272).
- Rejected fix (Variant B): adding a wildcard deny to `scout` moves it to the blanket branch (script lines 458-464) and yields exactly ONE `blanket permission=deny` WARN, so 14 rows become 1, not 0. It is also inert at dispatch: a `disabled: true` agent cannot be dispatched and is removed from the runtime agent list (`.opencode/scripts/lib/jsonc-parse.js:614-619` skips disabled agents; the probe comment at lines 224-227 of `.opencode/opencode.jsonc` records that `agents.scout.disabled: true` removes it from `opencode debug agents`).
- Tier-2: https://opencode.ai/docs/permissions/ (fetched 2026-12-10) - wildcard `{action:"*", resource:"*"}` rules are legal; the built-in base policy is exactly that allow rule.
- Test pins: `scripts/__tests__/audit-agent-tool-coverage.bats` asserts only on synthetic trees and `AUDIT_TOOL_CENSUS_FILE` stubs - no `scout` match and no live warning-count assertion. `scripts/test-builtin-containment.sh:93,129-135` pins `disabled:scout:True`, which an audit-side skip does not disturb. No validator rejects a wildcard deny (`--v1-keys` rejects only V1 action names; `--doc-drift` skips disabled agents).

## Decision (EBDV, developer-approved 2026-12-10)

- Chosen: Variant A - teach the audit's static parser to skip entries carrying a literal `"disabled": true`, so the warning matches the runtime's own model. Rejected: Variant B (config wildcard deny, does not silence the rows), Variant C (status quo noise).
- Fail-closed duty: the skip must key on the literal `disabled: true` value, never on the mere absence of a permissions block, so a live agent that lost its rules is still audited.

## Trust note and open evidence gaps

- The research lane had no shell, so the census universe and the exact tool IDs were reasoned from code, not observed. The empirical warning distribution is captured separately by the gate lane.
- Trust-model limit shared with every gate record: this proves a qualifying record exists on disk, not that the research was sound.

## Outcome

- Variant A landed in commit `fix(scripts): skip disabled agents in the tool-coverage audit (W4-B0)` (this file ships inside that commit, so the hash is read from git log): the parser skips entries whose `disabled` value is literally `true`, keyed on the VALUE only (never on an absent permission block, so a live agent that lost its rules still FAILs); live config warnings 340 -> 245, agents audited 19 -> 14, zero rows for explore/general/build/plan/scout, `make test-config` and `make test-shell` both exit 0.
