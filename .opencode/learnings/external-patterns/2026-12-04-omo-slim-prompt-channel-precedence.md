# OMO-Slim prompt channels: three surfaces, an inverted merge, and byte-exact attribution (2026-12-04)

Date: 2026-12-04
Ticket: DIA-261203-j8zz 'OMO-Slim prompt surface: reviewer desync, missing per-agent body files, and 56 KB orchestrator routing duplication'
Gate: ai-specialist, AGENTS.md section 2.5 step 1 read-only research lane (evidence 2026-12-04). Docs only, no config edit.
Source: ai-specialist gate findings, verified 2026-12-04 against live OpenCode 2.3.2 + oh-my-opencode-slim 3.0.7 (`opencode debug agents` byte-exact probe) and the installed 3.0.7 dist `index.js`; registered for governing ticket DIA-261203-j8zz per AGENTS.md section 2.5 step 1.

Every claim below was verified on 2026-12-04 by the ai-specialist probe. Nothing
in this file is inferred from documentation alone.

## Finding 1 - three prompt channels, not three variants of one

The prompt surface is three independent channels. Each one reaches a different
consumer, and editing the wrong channel silently does nothing.

1. `.opencode/oh-my-opencode-slim/<lane>.md` is the OMO prompt-file channel.
   Inside that channel the precedence is winner-take-all: an inline
   `agents.<lane>.prompt` beats the file, the file beats the OMO built-in
   default. `_append.md` is the only additive layer (resolvePrompt, installed
   dist `index.js:19170-19178`).
2. `.opencode/agents/<lane>.md` is an OpenCode core native agent definition. Its
   markdown body becomes the agent `system` prompt. Under the OMO 3.0.7 v2
   bridge the host fields win per-field over OMO's entry:
   `Object.assign(entry, clone(hostEntry))`.
3. `agents.<lane>.orchestratorPrompt` is orchestrator-only routing text. It is
   appended to the ORCHESTRATOR system prompt under the header
   `# Project-specific routing guidance` (dist `index.js:20204-20277`, header
   string at `:20273`). It NEVER reaches its own lane. The schema rejects the
   key on the orchestrator agent itself (verified: the orchestrator entry
   declares no `orchestratorPrompt`).

Consequence: a prompt edit in the wrong channel is a no-op that still looks
authoritative in review.

## Finding 2 - 2.2.19 vs 3.0.7 merge direction is inverted, not a version bump

- 2.2.19's v2 bridge overwrote native `agent.system` unconditionally.
- 3.0.7 merges host-provided fields over OMO's, per-field.

Anyone reasoning from the stale 2.2.19 notes gets precedence backwards. This is
the root cause of the original ticket draft's inverted channel conclusion.

## Finding 3 - the orchestrator routing block cost is measurable

- 9 `orchestratorPrompt` strings total 23,792 B (23.2 KiB) and are injected into
  the orchestrator prompt on every model call. Eight are under `agents.*`; the
  ninth is `presets.mimo-balanced.researcher` (3,442 B).
- Live orchestrator system prompt measured at 63,900 B = `orchestrator.md` +
  `orchestrator_append.md` + the 23,792 B routing block.

## Finding 4 - method lesson: attribute channels by bytes, never by text markers

Do not identify a prompt's source channel by text markers such as em dash vs
ASCII double hyphen. Em dashes appear in project `.md` sources too: `reviewer.md`,
`coder.md`, and 5 of the 6 `.opencode/agents/*.md` files carry them (verified per
file; only `ai-specialist.md` has none). Markers therefore produce false
attributions and an inverted conclusion.

Use byte-exact comparison instead:

1. Run `opencode debug agents` (verified working on OpenCode 2.3.2; documented at
   `openspec/changes/opencode-v2-migration/tasks.md:393`).
2. Compare each lane's live `system` string against every candidate source:
   byte length first, then equality, then substring.

This method REFUTED a marker-based read-only gate conclusion that the native
channel was dead. Byte-exact evidence proved the native channel live for 6 lanes.
Marker-based channel attribution is unreliable and disqualified as evidence.

## Finding 5 - measured channel reality at this HEAD (OpenCode 2.3.2, OMO 3.0.7)

