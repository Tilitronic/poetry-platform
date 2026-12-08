/**
 * DIA-261112-exon B3 RED/GREEN slice: the duplicate-call loop stop.
 *
 * ToolCircuitBreaker and its apoptosis propagation were deleted in Commit A,
 * so this is the plugin's only loop backstop: a session that makes the SAME
 * call (tool name + identical arguments) four times in a row is looping, and
 * the fourth call is refused. Any other tool or different arguments resets
 * the streak; session.deleted drops the entry.
 *
 * Seam: the REAL plugin through the V2 harness. `read` is used because every
 * other gate in execute.before is inert for it (envelope/ticket/routing gates
 * are subagent-only, the bash tripwire is shell-only), so a throw here can
 * only come from the new check.
 *
 * DIA-079: this file is ASCII-only.
 *
 * RUN:
 *   cd .opencode/plugins && bun test __tests__/delegation-observer.duplicate-call.test.mjs
 */
import { test, expect, afterEach } from "bun:test"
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
      // best-effort temp cleanup only
    }
  }
})

// ---- @opencode-ai/plugin mock (registered BEFORE the plugin import) ----
mockOpencodePlugin()

function freshDirectory() {
  const { directory, cleanup } = createTempWorkspace("b3-duplicate-call-")
  workspaceCleanups.push(cleanup)
  return directory
}

const SESSION = "ses_b3_duplicate"

function readCall(harness, sessionID = SESSION) {
  return harness.before({
    sessionID,
    tool: "read",
    input: { filePath: "README.md" },
  })
}

async function expectLoopStop(promise) {
  let thrown
  try {
    await promise
  } catch (err) {
    thrown = err
  }
  expect(thrown).toBeInstanceOf(Error)
  expect(thrown.message).toMatch(/^LOOP STOP:/)
  expect(thrown.message).toContain('"read"')
}

test("the 4th consecutive identical call throws a loop-stop error", async () => {
  const harness = await createHarness(freshDirectory())
  await readCall(harness)
  await readCall(harness)
  await readCall(harness)
  await expectLoopStop(readCall(harness))
})

test("3 identical calls followed by a different call do not throw", async () => {
  const harness = await createHarness(freshDirectory())
  await readCall(harness)
  await readCall(harness)
  await readCall(harness)
  // Different arguments, then a different tool: neither completes a streak.
  await harness.before({
    sessionID: SESSION,
    tool: "read",
    input: { filePath: "OTHER.md" },
  })
  await harness.before({
    sessionID: SESSION,
    tool: "write",
    input: { filePath: "OUT.md", content: "x" },
  })
})

test("a differing call resets the streak, and session.deleted clears it", async () => {
  const harness = await createHarness(freshDirectory())
  await readCall(harness)
  await readCall(harness)
  await readCall(harness)
  // Reset: a different call starts the streak over, so 3 more are fine.
  await harness.before({
    sessionID: SESSION,
    tool: "read",
    input: { filePath: "OTHER.md" },
  })
  await readCall(harness)
  await readCall(harness)
  await readCall(harness)
  // session.deleted evicts the per-session state: the next 3 are fine again.
  await harness.emit("session.deleted", { sessionID: SESSION })
  await readCall(harness)
  await readCall(harness)
  await readCall(harness)
})

// DIA-261112-exon E: LOOP STOP must replay the gate diagnostic that kept
// rejecting the retries. The ticket gate is the deterministic trigger - an
// unlisted lane with no ticket_id and no DIA id anywhere in description/prompt
// throws before any filesystem lookup, so no ticket fixture is needed.
const GATE_SESSION = "ses_b3_gate_replay"

function blockedDispatch(harness, description = "lane check") {
  return harness.before({
    tool: "subagent",
    sessionID: GATE_SESSION,
    agent: "orchestrator",
    messageID: "msg_b3_gate_replay",
    id: "call_b3_gate_replay",
    input: {
      agent: "unlisted-lane",
      description,
      prompt: "read the config and report",
    },
  })
}

async function collectError(promise) {
  try {
    await promise
  } catch (err) {
    return err
  }
  return undefined
}

test("the 4th identical gate-blocked dispatch replays the gate error", async () => {
  const harness = await createHarness(freshDirectory())
  const gateErrors = []
  for (let call = 0; call < 3; call += 1) {
    const err = await collectError(blockedDispatch(harness))
    expect(err).toBeInstanceOf(Error)
    expect(err.message).toMatch(/^DIA-217 GATE:/)
    gateErrors.push(err)
  }

  const loopStop = await collectError(blockedDispatch(harness))
  expect(loopStop).toBeInstanceOf(Error)
  expect(loopStop.message).toMatch(/^LOOP STOP:/)
  // The verdict AND the diagnosis that caused the retries are both present.
  expect(loopStop.message).toContain("DIA-217 GATE:")
  expect(loopStop.message).toContain(gateErrors[2].message)

  // Reset guard: a differing call starts a new streak and drops the recorded
  // error (the record is rebuilt, never reused), so the next blocked dispatch
  // reports the plain gate error instead of a LOOP STOP supplement.
  const differing = await collectError(blockedDispatch(harness, "different task"))
  expect(differing).toBeInstanceOf(Error)
  expect(differing.message).toMatch(/^DIA-217 GATE:/)

  const afterReset = await collectError(blockedDispatch(harness))
  expect(afterReset).toBeInstanceOf(Error)
  expect(afterReset.message).toMatch(/^DIA-217 GATE:/)
  expect(afterReset.message).not.toMatch(/^LOOP STOP:/)
  expect(afterReset.message).not.toContain("Last gate error:")
})
