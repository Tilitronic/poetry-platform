# DIA-074 — Ticket filenames lack human-readable descriptors — orchestrator ticket references are opaque to the developer

<!-- Owner-reported docs gap (2026-08-09): ticket files are named `DIA-<NNN>.md`
     (numeric ID only); the human-readable title lives only inside each file
     (heading + frontmatter `title:`). Orchestrator session summaries and
     log_decision events reference tickets by bare ID ("DIA-072 CLOSED",
     "DIA-069 PR #54", "DIA-071 deferred"), forcing the developer to open
     ticket files or the README index to identify each one. Developer's
     verbatim complaint: "ти згадуєш тікети і я вже ніфіга не розумію що це
     за тікети" (you mention tickets and I no longer understand what those
     tickets are). PROPOSAL ticket: records the gap and fix directions (a)–(d);
     NO code/config change by this ticket — adoption is a separate decision. -->

---

id: DIA-074
title: "Ticket filenames lack human-readable descriptors — orchestrator ticket references are opaque to the developer"
area: docs
severity: Medium
status: CLOSED
blocked_by: []
discovered: 2026-08-09
source: owner-reported
date: 2026-08-09
created: 2026-08-09
updated: 2026-08-09

# --- Session Attribution (v2 schema, optional) ---

session_id: "ses_019efa2baffeOUizw57Jhv5J26"
lane_id: "dia-074-ticket"
agent: "coder"
model: "deepseek-v4-flash"
parent_session_id: ""
attempts: 0
lease_expires_at: ""
files_touched: ["docs/dev-infra-audit/tickets/DIA-074-ticket-human-readable-names.md", "docs/dev-infra-audit/tickets/README.md"]
artifacts: []
evidence: []

---

## Description

**Summary:** Ticket files are named `DIA-<NNN>.md` (numeric ID only); the
human-readable title lives only in each file's heading and frontmatter
(`title:`). Orchestrator session summaries and `log_decision` events reference
tickets by ID alone — e.g. "DIA-072 CLOSED", "DIA-069 PR #54", "DIA-071
deferred" — forcing the developer to open ticket files or the README index to
identify each ticket. Developer's verbatim complaint: "ти згадуєш тікети і я
вже ніфіга не розумію що це за тікети" (you mention tickets and I no longer
understand what those tickets are).

**Facts:**

1. **Numeric-only filenames.** The ledger at `docs/dev-infra-audit/tickets/`
   names files `DIA-<NNN>.md` — no human-readable slug in the filename.
2. **Title lives inside the file only.** Each ticket's heading
   (`# DIA-NNN — <Title>`) and YAML frontmatter `title:` carry the
   human-readable description; neither is visible from the filename alone.
3. **References are ID-only.** Session summaries and `log_decision`
   `content_ref`s quote bare `DIA-<NNN>` (per the examples above), with no
   title. A developer reading a session summary or `git log` cannot tell what
   each referenced ticket is about.
4. **The README index already carries ID→title rows.**
   `docs/dev-infra-audit/tickets/README.md` maps each ID to its title — the
   gap is that references do not include titles, and filenames are not
   self-describing in `git status` / `git log`.

**Root cause:** the ticket identifier visible to humans (the filename / the
bare ID in references) carries no semantic content; the semantic content lives
only inside the file, which is one lookup away.

**Impact:** Medium — developer comprehension of every session summary and
git-log scan; no functional or data impact.

## Verification

1. Scan recent session summaries / `log_decision` `content_ref`s — ticket
   references appear as bare `DIA-<NNN>` with no title.
2. `git status` / `git log` show only `DIA-<NNN>.md` filenames with no
   descriptive content.
3. Acceptance (post-fix): a developer reading a session summary or git log can
   identify each referenced ticket without opening the file.

## Fix

**Fix directions (proposal scope — this ticket RECORDS the proposal; adoption
is a separate decision):**

- **(a) Descriptive filenames.** Rename ticket files to
  `DIA-<NNN>-<human-slug>.md` (e.g. `DIA-072-source-archival-fallback.md`);
  update README index links; `DIA-*.md` globs still match. Pros:
  self-documenting in `git log` / `git status`. Cons: rename churn across ~27
  files + link updates.
