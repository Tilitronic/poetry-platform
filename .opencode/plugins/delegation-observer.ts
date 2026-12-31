/**
 * delegation-observer — OpenCode plugin for session-attributed delegation gates.
 *
 * DIA-261112-exon (ADR 16, .sdd/dev-infra/architecture.md:168): the file-locked
 * JSONL journal (registry.jsonl / messages.jsonl) is retired. The V1 surfaces
 * that outlived it are gone too: adaptive routing (its JSON state under
 * .opencode/session/ and its idempotency cache), capability tokens, the A1
 * batch-dispatch classifier, and the tool circuit breaker with its apoptosis
 * propagation. This plugin now enforces gates only and keeps no on-disk state;
 * what it remembers is in-memory lane attribution.
 *
 * Hook surface (OpenCode 2.3.2 V2 contract, DIA-261119-ui01):
 *  - "execute.before" (ctx.tool.hook) - the blocking gates: DIA-217 ticket gate
 *    (with the strict meta-task carve-out), reviewer immutable git envelope,
 *    bash write tripwire, DIA-230 routing-order gate. The event carries
 *    sessionID/tool/id at top level and the tool args as `input` (V1 read them
 *    from output.args).
 *  - "execute.after" (ctx.tool.hook) - A2 child-session capture (from
 *    result.metadata.sessionID) + DIA-105
 *    edit-time formatter hook (PostToolUse pattern): after an agent edits a
 *    file via edit/write/patch, run `npx --no-install prettier --write` on the
 *    touched file(s) so formatting diffs do not accumulate until the DIA-094
 *    commit gate. NON-FATAL by construction: a missing/erroring formatter
 *    warns and never blocks the edit.
 *    Deliberately prettier-only (no eslint --fix) and repo-config-respecting
 *    (prettier natively honors .prettierignore/.prettierrc). The seam lives in
 *    lib/formatter.ts (ADR 16 keeps the formatter, retires its journal row).
 *  - bus events (ctx.event.subscribe) - C1 session lifecycle: session.created
 *    lane capture for the bash tripwire, session.deleted per-session eviction.
 *
 * Design rules enforced: DIA-217 ticket gate, DIA-230 routing-order gate,
 * reviewer immutable git envelope, DIA-260827-ft3z bash write tripwire, DIA-105
 * edit-time format (non-fatal, ignore-set-scoped, deterministic local
 * prettier). A5 final-message quality is orchestrator self-discipline only:
 * ADR 16 removed its journal row and this plugin never gates it.
 */
import { spawnSync } from "node:child_process"
import { join } from "node:path"
// V2 authoring SDK (DIA-261119-ui01). `@opencode-ai/plugin` is the V1 compat
// bridge; its `tool()` helper and `tool.schema` do not exist on 2.3.2.
import type { Plugin } from "@opencode/plugin"
// Shared error helpers, consolidated from this file and the since-removed
// needs-input plugin (DIA-260825-oyh). Explicit .ts extension: plugins load via
// node --experimental-strip-types as individual files (no bundler).
import { errorMessage } from "./lib/errors.ts"
// DIA-261112-exon W3-C: the V1 shell re-exports (A1 reference-identity dedup)
// and the Wy `.server` guards are gone - the V2 loader validates only the
// default export and never invokes a helper export.
import {
  ticketIdRegex,
  scanTickets,
  isMetaTaskBypass,
  resolveGoverningTicketId,
} from "./lib/ticket-gate.ts"
import { runEditTimeFormatter } from "./lib/formatter.ts"
import {
  evaluateRoutingGate,
  buildRoutingGateError,
  ROUTING_GATE_PREFIX,
} from "./lib/routing-gate.ts"
import { evaluateEnvelopeDuplication } from "./lib/envelope-gate.ts"
// DIA-260827-ft3z D5: pure bash write-tripwire classifier (rules live in lib;
// this file only resolves the lane and throws). Explicit .ts extension, same
// loading contract as the other lib imports above.
import { classifyBashWrite, protectedPathLiterals } from "./lib/bash-write-gate.ts"
// DIA-261231-1x6m: plugin-local tolerant manifest loader; derives tickets dir,
// runtime dir and learnings paths from .harness.yaml (defaults = fallback).
import { loadHarnessConfig } from "./lib/harness.ts"

// DIA-261204-k6mf: canonical ledger spelling of a ticket id - uppercase prefix,
// lowercase suffix (DIA-234). resolveGoverningTicketId returns the uppercase
// form; the materialized field and the grammar check use this form.
const canonicalTicketId = (prefix: string, id: string): string =>
  `${prefix}-${id.slice(prefix.length + 1).toLowerCase()}`

// DIA-261204-k6mf: lanes with NO ticket requirement at all - no governing-id
// resolution, no ticket status lookup, no block, whatever ids the brief quotes
// (a reviewer or researcher may cite a closed record for context).
// Read-only lanes and artifact writers legitimately run before an engineering
// ticket exists (recon, research, spec drafting) or after tickets close
// (memory writes, review). Only the implementation lane is gated, and an
// ABSENT / empty / unlisted lane is NOT exempt: this gate fires before the
// permission layer, so it cannot lean on the deny map to identify a lane.
const NO_TICKET_REQUIRED_LANES = new Set([
  "code-navigator",
  "researcher",
  "ai-specialist",
  "reviewer",
  "observer",
  "architector",
  "memory-manager",
  "analyst",
  "openspec-plan",
])

// Lane handed to the bash tripwire classifier when a session is unattributed
// (DIA-261203-uwmi B2). lib/bash-write-gate.ts is the hard-retain seam and
// returns `{ blocked: false }` for an undefined lane, so the CALLER must pass
// the scope lane (SCOPE_LANES = {"coder"}) to make an unknown session fail
// closed. Revisit only if that SCOPE_LANES set grows.
const TRIPWIRE_FAILCLOSED_LANE = "coder"

