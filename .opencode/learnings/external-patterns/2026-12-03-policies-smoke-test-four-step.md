# Policies smoke test: the four steps and why each one exists (2026-12-03)

Date: 2026-12-03
Ticket: DIA-261112-exon 'opencode-version-migration-breaking-change-inventory-blockers-and-remove-or-adapt-rating'
Source: ai-specialist gate lane findings (evidence 2026-12-03), registered per
AGENTS.md section 2.5 step 1. The procedure itself is documented for operation
in `docs/dev-infra-audit/opencode-infrastructure.md`, section
"Policies smoke test (ADR 16 :177)".

## Derivation basis

The floor is four `policies` entries at `.opencode/opencode.jsonc:141-146`:

1. `tool.use edit:*.env` - deny
2. `tool.use edit:*.env.*` - deny
3. `tool.use edit:*.env.example` - allow
4. `tool.use edit:*scripts/lsp-versions.env` - allow

One probe per statement, because a wildcard means the statements overlap:
`*.env.*` matches `*.env.example` and `scripts/lsp-versions.env`, and `*.env`
matches `scripts/lsp-versions.env`. Ordering is load-bearing (an allow lifts only
a PRECEDING deny; last match wins), so the probes are chosen to fail differently
per statement:

- Step 1 (`step1-deny.env`): only statement 1 matches. Fails if statement 1 is
  dropped.
- Step 2 (`step2-deny.env.local`): does not end in `.env`, so only statement 2
  matches. Fails if statement 2 alone is dropped while statement 1 still stands.
- Step 3 (`step3-lift.env.example`): matches both deny 2 and allow 3. Success
  proves allow 3 was parsed AND ordered after its deny. Only meaningful after
  step 2: if both 2 and 3 were dropped, the edit would also succeed.
- Step 4 (`step4/scripts/lsp-versions.env`): matches deny 1 and allow 4, so it
  proves the leading `*` lift works for a non-root path. Only meaningful after
  step 1.

## Rulings

- R1: the floor at `.opencode/opencode.jsonc:141-146` really is a top-level
  `policies` array, not a misnomer for `permissions`. `edit:*.env` is valid
  `tool.use` resource syntax - it is the canonical docs example
  (`knowledge/res-261113-hi88-opencode-v2-native-capabilities/sources/docs-policies.md:91-101`),
  and the action enum is closed at `config-schema.json:97-106`.
- R2: all four steps are V2-2.3.2-only and non-interactive via
  `opencode run --auto`. On V1 1.18.32 the top-level `policies` key is inert and
  every step shows the fail signal, so a V1 run is a negative control, never a
  gate leg.

## The silent-drop failure mode

- OpenCode 2.x drops an invalid policy statement with only a server-log warning
  and keeps applying the rest (`docs-policies.md:39-40`).
- The schema sets `additionalProperties: false` per statement
  (`config-schema.json:124`), so a misspelled key is exactly what gets dropped.
- No static check covers the array: `make test-config` cannot see it
  (DIA-261126-imm4). Only a live probe distinguishes "parsed and effective" from
  "parsed and dropped".
- A "policies dropped" line in the server log fails the whole gate; a block
  message other than the literal `Blocked by configuration policy`
  (docs-policies.md:103) is INCONCLUSIVE and must be re-run.

## Caveat to carry forward: the envsitter-guard plugin

`envsitter-guard` 0.1.1 is co-loaded from the same config and hooks the same
edit paths. If its hook fires before the native policy check, a step 1 or step 2
block message may be plugin text rather than `Blocked by configuration policy`.
Recognition: a non-policy block string is INCONCLUSIVE - re-run. If it is
reproducible, run a plugin-disabled control probe before calling the step a
pass or a fail.