- **(b) Reference discipline.** Keep numeric filenames; require the
  orchestrator (AGENTS.md / instructions) to always quote ID + title in
  user-facing references ("DIA-072 — source-archival fallback"). Pros: zero
  file churn. Cons: relies on prompt discipline, not structural.
- **(c) README-index-as-authority.** Orchestrator resolves ID→title from the
  README index before referencing. Mechanical, but the same discipline
  dependency as (b).
- **(d) Hybrid.** Adopt (a) for NEW tickets going forward, (b) for all
  references; backfill renames optional/later.

**Routing note:** renaming ticket files = dev-infra docs change (works via
this ledger workflow); changing orchestrator reference behavior = §10-routed
if it touches agent instructions/AGENTS.md; README-index resolution could be
enforced by a validation script (`scripts/`) without §10.

**Implemented (2026-08-09, direction (a) + (b) hybrid):**

- **(a) Descriptive filenames applied to ALL tickets.** Every ticket file
  renamed `DIA-<NNN>.md` → `DIA-<NNN>-<slug>.md` via `git mv` (25 files):
  - 6 stay in the main ledger (`tickets/`): DIA-052, DIA-053, DIA-054,
    DIA-063, DIA-071, DIA-074 — statuses DONE/OPEN, not yet eligible for
    the archive rule.
  - 19 completed tickets (VERIFIED/CLOSED) moved to `tickets/archive/` with
    their descriptive names: DIA-045, DIA-050, DIA-051, DIA-055, DIA-056,
    DIA-057, DIA-058, DIA-059, DIA-060, DIA-061, DIA-062, DIA-064, DIA-066,
    DIA-067, DIA-068, DIA-069, DIA-070, DIA-072, DIA-073.
- **Archive rule formalized + executed.** README.md archive-policy note
  replaced with the numbered RULE block (effective 2026-08-09): VERIFIED /
  CLOSED tickets move to `tickets/archive/` renamed `DIA-<NNN>-<slug>.md`,
  kept forever; OPEN/DONE/BLOCKED/DEFERRED stay. `archive/README.md` process
  updated to match (index rows are kept, links re-pointed to `archive/`).
- **DIA-063 index gap fixed.** DIA-063 (OPEN, Blocker — ticket-creation gate
  not enforced) existed on disk but was missing from the README index; row
  added with correct status/title/link.
- **Index/counts reconciled with frontmatter.** README statuses corrected for
  DIA-055 (was VERIFIED, actually CLOSED), DIA-056 (was VERIFIED, actually
  CLOSED), DIA-069 (was OPEN, actually CLOSED); counts recomputed across all
  25 ledger files (OPEN 2, DONE 3, VERIFIED 10, CLOSED 10).
- **(b) Reference discipline adopted operationally.** References now quote
  ID + descriptive slug ("DIA-074-ticket-human-readable-names"); a future
  §10 change may harden this in AGENTS.md/orchestrator instructions.
- **DIA-074 self-archive exemption.** Per rule this ticket (now CLOSED) would
  move to `tickets/archive/`; it is kept in the main ledger this cycle so the
  developer can inspect the executed change at the known path. It is eligible
  for the next archive cycle.

## Re-verify

**Evidence (2026-08-09):**

1. **README index links verified against actual filenames.** Every index row
   points to an existing file: main-ledger rows → `tickets/DIA-<NNN>-<slug>.md`;
   archived rows → `tickets/archive/DIA-<NNN>-<slug>.md`. Verified by
   `ls docs/dev-infra-audit/tickets/` and `ls docs/dev-infra-audit/tickets/archive/`
   after the renames — all 25 referenced files present, no stale
   `DIA-<NNN>.md` names remain in the ledger.
2. **Counts match frontmatter.** Status summary recomputed from each file's
   `status:` field: OPEN 2 (DIA-063, DIA-071), DONE 3 (DIA-052/053/054),
   VERIFIED 10, CLOSED 10 (incl. DIA-074). Severity rollup verified per-file
   (Blocker 6, Critical 1, Major 3, Medium 11, Low 4).
3. **DIA-063 row present** in the index with correct OPEN/Blocker status.
4. **`make test-config` exit 0** — no ledger/config validation regression.
5. **`git log` shows renames** via `git mv` (history preserved, no delete+add).
