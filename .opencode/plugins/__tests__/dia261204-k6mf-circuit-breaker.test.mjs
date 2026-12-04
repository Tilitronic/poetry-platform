/**
 * RED slice for DIA-261204-k6mf Part C: ToolCircuitBreaker false positives and
 * state eviction (test-author lane, DIA-175 instance separation).
 *
 * Two seams, both exercised here because they answer different questions:
 *   1. lib/ToolCircuitBreaker.clear(sessionID) - the missing eviction API,
 *      tested directly with a fake clock.
 *   2. the REAL plugin's V2 execute.after / session.deleted registrations,
 *      driven by the shared harness - where error classification actually
 *      happens ("empty search result" and "permission denial" versus a
 *      genuine tool failure).
 *
 * Contract this slice pins:
 *   - an empty trimmed result from a non-subagent tool does NOT advance the
 *     breaker (an empty glob/grep is a legitimate no-match)
 *   - three such empty results do NOT lock out a following dispatch
 *   - a permission-denial error does NOT advance the breaker when the
 *     STRUCTURED error message starts with the pinned marker (leading
 *     whitespace ignored)
 *   - the exclusion is unforgeable: a failure whose text merely CONTAINS the
 *     phrase still counts, and result output is never read for it
 *   - three genuine tool failures DO open the circuit (positive control)
 *   - clear(sessionID) drops that session's entry and nothing else
 *   - a session.deleted event evicts that session's breaker entry
 *
 * The lockout observable is the CIRCUIT_BREAKER error thrown by
 * execute.before, so each allow case asserts the ABSENCE of that marker
 * (other gates, e.g. DIA-217, may still refuse the probe - that is fine and
 * keeps this file independent of the lane-gating slice).
 *
 * DIA-079: ASCII only. No literal at-sign agent mention.
 *
 * RUN: cd .opencode/plugins/__tests__ && bun test dia261204-k6mf-circuit-breaker.test.mjs
 */
import { test, expect, afterEach } from "bun:test"
import { ToolCircuitBreaker } from "../lib/circuit-breaker.ts"
import {
  createHarness,
  createTempWorkspace,
  mockOpencodePlugin,
} from "./helpers/plugin-harness.mjs"

const workspaceCleanups = []
afterEach(() => {
  while (workspaceCleanups.length) {
    const fn = workspaceCleanups.pop()
    try {
      fn()
    } catch {
      try {
        fn()
      } catch {
        // best-effort fail-safe only
      }
    }
  }
})

// ---- @opencode-ai/plugin mock (registered BEFORE the plugin import) ----
mockOpencodePlugin()

// ---------------------------------------------------------------------------
// Harness plumbing
// ---------------------------------------------------------------------------

const PERMISSION_DENIAL_TEXT =
  "Permission denied: read .opencode/session/handoffs/LATEST.md is not permitted"
const GENUINE_FAILURE_TEXT = "spawn ENOENT: no such file or directory"

function freshWorkspace(prefix = "k6mf-breaker-") {
  const { directory, cleanup } = createTempWorkspace(prefix)
  workspaceCleanups.push(cleanup)
  return directory
}

let eventSeq = 0
/**
 * One execute.after event. `output`/`errorMessage` are optional channels: the
 * host's error arm is not guaranteed to carry `result`, so a caller can place
 * the failure text on either channel (or both).
 */
function afterEvent({ tool, sessionID, status = "completed", output, errorMessage }) {
  eventSeq += 1
  const id = `call_after_${eventSeq}`
  const event = {
    tool,
    sessionID,
    agent: "orchestrator",
    messageID: `msg_after_${eventSeq}`,
    id,
    input: {},
    status,
  }
  if (output !== undefined) event.result = { output }
  if (errorMessage !== undefined) event.error = { message: errorMessage }
  return event
}

/** Dispatch a coder subagent and return the thrown error (or null). */
async function probeDispatch(harness, sessionID) {
  eventSeq += 1
  try {
    await harness.before({
      tool: "subagent",
      sessionID,
      agent: "orchestrator",
      messageID: `msg_probe_${eventSeq}`,
      id: `call_probe_${eventSeq}`,
      input: {
        agent: "coder",
        prompt: "Implement one bounded slice.",
        description: "circuit breaker probe",
      },
    })
    return null
  } catch (err) {
    return err instanceof Error ? err : new Error(String(err))
  }
}