| Channel | Lane | Live bytes | Identity |
| --- | --- | --- | --- |
| FILE_OMO | reviewer | 4865 | exact `.opencode/oh-my-opencode-slim/reviewer.md` |
| FILE_OMO | coder | 5717 | `coder.md` + `coder_append.md`, exact composite |
| FILE_OMO | orchestrator | 63900 | `orchestrator.md` + `orchestrator_append.md` + 23792 B routing block |
| FILE_AGENTS | analyzer | 2921 | byte-exact body of `.opencode/agents/analyzer.md`, frontmatter stripped |
| FILE_AGENTS | researcher | 6337 | byte-exact body of `.opencode/agents/researcher.md` |
| FILE_AGENTS | conspecter | 3859 | byte-exact body of `.opencode/agents/conspecter.md` |
| FILE_AGENTS | memory-manager | 1890 | byte-exact body of `.opencode/agents/memory-manager.md` |
| FILE_AGENTS | ai-specialist | 3016 | byte-exact body of `.opencode/agents/ai-specialist.md` |
| FILE_AGENTS | ai-auditor | 2028 | byte-exact body of `.opencode/agents/ai-auditor.md` |
| GENERIC_FALLBACK | architector | 140 | the sentence "You are the architector specialist." plus an outside-role line |
| GENERIC_FALLBACK | openspec-plan | 142 | same fallback shape |
| GENERIC_FALLBACK | code-navigator | 143 | same fallback shape |
| BUILT-IN PACKAGE | designer | 4172 | OMO bundled prompt, no project surface |
| BUILT-IN PACKAGE | observer | 1595 | OMO bundled prompt, no project surface |

The three GENERIC_FALLBACK lanes have NO workflow body at runtime: their entire
prompt is the one-line fallback. architector and openspec-plan keep their real
body only inside `orchestratorPrompt`, which is why their body move must land
before any routing trim.

## Finding 6 - two dead surfaces found by the probe

1. `ai-specialist` has a 2991 B inline `agents.ai-specialist.prompt` in
   `.opencode/oh-my-opencode-slim.jsonc` that is NOT in effect. The live prompt
   is the `.opencode/agents/ai-specialist.md` body. Dead config that looks
   authoritative.
2. `.opencode/oh-my-opencode-slim/analyzer_append.md` (1335 B, `## OWNERSHIP
   TRACKING`) does NOT reach the analyzer lane. The live analyzer prompt is the
   native file body only. The append channel is clobbered by the native system
   prompt, so the analyzer has been running without its ownership-tracking block.

## Finding 7 - reviewer desync is cross-channel, both copies live

- `.opencode/oh-my-opencode-slim/reviewer.md` (4865 B) is the reviewer lane's own
  contract and carries `## Falsification` (line 28), which the jsonc copy lacks
  entirely.
- The jsonc reviewer `orchestratorPrompt` copy (4268 B, `jsonc:284`) carries
  `## VERIFICATION EVIDENCE`, `## RE-REVIEW MODE` and
  `## FRESH-CONTEXT EVALUATION`, and reaches only the ORCHESTRATOR.
- Direct contradiction: `reviewer.md:57` forbids git blame ("Do not run git
  blame"), while the jsonc OWNERSHIP text instructs "Check git blame /
  CODEOWNERS if available".

This is not dead text. It is a live cross-channel desync: the orchestrator is
routed by instructions the reviewer never receives, and vice versa.

## Sources

- `opencode debug agents` live probe, OpenCode 2.3.2, 2026-12-04 (byte lengths
  and byte-exact identity per lane).
- oh-my-opencode-slim 3.0.7 dist `index.js`: `resolvePrompt` at 19170-19178;
  routing-guidance injection at 20204-20277 (header string 20273).
- oh-my-opencode-slim 2.2.19 dist `index.js` (contrast case for the inverted
  merge; routing header at 21188).
- `.opencode/oh-my-opencode-slim.jsonc` (8 agent + 1 preset `orchestratorPrompt`
  strings, 23,792 B total; ai-specialist inline prompt 2991 B; reviewer copy
  4268 B at line 284).
- `.opencode/oh-my-opencode-slim/reviewer.md`, `analyzer_append.md`.
- `openspec/changes/opencode-v2-migration/tasks.md:393` (`opencode debug agents`
  documentation).

## Outcome

- **shipped** (2026-12-04, DIA-261203-j8zz, three commits: 73c27eeb cycle 1,
  8da45cad cycle 2, e467731e closeout). The findings drove: one body per lane
  (architector and openspec-plan bodies moved to per-lane files before the
  trim), reviewer body reconciled with the Falsification section canonical,
  routing trimmed 2764 B -> 1030 B across 9 lanes (DELEGATION DIRECTORY becomes
  the routing table), the two dead surfaces removed, and the drift gate
  hardened with the new checks.
- **method validated**: the byte-exact `opencode debug agents` comparison caught
  a marker-based misattribution (the "native channel is dead" read), which is
  why channel attribution is bytes, never text markers.
- **late finding**: the `\n` double-escape defect in openspec-plan.md was
  discovered AFTER this file was registered (cycle 2), not by the gate probe;
  it is recorded in the ticket and became the S4 follow-up item in
  DIA-261204-mymx.

## Tags

DIA-261203-j8zz, oh-my-opencode-slim, prompt-channels, precedence,
byte-exact-probe, section-2.5-gate, reviewer-desync
