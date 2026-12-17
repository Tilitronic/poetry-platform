# Sec. 2.5 ai-specialist gate record: DIA-261217-k0io FIXED_POINT parser strictness (2026-12-17)

Date: 2026-12-17
Ticket: DIA-261217-k0io
Tickets: DIA-261217-k0io
Source: ai-specialist
Gate: read-only section 2.5 ai-specialist gate for FIXED_POINT parser strictness in delegation-observer

Registered per AGENTS.md section 2.5 step 1 (ai-specialist gate research,
read-only) for campaign ticket DIA-261217-k0io.

## Finding

The FIXED_POINT gate regex in delegation-observer accepts inline, fenced,
quoted, and punctuated occurrences; the documented contract requires exactly
one standalone column-0 bare line outside fenced code.

## Precedent

The ROLE marker parser in the same function already does CRLF-safe line split,
trailing-whitespace trim, fence toggling, and a column-0 anchored regex. Reuse
the same loop for FIXED_POINT parsing.

## Proposed change

- Collect FIXED_POINT lines in the ROLE loop with
  `/^FIXED_POINT[ \t]*:[ \t]*([A-Za-z0-9._/~^-]+)$/` (case-insensitive).
- Track malformed column-0 FIXED_POINT lines.
- Zero valid + malformed -> malformed error; zero valid + zero malformed ->
  no standalone marker error; more than one valid -> existing duplicate error.
- Resolution, merge-base, and diff checks remain unchanged.

## Doc sync

- Remove the obsolete punctuation-absorption discipline note in
  `orchestrator_append.md` that the strict parser supersedes.
- `AGENTS.md` and `review-re-verify` wording already match; no change needed.

## Tests

- Update existing inline FIXED_POINT prompts to own-line form.
- Add cases for: inline-only, fenced example inert, fenced-only, prose mention
  plus a real marker, malformed backtick/punctuation, duplicate standalone,
  CRLF, and ROLE: audit inert.

## Risks

- Inline-only dispatch now fails closed with an actionable error.
- Exotic refs outside the charset throw malformed; the charset can be widened
  if ever needed.

## Route

- Gated plugin scope.
- Restart-verify required after implementation.
- Phase 6 reviewer ROLE: audit is separate.
- Changelog via `scripts/changelog-add`.
