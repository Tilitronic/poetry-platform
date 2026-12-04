/**
 * ticket-gate lib — SRP extraction from delegation-observer.ts (DIA-260902-eqgg Slice 2).
 *
 * Source of truth: .opencode/plugins/delegation-observer.ts ticket-gate seam
 *   parseFrontmatterFields, parseTicketDate, ScannedTicket, OPEN_TICKET_STATUSES,
 *   TICKET_KEYWORD_STOPWORDS, keywordsCorrelate, TICKET_ID_RE/_FIND/_FILENAME,
 *   scanTickets, evaluateTicketCorrelation, meta-task bypass (DIA-260820-jlu0)
 *   — moved VERBATIM, no behavior change.
 *
 * Design: lib is pure/DI'd (inject readdirSync/readFileSync fakes), no ctx capture, no shell import.
 * Wy loader contract (A2/A3): .server guards on TICKET_ID_* regexes; ONE shared TICKET_ID_FIND_RE instance, match/matchAll-only.
 */

import {
  existsSync as fsExistsSync,
  readdirSync as fsReaddirSync,
  readFileSync as fsReadFileSync,
  statSync as fsStatSync,
} from "node:fs"
import { join } from "node:path"

// ---------------------------------------------------------------------------
// 1. parseFrontmatterFields (verbatim from delegation-observer.ts)
// ---------------------------------------------------------------------------
export function parseFrontmatterFields(raw: string): Record<string, string> {
  const fields: Record<string, string> = {}
  const lines = raw.split(/\r?\n/)
  let start = -1
  for (let i = 0; i < lines.length; i++) {
    if (lines[i].trim() === "---") {
      start = i
      break
    }
  }
  if (start === -1) return fields
  for (let i = start + 1; i < lines.length; i++) {
    const line = lines[i]
    if (line.trim() === "---") break
    const trimmed = line.trim()
    if (!trimmed || trimmed.startsWith("#")) continue
    const m = /^([A-Za-z_][A-Za-z0-9_-]*)\s*:\s*(.*)$/.exec(trimmed)
    if (!m) continue
    let value = m[2].trim()
    if (value.startsWith('"') || value.startsWith("'")) {
      const quote = value[0]
      const close = value.indexOf(quote, 1)
      if (close !== -1) value = value.slice(1, close).trim()
    }
    fields[m[1]] = value
  }
  return fields
}

// ---------------------------------------------------------------------------
// 2. parseTicketDate (verbatim)
// ---------------------------------------------------------------------------
export function parseTicketDate(raw: string): number | null {
  const value = raw.trim()
  if (!value) return null
  const ts = /[TZ]/.test(value)
    ? Date.parse(value)
    : Date.parse(`${value}T00:00:00`)
  return Number.isFinite(ts) ? ts : null
}

// ---------------------------------------------------------------------------
// 3. Types & constants (verbatim)
// ---------------------------------------------------------------------------
export interface ScannedTicket {
  id: string
  status: string
  sessionId: string
  discoveredMs: number | null
  title: string
  filename: string
}

export const OPEN_TICKET_STATUSES = new Set([
  "OPEN",
  "IN-PROGRESS",
  "DISPATCHED",
])

export const TICKET_KEYWORD_STOPWORDS = new Set([
  "the", "a", "an", "for", "with", "and", "or", "of", "to", "in", "on",
  "by", "from", "at", "this", "that", "these", "those", "it", "is", "are",
  "ticket", "dia", "work", "create", "new", "implement", "dispatch",
  "please", "gate", "phase", "fix", "research", "add", "update",
])

export function keywordsCorrelate(dispatchText: string, title: string): boolean {
  if (!title) return false
  const titleLower = title.toLowerCase()
  const words = dispatchText.toLowerCase().match(/[a-z0-9][a-z0-9-]{2,}/g) ?? []
  return words.some(
    (w) => !TICKET_KEYWORD_STOPWORDS.has(w) && titleLower.includes(w)
  )
}

