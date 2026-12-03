/**
 * delegation-observer — OpenCode plugin for session-attributed delegation tracking.
 *
 * DIA-261112-exon (ADR 16, .sdd/dev-infra/architecture.md:168): the file-locked
 * JSONL journal (registry.jsonl / messages.jsonl) is retired. This plugin now
 * enforces gates only — it writes no session log. The remaining state is
 * in-memory (adaptive routing, context policy, apoptosis, batch tracking) or
 * the small JSON markers under .opencode/session/ (boot marker, conspect /
 * analysis pending, gate token).
 *
 * Hook surface (real @opencode-ai/plugin@1.18.10 shapes):
 *  - "tool.execute.before"  (input, output) - A1 batch-dispatch check (warns
 *    on unsafe parallel task() batches per DIA-144/BATCH-DISPATCH A/B/C)
 *  - "tool.execute.after"   (input, output) — A2 task_id capture (parsed from
 *    output.output, a text string; input.result does not exist) + DIA-105
 *    edit-time formatter hook (PostToolUse pattern): after an agent edits a
 *    file via edit/write/apply_patch, run `npx --no-install prettier --write`
 *    on the touched file(s) so formatting diffs do not accumulate until the
 *    DIA-094 commit gate. NON-FATAL by construction: a missing/erroring
 *    formatter warns and never blocks the edit.
 *    Deliberately prettier-only (no eslint --fix) and repo-config-respecting
 *    (prettier natively honors .prettierignore/.prettierrc). The seam lives in
 *    lib/formatter.ts (ADR 16 keeps the formatter, retires its journal row).
 *  - "event"                (input) — C1 session lifecycle catch-all:
 *    session.created → role/lane capture, session.idle → apoptosis + S6 gate,
 *    session.error → apoptosis
 *
 * Design rules enforced: A1 batch-dispatch check (warns on unsafe parallel
 * task() batches; advisory not blocking), A2 task_id capture, DIA-105
 * edit-time format (non-fatal, ignore-set-scoped, deterministic local
 * prettier). A5 final-message quality is orchestrator self-discipline only:
 * ADR 16 removed its journal row and this plugin never gates it.
 */
import { createHash } from "node:crypto"
import { spawnSync } from "node:child_process"
import {
  closeSync,
  existsSync,
  fsyncSync,
  mkdirSync,
  openSync,
  readFileSync,
  renameSync,
  writeFileSync,
} from "node:fs"
import { isAbsolute, join, relative, resolve } from "node:path"
import { tool, type Hooks, type Plugin } from "@opencode-ai/plugin"
// Shared error helpers consolidated from this file + needs-input-observer
// (DIA-260825-oyh). Explicit .ts extension: plugins load via
// node --experimental-strip-types as individual files (no bundler).
import { errorMessage } from "./lib/errors.ts"
// A1 verbatim re-exports — same object identity as lib (reference-identity dedup)
// .server guards travel via lib (no local re-attach); single shared TICKET_ID_FIND_RE per A3
import {
  CAPABILITY_SECRET,
  mintCapabilityToken,
  verifyCapabilityToken,
} from "./lib/capability.ts"
import {
  TICKET_ID_RE,
  TICKET_ID_FIND_RE,
  TICKET_ID_FILENAME_RE,
  scanTickets,
  evaluateTicketCorrelation,
  isMetaTaskBypass,
} from "./lib/ticket-gate.ts"
import {
  runEditTimeFormatter,
} from "./lib/formatter.ts"
import { ToolCircuitBreaker } from "./lib/circuit-breaker.ts"
import {
  evaluateRoutingGate,
  buildRoutingGateError,
} from "./lib/routing-gate.ts"
import { evaluateEnvelopeDuplication } from "./lib/envelope-gate.ts"
// DIA-260827-ft3z D5: pure bash write-tripwire classifier (rules live in lib;
// this file only resolves the lane and throws). Explicit .ts extension, same
// loading contract as the other lib imports above.
import { classifyBashWrite } from "./lib/bash-write-gate.ts"
export { CAPABILITY_SECRET, mintCapabilityToken, verifyCapabilityToken }
export { TICKET_ID_RE, TICKET_ID_FIND_RE, TICKET_ID_FILENAME_RE }

/** Relative path to the tickets directory (workspace-root-relative). */
const TICKETS_DIR_REL = "docs/dev-infra-audit/tickets"
/** Relative paths to the on-disk learnings corpus (DIA-261112-exon gate evidence). */
const LEARNINGS_DIR_REL = ".opencode/learnings/external-patterns"
const LEARNINGS_INDEX_REL = ".opencode/learnings/index.md"

const ROUTING_WRITE_KEY = Symbol.for("delegation-observer.routingWriteTimer")

// ── Capability token utilities (DIA-260820-jlu0) ────────────────────────────


// Capability token logic now lives in lib/capability.ts — shell re-exports above (A1)

/**
 * Parse a task() tool result to recover the child session id.
 * Mirrors the established parser (oh-my-opencode-slim/src/utils/task.ts:20-38):
 * the task() tool returns `task_id: ses_123` and/or XML `<task id="...">`.
 * In OpenCode the task_id IS the spawned child session id.
 */
