/**
 * routing-gate lib — SRP extraction from delegation-observer.ts (DIA-260827-uv).
 *
 * Single source of truth for the DIA-230 routing-order gate decision logic,
 * shared by BOTH the plugin gate and scripts/__tests__/routing-order-gate.test.mjs
 * (node:test imports this file directly — Node >=23 strips erasable TS by
 * default, so keep this module to erasable syntax only: no enums, namespaces,
 * or parameter properties).
 *
 * NOTE (DIA-260827-uv c): no dcp.jsonc token — that file was deleted long ago
 * (DIA-260821-8kpc); blocking on a ghost path is wrong.
 */

import {
  existsSync as fsExistsSync,
  readdirSync as fsReaddirSync,
  readFileSync as fsReadFileSync,
} from "node:fs"
import { join } from "node:path"
// DIA-261112-exon: ticket-gate.ts is a leaf (node:fs + node:path only), so
// importing it here cannot create a cycle. DIA-261204-k6mf: the id choice is
// shared with DIA-217 through the ONE resolver, so both gates agree on which
// ticket a dispatch is about.
import { resolveGoverningTicketId } from "./ticket-gate.ts"

// Config-work path pattern (narrowed by DIA-261112-exon B2 to exactly what
// AGENTS.md section 2.5 gates - the two kinds that still exist):
//   1. .opencode/*.jsonc        -> the runtime configs: opencode.jsonc,
//                                  oh-my-opencode-slim.jsonc (single path
//                                  segment; the overnight profile is retired)
//   2. the plugin surface       -> .opencode/plugins/** (every file) plus
//                                  .opencode/package.json (its manifest)
// Markdown prompts and docs (.opencode/agents/*.md, skills/**, commands/**,
// AGENTS.md, practice-protected.md, orchestrator.md) are NOT
// matched: they follow the standard coder -> reviewer route. A bare
// "opencode.jsonc" without the .opencode/ prefix is likewise not matched -
// the gate keys on paths, and the two kinds are paths.
// Deliberately excludes .opencode/session/* and .opencode/learnings/*
// (runtime artifacts, not config).
export function buildConfigWorkPattern(runtimeDir = ".opencode"): RegExp {
  const escaped = runtimeDir
    .replace(/\/+$/, "")
    .replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
  return new RegExp(
    `(${escaped}/[^\\s/]+\\.jsonc|${escaped}/plugins/|${escaped}/package\\.json)`,
    "i"
  )
}

export const CONFIG_WORK_PATTERN = buildConfigWorkPattern(".opencode")

/** Detect if a dispatch text contains config-work path indicators. */
export function isConfigWorkDispatch(
  dispatchText: string,
  runtimeDir?: string
): boolean {
  if (runtimeDir === undefined) return CONFIG_WORK_PATTERN.test(dispatchText)
  return buildConfigWorkPattern(runtimeDir).test(dispatchText)
}

// DIA-261021-cs3v: verification-only marker vocabulary (DIA-260826-zvu4),
// exported so the routing gate and the delegation-observer empty-result
// detector share one source of truth. The trailing \b after "verif" needs
// \w* because the phrase is usually "read-only verification" (the word
// continues past "verif").
// ponytail: marker is self-declared, so a brief could stamp it on a real
// config edit; the resulting diff still passes reviewer (ROLE: review + ROLE: audit).
// Upgrade path: drop the exemption if a stamped marker is ever observed on
// an actual config edit.
export const VERIFICATION_ONLY_PATTERN =
  /\b(verification.only|read.only.verif\w*|verify.only)\b/i

/** Check if a subagent type is the single implementation lane (coder). */
export function isCoderAgent(subagentType: string): boolean {
  return subagentType === "coder"
}

type FsDeps = {
  existsSync: typeof fsExistsSync
  readdirSync: typeof fsReaddirSync
  readFileSync: typeof fsReadFileSync
}

function resolveDeps(partial?: Partial<FsDeps>): FsDeps {
  return {
    existsSync: partial?.existsSync ?? fsExistsSync,
    readdirSync: partial?.readdirSync ?? fsReaddirSync,
    readFileSync: partial?.readFileSync ?? fsReadFileSync,
  }
}

