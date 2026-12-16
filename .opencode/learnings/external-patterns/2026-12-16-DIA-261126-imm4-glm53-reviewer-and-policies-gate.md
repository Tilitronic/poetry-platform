# Sec. 2.5 ai-specialist gate record: DIA-261126-imm4 GLM-5.3 reviewer swap and policies validator (2026-12-16)

Date: 2026-12-16
Ticket: DIA-261126-imm4
Tickets: DIA-261126-imm4
Source: ai-specialist

Registered per AGENTS.md section 2.5 step 1 (ai-specialist gate research,
read-only). Phase 1 findings for campaign ticket DIA-261126-imm4.

## Reviewer swap in the OMO preset mimo-balanced

- Current `.opencode/oh-my-opencode-slim.jsonc` lines 106-118 reviewer
  block has model `["opencode-go/hy4","opencode-go/qwen4-max"]` and variant
  `"high"`.
- Change primary to `opencode-go/glm-5.3`, keeping fallback `qwen4-max` and
  variant `high`.
- Live catalog check: `glm-5.3` variants are low/high/max; `qwen4-max`
  variants are none/low/high/xhigh; both support `high`.
- Cross-family vs coder `opencode-go/deepseek-v4.1-flash` holds (GLM vs
  DeepSeek).
- Also update header comment line 30 (reviewer model text) and line 25
  (drop "and observer" from the hy4-flash bullet since observer routes to
  `opencode-go/qwen3.8-flash`).
- Sync `knowledge/model-registry.yaml`: `glm-5.3` role/lane adds reviewer,
  `hy4` role retired / lane empty, keep `qwen4-max` fallback.
- Incidental drift: registry line 347 says `hy4-flash` has no variants but
  live catalog says none/high.

## Policies validator (DIA-261126-imm4)

- `.opencode/opencode.jsonc` lines 199-204 top-level policies.
- OpenCode 2.x policy statement schema: action in a closed enum (`tool.use`
  among 8 actions), resource non-empty string matching `<action>:<pattern>`
  for `tool.use`, effect exactly `allow` or `deny`, no unknown keys
  (additionalProperties false), ordering last-match-wins (broad deny before
  narrower allow; an allow lifts only a preceding deny, so an allow placed
  before the deny it must lift is a no-op ordering defect).
- Invalid statements are warn-and-dropped at runtime, hence static
  validation is needed.
- Recommended wiring: add a `--policies` mode to
  `.opencode/scripts/lib/jsonc-parse.js` (precedent `--doc-drift` line 267,
  `--v1-keys` line 648), call it from
  `.opencode/scripts/validate-opencode-config.sh` after the `--v1-keys`
  block (lines 60-68), and cover it in
  `scripts/__tests__/test-config-wiring.bats`.
- Validator must run on comment-stripped parse, scope only top-level
  policies, and fail on invalid action/effect/resource/unknown key and on
  the allow-before-deny ordering defect.
- Add `edit:*.env.sample` and `edit:*.env.template` allow entries after the
  two denies `edit:*.env` / `edit:*.env.*` at lines 200-201 (matching
  `.gitignore:33-37` and `scripts/scan-staged-secrets.sh:151`), and update
  comment line 198.

## Verification gate

- Run `make test-config`.
- Then ai-auditor review (AGENTS.md section 2.5).

## Outcome

- Landed in commit 5923b8d3 (branch chore/post-v2-wave2-stabilization);
  DIA-261126-imm4 closed.
- Policies validator is fail-closed on missing, non-array and empty policies,
  and on an orphan allow rule (review Major fixed).
- ai-auditor advisory accepted minors: hy4 active:false, docs Hy4->glm-5.3 in
  opencode-infrastructure.md and NEXT-RUN.md. Rejected/deferred: runtime
  glob-engine replication, smoke-text rewrite, secondary-fallback family
  matrix.
- Final gates green: make test-config, make test-shell 786 ok, bun test 246
  pass, pnpm typecheck --force, two-pass pnpm verify:format, openspec validate
  --all --strict 60 passed, STACK_READY.
