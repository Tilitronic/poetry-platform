/**
 * RED slice for DIA-261204-k6mf Part A, routing-gate half (test-author lane,
 * DIA-175 instance separation).
 *
 * Seam used: the EXPORTED routing-gate entry point `evaluateRoutingGate(...)`
 * from lib/routing-gate.ts, backed by a REAL temp learnings fixture (no fs
 * fakes). `hasPriorAiSpecialistGate(...)` is also called directly for the
 * narrow "which id is looked up" case, because that is where the id choice
 * lives.
 *
 * Why this must fail today: `hasPriorAiSpecialistGate` resolves the ticket id
 * with `dispatchText.match(TICKET_ID_FIND_RE)?.[0]` - the FIRST id that
 * appears anywhere in the text. A brief that quotes an incidental id before
 * its `Governing ticket:` line therefore looks up the wrong ticket: it either
 * blocks a dispatch whose governing gate record exists, or (worse) accepts a
 * record that belongs to the incidental id while the governing ticket has
 * none. The GREEN slice must resolve the GOVERNING id and look that up.
 *
 * DIA-079: ASCII only.
 *
 * RUN: cd .opencode/plugins/__tests__ && bun test routing-gate.governing-id.test.mjs
 */
import { describe, it } from "node:test"
import assert from "node:assert/strict"
import { mkdirSync, writeFileSync } from "node:fs"
import { join } from "node:path"
import {
  evaluateRoutingGate,
  hasPriorAiSpecialistGate,
} from "../lib/routing-gate.ts"
import { createTempWorkspace } from "./helpers/plugin-harness.mjs"

const GOVERNING = "DIA-261204-k6mf"
const INCIDENTAL_A = "DIA-260101-aaaa"
const INCIDENTAL_B = "DIA-260102-bbbb"

function makeFixture() {
  const { directory, cleanup } = createTempWorkspace("k6mf-routing-")
  const learningsDir = join(directory, ".opencode/learnings/external-patterns")
  mkdirSync(learningsDir, { recursive: true })
  return {
    directory,
    cleanup,
    learningsDir,
    learningsIndexPath: join(directory, ".opencode/learnings/index.md"),
  }
}

/**
 * A learnings record satisfies the gate only when its HEADER names the ticket
 * and attributes the record to the ai-specialist lane (identity positions).
 */
function writeGateRecord(learningsDir, ticketId, fileName) {
  writeFileSync(
    join(learningsDir, fileName),
    [
      `# ${ticketId} gate record`,
      "",
      `- Ticket: ${ticketId}`,
      "- Source: ai-specialist read-only gate",
      "",
    ].join("\n")
  )
}

/** Coder config-work brief: incidental ids FIRST, governing marker later. */
function briefWithIncidentalIdsFirst(governing) {
  return [
    `Context: the earlier sweep referenced ${INCIDENTAL_A} and ${INCIDENTAL_B}.`,
    `Governing ticket: ${governing}.`,
    "Update .opencode/plugins/delegation-observer.ts to relax the lane gate.",
  ].join("\n")
}

describe("lib/routing-gate - governing-id lookup for the prior ai-specialist record", () => {
  it("a record for the GOVERNING ticket satisfies the gate even when incidentals come first", () => {
    const fx = makeFixture()
    try {
      writeGateRecord(fx.learningsDir, GOVERNING, "governing-record.md")
      const result = evaluateRoutingGate({
        subagentType: "coder",
        dispatchText: briefWithIncidentalIdsFirst(GOVERNING),
        learningsDir: fx.learningsDir,
        learningsIndexPath: fx.learningsIndexPath,
      })
      assert.equal(
        result.violation,
        false,
        `governing gate record exists; expected no violation, got: ${result.reason}`
      )
      assert.match(result.reason, /record found/)
    } finally {
      fx.cleanup()
    }
  })

  it("a record for an INCIDENTAL ticket does NOT satisfy the gate (governing has none)", () => {
    const fx = makeFixture()
    try {
      writeGateRecord(fx.learningsDir, INCIDENTAL_A, "incidental-record.md")
      const result = evaluateRoutingGate({
        subagentType: "coder",
        dispatchText: briefWithIncidentalIdsFirst(GOVERNING),
        learningsDir: fx.learningsDir,
        learningsIndexPath: fx.learningsIndexPath,
      })
      assert.equal(
        result.violation,
        true,
        "only the incidental id has a record; the governing ticket has none, so this must still violate"
      )
      assert.match(result.reason, /no ai-specialist gate record/)
    } finally {
      fx.cleanup()
    }
  })

  it("hasPriorAiSpecialistGate looks up the governing id, not the first id in the text", () => {
    const fx = makeFixture()
    try {
      writeGateRecord(fx.learningsDir, GOVERNING, "governing-record.md")
      assert.equal(
        hasPriorAiSpecialistGate(
          fx.learningsDir,
          fx.learningsIndexPath,
          briefWithIncidentalIdsFirst(GOVERNING)
        ),
        true,
        "the governing ticket has an ai-specialist record, so the lookup must succeed"
      )
    } finally {
      fx.cleanup()
    }
  })
})

describe("lib/routing-gate - single-id behaviour preserved", () => {
  it("plain single-id dispatch keeps resolving (no regression for the simple case)", () => {
    const fx = makeFixture()
    try {
      writeGateRecord(fx.learningsDir, GOVERNING, "governing-record.md")
      const result = evaluateRoutingGate({
        subagentType: "coder",
        dispatchText: `Governing ticket: ${GOVERNING}.\nUpdate .opencode/plugins/lib/routing-gate.ts.`,
        learningsDir: fx.learningsDir,
        learningsIndexPath: fx.learningsIndexPath,
      })
      assert.equal(result.violation, false, `expected no violation, got: ${result.reason}`)
    } finally {
      fx.cleanup()
    }
  })

  it("no record for the governing ticket still violates (fail closed)", () => {
    const fx = makeFixture()
    try {
      const result = evaluateRoutingGate({
        subagentType: "coder",
        dispatchText: `Governing ticket: ${GOVERNING}.\nUpdate .opencode/plugins/lib/routing-gate.ts.`,
        learningsDir: fx.learningsDir,
        learningsIndexPath: fx.learningsIndexPath,
      })
      assert.equal(result.violation, true)
    } finally {
      fx.cleanup()
    }
  })

  it("ticketPrefix reaches governing-id lookup for custom manifest prefixes", () => {
    const fx = makeFixture()
    try {
      writeGateRecord(fx.learningsDir, "APP-001", "app-record.md")
      const dispatchText =
        "Governing ticket: APP-001.\nUpdate .opencode/plugins/delegation-observer.ts."
      const withPrefix = evaluateRoutingGate({
        subagentType: "coder",
        dispatchText,
        learningsDir: fx.learningsDir,
        learningsIndexPath: fx.learningsIndexPath,
        ticketPrefix: "APP",
      })
      assert.equal(withPrefix.violation, false, withPrefix.reason)
      const withoutPrefix = evaluateRoutingGate({
        subagentType: "coder",
        dispatchText,
        learningsDir: fx.learningsDir,
        learningsIndexPath: fx.learningsIndexPath,
      })
      assert.equal(withoutPrefix.violation, true, withoutPrefix.reason)
    } finally {
      fx.cleanup()
    }
  })
})