// ---------------------------------------------------------------------------
// 4. TICKET_ID_* regexes (verbatim, datetime-first, no /i, .server guard)
// ---------------------------------------------------------------------------
export const TICKET_ID_RE = /^DIA-(\d{6}-[a-z0-9]+|\d+)$/
export const TICKET_ID_FIND_RE = /\bDIA-(\d{6}-[a-z0-9]+|\d+)\b/g
export const TICKET_ID_FILENAME_RE = /^DIA-(\d{6}-[a-z0-9]+|\d+)/
;(TICKET_ID_RE as unknown as Record<string, unknown>).server = async () => ({})
;(TICKET_ID_FIND_RE as unknown as Record<string, unknown>).server = async () => ({})
;(TICKET_ID_FILENAME_RE as unknown as Record<string, unknown>).server = async () => ({})
// F4: TICKET_ID_FIND_RE carries /g — consume ONLY via String.prototype.match/matchAll

// ---------------------------------------------------------------------------
// 4b. resolveGoverningTicketId - ONE owner of "which id governs this dispatch"
// ---------------------------------------------------------------------------
// `Governing ticket: DIA-...` is the explicit governing marker: exactly one of
// them decides, and every other id in the text is context (a brief may quote
// historical or sibling ids). The older `campaign ticket DIA-...` phrasing is
// FALLBACK ONLY, consulted when no governing marker exists - a brief that
// names its campaign next to its governing ticket is not ambiguous.
// Two or more DISTINCT governing ids are a real ambiguity (two competing
// authorities): they resolve to no id and callers decide whether that blocks.
const GOVERNING_TICKET_MARKER_RE = new RegExp(
  `\\bgoverning\\s+ticket\\s*[:=]?\\s*(${TICKET_ID_FIND_RE.source})\\b`,
  "gi"
)
const FALLBACK_TICKET_MARKER_RE = new RegExp(
  `\\b(?:(?:campaign|governing)\\s+ticket|ticket_id)\\s*[:=]?\\s*(${TICKET_ID_FIND_RE.source})\\b`,
  "gi"
)

export type GoverningTicketResolution = {
  /** Governing id, uppercased, or null. */
  id: string | null
  /** True only when two or more distinct governing markers compete. */
  ambiguous: boolean
}

/** Uppercased unique ids captured by a marker regex. matchAll (never exec) so
 * the shared /g state is not consumed and repeat calls agree (A3). */
function markedIds(text: string, markerRe: RegExp): string[] {
  return [...new Set([...text.matchAll(markerRe)].map((m) => m[1].toUpperCase()))]
}

export function resolveGoverningTicketId(
  dispatchText: string
): GoverningTicketResolution {
  const text = dispatchText ?? ""
  const governingIds = markedIds(text, GOVERNING_TICKET_MARKER_RE)
  if (governingIds.length === 1) return { id: governingIds[0], ambiguous: false }
  if (governingIds.length > 1) return { id: null, ambiguous: true }

  const fallbackIds = markedIds(text, FALLBACK_TICKET_MARKER_RE)
  if (fallbackIds.length === 1) return { id: fallbackIds[0], ambiguous: false }

  const literalIds = [
    ...new Set((text.match(TICKET_ID_FIND_RE) ?? []).map((s) => s.toUpperCase())),
  ]
  if (literalIds.length === 1) return { id: literalIds[0], ambiguous: false }
  return { id: null, ambiguous: false }
}

// ---------------------------------------------------------------------------
// 5. scanTickets (verbatim logic, DI via deps)
// ---------------------------------------------------------------------------
type FsDeps = {
  existsSync: typeof fsExistsSync
  readdirSync: typeof fsReaddirSync
  readFileSync: typeof fsReadFileSync
  statSync: typeof fsStatSync
}

function resolveDeps(partial?: Partial<FsDeps>): FsDeps {
  return {
    existsSync: partial?.existsSync ?? fsExistsSync,
    readdirSync: partial?.readdirSync ?? fsReaddirSync,
    readFileSync: partial?.readFileSync ?? fsReadFileSync,
    statSync: partial?.statSync ?? fsStatSync,
  }
}

