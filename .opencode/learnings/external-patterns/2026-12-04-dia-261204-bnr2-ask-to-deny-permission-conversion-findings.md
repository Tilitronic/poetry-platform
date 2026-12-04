# Headless permission: ask-to-deny conversion findings for DIA-261204-bnr2 (2026-12-04)

Date: 2026-12-04
Ticket: DIA-261204-bnr2 'headless permission: bash ask resolves to allow under the unattended ruleset - convert ask rules to explicit deny/allow'
Source: ai-specialist gate lane findings (evidence 2026-12-04), registered per AGENTS.md section 2.5 step 1; persisted by the memory-manager lane.

Condensed from the ai-specialist review for the two implementation slices of
this campaign. This record emphasizes the permission conversion; the plugin and
config changes carry their own record under DIA-261204-k6mf.

## Permission conversion

- Exactly five ask rules exist today in the global shell map: rm -rf, rm,
  rmdir, chmod, chown. Ask is a silent allow under auto/unattended, so all five
  become explicit deny. No new allows are needed: the global catch-all plus the
  coder allow-list already covers routine commands. Consequence to state:
  interactive sessions lose the human delete prompt too, consistent with the
  existing deny-list philosophy.

## DIA-217 path

- The ticket gate lives inside the pre-spawn execute-before hook, the labeled
  gate block closes before envelope injection, and lane identity is already
  available at gate time from the dispatch args, so a lane-conditional gate
  needs no new plumbing.

## Lane exemption

- Only coder must hold an OPEN ticket. Exempt the read-only lanes
  (code-navigator, researcher, ai-specialist, ai-auditor, reviewer, observer,
  architector), the artifact writers (memory-manager, conspecter, analyzer,
  openspec-plan), and designer, which is dispatchable but was missing from the
  original enumeration. Fail closed when the lane is absent, unknown, or
  unlisted: the gate fires before the permission layer, so it cannot lean on
  the deny map.

## Governing id resolution

- Add one exported resolver: a single governing-ticket marker regex wins
  outright and every other id in the text is incidental; several markers
  hard-block; zero markers fall back to the existing marked-then-single-literal
  order. The same resolver must drive the routing gate's prior-record lookup,
  which today takes the FIRST raw id in the text and therefore mis-resolves a
  brief whose first id is incidental.

## Section-10 retirement

- The downstream duplicate check is practically unreachable on 2.3.2:
  capability dispatches break out of the gate block before reaching it,
  meta-task dispatches cannot match its scope predicate, and normal dispatches
  already passed the OPEN check. Delete it, but preserve the routing-gate call
  that sits inside the same block - that is a different rule. Do not land the
  deletion without the lane exemption in the same commit.

## Read permission

- The orchestrator read map is deny-first with a single-star allow for the
  session subtree, which matches files inside but not a bare directory read.
  Add an exact-path allow for the session root as well.

## Circuit breaker

- Empty search output is a legitimate no-match and must not count as a crash;
  a permission denial arrives as an ordinary tool error, so exclude it by a
  deterministic text marker; add a per-session clear and call it from the
  session-deleted eviction pass; the pending-reservation map is keyed by call
  id and stores no session id, so record the session id at reservation time or
  the eviction cannot find its entries.

## Hot load

- Editing a plugin hot-reloads and re-runs setup on this version, so keep the
  global dedup/reset pattern. A load-check script proves loadability but not
  gate behaviour, so the runtime gate probe script is the real check.

## Live-tree comment errors

- A comment claims capability dispatches still flow through the retired
  section-10 gate (they do not), and a stale status note says the port is not
  implemented. Correct both in passing.
