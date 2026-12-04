/**
 * DIA-217 test harness (test-author lane, DIA-175 instance separation).
 *
 * Seam under test: the universal ticket gate in the delegation-observer
 * plugin's execute.before registration (V2: registered through
 * ctx.tool.hook("execute.before", fn); the event carries the tool args as
 * `input` and `sessionID` at top level). Every task() dispatch must resolve
 * to a valid ticket_id (DIA-\d+ format). Four scenarios:
 *   1. No field and no literal DIA ID -> blocked
 *   2. No field and one literal DIA ID -> materialized and proceeds
 *   3. ticket_id present, ticket found -> proceeds
 *   4. ticket_id present, ticket not found -> warns and proceeds
 *
 * The tests invoke the REAL plugin (dynamic import) and drive its
 * tool.execute.before path via mocked hook inputs, exactly like the
 * DIA-085/DIA-189 harness pattern. The only external module is
 * @opencode-ai/plugin: mocked before the plugin import (ESM hoisting).
 *
 * Hermetic: every harness gets a fresh mkdtemp workspace with a
 * .opencode/session/ directory. Tests that need a ticket file create a
 * minimal ticket in docs/dev-infra-audit/tickets/. The REAL tickets
 * directory is never touched.
 *
 * DIA-079: this file is ASCII-only (no em-dashes, no smart quotes).
 *
 * RUN COMMAND (verified on bun in the poetry-dev container):
 *   docker compose exec dev bash -lc \
 *     'cd /workspace/.opencode/plugins/__tests__ && \
 *      bun test dia217-ticket-gate.test.mjs'
 */
import { test, expect, afterEach } from "bun:test"
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs"
import { join } from "node:path"
import { createHmac, randomUUID } from "node:crypto"
import { createTempWorkspace, mockOpencodePlugin, createHarness } from "./helpers/plugin-harness.mjs"

