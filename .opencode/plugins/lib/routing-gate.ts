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
// DIA-261112-exon: one regex for DIA ids. ticket-gate.ts is a leaf (node:fs +
// node:path only), so importing it here cannot create a cycle.
import { TICKET_ID_FIND_RE } from "./ticket-gate.ts"

// Config-work path pattern: matches .opencode/ config directories, config
// files, and agent instruction files listed in AGENTS.md section 2.5.
// Deliberately excludes .opencode/session/* and .opencode/learnings/*
// (runtime artifacts, not config).
export const CONFIG_WORK_PATTERN =
  /(\.opencode\/plugins\/|\.opencode\/oh-my-opencode-slim|orchestrator_append\.md|\.opencode\/agents\/|\.opencode\/skills\/|\.opencode\/commands\/|\.opencode\/rules\/|opencode\.jsonc|AGENTS\.md|practice-protected\.md)/i

/** Detect if a dispatch text contains config-work path indicators. */
export function isConfigWorkDispatch(dispatchText: string): boolean {
  return CONFIG_WORK_PATTERN.test(dispatchText)
}

// DIA-261021-cs3v: verification-only marker vocabulary (DIA-260826-zvu4),
// exported so the routing gate and the delegation-observer empty-result
// detector share one source of truth. The trailing \b after "verif" needs
// \w* because the phrase is usually "read-only verification" (the word
// continues past "verif").
// ponytail: marker is self-declared, so a brief could stamp it on a real
// config edit; the resulting diff still passes reviewer + ai-auditor.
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
const AI_SPECIALIST_LANE_RE = /ai-?specialist/i
const GATE_SOURCE_LINE_RE = /^\s*(?:[-*]\s*)?(?:source|gate)\b/i

/** A learnings file satisfies the gate when its header names the ticket AND a
 * source/gate line names the ai-specialist lane (canonical corpus shape:
 * "# AI-Specialist Gate - <ID>" + "Ticket: <ID>" + "Source: ai-specialist ..."). */
function learningsRecordSatisfiesGate(content: string, ticketId: string): boolean {
  const header = content.split(/\r?\n/).slice(0, GATE_HEADER_LINES)
  const namesTicket = header.some((line) => line.includes(ticketId))
  const namesLane = header.some(
    (line) => GATE_SOURCE_LINE_RE.test(line) && AI_SPECIALIST_LANE_RE.test(line)
  )
  return namesTicket && namesLane
}

/** An index row satisfies the gate when it names both the ticket and the lane. */
function indexRowSatisfiesGate(content: string, ticketId: string): boolean {
  return content
    .split(/\r?\n/)
    .some((line) => line.includes(ticketId) && AI_SPECIALIST_LANE_RE.test(line))
}

/**
 * DIA-261112-exon (ADR 16): prior-gate evidence moved from the session-scoped
 * messages.jsonl journal (deleted with `.opencode/session/*` in Group 6) to the
 * on-disk learnings corpus. True only when a gate record for THE SAME ticket
 * exists: a learnings file whose header names the ticket and the ai-specialist
 * lane, or a matching index row. ticketsDir is deliberately not evidence on its
 * own -- an open ticket is what the gate is protecting, not proof of review.
 * Fail-closed: missing/unreadable learnings tree, or no DIA id in the dispatch
 * text, all return false and therefore produce a violation.
 */
export function hasPriorAiSpecialistGate(
  learningsDir: string,
  learningsIndexPath: string,
  ticketsDir: string,
  dispatchText: string,
  depsOverride?: Partial<FsDeps>
): boolean {
  const ticketId = dispatchText.match(TICKET_ID_FIND_RE)?.[0]
  if (!ticketId) return false
  // ticketsDir is accepted for call-site symmetry (and to make the
  // not-evidence decision explicit); it is never read.
  void ticketsDir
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
  ticketsDir: string
}

export type RoutingGateResult = {
  violation: boolean
  reason: string
}

/**
 * Full routing-order gate decision: implementation lane + config-work paths +
 * no prior @ai-specialist dispatch in this session => violation.
 * Mirrors the tool.execute.before control flow in delegation-observer.ts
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
  if (!isConfigWorkDispatch(input.dispatchText)) {
    return { violation: false, reason: "no config-work paths detected" }
  }
  if (
    hasPriorAiSpecialistGate(
      input.learningsDir,
      input.learningsIndexPath,
      input.ticketsDir,
      input.dispatchText,
      depsOverride
    )
  ) {
    return { violation: false, reason: "ai-specialist gate record found for ticket" }
  }
  return { violation: true, reason: "no ai-specialist gate record for ticket" }
}

/** Prefix the catch-block re-throw condition matches on (alongside TICKET GATE:). */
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
