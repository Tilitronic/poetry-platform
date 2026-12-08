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
 * Public observable used here (no internals poked):
 *   - per-task identity through the shell write-tripwire lane lookup: the child
 *     session id captured from a completed result is the only thing that makes
 *     a protected write from that child attributable, and therefore denied.
 *
 * DIA-261112-exon: the circuit-breaker / apoptosis cases that used to live here
 * are gone with the breaker itself (Commit A). This file keeps the identity
 * contract only.
 *
 * RED basis (at authoring time): the plugin classified a subagent result by
 * grepping the result text for `state...completed`. That grep is gone
 * (DIA-261204-b5we); the assertion below still pins the identity contract, and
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