// Header block only: a gate record's identity lives in its title/header lines,
// so a body mention of another ticket never counts as evidence.
const GATE_HEADER_LINES = 20
// The lane's own names: `ai-specialist` plus the ai--N worker aliases the
// corpus uses on Source lines (e.g. "Source: ai--1 / ses_...").
const AI_SPECIALIST_LANE_RE = /(?:@?ai-?specialist|ai--\d+)\b/i
// Same alternation anchored to an attribution position: the value must OPEN
// with an attribution to the lane, so "Gate: ai-specialist, ..." attributes
// while "Gate: confirms the ai-specialist record" and
// "Source: reviewer session; the ai-specialist gate ran earlier" merely cite.
// Only two lead-ins are allowed, and both are part of the attribution itself:
// a scope qualifier ("Source: read-only ai-specialist section-2.5 gate") and
// co-authors joined by "+" ("Source: architector + ai-specialist"). Neither can
// carry a citing clause, which is what the anchor is there to reject. Measured
// against all 183 corpus files: this form keeps every (file,ticket) pair the
// unanchored Source match produced and leaves all 11 lane-naming Gate: values
// matching exactly as before.
const AI_SPECIALIST_ATTRIBUTION_RE = new RegExp(
  `^(?:read-?only\\s+)?(?:[\\w-]+\\s*\\+\\s*)*${AI_SPECIALIST_LANE_RE.source}`,
  "i"
)
// Trust-model limit, accepted not fixed (DIA-261112-exon): this proves a
// qualifying record EXISTS on disk for the ticket; it cannot prove the research
// happened. A forged or stale record satisfies it, but git history shows it.

// Identity positions. The old predicate tested token co-occurrence anywhere in
// the header (ticket id on one line, lane on another), so a reviewer record
// that merely CITED the gate satisfied it. A gate record instead declares
// (a) its ticket in the title or a Ticket:/Tickets: field and (b) its authoring
// lane in the title or a Source:/Gate: field.
const HEADING_RE = /^\s*#{1,6}\s/
const TICKET_FIELD_RE = /^\s*(?:[-*]\s*)?(?:tickets?|title)\s*:\s*(.*)$/i
const SOURCE_FIELD_RE = /^\s*(?:[-*]\s*)?source\s*:\s*(.*)$/i
const GATE_FIELD_RE = /^\s*(?:[-*]\s*)?gate\s*:\s*(.*)$/i

/** Field value for a `Label: value` header line, or null when absent. */
function headerFieldValue(fieldRe: RegExp, line: string): string | null {
  const match = line.match(fieldRe)
  return match ? match[1].trim() : null
}

/** DIA ids are case-insensitive (DIA-234: uppercase prefix, either suffix case
 * in prose), and the governing resolver returns the canonical uppercase form
 * while the learnings corpus is written lowercase - so compare id tokens
 * case-insensitively. */
function namesTicketId(haystack: string, ticketId: string): boolean {
  return haystack.toLowerCase().includes(ticketId.toLowerCase())
}

/** A learnings file satisfies the gate when its header names the ticket in an
 * identity position (title or Ticket: field) AND attributes the record to the
 * ai-specialist lane: the title, or a Source: value that opens with the lane;
 * a Gate: value only when the record declares no Source at all, and only when
 * that value opens with the lane. A record whose Source merely mentions the
 * lane mid-sentence, or whose Gate: line only cites the lane, is a citation,
 * not a gate record. */
function learningsRecordSatisfiesGate(content: string, ticketId: string): boolean {
  const header = content.split(/\r?\n/).slice(0, GATE_HEADER_LINES)
  const namesTicket = header.some((line) => {
    if (HEADING_RE.test(line) && namesTicketId(line, ticketId)) return true
    const field = headerFieldValue(TICKET_FIELD_RE, line)
    return field !== null && namesTicketId(field, ticketId)
  })
  const declaresSource = header.some((line) => headerFieldValue(SOURCE_FIELD_RE, line) !== null)
  const namesLane = header.some((line) => {
    if (HEADING_RE.test(line) && AI_SPECIALIST_LANE_RE.test(line)) return true
    const source = headerFieldValue(SOURCE_FIELD_RE, line)
    // Attribution position only: the Source: value must open with the lane.
    if (source !== null) return AI_SPECIALIST_ATTRIBUTION_RE.test(source)
    if (declaresSource) return false
    const gate = headerFieldValue(GATE_FIELD_RE, line)
    // Attribution position only: the Gate: value must open with the lane.
    return gate !== null && AI_SPECIALIST_ATTRIBUTION_RE.test(gate)
  })
  return namesTicket && namesLane
}

/** An index row satisfies the gate when it names both the ticket and the lane. */
function indexRowSatisfiesGate(content: string, ticketId: string): boolean {
  return content
    .split(/\r?\n/)
    .some((line) => namesTicketId(line, ticketId) && AI_SPECIALIST_LANE_RE.test(line))
}

