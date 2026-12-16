# DIA-186 - overnight AFK permission allow-list gaps: TUI permission prompts defeat autonomous mode

<!-- FILED 2026-08-15 (docs lane, coder agent). Planning/defect ticket - no
     implementation performed yet. An ai-specialist audit lane is dispatched
     separately and will feed findings into the disposition. -->

---

id: DIA-186
title: "overnight AFK permission allow-list gaps: TUI permission prompts defeat autonomous mode"
area: opencode-config
severity: Medium
status: OPEN
blocked_by: [] # no blockers
parent_epic: ""

# DIA-104 grilling-gate markers (ai--7 validated design): fill at creation time

# with the defaults below (absent = legacy/skipped, grandfather precedent).

gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-08-15
source: developer-report
date: 2026-08-15
created: 2026-08-15
updated: 2026-12-16

# --- Session Attribution (v2 schema, optional) ---

session_id: "ses_ffd17d2f9ffeJWz78uPpwPV7w2" # filing lane (docs, coder agent)
lane_id: "docs"
agent: "coder"
model: "opencode-go/deepseek-v4-flash"
parent_session_id: "ses_ffd75c86bffeO5sZkgqbTf2y3y" # orchestrator session (filing dispatch context)
attempts: 0
lease_expires_at: ""
files_touched: [docs/dev-infra-audit/tickets/DIA-186-overnight-permission-prompt-gaps.md, docs/dev-infra-audit/tickets/README.md]
artifacts: []
evidence: []

---

## Description

**Observed symptom (developer report, 2026-08-15):** during the overnight
AFK campaign (4 parallel coder lanes in worktrees - DIA-177 / DIA-180 /
DIA-181 / DIA-182), "multiple permission requests" appeared in the opencode
TUI, defeating overnight autonomy (nobody is at the keyboard, so each
permission ask stalls the lane until a human answers or the DIA-098 R3
watchdog auto-rejects after the 5-minute timeout).

The four overnight coder sessions (evidence):

- `ses_ffd2b0365ffe5Dh2PJTXgvaoZT` (DIA-177 worktree lane)
- `ses_ffd2ae81effe6krK05vapSYejJ` (DIA-180 worktree lane)
- `ses_ffd2ad276ffeDIt6gEZnFi5Xiw` (DIA-181 worktree lane)
- `ses_ffd2abcc4ffeMmYZX9JahKdmbw` (DIA-182 worktree lane)

**Hypothesis (root-cause direction):** the worktree coder lanes' tool calls
hit permission `ask` boundaries in the coder agent's permission config. The
likely ask-triggering calls, from the overnight worktree pattern:

- `docker compose build` / `docker compose up` (dev-service bring-up)
- `make test-shell` / `make test-config` / `make test-*` (verification gates)
- `git worktree add` / `git worktree remove` / `git commit` / `git push`
- file writes under `.worktrees/*` (the worktree base the batch-D
  dispatch payloads confine lanes to)

Each of these is a WRITE or EXEC-type permission whose pattern is not on the
coder agent's allow-list, so it surfaces as an interactive `ask`.

**Why the gap persists despite DIA-126 CLOSED:** DIA-126 (autonomous
overnight mode: permission allow-list + no-stall guarantees) is CLOSED in
the ledger as of 2026-08-14. Its closure satisfied:

- Direction (a) - expanded READ allow-list for the ORCHESTRATOR profile
  (knowledge/_, .opencode/learnings/_, scripts/_, docs/_, .sdd/_,
  openspec/_, .opencode/skills/\*, etc.).
- Direction (b)+(d) - DIA-098 R3: 5-minute permission-stall watchdog
  (auto-reject via postSessionIdPermissionsPermissionId) + a
  permission_asked_logged audit row per ask.

Neither covers this defect class:

1. DIA-126's profile expansion targeted the orchestrator's READ permissions
   and conspecter/tool-gap closures. The CODER lanes' WRITE/EXEC patterns
   (docker/make/git commands above, writes under .worktrees/\*) were not
   added to the coder agent's allow-list, so they still `ask`.
2. DIA-098 R3 is a STALL guarantee (auto-reject after a 5-minute timeout),
   not a NO-STALL guarantee: the prompt still appears in the TUI and the lane
   still stalls up to 5 minutes per ask before the watchdog fires. The
   developer still sees "multiple permission requests" in the TUI - the exact
   symptom reported.

The allow-list was "hardened" for the overnight pattern, yet prompts still
occurred: this is a REAL observed defect, not a stale-config suspicion.

**Impact:** autonomous overnight windows (no human at the keyboard) are
interrupted by permission asks; lanes stall for minutes per ask even with the
watchdog, and the TUI is polluted with prompt noise. Same class as the
DIA-126 original failure report, but in the worktree-coder WRITE/EXEC
dimension instead of the orchestrator READ dimension.

**Workflow requirement:** the fix routes through the section-10
AI-Devtools Modernization Workflow (gate research -> developer review ->
design -> implement -> validate -> independent review -> register). An
ai-specialist audit lane is dispatched separately; its findings feed the
disposition. DIA-063 section-10 ticket gate satisfied by this ticket.

## Verification

How to reproduce / confirm the defect:

1. **Reproduce (live):** run an overnight-style worktree coder lane - e.g.
   dispatch a coder into a `.worktrees/*` worktree with a payload that
   requires `docker compose build`, `make test-shell`/`make test-config`,
   `git worktree add`, `git commit`, and writes under `.worktrees/*` -
   and observe the TUI for permission `ask` prompts (docker/make/git/bash
   patterns and write paths not on the coder allow-list). With no human at
   the keyboard, each ask stalls the lane until the DIA-098 R3 watchdog
   auto-rejects (default PERMISSION_STALL_TIMEOUT_MINUTES=5).

