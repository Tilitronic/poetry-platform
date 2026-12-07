# DIA-261119-ud0v - S3.1-3.2 (group 4): delete needs-input tier; repair pre-push hook, bats, and batch-D manifest

---

id: DIA-261119-ud0v
title: "S3.1-3.2 (group 4): delete needs-input tier; repair pre-push hook, bats, and batch-D manifest"
area: scripts
severity: Medium
status: CLOSED
blocked_by: [DIA-261119-kq8x] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "DEVELOPER WAIVER 2026-12-07 (campaign DIA-261112-exon): the blocked_by edge is overridden for the dead-V1 needs-input deletion set because deleting dead modules does not depend on the probe matrix that blocker owns; bash-write-gate and the live permission-ask watchdog are hard-retained and untouched" # free-text: developer signal + reason; empty = no override
discovered: 2026-11-19
source: inventory
date: 2026-11-19
created: 2026-11-19
updated: 2026-12-07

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

- [x] V1 needs-input tier deleted: .opencode/plugins/needs-input-observer.ts and lib/permission-fast-resolve.ts removed (db4d934e); only the live permission-ask-watchdog.ts remains.
- [x] All six V1 suites deleted with the tier (65 tests across dia189, fast-resolve, per-permission-rows, platform-gate, reload-dedup, ticker-expiry).
- [x] Pre-push hook repaired: the host-local bun toast leg is gone from scripts/verify-pre-push.sh, so a deleted suite can no longer hard-fail every push.
- [x] Coupled assertions repointed to what the hook now does (scripts/**tests**/verify-pre-push.bats); the dead fake-bun fixture is removed.
- [x] Batch-D S7 manifest entry dropped (scripts/**tests**/batch-d-infra.test.mjs).
- [x] Stale comment and doc references to the deleted modules cleared in delegation-observer.ts, lib/errors.ts, inventory.md and opencode-infrastructure.md.
- [x] Hard-retained files untouched: lib/bash-write-gate.ts and permission-ask-watchdog.ts.
- [x] Four gates green at 3b8387c6: make test-config, make test-shell, bun test, tsc --noEmit.
- [x] Phase 5 runtime proof: five plugins load clean on run=be13b533 with zero PluginModule.LoadError in that run.
- [x] blocked_by left exactly as-is; the developer waiver is recorded in frontmatter gate_override and the Updates block.

## Fix

Closed 2026-12-07 (campaign DIA-261112-exon, group 4). The 2026-12-04 inspection that stood here is superseded; git history keeps it. The deletion set landed in db4d934e, with two follow-up commits clearing its residue.

Deleted in db4d934e (refactor(plugins): delete the V1 needs-input tier and repair its coupled gates):

- .opencode/plugins/needs-input-observer.ts (1671 lines) and .opencode/plugins/lib/permission-fast-resolve.ts (216 lines, whose only importer was that plugin).
- Six suites under .opencode/plugins/**tests**/ (65 tests: dia189 32, fast-resolve 8, per-permission-rows 7, platform-gate 5, reload-dedup 5, ticker-expiry 8).
- The host-local bun toast leg in scripts/verify-pre-push.sh. Under `set -e` it hard-failed EVERY push once its suite was gone.
- The coupled assertions in scripts/**tests**/verify-pre-push.bats (static pin, green path, in-container log assertion, dead fake-bun fixture) and the batch-D S7 manifest entry in scripts/**tests**/batch-d-infra.test.mjs.
- Stale comment references in delegation-observer.ts (3 sites) and lib/errors.ts, plus the two stale docs (docs/dev-infra-audit/inventory.md, docs/dev-infra-audit/opencode-infrastructure.md).

Residue cleared in follow-ups:

- 1740bf9c (docs(infra)): the Gate B comment in scripts/validate-plugin-structure.sh that still placed appendMessageRow's seam in the deleted lib/permission-fast-resolve.ts, and the three-plugin count in opencode-infrastructure.md.
- 3b8387c6 (fix(infra)): dropped the dead `export OPENCODE_UNATTENDED=1` from scripts/overnight.sh (its only reader was the deleted fast-resolve module) and repointed overnight.bats test 12 to what the launcher now owes the child, as an anti-resurrection assertion; widened the verify-pre-push absence pin so any bun spelling re-adds a host-local leg only as a red test.

Hard-retained and untouched per the developer waiver: .opencode/plugins/lib/bash-write-gate.ts and .opencode/plugins/permission-ask-watchdog.ts. blocked_by is unchanged by design; the waiver lives in frontmatter gate_override and the Updates block.

## Re-verify

