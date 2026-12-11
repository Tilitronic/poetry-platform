/**
 * RED slice for DIA-261204-k6mf Part A: deterministic governing-ticket
 * resolution in lib/ticket-gate.ts (test-author lane, DIA-175 instance
 * separation - a separate lane implements this).
 *
 * PINNED CONTRACT (unchanged for the GREEN lane):
 *   resolveGoverningTicketId(text: string): { id: string | null; ambiguous: boolean }
 *   - exactly one governing marker        -> { id: "<UPPERCASED ID>", ambiguous: false }
 *     every other bare DIA id in the text is ignored (context / history ids)
 *   - two or more governing markers       -> { id: null, ambiguous: true }
 *   - zero governing markers (fallback)   -> one phrase-marked id wins; else a
 *     single bare id wins; else { id: null, ambiguous: false }
 *   - marker forms: `Governing ticket: DIA-...` (governing) and the existing
 *     `campaign ticket DIA-...` phrase (FALLBACK ONLY, never governing)
 *
 * Why: a detailed brief that quotes historical / reference ids next to its one
 * `Governing ticket:` line used to be rejected as ambiguous, costing live
 * dispatches. The resolver makes the governing id deterministic.
 *
 * Case sensitivity of the marker word itself is NOT pinned here (only the
 * canonical `Governing ticket:` / `campaign ticket` spellings are asserted).
 *
 * DIA-079: ASCII only.
 *
 * RUN: cd .opencode/plugins/__tests__ && bun test ticket-gate.governing-id.test.mjs
 */
import { describe, it } from "node:test"
import assert from "node:assert/strict"
import * as mod from "../lib/ticket-gate.ts"

const GOVERNING = "DIA-261204-k6mf"
const GOVERNING_UPPER = "DIA-261204-K6MF"
const CAMPAIGN = "DIA-260929-sjwm"
const CAMPAIGN_UPPER = "DIA-260929-SJWM"

function resolve(text) {
  const fn = mod.resolveGoverningTicketId
  assert.equal(
    typeof fn,
    "function",
    "lib/ticket-gate.ts must export resolveGoverningTicketId(text)"
  )
  const result = fn(text)
  assert.equal(typeof result, "object", "resolver must return an object")
  assert.equal(typeof result.ambiguous, "boolean", "ambiguous must be a boolean")
  assert.ok(
    result.id === null || typeof result.id === "string",
    "id must be a string or null"
  )
  return result
}

describe("lib/ticket-gate - resolveGoverningTicketId cardinality", () => {
  it("export exists", () => {
    assert.equal(typeof mod.resolveGoverningTicketId, "function")
  })

  it("exactly one governing marker -> that id, uppercase, not ambiguous", () => {
    const result = resolve(
      `Governing ticket: ${GOVERNING}.\nImplement the bounded slice.`
    )
    assert.equal(result.id, GOVERNING_UPPER)
    assert.equal(result.ambiguous, false)
  })

  it("one governing marker plus three incidental ids -> governing id wins", () => {
    const result = resolve(
      [
        "Earlier work referenced DIA-260101-aaaa and DIA-260102-bbbb.",
        `Governing ticket: ${GOVERNING}.`,
        "Policy note: DIA-260103-cccc must not be re-opened.",
        "Implement the bounded slice.",
      ].join("\n")
    )
    assert.equal(result.id, GOVERNING_UPPER)
    assert.equal(result.ambiguous, false)
  })

  it("two governing markers -> ambiguous (no id)", () => {
    const result = resolve(
      `Governing ticket: ${GOVERNING}.\nGoverning ticket: DIA-260101-aaaa.`
    )
    assert.equal(result.id, null)
    assert.equal(result.ambiguous, true)
  })

  it("zero markers, one campaign-marked id -> that id (phrase fallback)", () => {
    const result = resolve(`campaign ticket ${CAMPAIGN}. Implement one slice.`)
    assert.equal(result.id, CAMPAIGN_UPPER)
    assert.equal(result.ambiguous, false)
  })

  it("zero markers, one bare id -> that id", () => {
    const result = resolve("Context only: DIA-260101-aaaa is the sibling.")
    assert.equal(result.id, "DIA-260101-AAAA")
    assert.equal(result.ambiguous, false)
  })

  it("zero markers, several bare ids -> no id, and NOT ambiguous", () => {
    const result = resolve(
      "See DIA-260101-aaaa, DIA-260102-bbbb and DIA-260103-cccc for context."
    )
    assert.equal(result.id, null)
    assert.equal(result.ambiguous, false)
  })
})

describe("lib/ticket-gate - resolveGoverningTicketId marker precedence", () => {
  it("campaign is fallback only: it does not outrank a governing marker", () => {
    const result = resolve(
      `campaign ticket ${CAMPAIGN} is the umbrella.\nGoverning ticket: ${GOVERNING}.`
    )
    assert.equal(result.id, GOVERNING_UPPER)
    assert.equal(result.ambiguous, false)
  })

  it("campaign fallback wins over bare ids when no governing marker exists", () => {
    const result = resolve(
      `campaign ticket ${CAMPAIGN}. History: DIA-260101-aaaa DIA-260102-bbbb.`
    )
    assert.equal(result.id, CAMPAIGN_UPPER)
    assert.equal(result.ambiguous, false)
  })

  it("governing marker first in the text still wins over a later campaign marker", () => {
    const result = resolve(
      `Governing ticket: ${GOVERNING}.\nAlso tracked under campaign ticket ${CAMPAIGN}.`
    )
    assert.equal(result.id, GOVERNING_UPPER)
    assert.equal(result.ambiguous, false)
  })

  it("empty text -> no id, not ambiguous", () => {
    const result = resolve("")
    assert.equal(result.id, null)
    assert.equal(result.ambiguous, false)
  })

  it("does not consume the shared TICKET_ID_FIND_RE state (repeat calls agree)", () => {
    const text = `Governing ticket: ${GOVERNING}.\nSee DIA-260101-aaaa.`
    const first = resolve(text)
    const second = resolve(text)
    assert.deepEqual(second, first)
  })
})