2. **Confirm from live evidence (post-hoc):** the V1 session journals are gone
   (ADR 16), so the ask history must be reconstructed from committed artifacts
   rather than from logged permission rows:
   - `git log --since=2026-08-15 --until=2026-08-16 --oneline` - the commit
     trail for the overnight window: which of the four lanes landed work and
     which produced only bookkeeping.
   - `make test-shell` -> `scripts/__tests__/overnight.bats` - the S1 oracle
     proves the exported profile still carries all 15 deny rules and the
     approved allow set, and S2 proves the fail-closed shape; a green run shows
     the config gap stays closed.
   - `bash scripts/overnight.sh --help` - the live allow/deny set a lane actually
     receives.

   A green suite while a supervised overnight window still surfaces asks keeps
   this ticket OPEN; no asks in that window is the confirmation.

3. **Config gap check (static):** inspect the coder agent's permission block
   in `.opencode/opencode.jsonc` (and the effective merged config via
   `opencode debug config`) and verify whether `docker compose *`,
   `make test-*`, `git worktree add|remove|commit`, and writes under
   `.worktrees/*` are `allow`-listed or fall through to `ask`/`deny`.

## Verification status 2026-09-22 (implement lane, DIA-186 F2/F3)

- [x] Step 3 static config-gap check: SUPPORTED. `make test-shell` exit 0
      (742 ok, 0 not-ok; overnight suite 11/11 incl. S1 15-rule v2 payload
      proof + S2 fail-closed tests). `make test-config` exit 0 (all structural
      gates PASS). `scripts/validate-changelog.sh` 1 passed, 0 failed.
- [ ] Step 1 live reproduce: NOT SUPPORTED in this lane. Needs a
      human-supervised overnight window with unattended lanes; pending.
- [ ] Step 2 log confirm: NOT SUPPORTED in this lane. Pending the same
      overnight window (grep permission_asked_logged / permission_auto_rejected
      rows after it runs).

## Fix

> Filled 2026-09-22 (implement lane, developer-approved F2 baseline v2 +
> F3 out-of-band approval with comment update).

Profile (`.opencode/opencode-overnight.jsonc`): deny baseline bumped
v1 -> v2 (11 -> 15 rules). The 4 DIA-186 podman mirrors are
`podman volume rm *`, `podman system prune *`, `podman system prune -af*`
(1:1 mirrors of the docker keys, same glob shape, placed after the docker
keys in the baseline block) plus `podman compose down -v`. Rule 12 lives
in the guard-denies section AFTER the allows, not in the baseline block:
it overlaps the `podman compose *` allow, and last-match-wins evaluation
would let the allow win from the baseline position (same reason the git
branch/worktree/push guards sit after the allows). S2 validation is
order-insensitive (presence + "deny"), so rule 12 is still baseline-v2
enforced. Allow-list comment rewritten to the approved set: 19 entries
(docker/podman compose, docker/podman ps, make, git worktree/commit/push/
add/status/diff/log/branch, pnpm, npm, node, prettier) + deny v2.

Launcher (`scripts/overnight.sh`): `OVERNIGHT_DENY_BASELINE` extended with
the same 4 podman keys (that is the v2 bump - the array IS the assertion;
no exact-count check exists to weaken, nothing weakened). Usage text,
echo lines, and header comments moved v1/11 -> v2/15 coherently.

Tests (`scripts/__tests__/overnight.bats`): `OVERNIGHT_BASELINE_RULES`
+4 podman keys (S1 oracle now proves all 15 deny in the exported
payload); `OVERNIGHT_ALLOW_RULES` +2 podman allows (oracle gap from the
prior lane closed); `.slim` -> `.worktrees` assertion (F1); v2 echo/S1
strings updated. No new test cases needed - the subset-presence arrays
extend the existing S1/TUI tests.

Changelog (F4): DIA-186 entry appended via `scripts/changelog-add`,
validated + rendered (159 entries).

Committed as `DIA-186 ...` (profile + launcher + bats + changelog +
this ticket), pre-commit hook enforced (no --no-verify).

## Re-verify

> Filled 2026-09-22. Overnight S2 shape validation re-run against the v2
> payload still pending human/long-run confirmation: the automated S1/S2
> bats proofs pass in-tree (see Verification status above), but an
> end-to-end `scripts/overnight.sh` launch asserting 15/15 deny in a live
> overnight window has not been observed by a human. Status stays OPEN
> until that long-run re-verification completes.

## UPDATE (2026-12-09 V2 retarget)

Removed from the premise: Verification step 2's registry greps
(`permission_asked_logged` / `permission_auto_rejected` rows in
`.opencode/session/registry.jsonl` and `.opencode/session/messages.jsonl`).
Both journals are cancelled by ADR 16 and no V2 telemetry row of that shape is
written, so the post-hoc ask history cannot be reconstructed from logs.

Live remainder: step 2 now uses git history for the overnight window plus the
`overnight.bats` S1/S2 payload proofs and the `scripts/overnight.sh` exported
set; steps 1 and 3 are unchanged, and the long-run supervised-window
confirmation is still the open item. Their `.slim/worktrees/*` references are the
V1 worktree base - the live base is `.worktrees/` (see DIA-260927-vw0o), so read
them as `.worktrees/*`.

## UPDATE (2026-12-16 triage)

Re-checked during the pre-freeze triage and deliberately left OPEN. The
Re-verify section explicitly holds status OPEN until a human-supervised
long-run overnight window confirms the exported deny baseline end to end; the
automated S1/S2 bats proofs pass in-tree, and the supervised confirmation is
still pending.
