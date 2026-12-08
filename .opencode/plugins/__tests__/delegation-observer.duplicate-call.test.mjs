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