/**
 * DIA-261112-exon (ADR 16): prior-gate evidence moved from the session-scoped
 * messages.jsonl journal (deleted with `.opencode/session/*` in Group 6) to the
 * on-disk learnings corpus. True only when a gate record for THE SAME ticket
 * exists: a learnings file whose header names the ticket and the ai-specialist
 * lane, or a matching index row. The tickets directory is deliberately not
 * evidence -- an open ticket is what the gate is protecting, not proof of
 * review. Fail-closed: missing/unreadable learnings tree, or no DIA id in the
 * dispatch text, all return false and therefore produce a violation.
 */
export function hasPriorAiSpecialistGate(
  learningsDir: string,
  learningsIndexPath: string,
  dispatchText: string,
  depsOverride?: Partial<FsDeps>,
  ticketPrefix = "DIA"
): boolean {
  // DIA-261204-k6mf: look up the GOVERNING id, not the first id in the text -
  // a brief that quotes a sibling ticket before its `Governing ticket:` line
  // used to search (and satisfy) the wrong ticket's record. An ambiguous text
  // has no governing id and therefore no record: fail closed.
  const ticketId = resolveGoverningTicketId(dispatchText, ticketPrefix).id
  if (!ticketId) return false
  const deps = resolveDeps(depsOverride)
  let entries: string[]
  try {
    entries = deps.readdirSync(learningsDir) as string[]
  } catch {
    return false
  }
  for (const entry of entries) {
    if (!entry.endsWith(".md")) continue
    let content: string
    try {
      content = deps.readFileSync(join(learningsDir, entry), "utf-8") as unknown as string
    } catch {
      return false
    }
    if (learningsRecordSatisfiesGate(content, ticketId)) return true
  }
  if (!deps.existsSync(learningsIndexPath)) return false
  try {
    return indexRowSatisfiesGate(
      deps.readFileSync(learningsIndexPath, "utf-8") as unknown as string,
      ticketId
    )
  } catch {
    return false
  }
}

export type RoutingGateInput = {
  subagentType: string
  dispatchText: string
  learningsDir: string
  learningsIndexPath: string
  /** Manifest paths.runtime_dir; omitted preserves the fallback .opencode pattern. */
  runtimeDir?: string
  /** Manifest tickets.prefix; omitted preserves the fallback DIA prefix. */
  ticketPrefix?: string
}

export type RoutingGateResult = {
  violation: boolean
  reason: string
}

/**
 * Full routing-order gate decision: implementation lane + config-work paths +
 * no on-disk ai-specialist gate record for the governing ticket => violation.
 * Mirrors the ctx.tool.hook("execute.before") control flow in delegation-observer.ts
 * (fires BEFORE any ticket-gate early return).
 * DIA-261021-cs3v: a coder dispatch carrying the verification-only marker
 * is exempt (read/verify/report lanes naming a config path, e.g. running
 * the test suite under .opencode/plugins/, are not config implementation).
 */
export function evaluateRoutingGate(
  input: RoutingGateInput,
  depsOverride?: Partial<FsDeps>
): RoutingGateResult {
  if (!isCoderAgent(input.subagentType)) {
    return { violation: false, reason: "not a coder agent" }
  }
  if (VERIFICATION_ONLY_PATTERN.test(input.dispatchText)) {
    return { violation: false, reason: "verification-only lane" }
  }
  if (!isConfigWorkDispatch(input.dispatchText, input.runtimeDir)) {
    return { violation: false, reason: "no config-work paths detected" }
  }
  if (
    hasPriorAiSpecialistGate(
      input.learningsDir,
      input.learningsIndexPath,
      input.dispatchText,
      depsOverride,
      input.ticketPrefix
    )
  ) {
    return { violation: false, reason: "ai-specialist gate record found for ticket" }
  }
  return { violation: true, reason: "no ai-specialist gate record for ticket" }
}

/** Prefix the catch-block re-throw condition matches on. */
export const ROUTING_GATE_PREFIX = "ROUTING GATE:"

/** Blocking error thrown when the routing-order gate fires. */
export function buildRoutingGateError(): Error {
  return new Error(
    "ROUTING GATE: @coder dispatched on config-work without prior @ai-specialist gate review.\n" +
      "AGENTS.md section 2.5 requires:\n" +
      "  1. @ai-specialist gate research -> findings registered in .opencode/learnings/external-patterns/\n" +
      "  2. User reviews & approves findings\n" +
      "  3. THEN @coder implementation can proceed\n" +
      "Action: dispatch @ai-specialist first."
  )
}
