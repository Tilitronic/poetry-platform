---
description: >-
  Read the newest manual session handoff for the current branch from the
  dateless mirror LATEST.md and summarize before resuming work.
# DIA-261126-q9r9 (ADR 16): read side of the manual handoff pair. Read-only;
# no ticket-gate bypass.
# DIA-261204-k6mf: resolution is ONE direct read of LATEST.md - no wildcard
# match (the handoff directory is gitignored, so a glob finds nothing) and no
# shell (the dated filename rolls over at midnight).
---

# Read Handoff

1. Read `.opencode/session/handoffs/LATEST.md` directly - the dateless mirror
   resolves to the newest handoff in a single read. The dated
   `HANDOFF-<date>-<branch>.md` it mirrors is the durable history copy; read
   that file only when the developer names it. If the mirror is absent, say so
   and stop.
2. Print a 5-10 line summary: date and sha read, tickets the handoff mentions,
   blockers, and the recorded next step.
3. Ask the developer to confirm before resuming work. Do not start.

Optional verification block - needs a verifier lane with a shell. Skip it
entirely when no shell is available; the command must work end-to-end with no
bash.

- Re-check every DIA ticket it mentions with `scripts/tickets show <id>` - the
  handoff is a snapshot, the ticket ledger is live.
- Verify the recorded HEAD sha exists here: `git cat-file -e <sha>^{commit}`.
  Warn when the working tree has moved on (`git rev-parse HEAD` differs) or
  when the sha is unknown to this repo - the handoff may belong to another
  machine or branch.