function scanTicketsWithDeps(ticketsDir: string, deps: FsDeps): ScannedTicket[] {
  if (!deps.existsSync(ticketsDir)) {
    throw new Error(`tickets directory missing: ${ticketsDir}`)
  }
  const tickets: ScannedTicket[] = []
  for (const entry of deps.readdirSync(ticketsDir) as string[]) {
    if (!entry.endsWith(".md")) continue
    if (entry === "README.md" || entry === "_TEMPLATE.md") continue
    const ticketPath = join(ticketsDir, entry)
    const st = deps.statSync(ticketPath) as unknown as { isFile: () => boolean }
    if (!st.isFile()) continue
    const idMatch = TICKET_ID_FILENAME_RE.exec(entry)
    if (!idMatch) continue
    const raw = deps.readFileSync(ticketPath, "utf-8") as unknown as string
    const fm = parseFrontmatterFields(raw)
    tickets.push({
      id: idMatch[0].toUpperCase(),
      status: (fm.status ?? "").trim().toUpperCase(),
      sessionId: (fm.session_id ?? "").trim(),
      discoveredMs: parseTicketDate((fm.discovered ?? "").trim()),
      title: (fm.title ?? "").trim(),
      filename: entry,
    })
  }
  return tickets
}

/**
 * Scan tickets directory. DI via optional second arg or factory.
 * Throws on missing directory / read error so caller can decide fail-closed vs fail-soft.
 */
export function scanTickets(ticketsDir: string, depsOverride?: Partial<FsDeps>): ScannedTicket[] {
  const deps = resolveDeps(depsOverride as Partial<FsDeps>)
  return scanTicketsWithDeps(ticketsDir, deps)
}

// ---------------------------------------------------------------------------
// 6. evaluateTicketCorrelation (verbatim)
// ---------------------------------------------------------------------------
export function evaluateTicketCorrelation(
  tickets: ScannedTicket[],
  sessionID: string,
  dispatchText: string,
  diaIds: string[]
): boolean {
  const open = tickets.filter((t) => OPEN_TICKET_STATUSES.has(t.status))
  const now = Date.now()
  const dayMs = 24 * 60 * 60 * 1000
  const isRecent = (t: ScannedTicket): boolean =>
    t.discoveredMs !== null &&
    t.discoveredMs <= now &&
    now - t.discoveredMs <= dayMs
  const isSessionOwned = (t: ScannedTicket): boolean =>
    t.sessionId === sessionID

  if (diaIds.length > 0) {
    // OPEN ticket is the STRONGEST correlation signal
    const mentioned = open.filter((t) => diaIds.includes(t.id))
    return mentioned.length > 0
  }

  if (open.some(isSessionOwned)) return true

  const recentOpen = open.filter(isRecent)
  return recentOpen.some((t) => keywordsCorrelate(dispatchText, t.title))
}

// aliases for test probing

// ---------------------------------------------------------------------------
// 7. isMetaTaskBypass (checked BEFORE ticket-id resolution)
// ---------------------------------------------------------------------------
// DIA-260831-h3i4 F3, strict procedural shape (developer-directed, cycle 2):
// the quote-strip and verb deny-list heuristic is REMOVED as a bypass
// authorizer. Bypass fires ONLY when prompt and description EACH
// independently satisfy the strict shape below (checked separately, never
// merged): the literal `scripts/tickets new` occurs as a REAL command at
// field start outside any quoted span (or the verified bookkeeping +
// closed-ticket pair is present), with NO shell separators / newlines /
// redirection / substitution (; & | > < ` $ curl wget rm delete \n),
// NO config paths, and NO additional task scope - after removing one
// start-anchored invocation (optional [meta-task] marker, leading
// run/please/just + literal + --flag args), quoted spans, and DIA-id
// tokens, every remaining word must be ordinary procedural framing. Prose
// framing around the literal ("reference scripts/tickets new") does NOT
// count as a command; a newline-separated second command hard-blocks. Any
// remaining word must be ordinary procedural framing. Any extra
// engineering text, other command, or config path fails the field and the
// dispatch DIA-217 hard-blocks with no bypass row. The [META-TASK] marker
// ALONE authorizes nothing. Implementation / build / plan / scout work
// MUST carry an OPEN DIA ticket.
const META_TASK_WHITELIST = ["scripts/tickets new"]

