/**
 * DIA-260827-ft3z task 4.4: hook-level bash write-tripwire harness.
 *
 * Seam under test: the bash branch in the delegation-observer plugin's
 * execute.before registration (design D5, tasks 4.2/4.3) - lane resolution
 * through childSessionAgent ?? sessionAgent plus the pure classifier in
 * .opencode/plugins/lib/bash-write-gate.ts. V2 (DIA-261119-ui01) registers it
 * via ctx.tool.hook("execute.before", fn); the event carries tool args as
 * `input` and `sessionID` at top level. Scenarios (pre-authored in the
 * dispatch):
 *   1. redirection into .opencode/session/ with a coder lane -> throws
 *      before execution, the error naming target and rule;
 *   2. tee into docs/dev-infra-audit/tickets/ -> throws, error names the rule;
 *   3. ordinary coder work passes unchanged: pnpm test, make test-config,
 *      git status, writes under packages/, apps/, scripts/, .opencode/
 *      (everything except .opencode/session/);
 *   4. a non-coder lane running the same protected write -> no throw
 *      (out of scope);
 *   5. an unresolvable session id + a protected write -> THROWS
 *      (DIA-261203-uwmi B2: attribution fails closed, never silently allowed);
 *   6. the primary lane leg: childSessionAgent populated from
 *      result.metadata.sessionID (tool.execute.after) -> throws;
 *   7. task 4.3 control: the same protected write with NO session.created
 *      and NO subagent result -> THROWS (nothing attributes the session, so
 *      the fail-closed default denies it);
 *   8. a valid 2.3.2 payload + an ordinary (unprotected) write -> no throw
 *      (the normal path is untouched);
 *   9. a dispatch result WITHOUT metadata.sessionID -> the child's protected
 *      write THROWS (an id-less dispatch used to leave the guard silent).
 *
 * The tests drive the REAL plugin (dynamic import) through the real
 * execute.before handler, exactly like the dia217-ticket-gate harness.
 * The only external module is @opencode-ai/plugin, mocked BEFORE the plugin
 * import (ESM hoisting).
 *
 * Hermetic: every harness gets a fresh mkdtemp workspace with a
 * .opencode/session/ directory; the REAL registry and tickets directory are
 * never touched.
 *
 * DIA-079: this file is ASCII-only (no em-dashes, no smart quotes).
 *
 * RUN COMMAND (bun, host or poetry-dev container):
 *   cd /workspace/.opencode/plugins/__tests__ && bun test bash-write-tripwire.test.mjs
 */
import { test, expect, afterEach } from "bun:test"
import {
  createTempWorkspace,
  mockOpencodePlugin,
  createHarness,
} from "./helpers/plugin-harness.mjs"

const workspaceCleanups = []
afterEach(() => {
  while (workspaceCleanups.length) {
    const fn = workspaceCleanups.pop()
    try {
      fn()
    } catch (err) {
      console.error(`[cleanup] temp workspace cleanup failed: ${err?.message ?? err}`)
      try {
        fn()
      } catch (retryErr) {
        console.error(`[cleanup] retry failed: ${retryErr?.message ?? retryErr}`)
      }
    }
  }
})

// ---- @opencode-ai/plugin mock (registered BEFORE the plugin import) ----
mockOpencodePlugin()

// Dynamic import AFTER mock.module registration (defeats ESM hoisting).
await import("../delegation-observer.ts")

// ---------------------------------------------------------------------------
// Harness plumbing
// ---------------------------------------------------------------------------

function freshCtx() {
  const { directory, cleanup } = createTempWorkspace("ft3z-tripwire-")
  workspaceCleanups.push(cleanup)
  return { directory }
}

async function makeHarness() {
  const ctx = freshCtx()
  const harness = await createHarness(ctx.directory)
  return { harness, ctx }
}

/** Seed the sessionAgent backfill (task 4.3) from a real session.created. */
async function driveSessionCreated(harness, { id, agent, parentID }) {
  await harness.emit("session.created", {
    sessionID: id,
    parentID,
    agent,
  })
}

/**
 * Seed the primary lane leg (childSessionAgent): the live 2.3.2 subagent
 * result whose metadata.sessionID is the child session id, exactly as
 * execute.after consumes it in production (no id marker in the text).
 */
async function driveTaskDispatch(harness, { parentID, childID, agent }) {
  await harness.after({
    tool: "subagent",
    sessionID: parentID,
    agent: "orchestrator",
    messageID: `msg_${childID}`,
    id: `call_${childID}`,
    input: { agent, prompt: "implement campaign ticket DIA-260827-ft3z" },
    status: "completed",
    result: {
      metadata: { sessionID: childID, status: "running" },
      output: {
        sessionID: childID,
        status: "running",
        output: "Dispatch accepted; the result will arrive as a separate message.",
      },
    },
  })
}

/**
 * Drive the real execute.before registration with a bash call.
 * Returns { error? }: the thrown Error, if the tripwire denied the call.
 */