// === DIA-105 edit-time formatter hook (PostToolUse pattern) ===
//
// The repo enforces formatting only at COMMIT time (husky pre-commit DIA-094
// runs lint-staged: prettier --write + eslint --fix inside the dev container).
// This hook adds EDIT-time enforcement: when an agent edits a file, run the
// repo formatter immediately after the edit tool returns, so formatting diffs
// stop accumulating until commit. The commit gate REMAINS (DIA-094): this hook
// supplements, never replaces it.
//
// Design rules (DIA-105):
//  - NON-FATAL: a missing formatter, spawn error, or prettier error NEVER
//    breaks the agent's edit or the session. A tuiSafeWarn note is the worst
//    case (never a throw from the hook).
//  - Deterministic formatter: `npx --no-install prettier --write <file>`
//    (--no-install forces the LOCAL prettier 3.8.3 from node_modules — never
//    a network fetch, so behavior is identical to the DIA-094 lint-staged
//    path). prettier honors .prettierrc.json (singleQuote, printWidth 100)
//    and .prettierignore natively.
//  - Ignore set: paths under FORMATTER_IGNORE_PREFIXES are skipped entirely.
//    the runtime session dir, knowledge/, the ticket ledger dir and
//    openspec/changes/archive/ are EXPLICITLY out of scope (session artifacts,
//    research artifacts, hand-controlled ledger, archived specs). prettier's
//    own .prettierignore (node_modules/, dist/, .opencode/, tools/, etc.) is
//    additionally honored by prettier itself — belt and braces.
//  - Extension allow-list: prettier-parseable extensions ONLY (.ts, .tsx, .js,
//    .jsx, .mjs, .cjs, .vue, .css, .scss, .html, .md, .json, .jsonc, .yaml,
//    .yml). .py/.sh are EXCLUDED on purpose: prettier cannot parse them
//    ("No parser could be inferred"), and the repo formats those at commit
//    time via scripts/lint-python-files.sh (ruff) and `bash -n` (lint-staged
//    *.sh rule) — running prettier on them would warn on every python/shell
//    edit.
//  - Performance: files larger than FORMATTER_MAX_BYTES are skipped (binary /
//    generated blobs are never worth reformatting).
//  - Scope: only files the agent ACTUALLY touched (edit/write path, patch
//    paths extracted from the patch). No whole-tree passes.

// TICKET_ID_* regexes live in lib/ticket-gate.ts (A3 one shared instance)

/**
 * Assemble the dispatch text (description + "\n" + prompt) used by the DIA-217
 * ticket gate and meta-task carve-out. DIA-260820-jlu0 F4: extracted to remove
 * the triplicate inline assembly (no behavior change).
 */
function buildDispatchText(args: Record<string, unknown>): string {
  const description =
    typeof args.description === "string" ? args.description : ""
  const prompt = typeof args.prompt === "string" ? args.prompt : ""
  return `${description}\n${prompt}`
}

// Payload fields this plugin reads from the bus. Optional on purpose: the real
// union carries ~90 event members and only these are ever touched.
type BusEvent = {
  type: string
  data?: {
    sessionID?: string
    agent?: string
  }
}

// Live 2.3.2 tool ids (DIA-261119-ui01). The V1 ids task/bash/apply_patch are
// deliberately NOT accepted as aliases: the drift-guard tests assert they stay
// inert, because a host that emitted them would be a different contract and
// silently matching both would hide a real id change.
const TOOL_SUBAGENT = "subagent"
const TOOL_SHELL = "shell"
const TOOL_PATCH = "patch"

