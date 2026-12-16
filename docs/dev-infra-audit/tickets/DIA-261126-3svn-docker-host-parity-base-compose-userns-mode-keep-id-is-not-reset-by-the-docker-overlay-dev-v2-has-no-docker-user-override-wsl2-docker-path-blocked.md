# DIA-261126-3svn - docker-host-parity: base compose userns_mode keep-id is not reset by the docker overlay, dev-v2 has no docker user override, WSL2 docker path blocked

---

id: DIA-261126-3svn
title: "docker-host-parity: base compose userns_mode keep-id is not reset by the docker overlay, dev-v2 has no docker user override, WSL2 docker path blocked"
area: docker
severity: Major
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-26
source: inventory
date: 2026-11-26
created: 2026-11-26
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

- commits 350ba9c6 afa032d3 0cb0744f; compose Docker parity; dead PUBLISHING_PORT removed; down -v comment clarity; V1 prose residue cleanup; check-compose-config bats pass; make test-config exit 0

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