const workspaceCleanups = []
afterEach(() => {
  while (workspaceCleanups.length) {
    const fn = workspaceCleanups.pop()
    try {
      fn()
    } catch (err) {
      console.error(`[cleanup] temp workspace cleanup failed: ${err?.message ?? err}`)
      // bounded retry: one immediate retry to surface ENOTEMPTY/EBUSY races without flaking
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
const { CAPABILITY_SECRET, mintCapabilityToken } = await import(
  "../delegation-observer.ts"
)

// ---------------------------------------------------------------------------
// Harness plumbing
// ---------------------------------------------------------------------------


function freshCtx() {
  const { directory, cleanup } = createTempWorkspace("dia217-tg-")
  workspaceCleanups.push(cleanup)
  return { directory }
}

async function makeHarness() {
  const ctx = freshCtx()
  const harness = await createHarness(ctx.directory)
  return { harness, ctx }
}

/**
 * Drive the real execute.before registration with a task() call.
 * Returns { error?, registryRows } where error is the thrown Error (if any)
 * and registryRows are the rows appended to registry.jsonl during the call.
 */
async function runTaskDispatch(harness, ctx, taskArgs) {
  const registryPath = join(ctx.directory, ".opencode/session/registry.jsonl")
  const rowsBefore = existsSync(registryPath)
    ? readFileSync(registryPath, "utf-8").trim().split("\n").filter(Boolean).length
    : 0

  let error = null
  try {
    await harness.before({
      tool: "subagent",
      sessionID: "ses_dia217_test",
      agent: "orchestrator",
      messageID: "msg_dia217_test",
      id: "call_dia217",
      input: taskArgs,
    })
  } catch (err) {
    error = err instanceof Error ? err : new Error(String(err))
  }

  // Read any new registry rows appended during the call.
  let newRows = []
  if (existsSync(registryPath)) {
    const allLines = readFileSync(registryPath, "utf-8").trim().split("\n").filter(Boolean)
    newRows = allLines.slice(rowsBefore).map((line) => {
      try {
        return JSON.parse(line)
      } catch {
        return null
      }
    }).filter(Boolean)
  }

  return { error, registryRows: newRows }
}

async function runTaskDispatchWithCallID(harness, ctx, taskArgs, callID) {
  let error = null
  try {
    await harness.before({
      tool: "subagent",
      sessionID: "ses_dia217_retry",
      agent: "orchestrator",
      messageID: `msg_${callID}`,
      id: callID,
      input: taskArgs,
    })
  } catch (err) {
    error = err instanceof Error ? err : new Error(String(err))
  }
  return error
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------


test("DIA-260824-p3hf: literal DIA ID is materialized when native task schema omits ticket_id", async () => {
  const { harness, ctx } = await makeHarness()
  const ticketsDir = join(ctx.directory, "docs/dev-infra-audit/tickets")
  mkdirSync(ticketsDir, { recursive: true })
  writeFileSync(
    join(ticketsDir, "DIA-260824-p3hf-schema-pass-through.md"),
    "---\nid: DIA-260824-p3hf\ntitle: Schema pass-through\nstatus: OPEN\n---\n"
  )
  const taskArgs = {
    agent: "coder",
    prompt: "DIA-260824-p3hf. Verify the lane-0 checksum only.",
    description: "Lane-0 checksum verification",
  }

  const { error, registryRows } = await runTaskDispatch(harness, ctx, taskArgs)

  expect(error).toBeNull()
  expect(taskArgs.ticket_id).toBe("DIA-260824-p3hf")
  expect(registryRows.find((row) => row.event === "gate_blocked")).toBeUndefined()
})

test("DIA-260824-p3hf: campaign ticket marker disambiguates reference DIA IDs", async () => {
  const { harness, ctx } = await makeHarness()
  const ticketsDir = join(ctx.directory, "docs/dev-infra-audit/tickets")
  mkdirSync(ticketsDir, { recursive: true })
  writeFileSync(
    join(ticketsDir, "DIA-260824-p3hf-campaign-marker.md"),
    "---\nid: DIA-260824-p3hf\ntitle: Campaign marker\nstatus: OPEN\n---\n"
  )
  const taskArgs = {
    agent: "coder",
    prompt:
      "LANE-0 CHECKSUM VERIFICATION (DIA-093 / DIA-120 / DIA-061) - campaign ticket DIA-260824-p3hf.",
    description: "Lane-0 checksum verification",
  }

  const { error } = await runTaskDispatch(harness, ctx, taskArgs)

  expect(error).toBeNull()
  expect(taskArgs.ticket_id).toBe("DIA-260824-p3hf")
})


test("DIA-217: dispatch with valid ticket_id, ticket found -> proceeds (no error)", async () => {
  const { harness, ctx } = await makeHarness()

  // Create a minimal ticket file so the gate finds it.
  const ticketsDir = join(ctx.directory, "docs/dev-infra-audit/tickets")
  mkdirSync(ticketsDir, { recursive: true })
  writeFileSync(
    join(ticketsDir, "DIA-999-test-ticket.md"),
    "---\nid: DIA-999\ntitle: Test ticket\nstatus: OPEN\n---\n"
  )

  const { error, registryRows } = await runTaskDispatch(harness, ctx, {
    agent: "coder",
    prompt: "implement something",
    description: "test dispatch with valid ticket",
    ticket_id: "DIA-999",
  })

  // Must NOT throw.
  expect(error).toBeNull()

  // Must NOT have gate_blocked or gate_warn rows.
  const blocked = registryRows.find((r) => r.event === "gate_blocked")
  const warned = registryRows.find((r) => r.event === "gate_warn")
  expect(blocked).toBeUndefined()
  expect(warned).toBeUndefined()
})



test("DIA-217: ticket_id is case-insensitive for file lookup", async () => {
  const { harness, ctx } = await makeHarness()

  // Create ticket with lowercase in filename.
  const ticketsDir = join(ctx.directory, "docs/dev-infra-audit/tickets")
  mkdirSync(ticketsDir, { recursive: true })
  writeFileSync(
    join(ticketsDir, "DIA-777-case-test.md"),
    "---\nid: DIA-777\ntitle: Case test\nstatus: OPEN\n---\n"
  )

  // Dispatch with uppercase ticket_id should still find the file.
  const { error } = await runTaskDispatch(harness, ctx, {
    agent: "coder",
    prompt: "implement something",
    description: "test case-insensitive lookup",
    ticket_id: "DIA-777",
  })

  expect(error).toBeNull()
})

test("DIA-260825-lro1: rejected preflight does not poison corrected retry", async () => {
  const { harness, ctx } = await makeHarness()
  const ticketsDir = join(ctx.directory, "docs/dev-infra-audit/tickets")
  mkdirSync(ticketsDir, { recursive: true })
  writeFileSync(
    join(ticketsDir, "DIA-260825-lro1-retry.md"),
    "---\nid: DIA-260825-lro1\ntitle: Retry slice\nstatus: OPEN\n---\n"
  )
  const dispatch = {
    agent: "coder",
    prompt: "implement one bounded slice",
    description: "retry after corrected task arguments",
  }

  const rejected = await runTaskDispatchWithCallID(
    harness,
    ctx,
    dispatch,
    "call_missing_ticket"
  )
  expect(rejected).not.toBeNull()
  expect(rejected.message).toContain("requires an unambiguous governing DIA ticket ID")

  const corrected = await runTaskDispatchWithCallID(
    harness,
    ctx,
    { ...dispatch, ticket_id: "DIA-260825-lro1" },
    "call_corrected_retry"
  )
  expect(corrected).toBeNull()

  const duplicate = await runTaskDispatchWithCallID(
    harness,
    ctx,
    { ...dispatch, ticket_id: "DIA-260825-lro1" },
    "call_true_duplicate"
  )
  expect(duplicate).not.toBeNull()
  expect(duplicate.message).toContain("Idempotent duplicate dispatch blocked")
})

test("DIA-260826-pjm: datetime-format ticket file is recognized by the gate with its FULL id (no warn-and-allow truncation)", async () => {
  const { harness, ctx } = await makeHarness()

  // Datetime-format ticket (DIA-234): DIA-YYMMDD-lowercase-suffix. The gate
  // must resolve the FULL id against this file - truncating to DIA-260825
  // would miss the file and degrade to the weak-correlation warn path.
  const ticketsDir = join(ctx.directory, "docs/dev-infra-audit/tickets")
  mkdirSync(ticketsDir, { recursive: true })
  writeFileSync(
    join(ticketsDir, "DIA-260825-test-datetime-gate-recognition.md"),
    "---\nid: DIA-260825-test\ntitle: Datetime gate recognition\nstatus: OPEN\n---\n"
  )

  const taskArgs = {
    agent: "coder",
    prompt: "campaign ticket DIA-260825-test. Implement one bounded slice.",
    description: "Datetime-format gate recognition",
  }

  const { error, registryRows } = await runTaskDispatch(harness, ctx, taskArgs)

  expect(error).toBeNull()
  // Materialized id must be the FULL datetime id, never DIA-260825.
  expect(taskArgs.ticket_id).toBe("DIA-260825-test")
  expect(registryRows.find((row) => row.event === "gate_blocked")).toBeUndefined()
  expect(registryRows.find((row) => row.event === "gate_warn")).toBeUndefined()
})

test("DIA-260826-pjm F1: datetime ticket correlates through section-10 Path 1 regardless of citation case (no hard block)", async () => {
  const { harness, ctx } = await makeHarness()

  // Lowercase-suffix datetime ticket file (generator emits lowercase).
  const ticketsDir = join(ctx.directory, "docs/dev-infra-audit/tickets")
  mkdirSync(ticketsDir, { recursive: true })
  writeFileSync(
    join(ticketsDir, "DIA-260825-abcd-case-correlation.md"),
    "---\nid: DIA-260825-abcd\ntitle: Case correlation\nstatus: OPEN\n---\n"
  )

  // The dispatch's agent field (live input key `agent`) arms the section-10
  // scope gate; text avoids
  // checksum phrases (exemption) and config paths (routing gate). The
  // dispatch cites the ticket in BOTH cases: canonical lowercase, plus an
  // uppercased variant (diaIds arrive UPPERCASED from the free-text scan at
  // the correlation site). Pre-fix this hard-blocked: diaIds were uppercased
  // while ScannedTicket.id kept raw filename case, so Path-1 includes()
  // missed every letter-suffix datetime citation. The uppercase variant
  // itself degrades to its digit prefix in extraction (pinned in
  // dia-ticket-id-parser.test.mjs F5a) - correlation must succeed via the
  // canonical lowercase citation either way.
  const taskArgs = {
    agent: "ai-specialist",
    prompt:
      "Research gate options. Canonical ref: campaign ticket DIA-260825-abcd (uppercased in ledgers as DIA-260825-ABCD).",
    description: "Section-10 Path-1 case correlation",
    ticket_id: "DIA-260825-abcd",
  }

  const { error, registryRows } = await runTaskDispatch(harness, ctx, taskArgs)

  // Unfixed behavior was a hard throw ("§10 TICKET GATE: No correlating DIA
  // ticket found") plus a ticket_gate_blocked row. Fixed: silent pass.
  expect(error).toBeNull()
  expect(registryRows.find((r) => r.event === "ticket_gate_blocked")).toBeUndefined()
  expect(registryRows.find((r) => r.event === "gate_blocked")).toBeUndefined()
  expect(registryRows.find((r) => r.event === "gate_warn")).toBeUndefined()
})

// ---------------------------------------------------------------------------
// DIA-260820-jlu0 carve-out, narrowed by DIA-260831-h3i4 F3: ONLY the
// literal `scripts/tickets new` invocation bypasses without a ticket_id.
// ---------------------------------------------------------------------------
















// ADR 16 (DIA-261112-exon): the JSONL journal is retired, so the gate's
// registry rows (gate_blocked / meta_task_bypass / capability_used) are no
// longer written. Each restored scenario below keeps its ORIGINAL inputs and
// re-expresses the observation against the surviving signal.
// DISCRIMINATION HONESTY: a BLOCKED assertion discriminates the branch - the
// thrown message names the failing check. An ALLOWED assertion (error null)
// does NOT by itself: the same observation is produced by any allow path (the
// intended carve-out, a valid resolved ticket, a weak-correlation allow) and
// by a hook that never ran. So every allow case below pairs its dispatch with
// a CONTROL dispatch from the same harness that strips the one signal under
// test and must then block. No case below rests on error === null alone; a
// case that could not add such a control would be a liveness check and must be
// labelled as one instead of claiming branch discrimination.
test("DIA-217: dispatch without ticket_id -> blocked (error)", async () => {
  const { harness, ctx } = await makeHarness()

  const { error } = await runTaskDispatch(harness, ctx, {
    agent: "coder",
    prompt: "implement something",
    description: "test dispatch without ticket",
  })

  expect(error).not.toBeNull()
  expect(error.message).toContain("DIA-217 GATE:")
  expect(error.message).toContain(
    "requires an unambiguous governing DIA ticket ID"
  )
})

test("DIA-217: dispatch with invalid ticket_id format -> blocked", async () => {
  const { harness, ctx } = await makeHarness()

  const { error } = await runTaskDispatch(harness, ctx, {
    agent: "coder",
    prompt: "implement something",
    description: "test dispatch with bad format",
    ticket_id: "NOT-A-DIA-ID",
  })

  expect(error).not.toBeNull()
  expect(error.message).toContain("DIA-217 GATE:")
  expect(error.message).toContain("invalid ticket_id format")
  expect(error.message).toContain("NOT-A-DIA-ID")
})

test("DIA-260827-mgfv: dispatch with valid ticket_id, ticket not found -> FAIL CLOSED (blocked)", async () => {
  const { harness, ctx } = await makeHarness()
  // No ticket file exists for DIA-888.
  const { error } = await runTaskDispatch(harness, ctx, {
    agent: "coder",
    prompt: "implement something",
    description: "test dispatch with missing ticket",
    ticket_id: "DIA-888",
  })

  // Fabricated id must hard-block the dispatch (no warn-and-allow).
  expect(error).not.toBeNull()
  expect(error.message).toContain("DIA-217 GATE:")
  expect(error.message).toContain("not found in")
})

test("DIA-260827-mgfv: dispatch referencing a CLOSED ticket -> FAIL CLOSED (blocked)", async () => {
  const { harness, ctx } = await makeHarness()

  const ticketsDir = join(ctx.directory, "docs/dev-infra-audit/tickets")
  mkdirSync(ticketsDir, { recursive: true })
  writeFileSync(
    join(ticketsDir, "DIA-888-closed-ticket.md"),
    "---\nid: DIA-888\ntitle: Closed ticket\nstatus: CLOSED\n---\n"
  )

  const { error } = await runTaskDispatch(harness, ctx, {
    agent: "coder",
    prompt: "implement something",
    description: "test dispatch with closed ticket",
    ticket_id: "DIA-888",
  })

  // Non-OPEN ticket must hard-block the dispatch.
  expect(error).not.toBeNull()
  expect(error.message).toContain("DIA-217 GATE:")
  expect(error.message).toContain("is not OPEN in")
})

test("DIA-260820-jlu0: 'scripts/tickets new' in dispatch bypasses gate without ticket_id", async () => {
  const { harness, ctx } = await makeHarness()
  const taskArgs = {
    agent: "coder",
    prompt: "Run scripts/tickets new --title 'New campaign ticket' to create it.",
    description: "Create the campaign ticket",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).toBeNull()
  // Carve-out returns BEFORE ticket_id resolution: nothing is attributed.
  // A resolved-ticket allow would have materialized ticket_id, so
  // `undefined` already excludes that competing path. What it cannot exclude
  // is "the hook never ran", so the control below proves the hook is live.
  expect(taskArgs.ticket_id).toBeUndefined()
  const control = await runTaskDispatch(harness, ctx, {
    agent: "coder",
    prompt: "Create the new campaign ticket for tracking.",
    description: "Create the campaign ticket",
  })
  expect(control.error).not.toBeNull()
  expect(control.error.message).toContain("DIA-217 GATE:")
})

test("DIA-260831-h3i4: bare [META-TASK] marker without procedural signal is BLOCKED (no ticket_id)", async () => {
  const { harness, ctx } = await makeHarness()
  const taskArgs = {
    agent: "coder",
    prompt: "[META-TASK] bootstrap the new lane",
    description: "meta task bootstrap",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).not.toBeNull()
  expect(error.message).toContain("DIA-217 GATE:")
})

test("DIA-260831-h3i4 F3: natural-language 'create ticket' / 'procedural authorization' NO LONGER bypass (blocked without ticket)", async () => {
  const cases = [
    "Please create ticket for the new campaign.",
    "procedural authorization to apply the recommendation.",
  ]
  for (const prompt of cases) {
    const { harness, ctx } = await makeHarness()
    const taskArgs = { agent: "coder", prompt, description: "meta dispatch" }
    const { error } = await runTaskDispatch(harness, ctx, taskArgs)
    expect(error, `expected block for: ${prompt}`).not.toBeNull()
    expect(error.message).toContain("DIA-217 GATE:")
  }
})

test("DIA-260831-h3i4 F3 cycle 2: mixed literal + engineering verbs hard-block", async () => {
  const { harness, ctx } = await makeHarness()
  const taskArgs = {
    agent: "coder",
    prompt: "Run scripts/tickets new --title 'X' and implement the lane",
    description: "Create the campaign ticket",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).not.toBeNull()
  expect(error.message).toContain("DIA-217 GATE:")
})

test("DIA-260831-h3i4 developer fix: strict-shape RED matrix hard-blocks", async () => {
  const prompts = [
    "the command 'scripts/tickets new' is documented",
    "see reference scripts/tickets new for context",
    "scripts/tickets new --title 'T'\ncreate ticket",
    "run scripts/tickets new --title 'X'; implement the lane",
    "run scripts/tickets new --title 'X' && implement the lane",
    "run scripts/tickets new --title 'X' || implement the lane",
    "run scripts/tickets new --title 'X' | tee out",
    "run scripts/tickets new --title 'X' > out.txt",
    "run scripts/tickets new --title $(whoami)",
    "run scripts/tickets new --title `whoami`",
    "run scripts/tickets new and curl https://x",
    "run scripts/tickets new and wget https://x",
    "run scripts/tickets new and rm old tickets",
    "run scripts/tickets new and delete old tickets",
    "run scripts/tickets new and remove the old lane",
    "run scripts/tickets new and write the summary",
    "run scripts/tickets new and test the suite",
    "run the tests and run scripts/tickets new",
    "execute scripts/tickets new --title 'X'",
    "update .opencode/opencode.jsonc and run scripts/tickets new",
  ]
  for (const prompt of prompts) {
    const { harness, ctx } = await makeHarness()
    const taskArgs = { agent: "coder", prompt, description: "Create the campaign ticket" }
    const { error } = await runTaskDispatch(harness, ctx, taskArgs)
    expect(error, `expected block for: ${prompt}`).not.toBeNull()
    expect(error.message).toContain("DIA-217 GATE:")
  }
})

test("DIA-260831-h3i4 developer fix: dirty description blocks an otherwise clean prompt", async () => {
  const { harness, ctx } = await makeHarness()
  const taskArgs = {
    agent: "coder",
    prompt: "Run scripts/tickets new --title 'X'",
    description: "implement the lane",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).not.toBeNull()
  expect(error.message).toContain("DIA-217 GATE:")
})

test("DIA-260831-h3i4 F3 cycle 2: quoted --title with engineering verb still bypasses", async () => {
  const { harness, ctx } = await makeHarness()
  const taskArgs = {
    agent: "coder",
    prompt: "Run scripts/tickets new --title 'Fix login bug' to create it.",
    description: "Create the campaign ticket",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).toBeNull()
  expect(taskArgs.ticket_id).toBeUndefined()
  // Control: the same intent without the literal invocation must block, so
  // the pass is attributable to the carve-out (not to a live-but-permissive
  // no-ID path).
  const control = await runTaskDispatch(harness, ctx, {
    agent: "coder",
    prompt: "Create a ticket titled 'Fix login bug' for tracking.",
    description: "Create the campaign ticket",
  })
  expect(control.error).not.toBeNull()
  expect(control.error.message).toContain("DIA-217 GATE:")
})

test("DIA-260831-h3i4 F3 cycle 2: verified closed-ticket bookkeeping pair bypasses", async () => {
  const { harness, ctx } = await makeHarness()
  const taskArgs = {
    agent: "coder",
    prompt: "bookkeeping for closed ticket DIA-260820-jlu0",
    description: "confirmed closed-ticket rollup",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).toBeNull()
  // Competing allow paths: a resolved OPEN ticket, weak correlation, or no
  // hook. The prompt cites a real DIA id but no ticket file exists in this
  // workspace, so ticket resolution cannot be the cause; the control drops the
  // "bookkeeping" half of the pair (keeping the closed-ticket half and the DIA
  // id) and must block with the DIA-217 message.
  const control = await runTaskDispatch(harness, ctx, {
    agent: "coder",
    prompt: "rollup for closed ticket DIA-260820-jlu0",
    description: "confirmed closed-ticket rollup",
  })
  expect(control.error).not.toBeNull()
  expect(control.error.message).toContain("DIA-217 GATE:")
})

test("DIA-260831-h3i4 F3: mixed engineering + natural-language phrasing is BLOCKED", async () => {
  const { harness, ctx } = await makeHarness()
  const taskArgs = {
    agent: "coder",
    prompt: "implement the new lane and create ticket for tracking the rollout",
    description: "mixed engineering and procedural phrasing",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).not.toBeNull()
  expect(error.message).toContain("DIA-217 GATE:")
})

test("DIA-260831-h3i4: bare 'meta-task' housekeeping text without procedural signal is BLOCKED", async () => {
  const { harness, ctx } = await makeHarness()
  const taskArgs = {
    agent: "coder",
    prompt: "This is a meta-task for housekeeping.",
    description: "meta dispatch",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).not.toBeNull()
  expect(error.message).toContain("DIA-217 GATE:")
})

test("DIA-260831-h3i4 F3: case-insensitive literal STILL bypasses - 'Run SCRIPTS/TICKETS NEW now'", async () => {
  const { harness, ctx } = await makeHarness()
  const taskArgs = {
    agent: "coder",
    prompt: "Run SCRIPTS/TICKETS NEW --title 'New campaign ticket' now.",
    description: "Create the campaign ticket",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).toBeNull()
  // Control: an ALL-CAPS procedural phrase that is not the literal invocation
  // must block; this is what separates case-insensitive matching of the real
  // literal from a case-insensitive allowance of any "create ticket" text.
  const control = await runTaskDispatch(harness, ctx, {
    agent: "coder",
    prompt: "Run SCRIPTS/CREATE TICKETS NOW --title 'New campaign ticket' now.",
    description: "Create the campaign ticket",
  })
  expect(control.error).not.toBeNull()
  expect(control.error.message).toContain("DIA-217 GATE:")
})

test("DIA-260831-h3i4 F3: capitalized natural language does NOT bypass - 'Create Ticket' blocked", async () => {
  const { harness, ctx } = await makeHarness()
  const taskArgs = {
    agent: "coder",
    prompt: "Please Create Ticket for the new campaign.",
    description: "meta dispatch capitalized",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).not.toBeNull()
  expect(error.message).toContain("DIA-217 GATE:")
})

test("DIA-260820-jlu0: carve-out returns BEFORE ticket_id resolution (stray DIA id not attributed)", async () => {
  const { harness, ctx } = await makeHarness()
  const taskArgs = {
    agent: "coder",
    prompt: "[META-TASK] run scripts/tickets new --title 'T' with reference DIA-260820-jlu0 for context.",
    description: "Create the campaign ticket",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).toBeNull()
  // No attribution to the stray literal id in the text.
  expect(taskArgs.ticket_id).toBeUndefined()
  // Control: drop ONLY the literal invocation and keep the stray id. The gate
  // then resolves that id and fails closed ("not found in"), proving the
  // original pass happened before resolution instead of through it.
  const control = await runTaskDispatch(harness, ctx, {
    agent: "coder",
    prompt: "[META-TASK] create the ticket with reference DIA-260820-jlu0 for context.",
    description: "Create the campaign ticket",
  })
  expect(control.error).not.toBeNull()
  expect(control.error.message).toContain("not found in")
})

test("DIA-260820-jlu0: normal dispatch with no whitelist signal and no ticket_id still hard-blocked", async () => {
  const { harness, ctx } = await makeHarness()
  const taskArgs = {
    agent: "coder",
    prompt: "implement something ordinary",
    description: "no meta signal, no ticket",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).not.toBeNull()
  expect(error.message).toContain("DIA-217 GATE:")
})

test("DIA-260831-h3i4: [META-TASK] marker on config-work is stopped at DIA-217 (marker never authorizes engineering)", async () => {
  const { harness, ctx } = await makeHarness()
  // Marker-only config-work dispatch carries no procedural signal and no
  // ticket, so DIA-217 hard-blocks it before any routing gate is reached.
  const taskArgs = {
    agent: "coder",
    prompt: "[META-TASK] update .opencode/plugins/delegation-observer.ts",
    description: "meta task touching config-work",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).not.toBeNull()
  expect(error.message).toContain("DIA-217 GATE:")
})

test("DIA-261204-k6mf: exempt lane citing an unresolved ticket is ALLOWED (supersedes the DIA-260831-h3i4 marker case)", async () => {
  const { harness, ctx } = await makeHarness()
  const ticketsDir = join(ctx.directory, "docs/dev-infra-audit/tickets")
  mkdirSync(ticketsDir, { recursive: true })
  const taskArgs = {
    agent: "ai-specialist",
    prompt: "[META-TASK] review config; see DIA-260820-jlu0 for context.",
    description: "meta-task config review",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  // POLICY CHANGE (DIA-261204-k6mf): only the coder lane resolves a governing
  // id and requires it OPEN. An exempt lane carries no ticket requirement, so
  // citing an id that does not resolve cannot block it. Coder blocking,
  // capability-token bypass, meta-task bypass and fail-closed unknown lanes are
  // covered by the other cases in this file.
  expect(error).toBeNull()
})

test("DIA-260820-jlu0 B1: valid capability token (real mint) bypasses the REAL gate", async () => {
  const { harness, ctx } = await makeHarness()
  const token = mintCapabilityToken("ticket-creation", "test")
  const taskArgs = {
    agent: "coder",
    prompt: `Apply the recommendation via [CAPABILITY: ${token}]`,
    description: "capability bypass dispatch",
  }
  const { error } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).toBeNull()
  // Control: the same dispatch without the token must block. The companion
  // test below covers the other competing allow path (a signed token with the
  // wrong shape), so together the two pin the capability branch.
  const control = await runTaskDispatch(harness, ctx, {
    agent: "coder",
    prompt: "Apply the recommendation.",
    description: "capability bypass dispatch",
  })
  expect(control.error).not.toBeNull()
  expect(control.error.message).toContain("DIA-217 GATE:")
})

// ---------------------------------------------------------------------------
// DIA-260820-jlu0 B1: capability-token scope tightening (REAL hook path)
// ---------------------------------------------------------------------------
// Driven through the actual gate (not a replica): mintCapabilityToken and
// CAPABILITY_SECRET are exported from the plugin so we can mint a validly-
// signed token WITHOUT a scope and assert the REAL gate rejects it.
function forgeCapabilityToken(payload) {
  const payloadB64 = Buffer.from(JSON.stringify(payload)).toString("base64url")
  const sig = Buffer.from(
    createHmac("sha256", CAPABILITY_SECRET).update(payloadB64).digest()
  ).toString("base64url")
  return `CAP-${payloadB64}.${sig}`
}


test("DIA-260820-jlu0 B1: validly-signed token WITHOUT scope is rejected by the REAL gate", async () => {
  const { harness, ctx } = await makeHarness()
  // Forge a token with a valid HMAC (real secret) but no `scope` in the payload.
  const noScopeToken = forgeCapabilityToken({
    id: randomUUID(),
    reason: "test",
    exp: Date.now() + 5 * 60 * 1000,
  })
  const taskArgs = {
    agent: "coder",
    prompt: `Apply via [CAPABILITY: ${noScopeToken}]`,
    description: "scope-leak attempt",
  }
  const { error, registryRows } = await runTaskDispatch(harness, ctx, taskArgs)
  expect(error).not.toBeNull()
  expect(error.message).toContain("Capability token invalid")
  expect(registryRows.find((r) => r.event === "capability_used")).toBeUndefined()
})

// ---------------------------------------------------------------------------
// DIA-261119-ui01 B1/B2: live tool-id drift guards.
// The 2.3.2 host names the dispatch tool "subagent" (V1: "task") and carries
// the lane in input.agent (V1: input.subagent_type). One fixture pair: the V1
// name must fall through, the live name must be gated.
// ---------------------------------------------------------------------------
async function runDispatchWithTool(harness, tool, taskArgs, sessionID) {
  let error = null
  try {
    await harness.before({
      tool,
      sessionID,
      agent: "orchestrator",
      messageID: `msg_${sessionID}`,
      id: `call_${sessionID}`,
      input: taskArgs,
    })
  } catch (err) {
    error = err instanceof Error ? err : new Error(String(err))
  }
  return { error }
}

test("DIA-261119-ui01 B1: V1 tool name 'task' does NOT trigger the ticket gate", async () => {
  const { harness } = await makeHarness()
  const { error } = await runDispatchWithTool(
    harness,
    "task",
    {
      agent: "coder",
      prompt: "implement something",
      description: "V1 tool name drift guard",
    },
    "ses_ui01_v1_tool_name"
  )
  // An unticketed dispatch is only allowed when the tool is not recognized
  // as the dispatch tool. A throw here means the gate still keys on "task".
  expect(error).toBeNull()
})

test("DIA-261119-ui01 B2: live tool name 'subagent' IS gated (positive control)", async () => {
  const { harness } = await makeHarness()
  const { error } = await runDispatchWithTool(
    harness,
    "subagent",
    {
      agent: "coder",
      prompt: "implement something",
      description: "live tool name control",
    },
    "ses_ui01_live_tool_name"
  )
  expect(error).not.toBeNull()
  expect(error.message).toContain("DIA-217 GATE:")
})