async function setup(ctx: Plugin.Context): Promise<() => Promise<void>> {
  // Child session id (task_id) -> agent name captured at dispatch. Used for
  // lane attribution (researcher/analyst gates, bash tripwire) after the
  // child session reports back.
  const childSessionAgent = new Map<string, string>()

  // DIA-260827-ft3z (tasks 4.2/4.3, design D5): sessionID -> agent name
  // captured from the session.created event (info.agent; precedent: the V1
  // needs-input plugin's sessionMeta). A best-effort WIDENING of the
  // childSessionAgent lookup above - it covers root sessions and dispatches
  // whose completed result carried no child id (the id arrives ONLY as
  // result.metadata.sessionID; no text parser exists any more) - NOT a
  // boundary. In-memory only: sessions predating a plugin/OpenCode restart and
  // task_revive sessions are never seeded here, and a session no map knows has
  // its protected-path writes DENIED - fail closed, never silently allowed.
  // See the bash tripwire branch in tool.execute.before for the honesty list.
  const sessionAgent = new Map<string, string>()

  // DIA-261112-exon B3: the loop backstop that replaced ToolCircuitBreaker and
  // its apoptosis propagation (both deleted in Commit A). In-memory only: one
  // streak per session, keyed by tool name + the call's arguments. Four
  // CONSECUTIVE byte-identical calls is a loop, not progress, so the fourth is
  // refused and the agent has to change approach. Any other tool or different
  // arguments resets the streak to 1; session.deleted drops the entry.
  const CALL_STREAK_LIMIT = 4
  // Gate advisories are multi-line; bound the replayed copy so the LOOP
  // STOP message stays readable in a tool result.
  const LAST_ERROR_LIMIT = 800

  function truncateLastError(text: string): string {
    return text.length > LAST_ERROR_LIMIT
      ? `${text.slice(0, LAST_ERROR_LIMIT)}...(truncated)`
      : text
  }

  // lastError carries the gate diagnostic that rejected the repeated call
  // (DIA-261112-exon E) so LOOP STOP can replay it on the 4th call.
  const callStreak = new Map<
    string,
    { key: string; count: number; lastError?: string }
  >()

  /** Order-insensitive JSON so identical arguments always yield one key. */
  function canonicalJson(value: unknown): string {
    if (value === null || typeof value !== "object") {
      return JSON.stringify(value) ?? "null"
    }
    if (Array.isArray(value)) {
      return `[${value.map(canonicalJson).join(",")}]`
    }
    const object = value as Record<string, unknown>
    return `{${Object.keys(object)
      .sort()
      .map((key) => `${JSON.stringify(key)}:${canonicalJson(object[key])}`)
      .join(",")}}`
  }

  /** Register one call; throw when it repeats the previous calls' key. */
  function checkDuplicateCall(
    sessionID: string,
    tool: string,
    args: unknown
  ): void {
    const key = `${tool}:${canonicalJson(args)}`
    const previous = callStreak.get(sessionID)
    const count = previous?.key === key ? previous.count + 1 : 1
    // Fresh literal on every call - the count recalculation above is what
    // resets the streak. lastError is carried forward ONLY while the key
    // matches, so a different call starts clean instead of replaying an
    // unrelated earlier streak's error.
    const record: { key: string; count: number; lastError?: string } = {
      key,
      count,
    }
    if (previous?.key === key && previous.lastError !== undefined) {
      record.lastError = previous.lastError
    }
    callStreak.set(sessionID, record)
    if (count >= CALL_STREAK_LIMIT) {
      // Replay the gate rejection the retries kept hitting, so the fourth
      // call reports WHY the loop existed, not only that it did.
      const detail =
        record.lastError === undefined
          ? ""
          : `\nThe repeated call was rejected by a gate each time. Last gate error:\n${record.lastError}`
      throw new Error(
        `LOOP STOP: "${tool}" called ${count} times in a row with identical arguments.\n` +
          "Action: change approach - pass different arguments, use a different tool, " +
          "or re-read the task instead of retrying the same call." +
          detail
      )
    }
  }

  /**
   * Diagnostics sink: stderr via console.warn, never stdout. stdout is the
   * TUI's channel (res007), so a raw console.log would corrupt the render.
   * DIA-233 originally mandated app.log; V2 has no ctx.client, so the same
   * single sink now writes to stderr with the level in the line.
   */
  function tuiSafeWarn(
    message: string,
    options?: {
      level?: "info" | "warn" | "error"  // Default: "warn"
    }
  ): void {
    const level = options?.level ?? "warn"
    console.warn(`[delegation-observer] ${level}: ${message}`)
  }

  // === tool.execute.before registration (gates) ===
  // V2 carries the tool args on `event.input` (typed unknown) and the call id
  // on `event.id`; each gate below narrows that one value once.
  await ctx.tool.hook("execute.before", async (event) => {
    // DIA-261112-exon B3: duplicate-call loop stop, first so it covers every
    // tool (see callStreak above). Deliberately before the policy gates: a
    // looping call must stop regardless of which gate would run next.
    checkDuplicateCall(event.sessionID, event.tool, event.input)

    // DIA-261112-exon E: ONE region around every policy gate below. The
    // body has no early returns, so a single catch covers the envelope,
    // ticket, tripwire and routing gates - per-gate wrappers would miss
    // the failEnvelope closure.
    try {
      const harnessConfig = loadHarnessConfig(ctx.location.directory)

      const input = {
        sessionID: event.sessionID,
        tool: event.tool,
      }
      // Capture the dispatch lane alongside the tool name - the live host
      // carries it in args.agent (V1: args.subagent_type).
      const taskArgRecord: Record<string, unknown> =
        input.tool === TOOL_SUBAGENT
          ? ((event.input ?? {}) as Record<string, unknown>)
          : {}
      const taskSubagent =
        typeof taskArgRecord.agent === "string" ? taskArgRecord.agent : undefined

      // Envelope VALIDATION phase (reviewer only): resolve the range and
      // build the envelope, but DO NOT mutate the prompt yet - every gate
      // below must see only the authored text. Injection happens after the
      // gates pass (see the ENVELOPE INJECTION phase). Validation keeps its
      // pre-existing precedence over the ticket gate (a bad range reports
      // REVIEWER ENVELOPE, not a ticket error).
      let envelopeInject: string | undefined
      // DIA-260827-4q3h: reviewer immutable git envelope. The reviewer lane
      // runs bash-denied (opencode.jsonc agent reviewer: edit/bash/task deny),
      // so it cannot resolve refs or run git diff/log itself — yet its prompt
      // contract requires reviewing a fixed-point delta. The hook pins the
      // range HERE (setup completes before the reviewer dispatches) and
      // appends the evidence in-memory to the reviewer prompt.
      // Contract: exactly one standalone ROLE marker line (review | audit)
      // across description+prompt; quoted/inline/fenced markers do not count.
      // Missing/dual/unknown hard-blocks with a mode error before any envelope
      // work. ROLE: review keeps the exactly-one FIXED_POINT marker contract;
      // ROLE: audit is the advisory section 2.5 audit mode and skips the
      // envelope entirely (a FIXED_POINT is inert).
      // For ROLE: review FIXED_POINT resolves via the lane worktree (rev-parse
      // base+HEAD, merge-base), captures three-dot diff + double-dot log, and
      // hard-blocks missing/multiple/unresolvable/empty leaving the prompt
      // unchanged. Reviewer-only: every other lane skips this block (inert).
      // Rollback = delete this block (reviewer falls back to file inspection).
      if (input.tool === TOOL_SUBAGENT && taskSubagent === "reviewer") {
        const reviewPrompt =
          typeof taskArgRecord.prompt === "string" ? taskArgRecord.prompt : ""
        // Single pre-injection source for BOTH the marker scan and the
        // authored-envelope gate below: the description+prompt text the
        // dispatch author actually wrote (DIA-261023-d6b9 hoist).
        const authoredDispatchText = buildDispatchText(taskArgRecord)
        // Strict standalone-line marker scan: a marker only counts when it is
        // an entire column-0 line outside fenced code, so quoted/inline prose,
        // blockquotes, diff lines, and echoed prompt snippets cannot match.
        const roleMarkers: string[] = []
        const fixedPoints: string[] = []
        let malformedFixedPoint = false
        let fenceChar: string | null = null
        for (const rawLine of authoredDispatchText.split(/\r?\n/)) {
          const line = rawLine.replace(/[ \t]+$/g, "")
          const trimmed = line.trimStart()
          if (trimmed.startsWith("```") || trimmed.startsWith("~~~")) {
            const char = trimmed.startsWith("```") ? "`" : "~"
            if (fenceChar === null) fenceChar = char
            else if (fenceChar === char) fenceChar = null
            continue
          }
          if (fenceChar !== null) continue
          const marker = /^ROLE[ \t]*:[ \t]*([A-Za-z0-9_-]+)[ \t]*$/i.exec(line)
          if (marker) roleMarkers.push(marker[1])
          // DIA-261217-k0io: strict standalone FIXED_POINT line in the same
          // loop (column-0, outside fences). A column-0 FIXED_POINT line that
          // fails the bare-ref charset is malformed, not silently absorbed.
          const fixedPoint = /^FIXED_POINT[ \t]*:[ \t]*([A-Za-z0-9._/~^-]+)$/i.exec(line)
          if (fixedPoint) fixedPoints.push(fixedPoint[1])
          else if (/^FIXED_POINT\b/i.test(line)) malformedFixedPoint = true
        }
        const failMode = (detail: string): never => {
          throw new Error(
            `REVIEWER MODE: MODE_ERROR: ${detail}\n` +
              "Action: include exactly one standalone ROLE marker line, either " +
              "'ROLE: review' (two-axis code review) or 'ROLE: audit' " +
              "(independent section 2.5 config audit), on its own column-0 line " +
              "in the reviewer dispatch description or prompt."
          )
        }
        if (roleMarkers.length === 0) {
          failMode(
            "no ROLE marker found (missing standalone ROLE: review or ROLE: audit line)"
          )
        }
        if (roleMarkers.length > 1) {
          failMode(
            `multiple ROLE markers found (${roleMarkers.length}; expected exactly one standalone ROLE: review or ROLE: audit line)`
          )
        }
        const role = roleMarkers[0].toLowerCase()
        if (role !== "review" && role !== "audit") {
          failMode(
            `unknown ROLE marker '${roleMarkers[0]}' (expected ROLE: review or ROLE: audit)`
          )
        }
        if (role === "review") {
          const failEnvelope = (detail: string): never => {
            throw new Error(
              `REVIEWER ENVELOPE: ${detail}\n` +
                "Action: include exactly one standalone column-0 " +
                "'FIXED_POINT: <base-ref>' line (branch, tag, or commit OID; " +
                "no backticks, quotes, or trailing punctuation) in the " +
                "reviewer dispatch; any malformed column-0 FIXED_POINT line " +
                "is rejected. The range is pinned from this marker before " +
                "review starts."
            )
          }
          // DIA-261023-d6b9 Variant A: zero authored envelope blocks. Counted
          // PRE-injection - the one legitimate block is appended to
          // taskArgRecord.prompt below, after this gate, so any line-anchored
          // fence opener in the authored text is hand-written. Count==1 is the
          // defect here, so it throws; no advisory path.
          const authoredEnvelope = evaluateEnvelopeDuplication(authoredDispatchText)
          if (authoredEnvelope.violation) {
            failEnvelope(
              `authored reviewer dispatch contains ${authoredEnvelope.count} hand-written IMMUTABLE_GIT_ENVELOPE fence block(s). Action: the payload must carry zero envelope text - author only the single bare 'FIXED_POINT: <base-ref>' marker line; the hook supplies the envelope`
            )
          }
          if (malformedFixedPoint) {
            failEnvelope(
              "malformed FIXED_POINT line; author a standalone column-0 " +
                "'FIXED_POINT: <bare-ref>' line with no backticks, quotes, " +
                "or trailing punctuation"
            )
          }
          if (fixedPoints.length === 0) {
            failEnvelope("reviewer dispatch has no standalone FIXED_POINT marker line")
          }
          if (fixedPoints.length > 1) {
            failEnvelope(
              `reviewer dispatch has ${fixedPoints.length} FIXED_POINT markers ` +
                "(exactly one standalone column-0 line required)"
            )
          }
          const baseRef = fixedPoints[0]
          // Live 2.3.2: ctx.worktree is a SERVICE OBJECT ({list, create, ...}),
          // not a path - the workspace path is ctx.location.directory. Feeding
          // the object to spawnSync would make every reviewer dispatch
          // unresolvable ("[object Object]").
          const gitCwd = ctx.location.directory
          const runGit = (args: string[]): string | null => {
            try {
              const res = spawnSync("git", args, {
                cwd: gitCwd,
                encoding: "utf-8",
                timeout: 10_000,
              })
              if (res.error || res.status !== 0) return null
              return (res.stdout ?? "").toString()
            } catch {
              return null
            }
          }
          const baseOid: string =
            runGit(["rev-parse", "--verify", baseRef])?.trim() ?? ""
          const headOid: string =
            runGit(["rev-parse", "--verify", "HEAD"])?.trim() ?? ""
          if (baseOid === "" || headOid === "") {
            failEnvelope(
              `cannot resolve range (base='${baseRef}'${baseOid ? "" : " unresolvable"}${headOid ? "" : ", HEAD unresolvable"} in '${gitCwd}': not a git worktree or bad ref?)`
            )
          }
          const mergeBaseOid: string =
            runGit(["merge-base", baseOid, headOid])?.trim() ?? ""
          if (mergeBaseOid === "") {
            failEnvelope(
              `no merge-base between '${baseRef}' (${baseOid}) and HEAD (${headOid}) (unrelated histories?)`
            )
          }
          // Tri-state: null = capture failed (block); "" = captured but empty
          // (falls through to the empty-range check below). --no-ext-diff:
          // external diff drivers (gitconfig diff.external) must not change
          // reviewer evidence; the envelope always carries stock git output.
          const diffOut = runGit(["diff", "--no-color", "--no-ext-diff", `${baseOid}...${headOid}`])
          const logOut = runGit(["log", "--no-color", "--no-ext-diff", `${baseOid}..${headOid}`])
          if (diffOut === null || logOut === null) {
            failEnvelope(
              `could not capture diff/log for range ${baseOid}..${headOid}`
            )
          }
          const diff: string = diffOut ?? ""
          const log: string = logOut ?? ""
          if (diff.trim().length === 0 && log.trim().length === 0) {
            failEnvelope(
              `empty range: '${baseRef}' (${baseOid})..HEAD (${headOid}) has no commits and no changes (nothing to review)`
            )
          }
          const envelope = [
            "```IMMUTABLE_GIT_ENVELOPE",
          // Provenance line: because the hook mutates task args in place, the
          // injected block may be visible in the author's own prior dispatch if
          // the transcript renders post-hook args (that render path is NOT
          // verified - OpenCode core ships as a compiled binary), so the fence
          // carries an unmistakable "not authored text" marker.
          // Constraints: ASCII, no backticks, and only the colon-free spellings
          // of the scan tokens (marker scan, WORKTREE extraction, ticket gate)
          // - this diff rides into future reviewer envelopes, so a colon-form
          // token here would compete with the post-injection extractors.
          "# provenance: injected by the delegation-observer pre-spawn hook; not authored text; never reproduce this block",
          `worktree: ${gitCwd}`,
          `base_ref: ${baseRef}`,
          `base_oid: ${baseOid}`,
          `head_oid: ${headOid}`,
          `merge_base_oid: ${mergeBaseOid}`,
          "--- diff (three-dot) ---",
          diff.trimEnd(),
          "--- log (double-dot) ---",
          log.trimEnd(),
          "```",
          ].join("\n")
          envelopeInject = `${reviewPrompt}\n\n${envelope}\n`
        }
      }

      // === DIA-217: Universal ticket gate (juxtacrine) ===
      // Every task() dispatch must resolve to a valid ticket_id. OpenCode's
      // native task schema does not expose that project extension, so the hook
      // materializes a tagged governing ticket (or one unambiguous literal
      // DIA ID) from the dispatch text before applying the hard synchronous
      // gate. Biological equivalent:
      // juxtacrine signaling -- direct contact between dispatching cell
      // (orchestrator) and target cell (agent).
      //
      // Check order:
      //   1. ticket_id field present in task args -> validate format + file
      //   2. field missing + one tagged governing ticket -> materialize it
      //   3. field missing + one literal DIA ID in text -> materialize it
      //   4. field missing + no unambiguous governing ID -> block
      //   5. ticket_id present but invalid format -> block (DIA-217 GATE)
      //   6. ticket_id present, format valid, file not found or not OPEN -> block (DIA-217 GATE)
      //   7. ticket_id present, format valid, ticket OPEN -> proceed
      //
      // Fail-closed on scan errors: a missing/unreadable tickets directory leaves
      // ticketStatus null and hard-blocks the dispatch (DIA-217 GATE) -- a broken
      // gate must never fail open.
      if (input.tool === TOOL_SUBAGENT) {
        // === DIA-260820-jlu0 meta-task carve-out, narrowed by DIA-260831-h3i4 F3 ===
        // Removes the chicken-and-egg deadlock: a brand-new ticket's ID is
        // generated by `scripts/tickets new` with a random suffix, so the task()
        // that creates the ticket cannot cite its own future ID. The weak-
        // correlation path requires citing a known (but absent) ID, which is
        // impossible for a fresh ticket. This carve-out lets ONLY the strict
        // procedural shape bypass the DIA-217 ticket_id resolution/hard-block
        // WITHOUT a ticket ID, emitting a TUI warn: the literal
        // `scripts/tickets new` as a real command outside quotes (or the
        // verified bookkeeping + closed-ticket pair), with no shell
        // separators / redirection / substitution, no config paths, and no
        // additional task scope in the field. Mixed engineering + procedural
        // text hard-blocks. Natural-language substrings and the bare
        // [META-TASK] marker authorize nothing (they occur inside
        // engineering text).
        // F2: it sets `metaTaskBypass` and does NOT early-return from the whole
        // hook -- so the dispatch still reaches the DIA-230 routing-order gate,
        // which is a separate `if (input.tool === TOOL_SUBAGENT)` block after
        // this one. Only the DIA-217 resolution block below is skipped.
        // DIA-260831-h3i4 F3 (developer-directed, cycle 2): prompt and
        // description are checked SEPARATELY against the strict procedural
        // shape - never merged. Each field must independently satisfy it;
        // any extra engineering text, other command, or config path in
        // either field hard-blocks with no bypass warn.
        const metaTaskBypass = isMetaTaskBypass(
          typeof taskArgRecord.prompt === "string" ? taskArgRecord.prompt : "",
          typeof taskArgRecord.description === "string"
            ? taskArgRecord.description
            : ""
        )
        if (metaTaskBypass) {
          tuiSafeWarn(
            "[meta-task] bypassing ticket gate for scripts/tickets new invocation"
          )
        }

        // DIA-260824-p3hf: the native task tool schema cannot carry project
        // extension fields. Prefer an explicit governing-ticket marker so
        // policy references cannot make an otherwise attributable call
        // ambiguous; fall back to one unique literal ID.
        // F2: skip the entire DIA-217 resolution/hard-block when the meta-task
        // carve-out fired; the dispatch then continues to the DIA-230
        // routing-order gate below (the section-10 correlation check is
        // retired - DIA-261204-k6mf).
        if (!metaTaskBypass) {
        // DIA-261204-k6mf lane policy: ONLY the implementation lane resolves a
        // governing id and requires it to be OPEN. An exempt lane carries no
        // ticket requirement at all - no id resolution, no status lookup, no
        // block - so a brief may cite a closed or unknown record for context.
        // An ABSENT, empty or unlisted lane is NOT exempt: this gate fires
        // before the permission layer, so an unknown lane is treated like coder
        // (fail closed).
        const dispatchLane =
          typeof taskArgRecord.agent === "string"
            ? taskArgRecord.agent.trim()
            : ""
        if (!NO_TICKET_REQUIRED_LANES.has(dispatchLane)) {
        let ticketId =
          typeof taskArgRecord.ticket_id === "string"
            ? taskArgRecord.ticket_id
            : ""
        if (!ticketId) {
          // DIA-261204-k6mf: ONE resolver owns id semantics (shared with the
          // routing gate). A single `Governing ticket:` line decides and
          // incidental/historical ids are context; competing markers are
          // ambiguous and resolve to no id, which blocks the gated lane.
          const resolution = resolveGoverningTicketId(
            buildDispatchText(taskArgRecord),
            harnessConfig.tickets.prefix
          )
          if (resolution.id) {
            // Canonical spelling: the ledger form, not the resolver's
            // uppercase form. Canonicalization happens HERE, on a value the
            // resolver produced - never on an explicit field value below.
            ticketId = canonicalTicketId(harnessConfig.tickets.prefix, resolution.id)
            taskArgRecord.ticket_id = ticketId
          }
        }

        if (!ticketId) {
          throw new Error(
            `DIA-217 GATE: task() dispatch requires an unambiguous governing ${harnessConfig.tickets.prefix} ticket ID in its description or prompt.\n` +
              `Action: include 'Governing ticket: ${harnessConfig.tickets.prefix}-NNN' or 'campaign ticket ${harnessConfig.tickets.prefix}-YYMMDD-XXXX' in the task text.`
          )
        }

        // DIA-234: accept both sequential (DIA-NNN) and datetime (DIA-YYMMDD-XXXX) formats.
        // Lowercase-only enforcement: generator produces lowercase suffixes, no /i flag.
        // F3 (review finding): validate the string as it arrived. An explicit
        // ticket_id must match the grammar itself; rewriting it first could
        // turn an arbitrary value into a valid-looking id and pass the gate on
        // a string the caller never wrote.
        if (!ticketIdRegex(harnessConfig.tickets.prefix).test(ticketId)) {
          throw new Error(
            `DIA-217 GATE: invalid ticket_id format '${ticketId}'. Expected ${harnessConfig.tickets.prefix}-NNN or ${harnessConfig.tickets.prefix}-YYMMDD-XXXX.`
          )
        }

        // DIA-260827-mgfv: exact lookup through the single ticket scanner
        // (scanTickets is the single ticket scanner), then
        // require the resolved ticket to be OPEN. FAIL CLOSED: not found, not
        // OPEN, or scan/read error all hard-block the dispatch.
        const ticketsDir = join(ctx.location.directory, harnessConfig.tickets.dir)
        const normalizedId = ticketId.toUpperCase()
        let ticketStatus: string | null = null
        try {
          const scanned = scanTickets(ticketsDir, undefined, harnessConfig.tickets.prefix)
          const hit = scanned.find((t) => t.id === normalizedId)
          ticketStatus = hit ? hit.status : null
        } catch {
          // scanTickets throws on missing dir / read error -> fail closed
          // (ticketStatus stays null, which blocks below).
        }

        if (ticketStatus !== "OPEN") {
          throw new Error(
            `DIA-217 GATE: ticket_id '${ticketId}' ${ticketStatus === null ? "not found in" : "is not OPEN in"} tickets directory. ` +
              `Engineering work requires an existing OPEN ${harnessConfig.tickets.prefix} ticket.`
          )
        }
        }
        }
      }

      // === DIA-260827-ft3z D5: bash write tripwire (task 4.2) ===
      // Accident protection for the implementation lane that keeps a
      // shell. A throw from this hook skips item.execute (the established
      // block mechanism in this file, same as the reviewer/ticket gates
      // above), and it fires BEFORE the permission layer because permission
      // evaluation lives inside each tool's execute body via ctx.ask.
      // NOT a boundary: the classifier reads a command string and cannot see
      // interpreter writes (python3 -c, node -e) or future tools. The typed
      // fetch tool (D1-D4) is the provable control.
      //
      // Attribution FAILS CLOSED (DIA-261203-uwmi B2). A session neither map
      // knows is classified as the scope lane, so a protected write from it is
      // DENIED instead of silently allowed; before this, a dispatch result
      // without `metadata.sessionID` left no child entry and the guard quietly
      // stopped guarding that child. The four attribution gaps:
      //   1. root sessions never dispatched through task() - covered by the
      //      sessionAgent backfill (session.created info.agent) below;
      //   2. sessions created before a plugin or OpenCode restart - NOT
      //      attributed: both maps are in-memory only and are never seeded from
      //      disk (their protected writes are now blocked, not allowed);
      //   3. task_revive sessions - NOT attributed: a revive emits no
      //      session.created and no subagent result;
      //   4. dispatches whose result carried no metadata.sessionID - NOT
      //      attributed (blocked; the after hook warns).
      // The backfill covers cases 1 and 4 ONLY when session.created reports an
      // agent. Nobody may read this tripwire as policing pre-restart or revived
      // sessions -- it denies their protected writes and attributes nothing.
      if (input.tool === TOOL_SHELL) {
        // Same runtime args contract as the gates above: tool args live on
        // event.input.
        const bashArgs = (event.input ?? {}) as Record<string, unknown>
        const command = typeof bashArgs.command === "string" ? bashArgs.command : undefined
        if (command !== undefined) {
          const lane =
            childSessionAgent.get(input.sessionID) ?? sessionAgent.get(input.sessionID)
          const verdict = classifyBashWrite(
            command,
            lane ?? TRIPWIRE_FAILCLOSED_LANE,
            ctx.location.directory
          )
          if (verdict.blocked) {
            const why =
              lane === undefined
                ? "Attribution FAILED: this session is unknown to the plugin (its dispatch " +
                  "result carried no session id, or it predates a plugin restart / is a " +
                  "task_revive session), so the write cannot be attributed to a known lane " +
                  "and is DENIED (fail closed).\n" +
                  "Action: route the write through the project scripts/tools, or re-dispatch " +
                  "so the child session id reaches the plugin."
                : "Accident protection for coder (DIA-260827-ft3z design D5): " +
                  `writes resolving under ${protectedPathLiterals(harnessConfig).join(", ")} ` +
                  "are denied before execution.\n" +
                  "Action: pick a destination outside the protected set."
            throw new Error(
              `PROTECTED-PATH TRIPWIRE: bash write denied (rule: ${verdict.rule}) -> ${verdict.target}\n` +
                why
            )
          }
        }
      }

      // === JUXTACRINE MODULE -- Synchronous signal recognition ===
      // These hooks recognize dispatch patterns at execution boundary.
      // Biological equivalent: signal recognition at cell surface.
      //
      // DIA-230 routing-order gate (blocking) only. The downstream section-10
      // ticket-correlation check (DIA-063) was RETIRED by DIA-261204-k6mf: it
      // duplicated the DIA-217 gate above, and its scope predicate could not
      // match a normal dispatch once that gate had passed. The routing rule is
      // a DIFFERENT gate and is preserved.
      if (input.tool === TOOL_SUBAGENT) {
        try {
          // Same runtime args contract as the gates above: tool args live on
          // event.input.
          const args = (event.input ?? {}) as Record<string, unknown>
          const subagentType =
            typeof args.agent === "string" ? args.agent : ""
          const dispatchText = buildDispatchText(args)

          // === DIA-230: Routing-order gate (blocking) ===
          // Decision logic lives in ./lib/routing-gate.ts (DIA-260827-uv:
          // single source of truth shared with the node:test suite).
          // Fires for ALL subagent calls where the dispatch lane is coder and
          // the prompt contains config-work paths. BLOCKING: the dispatch is
          // rejected when no on-disk ai-specialist gate record exists for the
          // dispatch's governing DIA ticket (DIA-261112-exon, ADR 16). Same
          // blocking pattern as the other gates.
          const gateResult = evaluateRoutingGate({
            subagentType,
            dispatchText,
            learningsDir: join(
              ctx.location.directory,
              harnessConfig.paths.runtime_dir,
              "learnings/external-patterns"
            ),
            learningsIndexPath: join(
              ctx.location.directory,
              harnessConfig.paths.runtime_dir,
              "learnings/index.md"
            ),
            runtimeDir: harnessConfig.paths.runtime_dir,
            ticketPrefix: harnessConfig.tickets.prefix,
          })
          if (gateResult.violation) {
            throw buildRoutingGateError()
          }
        } catch (err) {
          // Only the routing-gate block re-throws; any other error (fs error
          // inside the gate) stays fail-soft -- a broken gate is worse than no
          // gate.
          if (
            err instanceof Error &&
            err.message.startsWith(ROUTING_GATE_PREFIX)
          ) {
            throw err
          }
          tuiSafeWarn(
            `[DIA-230] routing-gate evaluation failed, allowing dispatch: ${errorMessage(err)}`
          )
        }
      }

      // ENVELOPE INJECTION phase: the gates above read only the authored
      // text; the captured range is appended only now, once every gate has
      // passed. The prompt is mutated in place so the reviewer receives the
      // evidence (the only observable the harness and the host share).
      if (envelopeInject !== undefined) {
        taskArgRecord.prompt = envelopeInject
      }
    } catch (err) {
      // Attach the rejection to the streak that is about to be retried,
      // then rethrow the ORIGINAL error object: the propagating throw is
      // the V2 block contract, and a wrapper would change what the model
      // sees. Nothing is swallowed here.
      const message = errorMessage(err)
      const streak = callStreak.get(event.sessionID)
      if (streak !== undefined && message !== undefined) {
        streak.lastError = truncateLastError(message)
      }
      throw err
    }
  })

  // === tool.execute.after registration (A2 + DIA-105 formatter) ===
  // V2 carries the call args on event.input, and the tool result (or the
  // failure, on status "error") rides on the event itself.
  await ctx.tool.hook("execute.after", async (event) => {
    // Live 2.3.2 result: the tool's own output is event.result and
    // metadata.sessionID is the child session id for a subagent dispatch. A
    // completed dispatch carries NO state="completed" / <task id= / task_id: /
    // <task_result> marker, and metadata.status stays "running" forever -
    // success is ONLY event.status. `result` is absent on the error arm, so
    // the status discriminant narrows it.
    const succeeded = event.status !== "error"
    const metaSessionID =
      event.status === "completed" &&
      typeof event.result.metadata?.sessionID === "string"
        ? event.result.metadata.sessionID
        : undefined

    // === PARACRINE MODULE -- Local non-lethal signals ===
    // These hooks modify behavior but don't block execution.
    // Biological equivalent: local diffusion to nearby cells.
    //
    // DIA-105: format the file(s) the agent just touched, before the edit
    // result returns. Non-fatal by contract (see the design rules at the top).
    if (
      event.tool === "edit" ||
      event.tool === "write" ||
      event.tool === TOOL_PATCH
    ) {
      try {
        runEditTimeFormatter(
          { tool: event.tool, args: event.input },
          { spawnSync, workspaceRoot: ctx.location.directory }
        )
      } catch (err) {
        // Absolute last resort — never let a formatter defect reach the
        // tool result / session. warn + continue is the DIA-105 contract.
        tuiSafeWarn(
          `[DIA-105] formatter hook error: ${errorMessage(err)}`
        )
      }
      return
    }

    if (event.tool !== TOOL_SUBAGENT) return

    // A2 (B3): child identity is result.metadata.sessionID on 2.3.2 - the
    // only source; a completed result carries no id marker in its text.
    // DIA-261203-uwmi B2: when a completed dispatch yields no id the child
    // lane stays unattributed, so warn (silent loss hid the guard). The bash
    // tripwire no longer fails open on the unknown lane.
    const taskId = metaSessionID
    if (!taskId && succeeded) {
      tuiSafeWarn(
        "[delegation-observer] completed subagent result carried no metadata.sessionID; child lane unattributed until session.created"
      )
    }

    const taskArgs = (event.input ?? {}) as Record<string, unknown>
    const agentName =
      typeof taskArgs.agent === "string" && taskArgs.agent
        ? taskArgs.agent
        : "subagent"
    if (taskId) childSessionAgent.set(taskId, agentName)
  })

  // === ENDOCRINE MODULE -- Systemic broadcast ===
  // These handlers affect the entire system state.
  // Biological equivalent: hormones via bloodstream.
  //
  // C1: session lifecycle events arrive through the bus subscription below;
  // session.created / session.deleted are NOT named hooks. V2 nests payloads
  // under event.data (V1 used event.properties). The context-usage and
  // auto-compaction branches are gone: handoffs and compaction are strictly
  // manual on V2 (DIA-261119-ui01).
  async function handleBusEvent(event: BusEvent): Promise<void> {
    const data = event.data
    switch (event.type) {
      case "session.created": {
        if (!data?.sessionID) return
        // DIA-260827-ft3z task 4.3: lane backfill for the bash write
        // tripwire (precedent: the V1 needs-input plugin's sessionMeta.agent).
        // Covers sessions created after plugin load - root sessions and
        // dispatches whose completed result carried no child id (the id
        // arrives ONLY as result.metadata.sessionID; no text parser exists any
        // more) - and only those. Pre-restart and task_revive sessions never
        // land here; a session that cannot be attributed has its protected
        // writes DENIED (fail closed - see the tripwire honesty list).
        if (typeof data.agent === "string" && data.agent) {
          sessionAgent.set(data.sessionID, data.agent)
        }
        return
      }

      case "session.deleted": {
        // V2 setup runs ONCE per location, so every per-session map is
        // process-global. Without this eviction a finished session's state
        // lives for the host lifetime (contract section 7 state-lifetime inversion).
        const sessionID = data?.sessionID
        if (!sessionID) return
        childSessionAgent.delete(sessionID)
        sessionAgent.delete(sessionID)
        // DIA-261112-exon B3: drop the loop-detector streak with the session.
        callStreak.delete(sessionID)
        return
      }

      default:
        return
    }
  }

  // Event drain: `subscribe` is an AsyncIterable, never awaited in setup (a
  // pending next() would hold setup open forever). `stopped` plus the
  // iterator's return() ends the loop on reload; the cleanup below owns both.
  let stopped = false
  const iterator = ctx.event
    .subscribe({
      types: [
        "session.created",
        "session.deleted",
      ],
    })
    [Symbol.asyncIterator]()
  void (async () => {
    try {
      while (!stopped) {
        const next = await iterator.next()
        if (stopped || next.done) return
        await handleBusEvent(next.value as BusEvent)
      }
    } catch (err) {
      // Fail-soft: a broken stream must not surface as an unhandled rejection.
      if (!stopped) {
        tuiSafeWarn(
          `[delegation-observer] event drain failed: ${errorMessage(err)}`
        )
      }
    }
  })()

  // Cleanup owns only the event drain now: the plugin keeps no on-disk state
  // and no timer, so unload has nothing to flush. Idempotent: hot reload may
  // run it twice.
  let closed = false
  const cleanup = async (): Promise<void> => {
    if (closed) return
    closed = true
    stopped = true
    try {
      await iterator.return?.()
    } catch {
      // The drain may already have finished; nothing left to unwind.
    }
  }

  return cleanup
}

const delegationObserver = {
  id: "delegation-observer",
  setup,
} satisfies Plugin.Plugin

export default delegationObserver