2026-12-07 (campaign DIA-261112-exon). Verified at HEAD 3b8387c6 on branch migration/DIA-261112-exon, working tree clean.

Gate codes captured at 3b8387c6 (one figure corrected at HEAD 18efb0bd, marked inline):

- make test-config: exit 0 - 55 PASS / 0 FAIL, node subtests 123 pass / 0 fail (re-measured at HEAD 18efb0bd: batch-d-infra 65, routing-order-gate 40, envelope-gate 5, destination-policy 7, tripwire-classifier 6; the 138 figure from the parent-commit session report does not reproduce and is retired), final line `validate-plugin-structure.sh: all structural gates PASS`
- make test-shell: exit 0 - TAP plan `1..745`, ok 745, not ok 0
- bun test (cwd .opencode/plugins): exit 0 - `333 pass`, `0 fail`, `493 expect()`, `Ran 333 tests across 21 files`
- npx tsc --noEmit -p .opencode/plugins/tsconfig.json: exit 0 - 0 diagnostics, 0 bytes output

Phase 5 runtime proof (live daemon, run=be13b533, start 2026-12-07T17:37:42Z):

- 17:37:42.869Z..872Z: all five plugins loaded clean - delegation-observer.ts, permission-ask-watchdog.ts, oh-my-opencode-slim@3.0.7, @dietrichgebert/ponytail, envsitter-guard@0.1.1.
- run=be13b533 spans 92 log lines (window 2026-12-07T17:37:28.081Z..17:42:41.498Z) with ZERO `failed to load plugin` / PluginModule.LoadError lines, including every line at and after 17:37:42Z.
- The 11 historical WARN lines belong to an older run: run=c0ce3e73, all 11 targeting /workspace/.opencode/plugins/needs-input-observer.ts, last at 16:17:22.890Z. That file is deleted in db4d934e, so those WARNs are pre-deletion history and cannot recur on the current tree.
- bash scripts/check-stack-ready.sh -> STACK_READY.

Criteria correction (recorded, not papered over):

The original Phase 5 checklist expected explore/general/build/plan/scout to be ABSENT from `opencode debug agents`. They are PRESENT. The enumeration lists all built-ins regardless of the `disabled: true` flags at .opencode/opencode.jsonc:157,160,168,171,174, and that was confirmed on run=be13b533. The four that are absent (oracle, fixer, explorer, librarian) are OMO aliases that never register at all.

Builtin containment is therefore proven STATICALLY - scripts/test-builtin-containment.sh, run inside `make test-config` (55 PASS / 0 FAIL), plus the disabled flags above - and NOT by agent enumeration. A future reader must not cite the `debug agents` listing as the proof.

Likewise the `/api/skill?directory=/workspace` probe returned the daemon's own project (/home/dev, 3 built-in skills) because the endpoint ignores the directory parameter. Skill loading is instead evidenced by the absent `skills` key in the resolved config plus the live session's skill surface.

Developer ACCEPTED this corrected criteria set on 2026-12-07 (variant A).

## Updates

- 2026-12-04 A5 leftovers found in the V2 port review:
  permission-fast-resolve.ts is imported only by the plugin slated for deletion
  here, and the delegation-observer file still carries stale pre-port line
  references (~line 3156 / ~line 3193 in a 2017-line file) and stale
  `session.error` naming where V2 emits session.execution.failed. Delete and
  refresh together with this ticket.
- 2026-12-07 DEVELOPER WAIVER (campaign DIA-261112-exon, group 4). The
  blocked_by edge (DIA-261119-kq8x) is formally OPEN and is NOT closed here:
  the developer explicitly overrode it for this deletion set, on the grounds
  that deleting dead V1 modules does not depend on the probe matrix that
  blocker owns. The override is recorded in frontmatter gate_override; the
  blocked_by list is deliberately left unchanged so the open edge stays
  visible. Two hard constraints travel with the waiver and both files are
  UNTOUCHED by this commit: `.opencode/plugins/lib/bash-write-gate.ts` (bash
  write gate) and `.opencode/plugins/permission-ask-watchdog.ts` (the live
  permission ask watchdog that replaces the deleted tier). The remaining
  blocked_by edges stay open by design. Status stays OPEN - closing is a
  later bookkeeping step, not part of this commit.
  Deletion set landed: needs-input-observer.ts, lib/permission-fast-resolve.ts,
  the six needs-input-observer.\* suites, the pre-push toast leg, the coupled
  bats assertions, the batch-D S7 manifest entry, the stale comment references
  in delegation-observer.ts and lib/errors.ts, and the two stale docs
  (inventory.md, opencode-infrastructure.md).
