# Loop-stop diagnostic carry: gate-error replay in the duplicate-call streak (DIA-261112-exon)

Ticket: DIA-261112-exon
Source: ai-specialist, section-2.5 read-only gate, 2026-12-08
Date: 2026-12-08
Scope: verdict on carrying the last gate error text inside the LOOP STOP
message of the delegation-observer duplicate-call streak
(.opencode/plugins/delegation-observer.ts execute.before), pre-implementation
gate research only
Status: findings delivered to the orchestrator before the Commit E
implementation and registered within the E cycle; this record registers gate
findings only and is not evidence that any code changed. All line anchors in
this record are baseline-relative to the pre-Commit-E tree, so a reader
re-checking them against committed code will find an offset.

## Problem under gate

Four byte-identical dispatches each rejected by a policy gate (envelope
:300, ticket :444, bash tripwire :595, routing :638) surface LOOP STOP on
the 4th call instead of the real gate error, masking the actionable
diagnostic (confirmed by the reviewer lane, session
ses_da92b14fdffepfSZWtP0HTr3JB, task "Two-axis review A-D series", and the
ai-auditor lane, session ses_da92b14f4ffey5FO0o6sYWuZLj, task "Config surface
audit A-D series").

## Findings

1. Throw semantics: a throw from execute.before skips the tool execute
   body and reaches the tool result the model sees; this is the documented
   V2 block idiom (archived V2 material
   knowledge/res-261113-hi88-opencode-v2-native-capabilities and
   knowledge/res-261112-1ima-opencode-version-migration, dated 2026-11-13
   and 2026-11-12; V1 throw semantics in
   .opencode/learnings/external-patterns/2026-11-04-ft3z-tool-hook-permission-gate.md:20)
   and matches the in-repo contract comment
   delegation-observer.ts:568-573. Catch-and-rethrow is transparent IFF the
   original error object is rethrown (no wrapping, no swallowing);
   plugin-harness.mjs:272-273 documents the propagating throw as the block
   contract.
2. Capture point: ONE try/catch around the whole gate region, opened
   after checkDuplicateCall (:264) and closed at the end of the hook body.
   Verified NO early returns exist inside execute.before (only returns are
   the canonicalJson helpers :209/:212/:215 and the after-hook :741), so a
   single region catch reaches all four gates without changing control
   flow; per-gate wrappers would miss the failEnvelope closure (:314) and
   the routing gate's internal fail-soft catch (:668-681) stays intact
   inside the region.
3. Error text: all four gates' messages carry only refs, OIDs, ticket ids,
   local paths, and fixed advisory text - no file contents or secrets - and
   the streak map is per-session, evicted on session.deleted (:794-804), so
   replay cannot cross sessions. No redaction needed; bound the recorded
   text at 800 chars with a ...(truncated) suffix for message hygiene.
4. State safety: checkDuplicateCall rebuilds the record fresh on EVERY
   call (:228-230), so lastError added to that literal auto-wipes on any
   non-matching call - use that shape. "Reset on hash change only" on a
   reused record risks replaying a stale gate error from an unrelated
   earlier streak. On the 4th call the LOOP STOP throw (:231-236) fires
   before the gates, so the record still holds call 3's gate rejection.
5. Testability: drive the real plugin via the existing hermetic harness
   with a task() dispatch (unlisted lane, no ticket_id, no DIA id) that
   deterministically throws at :523-527 with zero filesystem deps; the
   dia217 suite already proves the drive pattern. Acceptance: calls 1-3
   reject with /^DIA-217 GATE:/, call 4 rejects with /^LOOP STOP:/ AND
   contains the recorded gate text; a differing call between retries must
   restore the plain gate error (lastError not sticky); the read-tool
   suite stays green.
6. No better primitive: the V2 hook surface exposes only execute.before
   and execute.after (archived V2 material
   knowledge/res-261113-hi88-opencode-v2-native-capabilities and
   knowledge/res-261112-1ima-opencode-version-migration, dated 2026-11-13
   and 2026-11-12), and the after-hook error arm reports tool execution
   failures rather than before-hook aborts, with no cross-call memory, so no
   existing primitive replays a prior hook error. The proposed field is not
   redundant.

## Verdict

READY with three binding notes: region try/catch after checkDuplicateCall;
rethrow the original error object; 800-char truncation. Streak stays at the
top of execute.before per the developer ruling - no conflict found.