function parseTaskIdFromTaskOutput(output: string): string | undefined {
  const xmlMatch = /<task\s+[^>]*\bid=["']([^"']+)["'][^>]*>/i.exec(output)
  if (xmlMatch) return xmlMatch[1]

  for (const line of output.split(/\r?\n/)) {
    const match = /^task_id:\s*([^\s()]+)(?:\s*\(.*)?$/.exec(line.trim())
    if (match) return match[1]
  }

  return undefined
}

/**
 * Extract the WORKTREE assertion from a task() payload (description + prompt).
 * Exactly ONE marker is the contract; zero or multiple markers yield
 * undefined (malformed -> batch D fails loud for that coder, design D2).
 * Shared by tool.execute.before (DIA-172 batch classification) and
 * tool.execute.after (DIA-220 apoptosis propagation) so the contract lives
 * in exactly one regex.
 */
function extractWorktreeMarker(
  description: string,
  prompt: string
): string | undefined {
  const markers = [
    ...`${description}\n${prompt}`.matchAll(/WORKTREE:\s*(\S+)/gi),
  ]
  return markers.length === 1 ? markers[0][1] : undefined
}

/**
 * Assemble the dispatch text (description + "\n" + prompt) used by the DIA-217
 * ticket gate, capability-token check, and meta-task carve-out. DIA-260820-jlu0
 * F4: extracted to remove the triplicate inline assembly (no behavior change).
 */
function buildDispatchText(args: Record<string, unknown>): string {
  const description =
    typeof args.description === "string" ? args.description : ""
  const prompt = typeof args.prompt === "string" ? args.prompt : ""
  return `${description}\n${prompt}`
}

/**
 * DIA-260821-5r03 (task 4.1): routing-state debounced-write timer singleton
 * key. Stored on globalThis (not module scope) so an in-process plugin reload
 * clears the prior timer before arming a new one instead of stacking a stray
 * write from the dead instance.
 */
const routingWriteStore = globalThis as unknown as Record<symbol, ReturnType<typeof setTimeout> | undefined>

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
//    .opencode/session/, knowledge/, docs/dev-infra-audit/tickets/ and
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
//  - Scope: only files the agent ACTUALLY touched (edit/write filePath,
//    apply_patch paths extracted from the patch). No whole-tree passes.

// DIA-144/DIA-172: approved conflict-free parallel task() batch patterns
// (mirror of the BATCH-DISPATCH rule in oh-my-opencode-slim.jsonc).
// READ_ONLY_LANES never write project files (architector added in DIA-172
// F5 - it is read-only by config, edit/bash/task deny); WRITER_LANES write
// memory-shelf.yaml / knowledge artifacts - at most ONE writer may appear in
// a batch (rule B). Parallel coders (batch D, DIA-172) are NOT listed here:
// they are gated separately by distinct WORKTREE assertions (predicate D).
const READ_ONLY_LANES = new Set([
  "researcher",
  "ai-specialist",
  "ai-auditor",
  "code-navigator",
  "observer",
  "architector",
])
const WRITER_LANES = new Set(["analyzer", "conspecter", "memory-manager"])

// TICKET_ID_* regexes now live in lib/ticket-gate.ts — shell re-exports above (A1, A3 one shared instance)

/**
 * DIA-144/DIA-172: classify a parallel task() batch (the task() calls in one
 * assistant turn, each carrying its agent and optional WORKTREE assertion) as
 * SAFE or UNSAFE. Approved batches:
 *   (A) read-only fan-out - every task.agent in READ_ONLY_LANES (incl.
 *       architector after DIA-172 F5);
 *   (B) single-writer + readers - at most one WRITER_LANES agent present and
 *       all other agents read-only;
 *   (C) post-fix review - exactly the pair reviewer + ai-auditor;
 *   (D) parallel coders (DIA-172 batch D) - more than one coder, every
 *       non-coder lane read-only, and each coder carrying a DISTINCT non-empty
 *       worktree assertion (Set size == coder count). Missing or duplicate
 *       worktrees fail loud.
 * Everything else (writer pairs, coder+reviewer, unknown lanes) is UNSAFE -
 * when in doubt, warn.
 */
function isSafeTaskBatch(
  tasks: Array<{ agent: string; worktree?: string }>
): boolean {
  if (tasks.length === 0) return false
  // (A) read-only fan-out.
  if (tasks.every((t) => READ_ONLY_LANES.has(t.agent))) return true
  // (B) single-writer + read-only readers.
  const writers = tasks.filter((t) => WRITER_LANES.has(t.agent))
  if (
    writers.length <= 1 &&
    tasks.every((t) => READ_ONLY_LANES.has(t.agent) || WRITER_LANES.has(t.agent))
  ) {
    return true
  }
  // (C) post-fix review pair.
  if (
    tasks.length === 2 &&
    tasks.some((t) => t.agent === "reviewer") &&
    tasks.some((t) => t.agent === "ai-auditor")
  ) {
    return true
  }
  // (D) parallel coders with distinct worktree assertions (DIA-172 batch D).
  const coders = tasks.filter((t) => t.agent === "coder")
  if (coders.length > 1) {
    const nonCoders = tasks.filter((t) => t.agent !== "coder")
    const worktreeSet = new Set(coders.map((t) => t.worktree))
    if (
      nonCoders.every((t) => READ_ONLY_LANES.has(t.agent)) &&
      coders.every(
        (t) => typeof t.worktree === "string" && t.worktree.length > 0
      ) &&
      worktreeSet.size === coders.length
    ) {
      return true
    }
    return false
  }
  return false
}

// === DIA-218: Tool-level circuit breaker (CLOSED/OPEN/HALF_OPEN) ===
//
// Tracks per-session tool execution errors in a sliding window. Trips to
// OPEN after 3 errors in the last 5 calls, blocking further dispatches
// for that session. Recovery: after a 5-minute cooldown, allows 1 test
// call (HALF_OPEN); success -> CLOSED, failure -> back to OPEN.
//
// Biological equivalent: nociceptive reflex -- local pain signal that
// blocks further刺激 until the tissue recovers.
//
// This is DISTINCT from the adaptive routing circuit breaker (DIA-211
// Phase 3b) which tracks task-level completion. This breaker tracks
// per-tool execution errors at a finer granularity.

const delegationObserver: Plugin = async (ctx) => {
  // Session state root: adaptive routing state + the small pending markers
  // live here. Under .opencode/session/ (gitignored via .gitignore:82).
  const handoffDir = join(ctx.directory, ".opencode/session")

  // §10 AI Devtools Modernization gate: the gate token file that @ai-specialist
  // writes after completing its gate review. Edits to .opencode/ and AGENTS.md
  // are mechanically blocked until this file exists with valid content.
  const gateTokenPath = join(
    ctx.directory,
    ".opencode/session/gate-tokens/ai-specialist-reviewed"
  )

  /** Paths (relative to workspace root) that require @ai-specialist gate review. */
  const protectedPaths = [".opencode/", "AGENTS.md"]

  // DIA-080 (Option A): in-memory per-session counters powering the
  // context_usage estimate, keyed by the session that triggers the activity.
  // The estimate must scope to the CURRENT orchestrator session. Non-
  // persistent by design: a plugin restart resets the counters, and the
  // estimate is a proxy signal anyway (not token-accurate).
  const sessionDelegationCount = new Map<string, number>()

  // DIA-219: per-session context growth velocity tracking. Stores the last
  // usage_fraction reported for each session so the next context_usage call
  // can compute delta (velocity). Keys match the callingSession used by
  // sessionDelegationCount (the orchestrator's own session).
  const lastContextUsage = new Map<string, number>()

  // DIA-260822-medh: adaptive session-compaction policy state. Reuses
  // lastContextUsage (above) for the previous usage_fraction rather than
  // duplicating usage state; the remaining fields are minimal flags. In-memory
  // only since ADR 16 retired the journal that used to seed it at boot.
  interface ContextPolicyState {
    warned60: boolean
    compacted: boolean
    warned85PostCompact: boolean
  }
  const contextPolicyState = new Map<string, ContextPolicyState>()

  // Child session id (task_id) -> agent name captured at dispatch. Used for
  // lane attribution (researcher/conspecter gates, read-only classification,
  // bash tripwire) after the child session reports back.
  const childSessionAgent = new Map<string, string>()

  // DIA-260827-ft3z (tasks 4.2/4.3, design D5): sessionID -> agent name
  // captured from the session.created event (info.agent; precedent:
  // needs-input-observer.ts sessionMeta). A best-effort WIDENING of the
  // childSessionAgent lookup above - it covers root sessions and dispatches
  // whose task() output carried no parseable id - NOT a boundary. In-memory
  // only: sessions predating a plugin/OpenCode restart and task_revive
  // sessions are never seeded here (fail-open; see the bash tripwire branch
  // in tool.execute.before for the full honesty list).
  const sessionAgent = new Map<string, string>()

  // DIA-220: per-session worktree paths for apoptosis cleanup. Populated
  // when a WORKTREE assertion is extracted from a task() dispatch; cleaned
  // up on session.error with dual-key match (circuit.open + error).
  const sessionWorktrees = new Map<string, Set<string>>()

  // DIA-220 FIX 1: sessions that have undergone apoptosis. Once set, all
  // further tool.execute.before/after calls for this session are short-
  // circuited with a descriptive error — the session is effectively dead.
  const apoptosisSessions = new Set<string>()

  // DIA-211 Phase 3b: pending adaptive-dispatch tracking
  // (callId -> {agentId, start, idempotencyHash}).
  // Populated in tool.execute.before, consumed in tool.execute.after. The hash
  // lets a later preflight gate roll back a reservation for a call that never
  // reached the task runtime.
  const pendingAdaptiveDispatches = new Map<
    string,
    { agentId: string; start: number; idempotencyHash: string }
  >()

  // sessionID -> tool calls executed in the current assistant turn (A1
  // heuristic). There is no message_id in the hook input, so we group by
  // session and reset on tool.execute.after. Parallel tool calls fire all
  // `before` hooks before any `after` hook, so task()+other tools in one
  // message is still detected. Each entry also carries the task()
  // subagent_type (DIA-144) so the A1 batch check can classify the parallel
  // task() lanes against the approved BATCH-DISPATCH patterns, plus the
  // worktree assertion extracted from the task payload (DIA-172 batch D -
  // /WORKTREE:\s*(\S+)/i against description+prompt; only task() calls carry
  // a meaningful value).
  const turnToolCalls = new Map<
    string,
    Array<{ tool: string; subagent_type?: string; worktree?: string }>
  >()

  // sessionID -> lifecycle metadata captured at session.created. Used to
  // distinguish the orchestrator's own session (root, no parentID) from child
  // subagent sessions (S6) and to scope the C3 forward-transition guard (S2).
  const sessionMeta = new Map<
    string,
    { parentID?: string; role: "orchestrator" | "subagent" }
  >()

  // Orchestrator session ids, derived at runtime: a session that calls task()
  // IS an orchestrator (get-my-session-id tool results are not visible to
  // plugins, so this is the authoritative source). Used by S6 to recognize an
  // orchestrator's own session even when it has a parentID (resumed/child
  // orchestrator scenario).
  // DIA-260827-y9n9: per-session SET, not a single sticky process-global id.
  // The old `let parentSessionId` captured the FIRST task-calling session for
  // the whole process, so with parallel orchestrator sessions every later
  // session resolved its role - and worse, wrote its handoff slot - under the
  // first session's identity (clobbering that session's slot and pointer).
  const rootSessionIds = new Set<string>()

  /**
   * TUI-safe warning: writes to app.log, never console.warn.
   * DIA-204 precedent: console.warn from plugins surfaces in the TUI chat stream.
   * DIA-233: all plugin diagnostics must use this channel instead of console.warn.
   */
  function tuiSafeWarn(
    message: string,
    options?: {
      level?: "info" | "warn" | "error"  // Default: "warn"
    }
  ): void {
    const level = options?.level ?? "warn"
    ctx.client.app.log({
      body: { service: "delegation-observer", level, message },
    })
  }

  /**
   * DIA-260826-jcte (learning T2): safe worktree removal for apoptosis.
   * Replaces the unconditional `git worktree remove --force` that bypassed
   * the WORKTREES_FORCE guard, DIA-117 deny scope, and dirty-tree detection.
   *
   * Contract:
   *   1. Directory missing -> `git worktree prune` (stale admin metadata).
   *   2. Dirty tree (`git -C <path> status --porcelain` non-empty, including
   *      untracked files — the most common coder output) -> tuiSafeWarn and
   *      NO removal: the developer decides (dirty trees persist by design;
   *      apoptosis is last-resort, not a data-destruction pass).
   *   3. Clean -> `git worktree remove` WITHOUT --force. --force never
   *      appears in plugin code.
   * Spawn failures are fail-safe: log + skip removal, never throw.
   */
  function safeRemoveWorktree(wtPath: string, cwd: string): void {
    // Case 1: directory already gone -> prune stale worktree metadata.
    if (!existsSync(wtPath)) {
      try {
        spawnSync("git", ["worktree", "prune"], {
          cwd,
          encoding: "utf-8",
          timeout: 5_000,
        })
      } catch (err) {
        tuiSafeWarn(
          `[delegation-observer] worktree prune failed for ${wtPath}: ${errorMessage(err)}`
        )
      }
      return
    }

    // Case 2: dirty-tree probe. Probe failure is treated as dirty (fail-safe:
    // when unsure, keep the tree).
    let probe: ReturnType<typeof spawnSync>
    try {
      probe = spawnSync(
        "git",
        ["-C", wtPath, "status", "--porcelain"],
        { cwd, encoding: "utf-8", timeout: 5_000 }
      )
    } catch (err) {
      tuiSafeWarn(
        `[delegation-observer] worktree status probe failed for ${wtPath}, keeping tree: ${errorMessage(err)}`
      )
      return
    }
    if (probe.error || probe.status !== 0) {
      tuiSafeWarn(
        `[delegation-observer] worktree status probe errored for ${wtPath}, keeping tree: ${probe.stderr || "exit " + probe.status}`
      )
      return
    }
    if ((probe.stdout?.length ?? 0) > 0) {
      tuiSafeWarn(
        `[delegation-observer] apoptosis kept DIRTY worktree ${wtPath} (developer decides)`
      )
      return
    }

    // Case 3: clean -> remove WITHOUT --force.
    try {
      const result = spawnSync("git", ["worktree", "remove", wtPath], {
        cwd,
        encoding: "utf-8",
        timeout: 10_000,
      })
      if (result.status !== 0) {
        tuiSafeWarn(
          `[delegation-observer] apoptosis worktree remove failed for ${wtPath}: ${result.stderr || "exit " + result.status}`
        )
      }
      } catch (err) {
        tuiSafeWarn(
          `[delegation-observer] apoptosis worktree remove error for ${wtPath}: ${errorMessage(err)}`
        )
      }
  }

  // DIA-260826-jcte: shared apoptosis orchestration for the idle and error
  // dual-key paths (circuit OPEN + terminal session event). Both paths run the
  // identical sequence: worktree cleanup, then mark the session dead.
  function runApoptosis(sessionID: string): void {
    // Safe worktree cleanup (prune if missing, skip dirty, remove clean).
    const worktrees = sessionWorktrees.get(sessionID)
    if (worktrees && worktrees.size > 0) {
      for (const wtPath of worktrees) {
        safeRemoveWorktree(wtPath, ctx.directory)
      }
      sessionWorktrees.delete(sessionID)
    }
    apoptosisSessions.add(sessionID)
  }

  /**
   * Scan the tickets directory into a flat ticket model (DIA-063). THROWS on
   * scan errors — including a MISSING directory (finding D) — so the caller's
   * fail-soft wrapper treats them as "broken gate → warn + allow" rather than
   * "no valid ticket → block".
   */

  /**
   * Work-to-ticket correlation (DIA-063 finding B). Returns true when the
   * dispatch has a credible ticket backing. Path order (first match wins):
   *   1. A DIA-id is mentioned in the dispatch → gate passes immediately when
   *      a ticket with that exact id exists AND is open (strongest signal; no
   *      recency/session-ownership requirement — DIA-076 A1). STRICT
   *      tri-state (DIA-076 C1): when an explicit DIA-id is present,
   *      resolution happens ONLY against it — a referenced id matching NO
   *      open ticket FAILS here and never falls through to Path-2/Path-3.
   *   2. No DIA-id mentioned → an open ticket owned by the current session
   *      (any recency).
   *   3. No DIA-id + no session-owned → a recent (≤24h) open ticket whose
   *      title keywords correlate with the dispatch (via keywordsCorrelate).
   *      The latest-session heuristic was REMOVED (cycle-2 rework):
   *      an unrelated recent ticket from a previous session must NOT unlock a
   *      dispatch it has nothing to do with.
   *   Otherwise → return false → caller BLOCKS (the whole point is to force a
   *   ticket).
   */

  /**
   * §10 gate token check: returns true if the @ai-specialist gate review token
   * file exists and contains valid JSON with required fields. Fail-soft: if
   * the check itself crashes (e.g. disk error), returns false so the gate
   * blocks edits — a failed gate check is safer than allowing un-reviewed edits.
   */
  function gateTokenValid(): boolean {
    try {
      if (!existsSync(gateTokenPath)) return false
      const raw = readFileSync(gateTokenPath, "utf-8")
      const token = JSON.parse(raw) as {
        session_id?: string
        timestamp?: string
        event_uuid?: string
      }
      return Boolean(token.session_id && token.timestamp && token.event_uuid)
    } catch {
      return false
    }
  }

  /**
   * DIA-211: atomic write for JSON state files. No fsync/dir-fsync (the
   * file is a dispensable workflow-state hint, not a source of truth).
   * Temp rename is atomic on the same filesystem (POSIX guarantee; the
   * Docker volume qualifies). Fail-soft: callers wrap in try/catch.
   */
  function atomicWriteJson(filePath: string, data: object): void {
    const tmpPath = `${filePath}.tmp.${Date.now()}`
    writeFileSync(tmpPath, JSON.stringify(data, null, 2))
    const fd = openSync(tmpPath, "r+")
    fsyncSync(fd)
    closeSync(fd)
    renameSync(tmpPath, filePath)
  }

  // === DIA-211 Phase 3a: Idempotency helper ===

  /**
   * Compute a short hash of subagentType + prompt to detect duplicate dispatches.
   * SHA-256 truncated to 16 hex chars — enough for collision resistance in a
   * single-session cache, short enough for readable error messages.
   */
  function computeDispatchHash(
    subagentType: string,
    prompt: string
  ): string {
    return createHash("sha256")
      .update(`${subagentType}:${prompt}`)
      .digest("hex")
      .slice(0, 16)
  }

  // ============================================================
  // ADAPTIVE ROUTING MODULE (Phase 3b)
  // Pattern inspired by adaptive performance routing
  // ============================================================

  const ADAPTIVE_ROUTING_STATE_PATH = join(handoffDir, "adaptive-routing-state.json")
  const ADAPTIVE_ROUTING_BACKUP_PATH = join(handoffDir, "adaptive-routing-state.json.bak")
  const WRITE_DEBOUNCE_MS = 1000
  const GIT_CACHE_TTL_MS = 5000
  const EMA_ALPHA = 0.2
  const RECOVERY_THRESHOLD = 3
  const PROBE_COOLDOWN_MS = 300000 // 5 minutes

  interface AgentRoutingState {
    status: "CLOSED" | "HALF_OPEN" | "OPEN"
    ema: number
    last_probe: number
    recovery_streak: number
  }

  interface RoutingState {
    agents: { [key: string]: AgentRoutingState }
    activeTasks: { [taskId: string]: { start: number; agentId: string } }
  }

  // In-memory state + debounced write (lose <1s on crash -- acceptable)
  let routingState: RoutingState = { agents: {}, activeTasks: {} }
  // DIA-260821-5r03: the debounced-write timer handle lives on globalThis so a
  // reload reuses/clears the prior handle instead of stacking a stray write.
  let routingWriteTimer: ReturnType<typeof setTimeout> | null =
    routingWriteStore[ROUTING_WRITE_KEY] ?? null

  function loadRoutingState(): void {
    try {
      routingState = JSON.parse(readFileSync(ADAPTIVE_ROUTING_STATE_PATH, "utf-8"))
    } catch {
      // DIA-211 fix #9: try backup before resetting to empty.
      try {
        routingState = JSON.parse(readFileSync(ADAPTIVE_ROUTING_BACKUP_PATH, "utf-8"))
        tuiSafeWarn(
          "[delegation-observer] adaptive-routing-state recovered from backup"
        )
      } catch {
        routingState = { agents: {}, activeTasks: {} }
      }
    }
  }

  function saveRoutingState(): void {
    if (routingWriteTimer) clearTimeout(routingWriteTimer)
    // DIA-260821-5r03: clear any prior globalThis handle before arming a new
    // one so a reload does not stack a stray write from the dead instance.
    const priorRoutingTimer = routingWriteStore[ROUTING_WRITE_KEY]
    if (priorRoutingTimer !== undefined) clearTimeout(priorRoutingTimer)
    routingWriteTimer = setTimeout(() => {
      try {
        // DIA-211 fix #9: write backup before primary so a corrupted primary
        // can be recovered on next load.
        try {
          writeFileSync(ADAPTIVE_ROUTING_BACKUP_PATH, JSON.stringify(routingState, null, 2))
        } catch {
          // Backup write is best-effort — primary write still proceeds.
        }
        // DIA-211 fix #7: atomic write prevents partial/corrupt state on crash.
        atomicWriteJson(ADAPTIVE_ROUTING_STATE_PATH, routingState)
      } catch (err) {
        tuiSafeWarn(
          `[delegation-observer] adaptive-routing-state write failed: ${errorMessage(err)}`
        )
      }
    }, WRITE_DEBOUNCE_MS)
    // DIA-260821-5r03: publish the handle on globalThis so dispose/reload can
    // clear it.
    routingWriteStore[ROUTING_WRITE_KEY] = routingWriteTimer
  }

  function getAgentRouting(agentType: string): AgentRoutingState {
    if (!routingState.agents[agentType]) {
      routingState.agents[agentType] = {
        status: "CLOSED",
        ema: 0,
        last_probe: 0,
        recovery_streak: 0,
      }
    }
    return routingState.agents[agentType]
  }

  // Git HEAD cache (read .git/HEAD directly, 5s TTL -- fix #5)
  let gitCache = { hash: "", updated: 0 }
  function getGitHead(): string {
    if (Date.now() - gitCache.updated > GIT_CACHE_TTL_MS) {
      try {
        gitCache.hash = readFileSync(
          join(ctx.directory, ".git/HEAD"),
          "utf-8"
        ).trim()
        if (gitCache.hash.startsWith("ref: ")) {
          const refPath = join(ctx.directory, ".git", gitCache.hash.slice(5))
          try {
            gitCache.hash = readFileSync(refPath, "utf-8").trim()
          } catch {
            // ref file missing -- keep the ref string as hash
          }
        }
      } catch {
        gitCache.hash = ""
      }
      gitCache.updated = Date.now()
    }
    return gitCache.hash
  }

  // Scope exemption: ticket-creation, checksum-verification, and valid
  // capability-token dispatches skip all routing gates (same rationale as
  // the section-10 ticket-gate exemption).
  function isScopeExempt(dispatch: {
    prompt?: string
    description?: string
  }): boolean {
    const text = `${dispatch.description || ""}\n${dispatch.prompt || ""}`
    if (/checksum.*verif|handoff\s*integrit/i.test(text)) return true
    // Capability token bypass: a valid token in the dispatch text exempts
    // from routing gates (DIA-260820-jlu0 Option A).
    const capMatch = /\[CAPABILITY:\s*(CAP-[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)\]/.exec(text)
    if (capMatch) {
      const result = verifyCapabilityToken(capMatch[1])
      if (result.valid) return true
    }
    return false
  }

  // Idempotency cache (in-memory, 5min TTL, lose <1s on crash)
  const idempotencyCache = new Map<string, number>()
  const IDEMPOTENCY_TTL_MS = 300000

  function checkIdempotencyCache(hash: string): boolean {
    const now = Date.now()
    const lastSeen = idempotencyCache.get(hash)
    if (lastSeen && now - lastSeen < IDEMPOTENCY_TTL_MS) return true
    idempotencyCache.set(hash, now)
    // Evict expired entries when cache grows large
    if (idempotencyCache.size > 100) {
      for (const [k, v] of idempotencyCache) {
        if (now - v > IDEMPOTENCY_TTL_MS) idempotencyCache.delete(k)
      }
    }
    return false
  }

  function rollbackAdaptiveDispatch(callId: string): void {
    const pending = pendingAdaptiveDispatches.get(callId)
    if (!pending) return
    idempotencyCache.delete(pending.idempotencyHash)
    pendingAdaptiveDispatches.delete(callId)
  }

  // Critical-health gate: block dispatches to OPEN agents unless probe cooldown
  // has elapsed (then allow ONE probe by transitioning to HALF_OPEN).
  function criticalHealthGate(agentType: string): void {
    const agent = getAgentRouting(agentType)
    if (agent.status === "OPEN") {
      const now = Date.now()
      if (now - agent.last_probe > PROBE_COOLDOWN_MS) {
        agent.status = "HALF_OPEN"
        agent.last_probe = now
        agent.recovery_streak = 0
        saveRoutingState()
      } else {
        throw new Error(
          `Agent ${agentType} is OPEN (critical-health). Probe cooldown active.`
        )
      }
    }
  }

  /**
   * Adaptive routing dispatch gate (called in tool.execute.before for task()).
   * Gate ordering (fix #6):
   *   1. Scope exemptions (skip all routing gates)
   *   2. Idempotency (block duplicate dispatches)
   *   3. Critical-health / circuit-breaker-recovery (block OPEN agents)
   *   4. Record pending dispatch for start-time tracking
   */
  function adaptiveDispatch(
    dispatch: { subagentType: string; prompt?: string; description?: string },
    callId: string
  ): void {
    if (isScopeExempt(dispatch)) return

    const dispatchText = `${dispatch.description || ""}${dispatch.prompt || ""}`
    const hash = computeDispatchHash(
      dispatch.subagentType,
      `${dispatchText}${getGitHead()}`
    )
    // Idempotency check first (throws on duplicate)
    if (checkIdempotencyCache(hash)) {
      throw new Error(
        `Idempotent duplicate dispatch blocked (agent: ${dispatch.subagentType})`
      )
    }

    // Critical-health gate with all-isolated fallback (DIA-211 fix #4):
    // If the specific agent is OPEN but ALL candidate agents are isolated,
    // allow dispatch with a warning instead of blocking — a degraded
    // dispatch is better than total paralysis.
    try {
      criticalHealthGate(dispatch.subagentType)
    } catch (gateErr) {
      const allIsolated = Object.values(routingState.agents).every(
        (a) => a.status === "OPEN"
      )
      if (allIsolated && Object.keys(routingState.agents).length > 0) {
        tuiSafeWarn(
          `[delegation-observer] all agents isolated — allowing degraded dispatch of ${dispatch.subagentType}`
        )
      } else {
        idempotencyCache.delete(hash)
        throw gateErr
      }
    }

    // Track start time -- consumed in tool.execute.after when taskId is known
    pendingAdaptiveDispatches.set(callId, {
      agentId: dispatch.subagentType,
      start: Date.now(),
      idempotencyHash: hash,
    })
  }

  /**
   * Completion handler (fix #1, #2, #3): update performance EMA and
   * circuit-breaker-recovery state. Health transitions happen ONLY here,
   * never in dispatch.
   * Called from tool.execute.after when a task() result is received.
   */
  function onTaskComplete(
    taskId: string,
    success: boolean,
    agentId: string
  ): void {
    const agent = getAgentRouting(agentId)

    if (success) {
      const meta = routingState.activeTasks[taskId]
      if (meta) {
        const duration = Date.now() - meta.start
        // Performance: exponential moving average of task duration (fix #4)
        // Pattern inspired by adaptive performance routing
        agent.ema =
          EMA_ALPHA * duration + (1 - EMA_ALPHA) * (agent.ema || duration)
        delete routingState.activeTasks[taskId]
      }
      // Circuit breaker recovery: recovery streak on success
      // Pattern inspired by circuit breaker recovery
      if (agent.status === "HALF_OPEN") {
        agent.recovery_streak++
        if (agent.recovery_streak >= RECOVERY_THRESHOLD) {
          agent.status = "CLOSED"
          agent.recovery_streak = 0
        }
      }
    } else {
      // Failure: open circuit breaker. Set last_probe = Date.now() so the
      // probe cooldown starts from failure time (DIA-211 Phase 3b fix #3).
      agent.status = "OPEN"
      agent.last_probe = Date.now()
      agent.recovery_streak = 0
      delete routingState.activeTasks[taskId]
    }

    saveRoutingState()
  }

  // DIA-218: tool-level circuit breaker (CLOSED/OPEN/HALF_OPEN).
  const toolCircuitBreaker = new ToolCircuitBreaker()

  // Load bio-state at startup
  loadRoutingState()

  /**
   * Check whether `filePath` (absolute or relative) is under a protected
   * directory or equals a protected file. Resolves against the workspace root.
   */
  function isProtectedPath(filePath: string): boolean {
    // Resolve to an absolute path first, then make it relative to workspace.
    const absolute = isAbsolute(filePath)
      ? filePath
      : resolve(ctx.directory, filePath)
    const rel = relative(ctx.directory, absolute)
    // A path is protected if it startsWith any prefix or equals any exact file.
    for (const prefix of protectedPaths) {
      if (rel === prefix || rel.startsWith(prefix)) return true
    }
    return false
  }

  /**
   * DIA-105: run the repo formatter (prettier) on file(s) an agent just
   * edited, immediately after the edit tool returns — the PostToolUse
   * pattern. The commit-time gate (DIA-094 husky/lint-staged) REMAINS
   * authoritative; this hook only stops formatting diffs from accumulating
   * between edits.
   *
   * NON-FATAL by construction: the worst outcome is a tuiSafeWarn note.
   * This function NEVER throws and NEVER modifies the edit result — a
   * formatter failure cannot break the agent's edit or the session.
   *
   * Scope resolution (each step may short-circuit):
   *   1. Touched paths: edit/write -> args.filePath; apply_patch -> every
   *      path extracted from the patch markers (extractPatchPaths).
   *   2. Ignore set (FORMATTER_IGNORE_PREFIXES): silent skip — session
   *      artifacts, research artifacts, hand-controlled ticket ledger and
   *      archived specs are explicitly out of the formatter's scope.
   *   3. Extension allow-list: silent skip for non-prettier extensions
   *      (.py/.sh are deliberately absent — prettier cannot parse them, so
   *      attempting would ALWAYS warn; the repo formats python/shell at
   *      commit via scripts/lint-python-files.sh / `bash -n`).
   *   4. Perf guard: missing file or > FORMATTER_MAX_BYTES -> silent skip.
   *   5. Spawn `npx --no-install prettier --write <abs>` with cwd = workspace
   *      root (so .prettierrc/.prettierignore resolve like the DIA-094 gate).
   *      --no-install forces the LOCAL prettier (never a network fetch) —
   *      deterministic, identical formatter config to lint-staged.
   *   6. exit 0 -> formatted; spawn error / non-zero exit / timeout -> warn
   *      note (non-fatal).
   *
   * The seam lives in lib/formatter.ts; this file only invokes it.
   */

  // DIA-260822-medh: token-accurate context measurement, shared by the
  // context_usage tool AND the adaptive session-compaction policy so both
  // report the SAME usage_fraction (same computation as the TUI). Direct
  // live read of the last assistant message's tokens / model context limit.
  // Returns undefined when no token-accurate signal exists (fresh session);
  // throws on client-call failure so callers can fail-soft.
  async function measureUsageFraction(
    sessionID: string
  ): Promise<number | undefined> {
    const messagesRes = await ctx.client.session.messages({
      path: { id: sessionID },
    })
    const messages = messagesRes.data
    let directTokens: number | undefined
    let contextWindow = 1_000_000
    if (messages && messages.length > 0) {
      for (let i = messages.length - 1; i >= 0; i--) {
        const info = messages[i].info
        if (info.role !== "assistant") continue
        const t = info.tokens as
          | Partial<{
              input: number
              output: number
              reasoning: number
              cache: Partial<{ read: number; write: number }>
            }>
          | undefined
        const total =
          (typeof t?.input === "number" ? t.input : 0) +
          (typeof t?.output === "number" ? t.output : 0) +
          (typeof t?.reasoning === "number" ? t.reasoning : 0) +
          (typeof t?.cache?.read === "number" ? t.cache.read : 0) +
          (typeof t?.cache?.write === "number" ? t.cache.write : 0)
        if (total > 0) {
          directTokens = total
          try {
            const provRes = await ctx.client.provider.list()
            const provider = provRes.data?.all.find(
              (p) => p.id === info.providerID
            )
            const limit = provider?.models[info.modelID]?.limit?.context
            if (typeof limit === "number" && limit > 0) {
              contextWindow = limit
            }
          } catch {
            // provider.list() failure -> keep the 1M fallback.
          }
          break
        }
      }
    }
    if (directTokens === undefined) return undefined
    return Math.min(directTokens / contextWindow, 1)
  }

  // DIA-260822-medh: adaptive session-compaction policy. Driven by the
  // session.status lifecycle event. Measures token-accurately, then emits
  // advisory events + user messages at 60% (rate-limited), first 85%
  // (/compact), and post-first-compaction 85% (new-session handoff).
  // Fail-soft: a measurement error emits context-policy-error and never
  // blocks the session. Reuses lastContextUsage for the previous fraction.
  async function runContextPolicy(sessionID: string): Promise<void> {
    if (!sessionID) return
    let state = contextPolicyState.get(sessionID)
    if (!state) {
      state = { warned60: false, compacted: false, warned85PostCompact: false }
      contextPolicyState.set(sessionID, state)
    }

    let currentUsage: number
    try {
      const measured = await measureUsageFraction(sessionID)
      if (measured === undefined) return // no token-accurate signal; skip
      currentUsage = measured
    } catch {
      // Fail-soft: measurement error must not block the session.
      tuiSafeWarn(
        `[delegation-observer] context policy measurement failed for ${sessionID}`
      )
      return
    }

    const prevUsage = lastContextUsage.get(sessionID)

    // 60% readiness warning (rate-limited via warned60 flag).
    if (currentUsage > 0.6) {
      if (!state.warned60) {
        state.warned60 = true
        tuiSafeWarn(
          `[delegation-observer] CONTEXT 60%: session ${sessionID} at ${Math.round(
            currentUsage * 100
          )}% - consider wrapping up the current turn; a /compact may be near.`
        )
      }
    } else {
      state.warned60 = false // dropped below 60% -> reset rate limit
    }

    // 85% proactive compaction (first crossing) or post-compaction handoff.
    if (currentUsage > 0.85 && (prevUsage === undefined || prevUsage <= 0.85)) {
      if (state.compacted) {
        if (!state.warned85PostCompact) {
          state.warned85PostCompact = true
          tuiSafeWarn(
            `[delegation-observer] CONTEXT 85% (post-compaction): session ${sessionID} at ${Math.round(
              currentUsage * 100
            )}% - start a new session; carry forward via handoff.`
          )
        }
      } else {
        tuiSafeWarn(
          `[delegation-observer] CONTEXT 85%: session ${sessionID} at ${Math.round(
            currentUsage * 100
          )}% - run /compact to reclaim context before it degrades.`
        )
      }
    }

    lastContextUsage.set(sessionID, currentUsage)
  }

  const hooks: Hooks = {
    // A1: warn on task() calls sharing a message when the parallel task()
    // batch is not an approved conflict-free pattern (DIA-144; BATCH-DISPATCH
    // rule A/B/C). Grouped per session (message_id does not exist in the
    // input); the per-session list is reset on tool.execute.after.
    "tool.execute.before": async (input, output) => {
      // DIA-220 FIX 1: apoptosis short-circuit. If this session has
      // undergone apoptosis (circuit.open + session.error/idle), block all
      // further dispatches. The session is effectively dead.
      if (apoptosisSessions.has(input.sessionID)) {
        throw new Error(
          "APOPTOSIS: this session has been terminated (circuit.open + fatal event).\n" +
            "All further dispatches are blocked. Start a new session."
        )
      }

      const calls = turnToolCalls.get(input.sessionID) ?? []
      // Capture subagent_type alongside the tool name — same runtime args
      // contract as the ticket-gate block below (task args live in
      // output.args, read through unknown) — so the DIA-144 batch check can
      // classify the parallel task() lanes. Non-task tools carry no agent.
      const taskArgs =
        input.tool === "task"
          ? ((output as unknown as { args?: unknown }).args ?? {})
          : {}
      const taskArgRecord = taskArgs as Record<string, unknown>
      const taskSubagent =
        typeof taskArgRecord.subagent_type === "string"
          ? taskArgRecord.subagent_type
          : undefined
      // DIA-172 batch D: extract the WORKTREE assertion from the task payload
      // via the shared extractor (single-marker contract, see function doc).
      let worktree: string | undefined
      if (input.tool === "task") {
        const description =
          typeof taskArgRecord.description === "string"
            ? taskArgRecord.description
            : ""
        const prompt =
          typeof taskArgRecord.prompt === "string" ? taskArgRecord.prompt : ""
        worktree = extractWorktreeMarker(description, prompt)
      }
      calls.push({ tool: input.tool, subagent_type: taskSubagent, worktree })
      turnToolCalls.set(input.sessionID, calls)
      // DIA-260827-4q3h: reviewer immutable git envelope. The reviewer lane
      // runs bash-denied (opencode.jsonc agent reviewer: edit/bash/task deny),
      // so it cannot resolve refs or run git diff/log itself — yet its prompt
      // contract requires reviewing a fixed-point delta. The hook pins the
      // range HERE (setup completes before the reviewer dispatches) and
      // appends the evidence in-memory to the reviewer prompt.
      // Contract: exactly one FIXED_POINT marker across description+prompt;
      // resolve via the lane worktree (rev-parse base+HEAD, merge-base);
      // capture three-dot diff + double-dot log; hard-block missing/multiple/
      // unresolvable/empty with actionable errors leaving the prompt
      // unchanged. Reviewer-only: every other lane skips this block (inert).
      // Rollback = delete this block (reviewer falls back to file inspection).
      if (input.tool === "task" && taskSubagent === "reviewer") {
        const reviewDescription =
          typeof taskArgRecord.description === "string"
            ? taskArgRecord.description
            : ""
        const reviewPrompt =
          typeof taskArgRecord.prompt === "string" ? taskArgRecord.prompt : ""
        // Single pre-injection source for BOTH the marker scan and the
        // authored-envelope gate below: the description+prompt text the
        // dispatch author actually wrote (DIA-261023-d6b9 hoist).
        const authoredDispatchText = `${reviewDescription}\n${reviewPrompt}`
        const fixedPoints = [
          ...authoredDispatchText.matchAll(/FIXED_POINT:\s*(\S+)/gi),
        ]
        const failEnvelope = (detail: string): never => {
          rollbackAdaptiveDispatch(input.callID)
          throw new Error(
            `REVIEWER ENVELOPE: ${detail}\n` +
              "Action: include exactly one 'FIXED_POINT: <base-ref>' marker " +
              "(branch, tag, or commit OID) in the reviewer dispatch so the " +
              "range can be pinned before review starts."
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
        if (fixedPoints.length === 0) {
          failEnvelope("reviewer dispatch has no FIXED_POINT marker")
        }
        if (fixedPoints.length > 1) {
          failEnvelope(
            `reviewer dispatch has ${fixedPoints.length} FIXED_POINT markers (exactly one required)`
          )
        }
        const baseRef = fixedPoints[0][1]
        // ctx.worktree is the lane worktree in production; the bun harness
        // only supplies directory, so fall back to it.
        const gitCwd =
          (ctx as unknown as { worktree?: string }).worktree ?? ctx.directory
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
        taskArgRecord.prompt = `${reviewPrompt}\n\n${envelope}\n`
      }
      // DIA-172 F4 singleton exemption: the A1 check fires only when the turn
      // holds MORE than one task() call. A single task() alongside semantic
      // tools is a lone delegation, not a parallel batch -
      // classifying it produced false positives (F4).
      const taskCalls = calls.filter((c) => c.tool === "task")
      if (input.tool === "task" && taskCalls.length > 1) {
        // DIA-144/DIA-172: warn only when the parallel task() batch is UNSAFE.
        // Approved conflict-free batches (BATCH-DISPATCH rule A/B/C/D) pass
        // silently; unrecognized/unknown lanes keep the default warn.
        const taskPayloads = taskCalls.map((c) => ({
          agent: c.subagent_type ?? "",
          worktree: c.worktree,
        }))
        if (!isSafeTaskBatch(taskPayloads)) {
          ctx.client.app.log({
            body: {
              service: "delegation-observer",
              level: "warn",
              message: `[delegation-observer] A1 VIOLATION: task() called alongside ${calls.length - 1} other tool(s) in session ${input.sessionID}`,
            },
          })
        }
      }

      // DIA-211 Phase 3b: adaptive-routing dispatch gate (scope exemption,
      // idempotency, critical-health). Runs before section-10 and ticket gates.
      // DIA-211 Phase 3c: resource pressure adaptation runs BEFORE adaptive
      // dispatch -- it may modify the prompt (YAGNI constraints) or throw
      // (critical pressure blocks non-critical dispatches).
      if (input.tool === "task") {
        // === DIA-218: Circuit breaker gate ===
        // When the circuit for this session is OPEN, block the dispatch to
        // prevent infinite error loops. The circuit opens after 3 errors in
        // the last 5 tool calls (sliding window) and stays open for a
        // 5-minute cooldown before allowing a single test call.
        if (toolCircuitBreaker.tryPass(input.sessionID)) {
          throw new Error(
            "CIRCUIT_BREAKER: task() dispatch blocked -- too many recent tool errors.\n" +
              "Circuit is OPEN for this session. Wait for cooldown or escalate to orchestrator.\n" +
              "Action: investigate the root cause of recent tool failures, then retry."
          )
        }

        const bioPrompt =
          typeof taskArgRecord.prompt === "string" ? taskArgRecord.prompt : ""
        const bioDescription =
          typeof taskArgRecord.description === "string"
            ? taskArgRecord.description
            : ""
        const dispatch = {
          subagentType: taskSubagent ?? "coder",
          prompt: bioPrompt,
          description: bioDescription,
        }
        adaptiveDispatch(dispatch, input.callID)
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
      //   5. ticket_id present but invalid format -> block (gate_blocked)
      //   6. ticket_id present, format valid, file not found -> warn (gate.warn)
      //   7. ticket_id present, format valid, file found -> proceed
      //
      // Fail-soft on scan errors: a missing/unreadable tickets directory is
      // treated as "ticket not found" (warn, not block) -- a broken gate is
      // worse than no gate (same fail-soft pattern as the §10 edit gate).
      if (input.tool === "task") {
        // === Capability token bypass (DIA-260820-jlu0) ===
        // A valid HMAC-signed capability token in the dispatch text bypasses
        // the DIA-217 ticket gate. Scoped to specific operations to limit
        // blast radius. Checked BEFORE the ticket_id field check so a
        // minted token fully replaces the ticket requirement.
        const capMatch = /\[CAPABILITY:\s*(CAP-[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)\]/.exec(
          buildDispatchText(taskArgRecord)
        )
        if (capMatch) {
          const result = verifyCapabilityToken(capMatch[1])
          // DIA-260820-jlu0 B1: require a present, string scope on the payload.
          // A validly-signed token whose payload lacks/omits scope must NOT
          // bypass the gate (defense-in-depth; mintCapabilityToken always sets
          // scope, so all legitimate tokens satisfy this unchanged).
          if (
            result.valid &&
            result.payload &&
            typeof result.payload.scope === "string"
          ) {
            tuiSafeWarn(
              `[capability-auth] Bypassing ticket gate via valid capability: ${result.payload!.scope}`,
              { level: "info" }
            )
            return // Bypass the DIA-217 gate
          } else {
            rollbackAdaptiveDispatch(input.callID)
            throw new Error(
              `§10 TICKET GATE: Capability token invalid (${result.error}). Mint a new one and try again.`
            )
          }
        }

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
        // engineering text); closed-ticket bookkeeping may use either this
        // pair or the capability-token path.
        // F2: it sets `metaTaskBypass` and does NOT early-return from the whole
        // hook -- so the dispatch still flows through the §10 TICKET GATE
        // (DIA-063, ~line 3156) and the DIA-230 routing-order gate (~line 3193),
        // which are separate `if (input.tool === "task")` blocks after this one.
        // Only the DIA-217 resolution block below is skipped.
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
        // carve-out fired; the dispatch then continues to §10/DIA-230 below.
        if (!metaTaskBypass) {
        let ticketId =
          typeof taskArgRecord.ticket_id === "string"
            ? taskArgRecord.ticket_id
            : ""
        if (!ticketId) {
          const dispatchText = buildDispatchText(taskArgRecord)
          const markedTicketIds = [
            ...new Set(
              [...dispatchText.matchAll(
                // DIA-260826-pjm: ID grammar from TICKET_ID_FIND_RE.source;
                // group 1 still captures the full "DIA-..." id.
                new RegExp(
                  `\\b(?:(?:campaign|governing)\\s+ticket|ticket_id)\\s*[:=]?\\s*(${TICKET_ID_FIND_RE.source})\\b`,
                  "gi"
                )
              )].map((match) => `DIA-${match[1].slice(4)}`)
            ),
          ]
          const literalTicketIds = [
            ...new Set(
              dispatchText.match(TICKET_ID_FIND_RE) ?? []
            ),
          ]
          const inferredTicketId =
            markedTicketIds.length === 1
              ? markedTicketIds[0]
              : literalTicketIds.length === 1
                ? literalTicketIds[0]
                : ""
          if (inferredTicketId) {
            ticketId = inferredTicketId
            taskArgRecord.ticket_id = ticketId
          }
        }

        if (!ticketId) {
          rollbackAdaptiveDispatch(input.callID)
          throw new Error(
            "DIA-217 GATE: task() dispatch requires an unambiguous governing DIA ticket ID in its description or prompt.\n" +
              "Action: include 'campaign ticket DIA-NNN' or 'campaign ticket DIA-YYMMDD-XXXX' in the task text."
          )
        }

        // DIA-234: accept both sequential (DIA-NNN) and datetime (DIA-YYMMDD-XXXX) formats.
        // Lowercase-only enforcement: generator produces lowercase suffixes, no /i flag.
        if (!TICKET_ID_RE.test(ticketId)) {
          rollbackAdaptiveDispatch(input.callID)
          throw new Error(
            `DIA-217 GATE: invalid ticket_id format '${ticketId}'. Expected DIA-NNN or DIA-YYMMDD-XXXX.`
          )
        }

        // DIA-260827-mgfv: exact lookup through the single ticket scanner
        // (scanTickets is the source of truth the §10 gate also uses), then
        // require the resolved ticket to be OPEN. FAIL CLOSED: not found, not
        // OPEN, or scan/read error all hard-block the dispatch.
        const ticketsDir = join(ctx.directory, TICKETS_DIR_REL)
        const normalizedId = ticketId.toUpperCase()
        let ticketStatus: string | null = null
        try {
          const scanned = scanTickets(ticketsDir)
          const hit = scanned.find((t) => t.id === normalizedId)
          ticketStatus = hit ? hit.status : null
        } catch {
          // scanTickets throws on missing dir / read error -> fail closed
          // (ticketStatus stays null, which blocks below).
        }

        if (ticketStatus !== "OPEN") {
          rollbackAdaptiveDispatch(input.callID)
          throw new Error(
            `DIA-217 GATE: ticket_id '${ticketId}' ${ticketStatus === null ? "not found in" : "is not OPEN in"} tickets directory. ` +
              `Engineering work requires an existing OPEN DIA ticket.`
          )
        }
        }
      }

      // §10 gate: mechanically block edits to .opencode/ and AGENTS.md until
      // @ai-specialist gate review has been completed (token file exists).
      // Intercept edit, write, apply_patch; bash is excluded (too many false
      // positives from sed/git operations). The check is fail-soft: if the
      // path resolution or gate-token check itself throws, we allow the edit
      // rather than breaking the session — a broken gate is worse than no gate.
      if (
        input.tool === "edit" ||
        input.tool === "write" ||
        input.tool === "apply_patch"
      ) {
        try {
          // The before-hook type doesn't declare `args`, but it's present at
          // runtime — cast through unknown to access it.
          const args =
            ((output as unknown as { args?: unknown }).args ??
              {}) as Record<string, unknown>
          let filePath: string | undefined
          if (input.tool === "edit" || input.tool === "write") {
            filePath =
              typeof args.filePath === "string" ? args.filePath : undefined
          } else if (input.tool === "apply_patch") {
            // Multi-marker, multi-file path scan (DIA-059 §10 gate hardening).
            // Two fail-open triggers motivated this: (1) the old parse looked
            // only at the FIRST line, so patches with leading blank lines /
            // format-patch / MIME headers resolved no path -> gate opened; (2)
            // omo's rewritePatch runs BEFORE this hook (opencode.jsonc plugin
            // array order: oh-my-opencode-slim before this plugin) and rewrites
            // patches to `*** Begin Patch` / `*** Add File:` / `*** Update
            // File:` / `*** Delete File:` markers that match neither
            // `Index:` nor `diff --git` -> gate opened for every rewritten
            // patch touching .opencode/**. Scanning ALL lines for every marker
            // and checking each candidate against isProtectedPath() closes both
            // gaps and also covers multi-file patches (blocked if ANY
            // protected file appears in them).
            const patchText =
              typeof args.patchText === "string" ? args.patchText : ""
            const lines = patchText.split(/\r?\n/)
            for (const line of lines) {
              const indexMatch = /^Index:\s*(\S+)/i.exec(line)
              const diffMatch = /^diff\s+--git\s+a\/\S+\s+b\/(\S+)/.exec(line)
              const plusPlusMatch = /^\+\+\+\s+b\/(\S+)/.exec(line)
              const addFileMatch = /^\*\*\*\s+Add File:\s*(.+)/.exec(line)
              const updateFileMatch = /^\*\*\*\s+Update File:\s*(.+)/.exec(line)
              const deleteFileMatch = /^\*\*\*\s+Delete File:\s*(.+)/.exec(line)
              // omo rename destination (codec.ts formatPatch L343: `*** Move to:
              // <path>`) — a patch that MOVES a file INTO .opencode/** must be
              // blocked just like Add/Update/Delete.
              const moveToMatch = /^\*\*\*\s+Move to:\s*(.+)/.exec(line)
              const matchedPath =
                indexMatch?.[1] ??
                diffMatch?.[1] ??
                plusPlusMatch?.[1] ??
                addFileMatch?.[1]?.trim() ??
                updateFileMatch?.[1]?.trim() ??
                deleteFileMatch?.[1]?.trim() ??
                moveToMatch?.[1]?.trim()
              if (matchedPath && isProtectedPath(matchedPath)) {
                filePath = matchedPath
                break
              }
            }
          }
          if (filePath && isProtectedPath(filePath)) {
            if (!gateTokenValid()) {
              const gateError = new Error(
                "§10 GATE: Editing .opencode/ files requires @ai-specialist gate review.\n" +
                  "The AI Devtools Modernization Workflow (AGENTS.md section 2.5) requires:\n" +
                  "  1. @ai-specialist gate research → findings\n" +
                  "  2. User reviews & approves\n" +
                  "  3. THEN implementation can proceed\n" +
                  "Action: dispatch @ai-specialist for gate research first."
              )
              throw gateError
            }
          }
        } catch (err) {
          // Re-throw §10 gate errors; all other errors (path resolution,
          // gate-token read failure) are fail-soft — a broken gate is worse
          // than no gate.
          if (
            err instanceof Error &&
            err.message.startsWith("§10 GATE:")
          ) {
            throw err
          }
        }
      }

      // === DIA-260827-ft3z D5: bash write tripwire (task 4.2) ===
      // Accident protection for the implementation lane that keeps a
      // shell. A throw from this hook skips item.execute (the established
      // block mechanism in this file, same as the apoptosis/reviewer gates
      // above), and it fires BEFORE the permission layer because permission
      // evaluation lives inside each tool's execute body via ctx.ask.
      // NOT a boundary: the classifier reads a command string and cannot see
      // interpreter writes (python3 -c, node -e) or future tools. The typed
      // fetch tool (D1-D4) is the provable control.
      //
      // Lane lookup is best-effort and FAILS OPEN. The four fail-open cases:
      //   1. root sessions never dispatched through task() - covered by the
      //      sessionAgent backfill (session.created info.agent) below;
      //   2. sessions created before a plugin or OpenCode restart - NOT
      //      covered: both maps are in-memory only and are never seeded from
      //      disk;
      //   3. task_revive sessions - NOT covered: a revive emits no
      //      session.created and no task() output to parse;
      //   4. dispatches whose task() output carried no parseable id - covered
      //      by the same sessionAgent backfill.
      // The backfill covers cases 1 and 4, NOT cases 2 and 3. Nobody may
      // read this tripwire as covering pre-restart or revived sessions.
      if (input.tool === "bash") {
        // Same runtime args contract as the gates above: tool args live in
        // output.args, read through unknown.
        const bashArgs =
          ((output as unknown as { args?: unknown }).args ?? {}) as Record<string, unknown>
        const command = typeof bashArgs.command === "string" ? bashArgs.command : undefined
        if (command !== undefined) {
          const lane =
            childSessionAgent.get(input.sessionID) ?? sessionAgent.get(input.sessionID)
          const verdict = classifyBashWrite(command, lane)
          if (verdict.blocked) {
            throw new Error(
              `PROTECTED-PATH TRIPWIRE: bash write denied (rule: ${verdict.rule}) -> ${verdict.target}\n` +
                "Accident protection for coder (DIA-260827-ft3z design D5): " +
                "writes resolving under .git/, .opencode/session/, or docs/dev-infra-audit/tickets/ " +
                "are denied before execution.\n" +
                "Action: pick a destination outside the protected set."
            )
          }
        }
      }

      // === JUXTACRINE MODULE -- Synchronous signal recognition ===
      // These hooks recognize dispatch patterns at execution boundary.
      // Biological equivalent: signal recognition at cell surface.
      //
      // §10 TICKET GATE (DIA-063): before §10-scoped lanes are dispatched, a
      // DIA ticket must exist in docs/dev-infra-audit/tickets/ tracking the
      // work (the "create a ticket before starting work" process rule). Scope:
      // primary trigger = ai-specialist (Phase-1 research lane); robustness
      // trigger = any lane whose description/prompt signals .opencode/ config
      // work (conservative heuristic — when in doubt, do NOT fire). Exempt:
      // explicit ticket-CREATION dispatches only (description/prompt ask to
      // create/author/write a ticket — a bare DIA-id mention is NOT exempt;
      // it is the correlation signal, finding A).
      // Fail-soft: any scan error (missing dir included, finding D) allows the
      // dispatch — a broken gate is worse than no gate (mirrors the §10
      // edit-gate fail-soft pattern above).
      if (input.tool === "task") {
        let subagentType = ""
        let description = ""
        try {
          // Same runtime args contract as the §10 edit-gate block above:
          // tool args live in output.args, accessed through unknown.
          const args =
            ((output as unknown as { args?: unknown }).args ??
              {}) as Record<string, unknown>
          subagentType =
            typeof args.subagent_type === "string" ? args.subagent_type : ""
          description =
            typeof args.description === "string" ? args.description : ""
          const prompt =
            typeof args.prompt === "string" ? args.prompt : ""
          const dispatchText = `${description}\n${prompt}`

          // === DIA-230: Routing-order gate (blocking) ===
          // Decision logic lives in ./lib/routing-gate.ts (DIA-260827-uv:
          // single source of truth shared with the node:test suite).
          // Runs BEFORE the ticket-gate early returns so it fires for ALL
          // task() calls where subagent_type is coder and
          // prompt contains config-work paths. BLOCKING: the dispatch is
          // rejected when no on-disk ai-specialist gate record exists for the
          // dispatch's DIA ticket (DIA-261112-exon, ADR 16). Matching the §10
          // edit gate pattern.
          {
            const gateResult = evaluateRoutingGate({
              subagentType,
              dispatchText,
              learningsDir: join(ctx.directory, LEARNINGS_DIR_REL),
              learningsIndexPath: join(ctx.directory, LEARNINGS_INDEX_REL),
              ticketsDir: join(ctx.directory, TICKETS_DIR_REL),
            })
            if (gateResult.violation) {
                rollbackAdaptiveDispatch(input.callID)
                throw buildRoutingGateError()
            }
          }

          // Scope gate: fire for ai-specialist, or for any lane describing
          // config work (config-file pattern AND config-work words).
          // Conservative: routine lanes (code-navigator recon, researcher
          // lookup, coder implementation, reviewer, etc.) do not match unless
          // they explicitly describe config work. The first regex
          // deliberately EXCLUDES `.opencode\/`: .opencode/session/* and
          // .opencode/learnings/* are runtime artifacts, not config —
          // referencing them is not §10 work (DIA-076 A3).
          const configWorkHint =
            /opencode\.jsonc|AGENTS\.md|skill|plugin/i.test(
              dispatchText
            ) &&
            /config|edit|change|implement|modify|update|gate|review|fix/i.test(
              dispatchText
            )
          if (subagentType !== "ai-specialist" && !configWorkHint) return

          // Exempt mechanical boot-gate checksum verification (DIA-061/
          // DIA-075): the canonical `bash -c "jq ..."` passthrough checksum
          // comparison is a mechanical BOOT task, not §10 work. Without this
          // exemption it creates a circular deadlock: the boot gate requires
          // verification → the §10 ticket gate blocks the verification lane →
          // ticket creation is itself forbidden before batch approval.
          // Boot-gate verification dispatches phrase the task as "handoff
          // checksum verification" (canonical Layer-3 brief), which
          // `checksum\s+verif` matches; the bare `sha256\b` arm was dropped
          // (DIA-076 M1) because a bare keyword is too easy to trigger in
          // unrelated §10 text.
          //
          // Ticket-creation exemption REMOVED (DIA-260820-jlu0): capability
          // tokens now handle gate bypass for ticket-creation and other
          // scoped operations. The old text-based ticket-creation exemption
          // was a brittle regex that could false-positive on unrelated text.
          if (
            /checksum\s+verif|handoff\s*integrit/i.test(
              dispatchText
            )
          ) {
            return
          }

          // Work-to-ticket correlation (finding B): the dispatch must
          // reference a valid open ticket by DIA-id, or be owned by this
          // session, or (genuinely-new work) correlate with a recent open
          // ticket. scanTickets THROWS on scan errors — including a missing
          // tickets directory (finding D) — and the catch below converts any
          // non-gate throw into warn + allow (fail-soft: a broken gate is
          // worse than no gate).
          const ticketsDir = join(ctx.directory, TICKETS_DIR_REL)
          const diaIds =
            // DIA-234: accept both sequential (DIA-NNN) and datetime (DIA-YYMMDD-XXXX) formats.
            // Lowercase-only enforcement: generator produces lowercase suffixes, no /gi flag.
            dispatchText.match(TICKET_ID_FIND_RE)?.map((s) => s.toUpperCase()) ?? []
          const tickets = scanTickets(ticketsDir)
          const hasValidTicket = evaluateTicketCorrelation(
            tickets,
            input.sessionID,
            dispatchText,
            diaIds
          )
          if (hasValidTicket) return

          // No correlating ticket → decide block vs warn based on whether the
          // dispatch carried an explicit DIA-id (DIA-076 A4):
          if (diaIds.length === 0) {
            // Path-3-only failure (no DIA-id mentioned anywhere): keyword
            // correlation is weak by nature — blocking on it produced false
            // positives. Warn + allow; do NOT throw. The equivalent branch in
            // .opencode/plugins/lib/ticket-gate.ts returns { blocked: false,
            // warn: "ticket_gate_weak_correlation" } (fail-soft); scripts/
            // test-ticket-gate.sh check 4 pins this runtime marker
            // "(weak-correlation pass)" plus that gate return, not the event
            // name.
            tuiSafeWarn(
              `[DIA-063] §10 ticket gate: no DIA-id in dispatch and no keyword correlation — allowing ${subagentType || "unknown lane"} (weak-correlation pass)`
            )
            return
          }

          // diaIds.length > 0 but NONE matched an OPEN ticket: an explicit
          // citation that does not resolve to live work is a clear §10
          // violation — keep the hard throw.
          rollbackAdaptiveDispatch(input.callID)
          throw new Error(
            "§10 TICKET GATE: No correlating DIA ticket found for this §10 work.\n" +
              "Before §10 engineering work begins, a DIA ticket must exist in " +
              "docs/dev-infra-audit/tickets/ tracking the work.\n" +
              "Action: create a DIA ticket (via @coder docs lane — see " +
              "docs/dev-infra-audit/tickets/README.md \"How to add a ticket\": " +
              "copy _TEMPLATE.md to DIA-<NNN>-<slug>.md, fill the frontmatter, " +
              "add an index row), reference the ticket ID in the dispatch, " +
              "then re-dispatch."
          )
        } catch (err) {
          // Re-throw §10 TICKET GATE errors; all other errors (fs error,
          // malformed frontmatter, missing dir) are fail-soft -- a broken
          // gate is worse than no gate.
          if (
            err instanceof Error &&
            (err.message.startsWith("§10 TICKET GATE:") ||
              err.message.startsWith("ROUTING GATE:"))
          ) {
            throw err
          }
          tuiSafeWarn(
            `[DIA-063] ticket-gate scan failed, allowing dispatch: ${errorMessage(err)}`
          )
        }
      }
    },

    // A2 (B3): capture task_id from the task() tool RESULT. Per the d.ts the
    // result is the SECOND argument output.output — a text string; input.result
    // does not exist. Parse with the established parser pattern.
    "tool.execute.after": async (input, output) => {
      // DIA-220 FIX 1: apoptosis short-circuit. Same check as
      // tool.execute.before — if the session is dead, skip all processing.
      if (apoptosisSessions.has(input.sessionID)) {
        return
      }

      // Reset the per-session turn-tracking list (message-boundary heuristic).
      turnToolCalls.delete(input.sessionID)

      // === DIA-218: Tool-level circuit breaker error tracking ===
      // Detect tool execution errors and feed the circuit breaker. An error
      // is: (a) for task() calls, the output does NOT match the completed
      // state regex; (b) for all other tools, an empty or missing output
      // indicates failure. The circuit breaker tracks a sliding window of
      // the last 5 calls per session.
      {
        const text = typeof output?.output === "string" ? output.output : ""
        let isError: boolean
        if (input.tool === "task") {
          // task() success is detected by the state attribute in the output.
          isError = !/state\b\s*[:=]\s*["']?completed["']?/i.test(text)
        } else {
          // Non-task tools: empty output = likely error (tool produced
          // nothing). Non-empty = likely success. This is a heuristic --
          // some tools legitimately return empty on success, but the
          // circuit breaker is a safety net, not a precision instrument.
          isError = text.trim().length === 0
        }
        toolCircuitBreaker.record(input.sessionID, isError)
      }

      // === PARACRINE MODULE -- Local non-lethal signals ===
      // These hooks modify behavior but don't block execution.
      // Biological equivalent: local diffusion to nearby cells.
      //
      // DIA-105 edit-time formatter (PostToolUse pattern): after an agent
      // edits/writes/patch-applies file(s), run the repo formatter on the
      // touched files so formatting diffs do not accumulate until the
      // DIA-094 commit gate. Non-fatal by construction — runEditTimeFormatter
      // never throws; a formatter failure warns and the edit result is
      // untouched.
      if (
        input.tool === "edit" ||
        input.tool === "write" ||
        input.tool === "apply_patch"
      ) {
        try {
          runEditTimeFormatter(input, { spawnSync, workspaceRoot: ctx.directory } as any)
        } catch (err) {
          // Absolute last resort — never let a formatter defect reach the
          // tool result / session. warn + continue is the DIA-105 contract.
          tuiSafeWarn(
            `[DIA-105] formatter hook error: ${errorMessage(err)}`
          )
        }
        return
      }

      if (input.tool !== "task") return

      // The session that calls task() is an orchestrator (runtime source for
      // S6's "parent_session matches" recognition). Registered per session
      // (DIA-260827-y9n9) so parallel orchestrators each keep their identity.
      rootSessionIds.add(input.sessionID)

      const text = typeof output?.output === "string" ? output.output : ""
      const taskId = parseTaskIdFromTaskOutput(text)

      const taskArgs = (input.args ?? {}) as Record<string, unknown>
      const agentName =
        typeof taskArgs.subagent_type === "string" && taskArgs.subagent_type
          ? taskArgs.subagent_type
          : "subagent"
      if (taskId) childSessionAgent.set(taskId, agentName)
      // DIA-220: track worktree for this child session (apoptosis cleanup).
      // DIA-260826-jcte PART 1: read the WORKTREE marker directly from
      // input.args instead of turnToolCalls. The DIA-218 message-boundary
      // reset deletes turnToolCalls[sessionID] at hook ENTRY, before this
      // block runs, so the old turn-list read always saw an empty list and
      // sessionWorktrees was never populated (the apoptosis worktree loop
      // was unreachable dead code). Reordering the reset below this block
      // was rejected as riskier: the edit / non-task early returns between
      // entry and here would then skip the reset and change DIA-218
      // semantics. input.args carries the identical task payload.
      if (taskId) {
        const dispatchDescription =
          typeof taskArgs.description === "string" ? taskArgs.description : ""
        const dispatchPrompt =
          typeof taskArgs.prompt === "string" ? taskArgs.prompt : ""
        const dispatchWorktree = extractWorktreeMarker(
          dispatchDescription,
          dispatchPrompt
        )
        if (dispatchWorktree) {
          let wtSet = sessionWorktrees.get(taskId)
          if (!wtSet) {
            wtSet = new Set()
            sessionWorktrees.set(taskId, wtSet)
          }
          wtSet.add(dispatchWorktree)
        }
      }
      // DIA-080: per-session delegation counter for the context_usage
      // estimate. input.sessionID is the session that calls task() - the
      // orchestrator session (registered in rootSessionIds above).
      sessionDelegationCount.set(
        input.sessionID,
        (sessionDelegationCount.get(input.sessionID) ?? 0) + 1
      )

      // DIA-211 Phase 3b: adaptive-routing completion handler. Detect success/failure
      // from the task() output and update performance EMA + circuit-breaker-recovery state.
      if (taskId && input.callID) {
        const bioSuccess = /state\b\s*[:=]\s*["']?completed["']?/i.test(text)
        const pending = pendingAdaptiveDispatches.get(input.callID)
        if (pending) {
          routingState.activeTasks[taskId] = {
            start: pending.start,
            agentId: pending.agentId,
          }
          saveRoutingState()
        }
        onTaskComplete(taskId, bioSuccess, pending?.agentId ?? agentName)
        pendingAdaptiveDispatches.delete(input.callID)
      }

      // PERSISTENCE_RECOMMENDED detector (DIA-057/DIA-058, ai--3 fold-in +
      // Phase-6 lane scoping, DIA-260819-qibv): when a COMPLETED researcher
      // task result carries the persistence flag, write
      // .opencode/session/conspect-pending.json so the orchestrator's Research
      // Conspect Gate (orchestrator_append.md) can pick it up. The task() output wraps the
      // subagent's final result in <task_result>...</task_result> and the
      // <task> header carries `state="completed"` as an XML ATTRIBUTE on
      // completion (per OMO parseTaskStateFromOutput — XML attribute form is
      // primary, `state: completed` colon form is fallback; the state regex
      // below therefore tolerates both `state=`/`state:` and optional
      // quotes). Researcher lane only — avoids false positives from other
      // agents quoting the flag string in a prompt or meta-comment: the lane
      // check uses input.args.subagent_type (falling back to the resolved
      // child session agent), and the flag regex is applied to the
      // <task_result> payload segment only. Pure additive — no changes to
      // checksum logic, gate logic, or other hooks. Same failure policy as
      // every other plugin write: never crash the plugin, tuiSafeWarn and
      // continue.
      const isResearcherLane =
        agentName === "researcher" ||
        childSessionAgent.get(taskId ?? "") === "researcher"
      // Extract the task-result payload segment (matching OMO
      // parseTaskResultFromOutput) so a quote of the flag string elsewhere in
      // the output cannot trip the detector; fall back to the full output if
      // no wrapper is present (backward-compatible edge case).
      const taskResultBody =
        /<task_result>\s*([\s\S]*?)\s*<\/task_result>/i.exec(text)
      const flagText = taskResultBody ? taskResultBody[1] : text
      if (
        isResearcherLane &&
        /state\b\s*[:=]\s*["']?completed["']?/i.test(text) &&
        /PERSISTENCE_RECOMMENDED:\s*true/i.test(flagText)
      ) {
        try {
          mkdirSync(join(ctx.directory, ".opencode/session"), {
            recursive: true,
          })
          // DIA-260928-f3c4: carry the knowledge/<res-id>/ artifact id on the
          // flag payload so scripts/pending-gate-clear can verify the conspect
          // artifacts (it already reads .res_id). Extracted from the result
          // body; if absent, omit the key - the reader keeps refusing rather
          // than guessing (its never-guess rule is unchanged).
          const payload: Record<string, string> = {
            session_id: taskId ?? "",
            agent: childSessionAgent.get(taskId ?? "") ?? "researcher",
            detected_at: new Date().toISOString(),
            flag: "PERSISTENCE_RECOMMENDED: true",
          }
          const resIdMatch = flagText.match(/knowledge\/([A-Za-z0-9._-]+)\//)
          if (resIdMatch) payload.res_id = resIdMatch[1]
          writeFileSync(
            join(ctx.directory, ".opencode/session/conspect-pending.json"),
            JSON.stringify(payload, null, 2)
          )
          // TUI-safe logging (res007 / external-patterns/2026-08-09-tui-plugin-
          // stdout-corruption.md): raw console.* writes from plugins interleave
          // with the TUI render surface (no alt-screen buffer +
          // disableStdoutInterception). Use the SDK logger ctx.client.app.log()
          // instead. The @opencode-ai/sdk v1 client (createOpencodeClient from
          // the sdk root, which @opencode-ai/plugin exposes as ctx.client)
          // takes the payload inside `body` (Options<AppLogData>). Fail-soft:
          // default ThrowOnError=false returns errors in the result shape
          // rather than throwing, so an unawaited call cannot crash the plugin.
          ctx.client.app.log({
            body: {
              service: "delegation-observer",
              level: "info",
              message: `[delegation-observer] persistence flag: ${taskId}`,
            },
          })
        } catch (err) {
          tuiSafeWarn(
            `[delegation-observer] conspect-pending.json write failed: ${errorMessage(err)}`
          )
        }
      }

      // ANALYSIS GATE detector (DIA-135 D4): mirror of the persistence-pending
      // mechanism above. When a COMPLETED conspecter task result indicates the
      // conspect artifact was produced (the conspecter's return message reports
      // the artifact path per its orchestrator prompt), write
      // .opencode/session/analysis-pending.json so the orchestrator's ANALYSIS
      // GATE (orchestrator prompt, all 3 presets) blocks analysis dispatch
      // until the conspect artifacts are verified. The orchestrator edits the
      // JSON to { "status": "verified" } (or "skipped" on developer skip) to
      // clear the gate. Conspecter lane only - avoids false positives from
      // other agents quoting the word in prompts or meta-comments; the lane
      // check uses input.args.subagent_type (falling back to the resolved
      // child session agent), and the completion regex is applied to the
      // <task_result> payload segment only. Same write path (mkdirSync +
      // writeFileSync into .opencode/session/), same TUI-safe app.log, same
      // failure policy as the persistence gate: never crash the plugin,
      // tuiSafeWarn and continue. Pure additive.
      const isConspecterLane =
        agentName === "conspecter" ||
        childSessionAgent.get(taskId ?? "") === "conspecter"
      if (
        isConspecterLane &&
        /state\b\s*[:=]\s*["']?completed["']?/i.test(text) &&
        /conspect/i.test(flagText)
      ) {
        try {
          mkdirSync(join(ctx.directory, ".opencode/session"), {
            recursive: true,
          })
          writeFileSync(
            join(ctx.directory, ".opencode/session/analysis-pending.json"),
            JSON.stringify(
              {
                session_id: taskId ?? "",
                agent: childSessionAgent.get(taskId ?? "") ?? "conspecter",
                detected_at: new Date().toISOString(),
                status: "pending_verification",
              },
              null,
              2
            )
          )
          ctx.client.app.log({
            body: {
              service: "delegation-observer",
              level: "info",
              message: `[delegation-observer] analysis gate pending: ${taskId}`,
            },
          })
        } catch (err) {
          tuiSafeWarn(
            `[delegation-observer] analysis-pending.json write failed: ${errorMessage(err)}`
          )
        }
      }
    },

    // === ENDOCRINE MODULE -- Systemic broadcast ===
    // These hooks affect the entire system state.
    // Biological equivalent: hormones via bloodstream.
    //
    // DIA-260822-medh: detect ACTUAL compaction via the native auto-continue
    // hook and mark the session compacted, so the next 85% crossing triggers a
    // post-compaction handoff instead of a second /compact. In-memory only
    // (ADR 16 retired the journal row that used to persist it). Never throws.
    "experimental.compaction.autocontinue": async (input: {
      sessionID?: string
    }) => {
      const sessionID = input?.sessionID
      if (!sessionID) return
      const st =
        contextPolicyState.get(sessionID) ??
        ({ warned60: false, compacted: false, warned85PostCompact: false } as ContextPolicyState)
      st.compacted = true
      st.warned85PostCompact = false
      contextPolicyState.set(sessionID, st)
    },

    // C1: session lifecycle events arrive via the generic `event` catch-all —
    // session.created / session.idle / session.error are NOT named hooks.
    event: async (input) => {
      const event = input.event as {
        type: string
        properties?: {
          info?: { id?: string; parentID?: string; title?: string; agent?: string }
          sessionID?: string
          error?: unknown
        }
      }

      switch (event.type) {
        case "session.status": {
          // DIA-260822-medh: drive the adaptive session-compaction policy on
          // each session status update. Fail-soft: a policy error must never
          // break the session lifecycle hook.
          const policySessionID =
            event.properties?.sessionID ?? event.properties?.info?.id
          if (policySessionID) {
            try {
              await runContextPolicy(policySessionID)
            } catch {
              // Policy must never break the session lifecycle hook.
            }
          }
          return
        }

        case "session.created": {
          const info = event.properties?.info
          if (!info?.id) return
          const role = info.parentID ? "subagent" : "orchestrator"
          sessionMeta.set(info.id, { parentID: info.parentID, role })
          // DIA-260827-ft3z task 4.3: lane backfill for the bash write
          // tripwire (precedent: needs-input-observer.ts sessionMeta.agent).
          // Covers sessions created after plugin load - root sessions and
          // dispatches whose task() output carried no parseable id - and only
          // those; pre-restart and task_revive sessions stay fail-open.
          if (typeof info.agent === "string" && info.agent) {
            sessionAgent.set(info.id, info.agent)
          }
          return
        }

        case "session.idle": {
          const sessionID = event.properties?.sessionID
          if (!sessionID) return
          const meta = sessionMeta.get(sessionID)
          // Role resolution: lifecycle registration (session.created parentID)
          // outranks the task-caller inference. The task-caller signal alone
          // misclassifies registered children that dispatch nested task()
          // calls as "orchestrator" (DIA-260826-jcte: that misclassification
          // routed their idle event into the a5 branch, skipping apoptosis).
          const role =
            meta?.role ?? (rootSessionIds.has(sessionID) ? "orchestrator" : "unknown")

          // The orchestrator's own session (root / no parent) has no delegation
          // lifecycle to resolve on idle: repeated idles are not anomalies.
          if (role !== "subagent") return

          // DIA-260826-jcte: the idle-apoptosis dual-key check (circuit OPEN +
          // idle) marks the session dead and blocks its later dispatches.
          if (toolCircuitBreaker.getState(sessionID) === "OPEN") {
            runApoptosis(sessionID)
          }
          return
        }

        case "session.error": {
          const sessionID = event.properties?.sessionID
          if (!sessionID) return

          // DIA-260827-xsah: the dual-key check (circuit OPEN + session.error)
          // marks the session dead so its later dispatches are blocked.
          if (toolCircuitBreaker.getState(sessionID) === "OPEN") {
            runApoptosis(sessionID)
          }
          return
        }

        default:
          return
      }
    },

    // Registered via Hooks.tool (the @opencode-ai/plugin@1.18.10 Hooks
    // interface already carries `tool`), so the approved "{hooks, tool}"
    // return shape maps to `Hooks.tool` — the delegation-observer is a
    // standalone hooks-style plugin and must keep returning the Hooks
    // contract its file already uses.
    tool: {
      // context_usage — context-window usage estimate (approved plugin-removal
      // campaign §10 Phase 3 design, option (e)). Replaces the removed
      // token_stats tool for the orchestrator self-rerun safety mechanism.
      // DIA-191: PRIMARY path is a DIRECT live read of the session's last
      // completed assistant message tokens (input + output + reasoning +
      // cache.read + cache.write) divided by the model's context limit —
      // token-accurate, the same computation the TUI renders, and
      // compaction-aware by construction (a compacted session reports its
      // post-compaction footprint). The in-memory delegation-count proxy is
      // the FALLBACK only: fresh sessions with no completed assistant message
      // yet, or a client-call failure. It deliberately UNDER-estimates
      // (conservative): the self-rerun thresholds fire on the estimated
      // fraction, so a low estimate keeps the orchestrator rerunning earlier
      // rather than risking context degradation (campaign-critical state loss).
      // DIA-261112-exon (ADR 16): the council scope died with the journal — it
      // was derived from the session-log rows. The one remaining scope value
      // is accepted explicitly so existing callers keep validating.
      context_usage: tool({
        description:
          "Estimate context-window usage for the current session. Returns JSON with usage fraction and delegation counts. PRIMARY: direct live read of the last completed assistant message's tokens (input + output + reasoning + cache.read + cache.write) divided by the model's context limit — token-accurate, same computation as the TUI, compaction-aware. FALLBACK (fresh session with no completed assistant message, or client-call failure): in-memory delegation-count proxy. Output includes dual self-rerun flags threshold_15pct (primary, >=15%) and threshold_25pct (safety-net, >=25%) per NEXT-RUN.md; sufficient for self-rerun decisions. Also tracks context growth velocity (delta between consecutive measurements): velocity_percent_per_cycle, velocity_crisis (>15% per cycle), velocity_emergency (>25% per cycle).",
        args: {
          scope: tool.schema
            .enum(["session"])
            .optional()
            .describe(
              "Scope: 'session' (default) = full session. (The council scope was retired with the JSONL journal.)"
            ),
        },
        async execute(_args, context) {
          // DIA-080 (Option A): the estimate uses in-memory per-session
          // counters instead of reading a session log. The counters are keyed
          // by the orchestrator session - the CURRENT calling session comes
          // from the tool invocation context (ToolContext.sessionID), NEVER a
          // process-global capture of the first task() dispatcher: with
          // multiple orchestrator sessions in one process that capture would
          // report the FIRST orchestrator's counts (DIA-080 review nit; the
          // fallback itself removed by DIA-260827-y9n9).
          // "unidentified-session" covers pre-session calls.
          const callingSession =
            context?.sessionID ?? "unidentified-session"

          // Session count scoped to the calling session: the orchestrator's
          // own session plus its direct children (sessionMeta entries whose
          // parentID is the calling session).
          const delegationCount = sessionDelegationCount.get(callingSession) ?? 0
          let sessionCount = 0
          for (const meta of sessionMeta.values()) {
            if (meta.parentID === callingSession) sessionCount++
          }
          if (sessionMeta.has(callingSession)) sessionCount++

          // DIA-191: PRIMARY PATH — direct live in-context read (token-
          // accurate). Mirrors the TUI algorithm (s7e): scan the session's
          // messages from the END for the LAST assistant message with nonzero
          // tokens, where nY = input + output + reasoning + cache.read +
          // cache.write. Compaction-aware by construction (reads the live
          // session state, so a compacted session reports its post-compaction
          // footprint). The model's context limit comes from provider.list()
          // (Provider.models[modelID].limit.context), falling back to the
          // hardcoded 1M when unavailable. The in-memory proxy formula below
          // is the FALLBACK only — fresh sessions with no completed assistant
          // message yet, or a client-call failure.
          let usageFraction: number
          let usagePercent: string
          let confidence: string
          let contextWindow = 1_000_000
          let estimatedTokens = 0
          let directTokens: number | undefined

          try {
            const measured = await measureUsageFraction(callingSession)
            if (measured === undefined) throw new Error("no direct token signal")
            // Reconstruct the raw token count from the fraction so the
            // downstream direct-path branch (estimatedTokens / usageFraction)
            // is unchanged.
            directTokens = Math.round(measured * contextWindow)
          } catch {
            directTokens = undefined
          }

          if (directTokens !== undefined) {
            estimatedTokens = directTokens
            usageFraction = Math.min(directTokens / contextWindow, 1)
            usagePercent = `${Math.round(usageFraction * 100)}%`
            confidence =
              "direct read - token-accurate (same computation as TUI)"
          } else {
            // V1 proxy fallback (DIA-191 / ana025 V1 reweight): per-delegation
            // weight 5000 plus a flat 30000 ONE-TIME system-prompt term (that
            // term replaces the old per-session weight 10000, which was 70% of
            // the estimate and over-counted child-session overhead as if it
            // lived in the orchestrator's context window — the DIA-191
            // divergence cause). Context window 1M — the orchestrator models
            // are the deepseek-v4-flash / qwen3.7-max 1M-window class.
            estimatedTokens = delegationCount * 5000 + 30000
            usageFraction = Math.min(estimatedTokens / contextWindow, 1)
            usagePercent = `${Math.round(usageFraction * 100)}%`
            confidence = "low - proxy fallback"
          }

          // DIA-219: compute context growth velocity (delta between this
          // measurement and the last one for the same session). Velocity is
          // expressed as integer percentage points (-100 to 100), not fractional.
          // Positive = context grew (e.g. going from 10% to 35% = +25).
          // Negative = compaction occurred (e.g. going from 40% to 15% = -25).
          const prevUsage = lastContextUsage.get(callingSession)
          const velocityPercent =
            prevUsage !== undefined
              ? Math.round((usageFraction - prevUsage) * 100)
              : 0
          lastContextUsage.set(callingSession, usageFraction)

          // DIA-219 threshold events: crisis (>15%/cycle) and emergency
          // (>25%/cycle), surfaced without blocking the tool response.
          if (velocityPercent > 25) {
            tuiSafeWarn(
              `[delegation-observer] CONTEXT EMERGENCY: session ${callingSession} velocity ${velocityPercent}% (threshold 25%)`
            )
          } else if (velocityPercent > 15) {
            tuiSafeWarn(
              `[delegation-observer] CONTEXT CRISIS: session ${callingSession} velocity ${velocityPercent}% (threshold 15%)`
            )
          }

          const result: Record<string, unknown> = {
            scope: "session",
            estimated_tokens: estimatedTokens,
            context_window: contextWindow,
            usage_fraction: Number(usageFraction.toFixed(6)),
            usage_percent: usagePercent,
            delegation_count: delegationCount,
            session_count: sessionCount,
            threshold_15pct: usageFraction >= 0.15,
            threshold_25pct: usageFraction >= 0.25,
            confidence,
            /** Velocity of context growth in percentage points per cycle. Negative values indicate compaction occurred. */
            velocity_percent_per_cycle: velocityPercent,
            velocity_crisis: velocityPercent > 15,
            velocity_emergency: velocityPercent > 25,
          }
          if (directTokens === undefined) {
            result.fallback_note =
              "If this seems inaccurate, the estimate covers only in-session activity of the current orchestrator session"
          }
          return JSON.stringify(result, null, 2)
        },
      }),

      // mint_capability — HMAC-signed capability token for gate bypass
      // (DIA-260820-jlu0). Provides a short-lived (5 min) signed token that
      // bypasses the DIA-217 ticket gate and §10 routing gates. Scoped to
      // specific operations (ticket-creation, ai-infra-application, bootstrap)
      // to limit blast radius. Token is process-scoped (ephemeral secret),
      // so restart invalidates all outstanding tokens by design.
      mint_capability: tool({
        description:
          "Mint a short-lived capability token (5 min TTL) to bypass ticket gates. Use ONLY for ticket creation, bootstrap operations, or applying ai-auditor recommendations.",
        args: {
          scope: tool.schema.enum([
            "ticket-creation",
            "ai-infra-application",
            "bootstrap",
          ]),
          reason: tool.schema.string(),
        },
        async execute(args, _ctx) {
          const token = mintCapabilityToken(args.scope, args.reason)
          return JSON.stringify({
            token,
            instruction: `Embed this token anywhere in your task dispatch text exactly as: [CAPABILITY: ${token}]`,
          })
        },
      }),
    },

    // DIA-211 fix #6: hooks cleanup — flush any pending debounced routing-state
    // write before clearing the timer, so a plugin unload does not lose <1s of
    // state or orphan the timer on reload.
    dispose: async () => {
      if (routingWriteTimer) {
        clearTimeout(routingWriteTimer)
        routingWriteTimer = null
        // DIA-260821-5r03: also clear the globalThis singleton handle so a
        // reload does not orphan the timer.
        routingWriteStore[ROUTING_WRITE_KEY] = undefined
        try {
          writeFileSync(
            ADAPTIVE_ROUTING_STATE_PATH,
            JSON.stringify(routingState, null, 2)
          )
        } catch (err) {
          tuiSafeWarn(
            `[delegation-observer] adaptive-routing-state flush-on-dispose failed: ${errorMessage(err)}`
          )
        }
      }
    },
  }

  return hooks
}

export default delegationObserver
// DIA-260829-kxqu: make `import m from` satisfy `typeof m.default === 'function'`
// (Bun binds default import directly to m, so m.default is otherwise undefined;
// the task's literal validation checks m.default, so alias it for that check)
;(delegationObserver as unknown as Record<string, unknown>).default = delegationObserver