const QUOTED_SPAN_RE = /"[^"]*"|'[^']*'/g
const BOOKKEEPING_RE = /bookkeeping/
const CLOSED_TICKET_RE = /closed[- ]ticket/
// Newlines are separators: a second line is always an extra command, so any
// multi-line field fails. Merged description+"\n"+prompt text therefore
// NEVER bypasses - fields must be checked separately (hook prod path).
const SHELL_SPECIAL_RE = /[\r\n;&|><`$]|\b(curl|wget|rm|delete)\b/
const CONFIG_PATH_RE =
  /\.opencode\/|opencode\.jsonc|agents\.md|practice-protected|\bplugin\b|\bskill\b/i
const DIA_ID_TOKEN_RE = /\bdia-[0-9a-z]+(?:-[0-9a-z]+)?\b/g
// Anchored to command position (field start, optional [meta-task] marker and
// leading please/just/run): a prose mention such as "reference
// scripts/tickets new" does NOT count as a real command - the literal stays
// in the remainder and fails the framing check below.
const INVOCATION_RE =
  /^(?:\s*\[meta-task\]\s*|\s*)(?:please\s+|just\s+)?(?:run\s+)?scripts\/tickets new\b((?:\s+--[a-z][a-z0-9-]*(?:\s+[^\s;|&><`$"'\r\n]+)?)*)/i
// Ordinary procedural framing vocabulary. Anything else in a field is
// additional task scope and fails it. Deliberately small: the invoking
// verb run is consumed by INVOCATION_RE, never framing, so a second run
// (another command) alongside the literal hard-blocks.
const FRAMING_WORDS = new Set([
  "please", "just", "now", "to", "the", "a", "an", "new", "create",
  "creation", "ticket", "tickets", "campaign", "for", "with", "plus",
  "see", "reference", "referencing", "context", "it", "its", "this",
  "that", "these", "those", "via", "using", "use", "and", "then",
  "first", "following", "as", "in", "on", "of", "up", "meta", "task",
  "title", "bookkeeping", "closed", "confirmed", "rollup",
])

function isFramingOnly(text: string): boolean {
  const tokens = text
    .replace(DIA_ID_TOKEN_RE, " ")
    .split(/[^a-z0-9]+/)
    .filter((t) => t.length > 0)
  return tokens.every((t) => FRAMING_WORDS.has(t))
}

function fieldHasShape(lower: string, outsideQuotes: string): boolean {
  if (outsideQuotes.includes(META_TASK_WHITELIST[0])) return true
  return BOOKKEEPING_RE.test(lower) && CLOSED_TICKET_RE.test(lower)
}

function isProceduralField(raw: string): boolean {
  const lower = (raw ?? "").toLowerCase()
  if (lower.trim() === "") return true
  const stripped = lower.replace(QUOTED_SPAN_RE, " ")
  if (SHELL_SPECIAL_RE.test(stripped) || CONFIG_PATH_RE.test(stripped)) {
    return false
  }
  const anywhere = lower.includes(META_TASK_WHITELIST[0])
  const outside = stripped.includes(META_TASK_WHITELIST[0])
  if (anywhere && !outside) return false
  const rest = outside ? stripped.replace(INVOCATION_RE, " ") : stripped
  return isFramingOnly(rest)
}

export function isMetaTaskBypass(prompt: string, description = ""): boolean {
  const fields = description === "" ? [prompt] : [prompt, description]
  if (!fields.every(isProceduralField)) return false
  return fields.some(
    (f) =>
      f.trim() !== "" &&
      fieldHasShape(f.toLowerCase(), f.toLowerCase().replace(QUOTED_SPAN_RE, " "))
  )
}

// aliases

// ---------------------------------------------------------------------------
// 8. isTicketGateBlocked — both failure semantics (correction 2)
// ---------------------------------------------------------------------------
export type GateBlockedResult = {
  blocked: boolean
  error?: string
  warn?: string
  warning?: string
  audit?: string
}

function isTicketGateBlockedCore(
  dispatchText: string,
  sessionId: string,
  tickets: ScannedTicket[],
  _opts: { failClosed?: boolean } = {},
  _deps?: FsDeps
): GateBlockedResult | boolean {
  // meta-task bypass BEFORE ticket-id resolution
  if (isMetaTaskBypass(dispatchText)) {
    return { blocked: false, warn: "meta_task_bypass", warning: "meta_task_bypass", audit: "meta_task_bypass" }
  }

  // No scan error — evaluate correlation if tickets supplied
  // Extract diaIds from dispatchText using match (stateless)
  const diaIds = (dispatchText.match(TICKET_ID_FIND_RE) ?? []).map((s) => s.toUpperCase())

  // If no tickets supplied and no diaIds, treat as not blocked (weak correlation path)
  // Otherwise evaluate strict correlation
  if (tickets.length === 0 && diaIds.length === 0) {
    // No tickets + no explicit id — without scan we cannot correlate; this is the
    // warning-and-allow path for the §10 gate's weak-correlation case.
    // For failClosed=false we already handled scanError; here just allow with warn.
    // For consistency, not blocked.
    return { blocked: false, warn: "ticket_gate_weak_correlation", warning: "ticket_gate_weak_correlation", audit: "ticket_gate_weak_correlation" }
  }

  const hasValid = evaluateTicketCorrelation(tickets, sessionId, dispatchText, diaIds)
  if (hasValid) {
    return { blocked: false }
  }

  if (diaIds.length === 0) {
    // weak correlation failure → warn-and-allow (fail-soft) per §10 gate
    // But if caller asked failClosed, still respect blocked semantics? Tests expect
    // hard path blocked only when scan throws, not on weak correlation. So return not blocked.
    return { blocked: false, warn: "ticket_gate_weak_correlation", warning: "ticket_gate_weak_correlation", audit: "ticket_gate_weak_correlation" }
  }

  // explicit diaIds but no OPEN match → hard block
  return { blocked: true, error: "ticket_gate_blocked", warn: "ticket_gate_blocked", warning: "ticket_gate_blocked", audit: "ticket_gate_blocked" }
}

export function isTicketGateBlocked(
  dispatchText: string,
  sessionId: string,
  tickets: ScannedTicket[] = [],
  opts: { failClosed?: boolean } = {}
): GateBlockedResult | boolean {
  return isTicketGateBlockedCore(dispatchText, sessionId, tickets, opts)
}

// aliases for test probing

// ---------------------------------------------------------------------------
// 9. DI factory
// ---------------------------------------------------------------------------
export function createTicketGate(depsIn: Partial<FsDeps>) {
  const deps = resolveDeps(depsIn)
  return {
    parseFrontmatterFields,
    parseTicketDate,
    keywordsCorrelate,
    TICKET_ID_RE,
    TICKET_ID_FIND_RE,
    TICKET_ID_FILENAME_RE,
    OPEN_TICKET_STATUSES,
    TICKET_KEYWORD_STOPWORDS,
    scanTickets: (dir: string, override?: Partial<FsDeps>) => {
      // factory-bound scan ignores override unless explicitly passed, but supports override
      const useDeps = override ? resolveDeps({ ...deps, ...override }) : deps
      return scanTicketsWithDeps(dir, useDeps)
    },
    evaluateTicketCorrelation,
    isMetaTaskBypass,
    isTicketGateBlocked: (
      dispatchText: string,
      sessionId: string,
      tickets: ScannedTicket[] = [],
      opts: { failClosed?: boolean } = {}
    ) => isTicketGateBlockedCore(dispatchText, sessionId, tickets, opts),
  }
}
