---
description: >-
  Write a manual session handoff to
  .opencode/session/handoffs/HANDOFF-<date>-<branch>.md and refresh the
  dateless mirror LATEST.md.
# DIA-261126-q9r9 (ADR 16): manual handoff replaces the deleted automatic
# plugin handoff contract. No ticket-gate bypass - read-only ticket queries.
# DIA-261204-k6mf: the dateless mirror is the deterministic read target; the
# dated file stays the durable history copy.
---

# Make Handoff

Gather state, then write TWO files: the dated handoff (durable history) and the
dateless mirror `.opencode/session/handoffs/LATEST.md` (what readers resolve).
If the invoking agent has no bash tool, have one coder lane collect the shell
facts and report them back.

1. Read `.opencode/session/handoffs/LATEST.md` directly - the dateless mirror of
   the previous handoff - to learn the last recorded HEAD sha and date. If it is
   absent, say so and fall back to `git log --oneline -10`.
2. Active tickets and statuses: `scripts/tickets list --status OPEN` plus
   `scripts/tickets list --status IN_PROGRESS` (script output is the source of
   truth - never read docs/dev-infra-audit/tickets/ directly).
3. Branch and HEAD: `git rev-parse --abbrev-ref HEAD`, `git rev-parse HEAD`.
4. `git status --porcelain` - uncommitted changes.
5. `git log --oneline <last-handoff-sha>..HEAD` - done since the last handoff,
   with commit hashes.
6. Open blockers: developer decisions, a missing gate, a failed check.
7. The exact next step - one concrete action, not a theme.

Then write `.opencode/session/handoffs/HANDOFF-<YYYY-MM-DD>-<branch>.md`
(slashes in the branch name become dashes). Header block first: ISO-8601
timestamp and the HEAD sha. Sections: Tickets, Branch and HEAD, Uncommitted,
Done (commit hashes), Blockers, Next step.

Then refresh the mirror: write the same content to
`.opencode/session/handoffs/LATEST.md` (overwrite on every run, so the mirror is
always the newest handoff).

Overwrite only the dated file whose date and branch match the current session.
Never commit either file - the directory is gitignored.