function isCircuitBreakerBlock(error) {
  return String(error?.message ?? "").includes("CIRCUIT_BREAKER")
}

async function recordGenuineFailures(harness, sessionID, count = 3) {
  for (let n = 0; n < count; n += 1) {
    await harness.after(
      afterEvent({
        tool: "read",
        sessionID,
        status: "error",
        errorMessage: GENUINE_FAILURE_TEXT,
      })
    )
  }
}

// ---------------------------------------------------------------------------
// 1. clear(sessionID) - the missing eviction API (lib level)
// ---------------------------------------------------------------------------

test("DIA-261204-k6mf: ToolCircuitBreaker.clear(sessionID) drops only that session's entry", () => {
  const breaker = new ToolCircuitBreaker({ now: () => 1_000_000 })
  expect(typeof breaker.clear).toBe("function")

  for (let n = 0; n < 3; n += 1) breaker.record("ses_a", true)
  for (let n = 0; n < 3; n += 1) breaker.record("ses_b", true)
  expect(breaker.getState("ses_a")).toBe("OPEN")
  expect(breaker.getState("ses_b")).toBe("OPEN")

  breaker.clear("ses_a")

  expect(breaker.getState("ses_a")).toBe("CLOSED")
  expect(breaker.tryPass("ses_a")).toBe(false)
  expect(breaker.getState("ses_b")).toBe("OPEN")
  expect(breaker.tryPass("ses_b")).toBe(true)

  // Idempotent and safe for an unknown session.
  expect(() => breaker.clear("ses_absent")).not.toThrow()
})

// ---------------------------------------------------------------------------
// 2. Empty search results do not advance the breaker
// ---------------------------------------------------------------------------

test("DIA-261204-k6mf: three empty search results do not lock out a following dispatch", async () => {
  const harness = await createHarness(freshWorkspace())
  const sessionID = "ses_empty_search"

  await harness.after(afterEvent({ tool: "glob", sessionID, output: "" }))
  await harness.after(afterEvent({ tool: "grep", sessionID, output: "   \n\t" }))
  await harness.after(afterEvent({ tool: "glob", sessionID, output: "" }))

  const error = await probeDispatch(harness, sessionID)
  expect(
    isCircuitBreakerBlock(error),
    `empty search results must not open the circuit; got: ${error?.message ?? ""}`
  ).toBe(false)
})

test("DIA-261204-k6mf: two genuine failures plus an empty search result do not lock out", async () => {
  const harness = await createHarness(freshWorkspace())
  const sessionID = "ses_two_fail_one_empty"

  await recordGenuineFailures(harness, sessionID, 2)
  await harness.after(afterEvent({ tool: "grep", sessionID, output: "" }))

  const error = await probeDispatch(harness, sessionID)
  expect(
    isCircuitBreakerBlock(error),
    `2 failures + 1 empty no-match must stay below the threshold; got: ${error?.message ?? ""}`
  ).toBe(false)
})

// ---------------------------------------------------------------------------
// 3. Permission denials: exclusion is UNFORGEABLE (structured error message,
//    prefix only) - free-form output can never mask a real failure
// ---------------------------------------------------------------------------

test("DIA-261204-k6mf: three permission denials on the structured error message do not lock out", async () => {
  const harness = await createHarness(freshWorkspace())
  const sessionID = "ses_permission_error_message"

  for (let n = 0; n < 3; n += 1) {
    await harness.after(
      afterEvent({
        tool: "read",
        sessionID,
        status: "error",
        errorMessage: PERMISSION_DENIAL_TEXT,
      })
    )
  }

  const error = await probeDispatch(harness, sessionID)
  expect(
    isCircuitBreakerBlock(error),
    `permission denials must not open the circuit; got: ${error?.message ?? ""}`
  ).toBe(false)
})

