/**
 * DIA-261119-ui01: subagent execute.after result contract RED (test-author lane).
 *
 * Authoritative live facts:
 *   - success is `ev.status === "completed"`; error is `ev.status === "error"`
 *     plus `ev.error`.
 *   - the child session id is `ev.result.metadata.sessionID`.
 *   - `ev.result.output` is `{ sessionID, status: "running", output: <notice> }`.
 *   - a completed subagent result contains NONE of the V1 markers the plugin
 *     once grepped for: `state="completed"`, `<task id=`, `task_id:`,
 *     `<task_result>`. Those detector branches were deleted in DIA-261204-b5we
 *     (variant c: the gates are orchestrator discipline, not plugin-enforced).
 *   - `ev.result.metadata.status` is `"running"` on every dispatch; it is not
 *     a completion signal.
 *   - the call id is `ev.id` (call_<24hex>), distinct from `ev.messageID`.
 *
 * Public observables used here (no internals poked):
 *   - circuit-breaker state through the apoptosis dual-key: N execute.after
 *     results, then emit `session.execution.failed`; if the breaker is OPEN the
 *     event arms apoptosis and a later execute.before throws APOPTOSIS.
 *   - per-task identity through the shell write-tripwire lane lookup.
 *
 * RED basis (at authoring time): the plugin classified a subagent result by
 * grepping the result text for `state...completed`, so a real completed result
 * was counted as an error and opened the breaker. That grep is gone
 * (DIA-261204-b5we); the assertions below still pin the observable contract,
 * success is `ev.status !== "error"` only.
 *
 * DIA-079: this file is ASCII-only.
 *
 * RUN:
 *   cd .opencode/plugins && bun test __tests__/delegation-observer.subagent-result.test.mjs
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

function freshDirectory() {
  const { directory, cleanup } = createTempWorkspace("ui01-result-")
  workspaceCleanups.push(cleanup)
  return directory
}

/**
 * Live completed subagent result. Deliberately carries none of the V1 markers:
 * only the notice object and the metadata session id exist on 2.3.2.
 */
function completedResult(childID) {
  return {
    metadata: { sessionID: childID, status: "running" },
    output: {
      sessionID: childID,
      status: "running",
      output: "Dispatch accepted; the result will arrive as a separate message.",
    },
  }
}

function subagentAfter({ sessionID, callID, messageID, status, result, error }) {
  return {
    tool: "subagent",
    sessionID,
    agent: "orchestrator",
    messageID: messageID ?? `msg_${callID}`,
    id: callID,
    input: {
      agent: "coder",
      description: "bounded slice",
      prompt: "implement the bounded slice",
    },
    status,
    ...(status === "completed" ? { result } : { error }),
  }
}

/** Probe apoptosis through execute.before; returns the thrown Error or null. */
async function probeEdit(harness, sessionID, callID) {
  try {
    await harness.before({
      tool: "edit",
      sessionID,
      agent: "coder",
      messageID: `msg_${callID}`,
      id: callID,
      input: { path: "AGENTS.md", oldString: "a", newString: "b" },
    })
    return null
  } catch (err) {
    return err instanceof Error ? err : new Error(String(err))
  }
}

// ---------------------------------------------------------------------------
// B1: completed subagent results are successes, not circuit errors
// ---------------------------------------------------------------------------

test("B1: completed subagent results (status completed, no V1 markers) do not open the breaker", async () => {
  const harness = await createHarness(freshDirectory())
  const sessionID = "ses_result_success"
  const childID = "ses_child_success"

  // Three REAL completed results. The plugin currently counts each as an error
  // because the result text has no `state=...completed` marker.
  for (let n = 0; n < 3; n += 1) {
    await harness.after(
      subagentAfter({
        sessionID,
        callID: `call_ok_${n}`,
        status: "completed",
        result: completedResult(childID),
      })
    )
  }

  // A CLOSED breaker leaves the apoptosis dual-key unarmed.
  await harness.emit("session.execution.failed", {
    sessionID,
    error: { message: "boom" },
  })

  const probe = await probeEdit(harness, sessionID, "call_probe_after_success")
  expect(probe).toBeNull()
})

// ---------------------------------------------------------------------------
// B2: error subagent results open the breaker (positive control)
// ---------------------------------------------------------------------------

test("B2: error subagent results (status error + error payload) open the breaker", async () => {
  const harness = await createHarness(freshDirectory())
  const sessionID = "ses_result_error"

  for (let n = 0; n < 3; n += 1) {
    await harness.after(
      subagentAfter({
        sessionID,
        callID: `call_err_${n}`,
        status: "error",
        error: { message: "dispatch failed" },
      })
    )
  }

  await harness.emit("session.execution.failed", {
    sessionID,
    error: { message: "boom" },
  })

  const probe = await probeEdit(harness, sessionID, "call_probe_after_error")
  expect(probe).not.toBeNull()
  expect(String(probe.message)).toContain("APOPTOSIS")
})

// ---------------------------------------------------------------------------
// B3: child/task identity comes from result.metadata.sessionID
// ---------------------------------------------------------------------------

test("B3: result.metadata.sessionID lands the child lane in the shell tripwire", async () => {
  const harness = await createHarness(freshDirectory())
  const parentID = "ses_result_parent"
  const childID = "ses_result_child"

  await harness.after(
    subagentAfter({
      sessionID: parentID,
      callID: "call_dispatch_identity",
      status: "completed",
      result: completedResult(childID),
    })
  )

  // The child session is a coder lane, so a protected write from it is denied.
  let error = null
  try {
    await harness.before({
      tool: "shell",
      sessionID: childID,
      agent: "coder",
      messageID: "msg_identity_child",
      id: "call_identity_child",
      input: { command: "echo pwned > .opencode/session/pwned.txt" },
    })
  } catch (err) {
    error = err instanceof Error ? err : new Error(String(err))
  }

  expect(error).not.toBeNull()
  expect(String(error.message)).toContain("TRIPWIRE")
})
