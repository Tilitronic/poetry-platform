/**
 * DIA-261119-ui01: V2 per-session state lifetime RED (test-author lane).
 *
 * Contract source:
 *   .opencode/learnings/external-patterns/2026-12-04-opencode-232-plugin-v2-contract.md
 * V2 setup runs ONCE per location (V1 instantiated the plugin per session), so
 * every in-body per-session Map is now process-global and must evict:
 *   B1. session.deleted (data { sessionID }) clears that session's state. The
 *       observation is apoptosis state: the tool circuit-breaker map is NOT
 *       evicted (ToolCircuitBreaker exposes no delete and session.deleted does
 *       not touch it), so after re-arming apoptosis and deleting the session a
 *       probe that stops throwing can only mean the apoptosis set was evicted.
 *   B2. session.execution.failed (data { sessionID, error }) replaces the V1
 *       session.error kind for the apoptosis dual-key path.
 *
 * Both observations go through the public gate surface only:
 *   - B1/B2 deduce apoptosis from execute.before throwing APOPTOSIS after an
 *     OPEN circuit plus the fatal event; the circuit is opened the normal way
 *     (CB_ERROR_THRESHOLD consecutive tool errors through execute.after).
 *
 * RETIREMENT (DIA-261119-ui01): the context_usage counter that B1 used to read
 * is being deleted with sessionDelegationCount, so the observation moved to
 * apoptosis state, which survives and is evicted in the same session.deleted
 * block.
 *
 * Harness note: emit() flushes with a single setTimeout(0). Both event paths
 * under test update synchronous in-memory state, so one macrotask turn is
 * enough; no arbitrary extra delays are used.
 *
 * DIA-079: this file is ASCII-only.
 *
 * RUN:
 *   cd .opencode/plugins && bun test __tests__/delegation-observer.v2-state-lifecycle.test.mjs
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
      try {
        fn()
      } catch {
        // best-effort temp cleanup only
      }
    }
  }
})

// ---- @opencode-ai/plugin mock (registered BEFORE the plugin import) ----
mockOpencodePlugin()

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

function freshDirectory() {
  const { directory, cleanup } = createTempWorkspace("ui01-state-")
  workspaceCleanups.push(cleanup)
  return directory
}

function beforeEvent({ tool, sessionID, id, input, agent = "orchestrator" }) {
  return {
    tool,
    sessionID,
    agent,
    messageID: `msg_${id}`,
    id: `call_${id}`,
    input,
  }
}

function afterEvent({ tool, sessionID, id, input, output, agent = "orchestrator" }) {
  return {
    tool,
    sessionID,
    agent,
    messageID: `msg_${id}`,
    id: `call_${id}`,
    input,
    status: "completed",
    result: { output },
  }
}

/** Probe apoptosis through execute.before; returns the thrown Error or null. */
async function probeEdit(harness, sessionID, id) {
  try {
    await harness.before(
      beforeEvent({
        tool: "edit",
        sessionID,
        id,
        input: { filePath: "AGENTS.md" },
        agent: "coder",
      })
    )
    return null
  } catch (err) {
    return err instanceof Error ? err : new Error(String(err))
  }
}

/**
 * The host delivers an event only to subscriptions that asked for its type.
 * Returns false when no live subscription accepted the kind - which is the
 * correct end state for a removed V1 event name.
 */
async function emitIfSubscribed(harness, kind, data) {
  try {
    await harness.emit(kind, data)
    return true
  } catch (err) {
    if (String(err?.message).includes("no live event subscription accepted")) {
      return false
    }
    throw err
  }
}

/**
 * Open the per-session tool circuit the production way: CB_ERROR_THRESHOLD
 * (3) tool errors inside CB_WINDOW_SIZE (5) execute.after results.
 * DIA-261204-k6mf: an EMPTY result is a legitimate no-match and no longer
 * counts, so the failures must be genuine errors (host status "error").
 */
async function openCircuit(harness, sessionID) {
  for (let n = 0; n < 3; n += 1) {
    const event = afterEvent({
      tool: "shell",
      sessionID,
      id: `call_circuit_${n}`,
      input: { command: "false" },
      output: "",
    })
    delete event.result
    event.status = "error"
    event.error = { message: "spawn ENOENT: no such file or directory" }
    await harness.after(event)
  }
}

// ---------------------------------------------------------------------------
// B1: session.deleted evicts apoptosis state
// ---------------------------------------------------------------------------

test("B1: session.deleted evicts per-session apoptosis state", async () => {
  const harness = await createHarness(freshDirectory())
  const sessionID = "ses_ui01_evict_apoptosis"

  // 1. Open the circuit the production way.
  await openCircuit(harness, sessionID)
  // 2. Arm apoptosis through the V2 fatal event.
  await harness.emit("session.execution.failed", {
    sessionID,
    error: { message: "boom" },
  })
  // 3. The session is dead: execute.before short-circuits with APOPTOSIS.
  const pre = await probeEdit(harness, sessionID, "call_pre")
  expect(pre).not.toBeNull()
  expect(String(pre.message)).toContain("APOPTOSIS")

  // 4. Delete the session.
  await harness.emit("session.deleted", { sessionID })

  // 5. The probe passes again. The circuit-breaker map is NOT evicted, so this
  // null can only come from the apoptosis set having been cleared.
  const post = await probeEdit(harness, sessionID, "call_post")
  expect(post).toBeNull()
})

// ---------------------------------------------------------------------------
// B2: session.execution.failed replaces session.error for apoptosis
// ---------------------------------------------------------------------------

test("B2: session.execution.failed opens apoptosis; the removed session.error kind is inert", async () => {
  const harness = await createHarness(freshDirectory())
  const sessionID = "ses_ui01_apoptosis"
  await openCircuit(harness, sessionID)

  // Stale V1 kind: it does not exist on 2.3.2. Delivered or not, it must not
  // mark the session dead.
  await emitIfSubscribed(harness, "session.error", {
    sessionID,
    error: { message: "boom" },
  })
  const afterStale = await probeEdit(harness, sessionID, "call_probe_stale")
  expect(afterStale).toBeNull()

  // V2 fatal kind: same OPEN circuit now marks the session dead.
  await harness.emit("session.execution.failed", {
    sessionID,
    error: { message: "boom" },
  })
  const afterFatal = await probeEdit(harness, sessionID, "call_probe_fatal")
  expect(afterFatal).not.toBeNull()
  expect(String(afterFatal.message)).toContain("APOPTOSIS")
})