test("DIA-261204-k6mf: leading whitespace before the denial marker is still a denial", async () => {
  const harness = await createHarness(freshWorkspace())
  const sessionID = "ses_permission_padded"

  for (let n = 0; n < 3; n += 1) {
    await harness.after(
      afterEvent({
        tool: "read",
        sessionID,
        status: "error",
        errorMessage: `   ${PERMISSION_DENIAL_TEXT}`,
      })
    )
  }

  const error = await probeDispatch(harness, sessionID)
  expect(
    isCircuitBreakerBlock(error),
    `a padded denial message is still a denial; got: ${error?.message ?? ""}`
  ).toBe(false)
})

test("DIA-261204-k6mf F1: a genuine failure that merely CONTAINS the denial phrase still counts (unforgeable exclusion)", async () => {
  const harness = await createHarness(freshWorkspace())
  const sessionID = "ses_permission_midstring"

  // A real crash whose stderr embeds the phrase mid-string. A substring match
  // anywhere in the message would silently exclude it and leave the circuit
  // closed forever - that is the false negative this case pins out.
  for (let n = 0; n < 3; n += 1) {
    await harness.after(
      afterEvent({
        tool: "shell",
        sessionID,
        status: "error",
        errorMessage: `sh: 1: ${PERMISSION_DENIAL_TEXT}/bin/tool`,
      })
    )
  }

  const error = await probeDispatch(harness, sessionID)
  expect(
    isCircuitBreakerBlock(error),
    `a mid-string mention must not mask a genuine failure; got: ${error?.message ?? ""}`
  ).toBe(true)
})

test("DIA-261204-k6mf F1: a denial carried ONLY by result output is not excluded (accepted channel gap)", async () => {
  const harness = await createHarness(freshWorkspace())
  const sessionID = "ses_permission_output_only"

  // Documents the deliberate trade-off: result.output is free-form and is never
  // read for the exclusion, so an output-only denial counts as a failure.
  // A missed exclusion costs one false positive; a missed failure costs the
  // whole safety net.
  for (let n = 0; n < 3; n += 1) {
    await harness.after(
      afterEvent({
        tool: "read",
        sessionID,
        status: "error",
        output: PERMISSION_DENIAL_TEXT,
      })
    )
  }

  const error = await probeDispatch(harness, sessionID)
  expect(
    isCircuitBreakerBlock(error),
    `output-only denial text must not mask a failure; got: ${error?.message ?? ""}`
  ).toBe(true)
})

// ---------------------------------------------------------------------------
// 4. Genuine failures still open the circuit (positive control)
// ---------------------------------------------------------------------------

test("DIA-261204-k6mf: three genuine tool failures DO open the circuit", async () => {
  const harness = await createHarness(freshWorkspace())
  const sessionID = "ses_genuine_failures"

  await recordGenuineFailures(harness, sessionID)

  const error = await probeDispatch(harness, sessionID)
  expect(
    isCircuitBreakerBlock(error),
    `3 genuine failures must open the circuit; got: ${error?.message ?? ""}`
  ).toBe(true)
})

// ---------------------------------------------------------------------------
// 5. session.deleted evicts the breaker entry
// ---------------------------------------------------------------------------

test("DIA-261204-k6mf: a session.deleted event evicts that session's breaker entry", async () => {
  const harness = await createHarness(freshWorkspace())
  const sessionID = "ses_deleted_eviction"
  const otherSessionID = "ses_deleted_eviction_other"

  await recordGenuineFailures(harness, sessionID)

  // Control: the circuit IS open before the eviction.
  const before = await probeDispatch(harness, sessionID)
  expect(
    isCircuitBreakerBlock(before),
    `the control probe must observe the open circuit; got: ${before?.message ?? ""}`
  ).toBe(true)

  await harness.emit("session.deleted", { sessionID })

  const after = await probeDispatch(harness, sessionID)
  expect(
    isCircuitBreakerBlock(after),
    `session.deleted must evict the breaker entry; got: ${after?.message ?? ""}`
  ).toBe(false)

  // Other sessions keep their own entry: still open after the eviction.
  await recordGenuineFailures(harness, otherSessionID)
  const other = await probeDispatch(harness, otherSessionID)
  expect(isCircuitBreakerBlock(other), "another session's circuit must be untouched").toBe(true)
})