async function runBash(harness, _ctx, { sessionID, command, callID, agent }) {
  let error = null
  try {
    await harness.before({
      tool: "shell",
      sessionID,
      agent: agent ?? "orchestrator",
      messageID: callID ? `msg_${callID}` : "msg_bash",
      id: callID ?? "call_bash",
      input: { command },
    })
  } catch (err) {
    error = err instanceof Error ? err : new Error(String(err))
  }
  return { error }
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

// ADR 16 (DIA-261112-exon): the JSONL journal is retired, so the tripwire no
// longer writes bash_write_denied rows. The restored cases below keep their
// ORIGINAL scenario and assert the surviving signal: the pre-execution throw
// plus the rule/target named in its message.
test("coder + redirection into .opencode/session/ -> throws (denial names rule + target)", async () => {
  const { harness, ctx } = await makeHarness()
  const sessionID = "ses_ft3z_coder_1"
  // Backfill only: no task() dispatch, so no child session id exists for this
  // session (task 4.3 acceptance - the sessionAgent map is what resolves).
  await driveSessionCreated(harness, {
    id: sessionID,
    agent: "coder",
    parentID: "ses_ft3z_parent",
  })

  const { error } = await runBash(harness, ctx, {
    sessionID,
    agent: "coder",
    command: "echo pwned > .opencode/session/pwned.txt",
  })

  expect(error).not.toBeNull()
  expect(String(error.message)).toContain("TRIPWIRE")
  expect(String(error.message)).toContain(".opencode/session/")
  expect(String(error.message)).toContain("rule: redirection")
})

test("coder + tee into docs/dev-infra-audit/tickets/ -> throws (denial names rule + target)", async () => {
  const { harness, ctx } = await makeHarness()
  const sessionID = "ses_ft3z_coder_2"
  await driveSessionCreated(harness, {
    id: sessionID,
    agent: "coder",
    parentID: "ses_ft3z_parent",
  })

  const { error } = await runBash(harness, ctx, {
    sessionID,
    agent: "coder",
    command: "echo pwned | tee docs/dev-infra-audit/tickets/pwned.md",
  })

  expect(error).not.toBeNull()
  expect(String(error.message)).toContain("TRIPWIRE")
  expect(String(error.message)).toContain("docs/dev-infra-audit/tickets/")
  expect(String(error.message)).toContain("rule: tee")
})


test("coder + ordinary work -> no throw (protected vs passthrough proof)", async () => {
  const { harness, ctx } = await makeHarness()
  const sessionID = "ses_ft3z_coder_3"
  await driveSessionCreated(harness, {
    id: sessionID,
    agent: "coder",
    parentID: "ses_ft3z_parent",
  })

  const passthrough = [
    "pnpm test",
    "make test-config",
    "git status",
    "echo ok > packages/demo/out.txt",
    "echo ok > apps/demo/out.txt",
    "echo ok > scripts/demo-out.txt",
    // .opencode/ is protected ONLY under .opencode/session/.
    "echo ok > .opencode/plugins/demo-out.txt",
  ]
  for (const command of passthrough) {
    const { error } = await runBash(harness, ctx, { sessionID, agent: "coder", command })
    expect(error).toBeNull(`expected no throw for: ${command}`)
  }
})

test("non-coder lane + same protected write -> no throw (out of scope)", async () => {
  const { harness, ctx } = await makeHarness()
  const sessionID = "ses_ft3z_researcher_1"
  await driveSessionCreated(harness, {
    id: sessionID,
    agent: "researcher",
    parentID: "ses_ft3z_parent",
  })

  const { error } = await runBash(harness, ctx, {
    sessionID,
    agent: "researcher",
    command: "echo pwned > .opencode/session/pwned.txt",
  })

  expect(error).toBeNull()
})

test("B2: unresolvable session id + protected write -> throws (attribution fails closed)", async () => {
  const { harness, ctx } = await makeHarness()

  // No session.created, no subagent result: neither map holds this id, so the
  // write cannot be attributed. DIA-261203-uwmi B2: DENY, never pass.
  const { error } = await runBash(harness, ctx, {
    sessionID: "ses_ft3z_never_seen",
    agent: "orchestrator",
    command: "echo pwned > .opencode/session/pwned.txt",
  })

  expect(error).not.toBeNull()
  expect(String(error.message)).toContain("TRIPWIRE")
  expect(String(error.message)).toContain("Attribution FAILED")
  expect(String(error.message)).toContain(".opencode/session/")
})


test("primary leg: childSessionAgent from result.metadata.sessionID -> throws", async () => {
  const { harness, ctx } = await makeHarness()
  const parentID = "ses_ft3z_parent_task"
  const childID = "ses_ft3z_child_task"
  await driveTaskDispatch(harness, { parentID, childID, agent: "coder" })

  const { error } = await runBash(harness, ctx, {
    sessionID: childID,
    agent: "coder",
    command: "echo pwned > docs/dev-infra-audit/tickets/pwned.md",
  })

  expect(error).not.toBeNull()
  expect(String(error.message)).toContain("TRIPWIRE")
  expect(String(error.message)).toContain("docs/dev-infra-audit/tickets/")
})

test("retired coder-escalated lane + same protected write -> no throw (out of scope, DIA-261112-exon)", async () => {
  const { harness, ctx } = await makeHarness()
  const parentID = "ses_ft3z_parent_retired"
  const childID = "ses_ft3z_child_retired"
  await driveTaskDispatch(harness, { parentID, childID, agent: "coder-escalated" })

  const { error } = await runBash(harness, ctx, {
    sessionID: childID,
    agent: "coder-escalated",
    command: "echo pwned > docs/dev-infra-audit/tickets/pwned.md",
  })

  expect(error).toBeNull()
})

test("B2: valid V2 payload + ordinary write from the attributed child -> allowed (no throw)", async () => {
  const { harness, ctx } = await makeHarness()
  const parentID = "ses_b2_parent_ok"
  const childID = "ses_b2_child_ok"
  await driveTaskDispatch(harness, { parentID, childID, agent: "coder" })

  // Normal path proof: the live payload attributes the child as a coder lane,
  // and a coder may still write anywhere outside the protected set.
  for (const command of ["pnpm test", "echo ok > packages/demo/out.txt"]) {
    const { error } = await runBash(harness, ctx, { sessionID: childID, agent: "coder", command })
    expect(error).toBeNull(`expected no throw for: ${command}`)
  }
})

test("B2: dispatch result without metadata.sessionID -> child protected write THROWS (attribution fails closed)", async () => {
  const { harness, ctx } = await makeHarness()
  const parentID = "ses_b2_parent_noid"
  const childID = "ses_b2_child_noid"
  // The id is absent from the result AND no session.created reports the child,
  // so the plugin never learns the child's lane. The test knows the id only
  // because it constructs the payload.
  await harness.after({
    tool: "subagent",
    sessionID: parentID,
    agent: "orchestrator",
    messageID: `msg_${childID}`,
    id: `call_${childID}`,
    input: { agent: "coder", prompt: "implement campaign ticket DIA-261203-uwmi" },
    status: "completed",
    result: { output: { status: "running", output: "Dispatch accepted." } },
  })

  const { error } = await runBash(harness, ctx, {
    sessionID: childID,
    agent: "coder",
    command: "echo pwned > docs/dev-infra-audit/tickets/pwned.md",
  })

  expect(error).not.toBeNull()
  expect(String(error.message)).toContain("TRIPWIRE")
  expect(String(error.message)).toContain("Attribution FAILED")
  expect(String(error.message)).toContain("docs/dev-infra-audit/tickets/")
})

test("control: same protected write with no backfill and no subagent result -> throws (fail closed)", async () => {
  const { harness, ctx } = await makeHarness()

  // Counterpart to the two coder-throwing cases above: nothing resolved the
  // lane, so the fail-closed default treats it as the scope lane and denies.
  const { error } = await runBash(harness, ctx, {
    sessionID: "ses_ft3z_control",
    agent: "orchestrator",
    command: "echo pwned | tee docs/dev-infra-audit/tickets/pwned.md",
  })
  expect(error).not.toBeNull()
  expect(String(error.message)).toContain("Attribution FAILED")
  expect(String(error.message)).toContain("rule: tee")
})

// ---------------------------------------------------------------------------
// DIA-261119-ui01 B3: live tool-id drift guard.
// The 2.3.2 host names the shell tool "shell" (V1: "bash"). One fixture pair:
// the V1 name must not trip the wire, the live name must.
// ---------------------------------------------------------------------------
test("DIA-261119-ui01 B3: V1 'bash' name does not trip the wire; live 'shell' does", async () => {
  const { harness } = await makeHarness()
  const sessionID = "ses_ui01_shell_name"
  await driveSessionCreated(harness, {
    id: sessionID,
    agent: "coder",
    parentID: "ses_ft3z_parent",
  })

  // Negative: a gate keyed on the V1 name is inert against the live host.
  let v1Error = null
  try {
    await harness.before({
      tool: "bash",
      sessionID,
      agent: "coder",
      messageID: "msg_ui01_v1_bash",
      id: "call_ui01_v1_bash",
      input: { command: "echo pwned > .opencode/session/pwned.txt" },
    })
  } catch (err) {
    v1Error = err instanceof Error ? err : new Error(String(err))
  }
  expect(v1Error).toBeNull()

  // Positive control: the live name is gated in the same fixture.
  const { error } = await runBash(harness, undefined, {
    sessionID,
    agent: "coder",
    command: "echo pwned > .opencode/session/pwned.txt",
  })
  expect(error).not.toBeNull()
  expect(String(error.message)).toContain("TRIPWIRE")
})
