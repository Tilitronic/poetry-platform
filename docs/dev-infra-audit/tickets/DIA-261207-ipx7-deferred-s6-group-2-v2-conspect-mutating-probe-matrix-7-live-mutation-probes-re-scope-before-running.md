# DIA-261207-ipx7 - Deferred (S6 group 2): V2 conspect mutating probe matrix - 7 live-mutation probes, re-scope before running

---

id: DIA-261207-ipx7
title: "Deferred (S6 group 2): V2 conspect mutating probe matrix - 7 live-mutation probes, re-scope before running"
area: opencode-config
severity: Low
status: DEFERRED
blocked_by: [] # DIA-NNN refs, or empty
parent_epic: DIA-261112-exon
gate_state: "skipped" # grilled | waived | bypassed | partial | skipped
gate_triggers: [] # new-module | cross-boundary | schema-state | new-public-api | cross-cutting | hard-to-reverse | new-ui-component
gate_waivers: [] # hotfix | incremental-to-grilled-module | spike-poc | refactor-no-behavior-change
gate_override: "" # free-text: developer signal + reason; empty = no override
discovered: 2026-12-07
source: inventory
date: 2026-12-07
created: 2026-12-07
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
evidence: []

---

## Description

Deferred remainder of the S6 group 2 probe matrix. DIA-261119-xy1n was closed
for every LIVE V2 consumer on 2026-12-07; the probes below were split out of it
by developer ruling because none of them can be answered read-only.

DELIBERATELY OFF THE MIGRATION CRITICAL PATH. This ticket must NOT be added as a
blocker to any ticket, and no lane should pull it into the cutover sequence.

Why it is deferred rather than run:

- Every remaining probe needs a MUTATING call: `POST /api/session` (probes 1, 2,
  5), a two-session KV race writing `ctx.storage` (probe 3), a scratch plugin
  exercising `agent.transform` (probe 4), `POST /api/worktree` (probe 8), or a
  scratch plugin that rejects a built-in tool with `Tool.Error` (probe 9). A
  read-only lane cannot close any of them, and the migration lanes are read-only
  by discipline.
- Most of them probed the `ctx.storage` cross-session KV surface, which ADR 16
  CANCELS (`.sdd/dev-infra/architecture.md:170`), and the JSONL
  journal/durability split it cancels at `:168`. Their answers would describe a
  design this tree no longer ships.
- Consequence: RE-SCOPE each probe against current design before running it.
  Drop any row whose mechanism is gone (probe 3 is the clear candidate), and
  rewrite the rest against the surfaces ADR 16 retained.

Probe names transcribed verbatim from
`knowledge/res-261113-hi88-opencode-v2-native-capabilities/res-261113-hi88-opencode-v2-native-capabilities-conspect.md:501-541`
(conspect gap numbering kept, so the omissions are visible: gap 6 is NOT here -
it is a read-only `rg` over the installed V1 package and any read-only lane can
close it; gap 7 is answered - the host does not expire an ask, see
`.opencode/learnings/external-patterns/2026-12-04-opencode-232-plugin-v2-contract.md:183-186`):

1. `Session.Info` / metadata read-back shape. Probe: `opencode api session.create
--data '{"title":"probe","metadata":{"k":"v"}}'` then `opencode api GET
/api/session/<id>` (and `session.update` with metadata) and inspect the
   returned fields; compare with `session.metadata.updated` payloads
   (docs-cli-commands.md shows the `opencode api` form; docs-api.md the routes).
2. Durable event replay / journal coverage. Probe: `GET
/api/experimental/session/<id>/log?after=0&follow=false` for a session that
   has seen a permission ask and a question, and diff the returned types against
   `Session.Event.Durable`; separately reconnect to `/api/event` after a gap to
   confirm the documented loss (docs-api.md; docs-build-client.md).
3. KV concurrency without CAS. Probe: a 40-line scratch plugin that fires two
   `ctx.storage.set("probe", ...)` calls concurrently from two sessions (or two
   plugin instances with the same id) and reads back which value won, plus a
   grep of the installed `@opencode/plugin` typings for any CAS/lock method not
   shown in the archived contract (gh-plugin-storage-type.ts; gh-kv-service.ts).
4. Whether `agent.transform` can mutate permissions. Probe: in a scratch plugin
   run `ctx.agent.transform(e => e.update("probe", a => { a.permissions =
[{action:"edit", resource:"*", effect:"deny"}] }))`, then
   `ctx.agent.get({agentID:"probe"})` and launch a subagent session to see
   whether the rule is enforced and where it sits in order
   (docs-build-plugins-server.md; docs-permissions.md ordering rules).
5. TUI per-session "waiting" status. Probe: start two sessions, leave a
   `permission.asked` pending in one, and inspect the session list view plus
   `GET /api/session/<id>` status fields and any `SessionStatusUpdated` payload
   for a waiting/waiting-for-input marker (docs-api.md; docs-cli-tui.md).
6. Worktree locking. Probe: two concurrent `POST /api/worktree` creates with the
   same `name`, then a create/remove pair racing a session writing inside the
   worktree; expected result is last-writer-wins, confirming no lock
   (docs-api.md; docs-build-plugins-server.md).
7. `execute.before` rejection visibility to the model. Probe: scratch plugin
   that rejects the `read` tool with `Tool.Error` once, then inspect the
   assistant transcript for the reason string and the next model turn
   (github-releases.md; docs-build-plugins-server.md).

## Verification

- [ ] A re-scope pass records, per row, whether the mechanism still exists after
      ADR 16 (`.sdd/dev-infra/architecture.md:168,170`) and either rewrites or
      drops the row; no row is run before this pass.
- [ ] Each surviving row has an executed probe on the dev-v2 host with an
      observed result and an evidence pointer (log line, API response, or source
      line); no row says "assumed".
- [ ] Probe 1: the returned `Session.Info` fields after a metadata create/update
      are recorded side by side with the `session.metadata.updated` payload.
- [ ] Probe 2: the durable-log type diff and the post-gap `/api/event`
      reconnect outcome are recorded, or the row is dropped with a reason.
- [ ] Probe 3: either dropped as ADR-16-cancelled, or the KV race winner and the
      typings grep result are recorded.
- [ ] Probe 4: whether `agent.transform` can deny an action is recorded with the
      ordering position observed.
- [ ] Probe 5: the presence or absence of a per-session waiting marker is
      recorded with the API or TUI surface that shows it.
- [ ] Probe 8: the concurrent `POST /api/worktree` outcome is recorded (lock
      present or last-writer-wins).
- [ ] Probe 9: the transcript reason string and the next model turn are recorded.
- [ ] Scope guard: this ticket is still absent from every other ticket's
      `blocked_by` at close time.

## Fix

> To be filled at fix time.

## Re-verify

> To be filled at re-verify time.

## UPDATE (2026-12-16 triage)

Status set to DEFERRED: the ticket already records the developer deferral and
is explicitly off the migration critical path; every remaining probe requires a
mutating call and a re-scope after ADR 16 (ctx.storage KV and JSONL
journal/durability surfaces are cancelled at .sdd/dev-infra/architecture.md:168,170;
probe 3 is the clear drop candidate). Non-urgent future probe backlog; no
blocked_by references.
