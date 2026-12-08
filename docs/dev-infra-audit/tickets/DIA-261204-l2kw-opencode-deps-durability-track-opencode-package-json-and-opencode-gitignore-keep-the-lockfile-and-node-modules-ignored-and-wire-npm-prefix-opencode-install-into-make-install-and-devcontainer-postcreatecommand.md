# DIA-261204-l2kw - opencode deps durability: track .opencode/package.json and .opencode/.gitignore, keep the lockfile and node_modules ignored, and wire npm --prefix .opencode install into make install and devcontainer postCreateCommand

---

id: DIA-261204-l2kw
title: "opencode deps durability: track .opencode/package.json and .opencode/.gitignore, keep the lockfile and node_modules ignored, and wire npm --prefix .opencode install into make install and devcontainer postCreateCommand"
area: scripts
severity: Medium
status: OPEN
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-04
source: inventory
date: 2026-12-04
created: 2026-12-04
updated: 2026-12-08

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

<To be filled at creation time: what is wrong / what to build, with exact
files and line references where known.>

## Verification

<Acceptance criteria as checkboxes - how to prove the ticket is done.>

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.

## UPDATE (2026-12-08) - BEFORE-state evidence for the fetch-source V2 port

Read-only probe at HEAD bec4e9e8 in the dev container (poetry-dev-v2): no
config, plugin or state mutation; the command behind each line is named.

- `opencode debug agents` -> 22 agents resolved; FETCH_SOURCE_IN_RESOLVED_SURFACE:
  NO. That subcommand exists on this daemon; the older `opencode debug agent
researcher` spelling in the findings record does not (`ERROR Unknown
subcommand "agent"`) and has been corrected there (body only).
- The same probe resolves 23 fetch-source permission entries across all 22
  agents: every agent carries `{action: "fetch-source", resource: "*"}` with
  effect `deny` (the global flat key at .opencode/opencode.jsonc:38), and
  researcher appends a second entry with effect `allow` (:477) - deny then
  allow on every lane. NOTE: the dispatch brief quoted 101 entries; the
  resolved map measures 23. The count is not load-bearing; the deny/allow
  pair on all agents is.
- The same probe emits NO `tools` key for any agent (top-level keys: color,
  description, hidden, id, mode, model, name, permissions, request, system),
  so no resolved tool registry can be obtained from the CLI. Registration
  therefore cannot be proven from `opencode debug` alone.
- `git show HEAD:.opencode/tools/fetch-source.ts` -> `export default tool({`
  at line 127: the tool was V1-shaped, in a directory the 2.3.2 loader never
  scans. Permission keys named a tool nothing registered.
- `git grep -c "tool.transform" HEAD -- .opencode/plugins` -> zero matches:
  nothing registered a tool through the V2 transform before this port.

## Status decision: OPEN (not closed)

The ticket's own subject is untouched here: track `.opencode/package.json`
and `.opencode/.gitignore`, keep the lockfile and node_modules ignored, and
wire `npm --prefix .opencode install` into `make install` and the devcontainer
postCreateCommand. The fetch-source V2 port (plugin-side registration in
.opencode/plugins/fetch-source-tool.ts, retirement of
.opencode/tools/fetch-source.ts) landed as the prerequisite slice; the
`@opencode-ai/plugin` drop in .opencode/package.json is NOT durable until the
tracking work above lands, because that manifest is untracked.

## UPDATE (2026-12-08) - placement ruling, live registration proof, accepted review residuals

### 1. Architectural ruling - dedicated plugin file, not the governance hub

The fetch-source registration lives in a DEDICATED plugin file
(.opencode/plugins/fetch-source-tool.ts) and is NOT folded into the
governance-hub plugin. Developer ruling, 2026-12-08:

- the separation isolates hot-reload risk from the gate hub;
- it keeps the Gate A retained-module manifest at exactly six modules.

The earlier single-plugin consolidation item in the migration spec concerned
merging three V1 observer plugins and does not apply to a new capability
registration.

Provenance, stated honestly: the orchestrator raised this choice while the
developer was unavailable, and it was subsequently blessed by the developer.
It is recorded here as a developer ruling made after the fact, not as a
pre-approved design decision.

### 2. Registration proof - REGISTERED and VISIBLE to the researcher lane

This replaces the earlier UNPROVEN verdict. Evidence: a read-only live lane (a
researcher subagent on this daemon) inspected its OWN tool declarations and
reported:

- the tool name is `fetch-source`, with a hyphen and no underscore variant;
- the input spec is JSON Schema style (type object, properties, required
  array, minLength keyword) rather than a Zod-style argument map;
- the fields `url` (string) and `output_path` (string) are both required;
- the description opens with the researcher-lane purpose and names a FOUR-tier
  fallback chain plus atomic publish via temp sibling and rename;
- the tool is permitted in that lane, while bash and task are denied there.

What this proves: the tool is REGISTERED and VISIBLE to its intended lane.

What this does NOT prove: a successful end-to-end invocation with a real URL.
No network call and no disk write was attempted, so that residual stays open.

### 3. Review residuals - accepted and named so they do not rot

- A sub-assertion in the new unit test cannot fail for its stated reason: the
  harness tool map is keyed by tool name, so the entry asserts a name rather
  than a registration count, and the harness dispose is a no-op. The
  load-bearing disposal assertion does fire, so the takeover seam is genuinely
  covered. Accepted as a documented residual rather than a cycle-2 fix.
- If two setups OVERLAP across the async registration call, one Registration
  can be orphaned. This hole is inherited verbatim from the in-repo precedent
  the fix copies, and it is strictly better than the pre-fix behaviour (no
  disposal at all). It was not introduced by the fix.

### 4. Status - stays OPEN; remainder restated

The ticket's own subject is still untouched: track .opencode/package.json and
.opencode/.gitignore, keep the lockfile and node_modules ignored, and wire the
package install (`npm --prefix .opencode install`) into the install target and
the devcontainer postCreateCommand. This update records evidence only; it does
not close the ticket.
