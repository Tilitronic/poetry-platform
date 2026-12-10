# DIA-261210-t1f1 - Commit the Wave 4 Phase 4B memory persistence and validate the memory shelf

---

id: DIA-261210-t1f1
title: "Commit the Wave 4 Phase 4B memory persistence and validate the memory shelf"
area: docs
severity: Medium
status: CLOSED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: ""
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-10
source: inventory
date: 2026-12-10
created: 2026-12-10
updated: 2026-12-10

# --- Session Attribution (v2 schema, optional) ---

session_id: ""
lane_id: ""
agent: ""
model: ""
parent_session_id: ""
attempts: 0
lease_expires_at: "" # ISO-8601; set on DISPATCHED, cleared on COMPLETE
files_touched: [".opencode/memory/lessons.md", ".opencode/memory/repo.md", "docs/dev-infra-audit/tickets/DIA-261210-t1f1-commit-the-wave-4-phase-4b-memory-persistence-and-validate-the-memory-shelf.md", "docs/dev-infra-audit/tickets/README.md"]
artifacts: ["commit docs(memory): persist the Wave 4 Phase 4B lessons (W4-J)", ".opencode/memory/lessons.md: L20261210-exon-001..006 (six lessons)", ".opencode/memory/repo.md: three navigational facts (tickets dir vs format gate, rollup count-only behaviour, host-bound gates)"]
evidence: ["bash scripts/validate-memory-shelf.sh -> exit 0 -> 'ok: /workspace/scripts/../.opencode/memory-shelf.yaml (shelf shape matches scripts/schemas/memory-shelf.schema.json)', '1 passed, 0 failed'; 9 warn lines are unregistered knowledge/ artifacts, all pre-existing", "LC_ALL=C grep -nP '[^\\x00-\\x7F]' on both memory files -> 48 hits (44 in lessons.md, 4 in repo.md), every one pre-existing: the last hit is lessons.md:3041 and repo.md:65, while the appended regions start at lessons.md:3770 and repo.md:529, so the appended ranges carry zero non-ASCII bytes", "scripts/tickets rollup -> README severity/status counts recomputed (OPEN 80 -> 79, CLOSED 297 -> 298 after this closure)", "scripts/tickets rollup --check -> exit 0 ('counts already match - README unchanged'); only the two pre-existing row-order warnings"]

---

## Description

The memory lane persisted nine Wave 4 Phase 4B lessons (six `L20261210-exon-NNN`
entries in `.opencode/memory/lessons.md` plus three navigational facts in
`.opencode/memory/repo.md`) but had shell denied, so neither the shelf validator
nor the commit could run from that lane. This ticket carries the
`scripts/validate-memory-shelf.sh` run (exit 0 required), the ASCII check on the
appended regions, and the commit of the persisted memory.

## Verification

- [x] `bash scripts/validate-memory-shelf.sh` exits 0.
- [x] The appended `.opencode/memory/` entries are ASCII-only.
- [x] The memory files are committed.
- [x] The ticket ledger rollup stays consistent
      (`scripts/tickets rollup --check` exits 0).

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.

## UPDATE 2026-12-10 W4-J (closure)

Shelf validation, ASCII check and commit of the nine Wave 4 Phase 4B memory
entries the memory lane wrote but could not validate or commit.

Validator: `bash scripts/validate-memory-shelf.sh` -> exit 0,
`ok: /workspace/scripts/../.opencode/memory-shelf.yaml (shelf shape matches
scripts/schemas/memory-shelf.schema.json)`, `1 passed, 0 failed`. The nine
`warn:` lines are `knowledge/` artifacts absent from `shelf.adrs`; all nine
predate this ticket and none touch `.opencode/memory/`. No fix was required -
nothing was renamed and no entry was reshaped.

ASCII: `LC_ALL=C grep -nP '[^\x00-\x7F]' .opencode/memory/lessons.md
.opencode/memory/repo.md` -> 48 hits, all pre-existing (last hit
`lessons.md:3041`, `repo.md:65`). The appended regions begin at
`lessons.md:3770` and `repo.md:529` and contain zero non-ASCII bytes, so
nothing in this ticket's diff needed repair.

Commit: `docs(memory): persist the Wave 4 Phase 4B lessons (W4-J)` - this
closure commit carries the ticket, so its hash is not self-recordable; read it
with `git log -1 --format=%h -- .opencode/memory/lessons.md`. Files in the
commit:

- `.opencode/memory/lessons.md` (+41 lines: `L20261210-exon-001` .. `-006`)
- `.opencode/memory/repo.md` (+28 lines: three navigational facts)
- `docs/dev-infra-audit/tickets/DIA-261210-t1f1-commit-the-wave-4-phase-4b-memory-persistence-and-validate-the-memory-shelf.md`
- `docs/dev-infra-audit/tickets/README.md` (rollup counts + this ticket's row)

Ledger: `scripts/tickets rollup` recomputed the count tables, then
`scripts/tickets rollup --check` -> exit 0 (`counts already match - README
unchanged`), with only the two pre-existing row-order warnings. The index row's
`scripts` -> `docs` area cell and `OPEN` -> `CLOSED` status cell were flipped by
hand because the rollup only recomputes counts (see `repo.md`, 2026-12-10) -
the same practice used for the two earlier rows in this batch.
