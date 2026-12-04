/**
 * RED slice for DIA-261204-k6mf Part A, dispatch-level lane gating
 * (test-author lane, DIA-175 instance separation).
 *
 * Seam under test: the REAL plugin (dynamic import) driven through the V2
 * `execute.before` registration by the shared harness in
 * helpers/plugin-harness.mjs - the same pattern as dia217-ticket-gate.test.mjs.
 *
 * Contract this slice pins:
 *   - only the `coder` lane requires a governing OPEN DIA ticket
 *   - read-only lanes (code-navigator, researcher, ai-specialist, ai-auditor,
 *     reviewer, observer, architector) and artifact writers (designer,
 *     memory-manager, conspecter, analyzer, openspec-plan) are allowed with no
 *     ticket id at all
 *   - absent / empty / unknown lane names fail CLOSED
 *   - coder with an OPEN ticket still passes and coder citing only a CLOSED
 *     ticket still blocks (the relaxation must not leak)
 *   - isMetaTaskBypass is untouched
 *   - the section-10 correlation block stays retired for capability-token
 *     dispatches, while the routing-order gate keeps blocking un-researched
 *     coder config work
 *
 * DISCIPLINE NOTE: an allowed assertion (no thrown error) does not by itself
 * prove the gate ran and chose to allow - a hook that never ran looks the
 * same. Every allow case below is therefore paired with a control dispatch
 * from the same harness that strips the one signal under test (the lane, the
 * ticket status, the capability token) and must then be blocked.
 *
 * Hermetic: every harness gets a fresh mkdtemp workspace; the real tickets
 * ledger, the real learnings tree and the real workspace repo are never
 * touched.
 *
 * DIA-079: ASCII only. No literal at-sign agent mention.
 *
 * RUN: cd .opencode/plugins/__tests__ && bun test dia261204-k6mf-lane-gating.test.mjs
 */
import { test, expect, afterEach } from "bun:test"
import { mkdirSync, writeFileSync } from "node:fs"
import { join } from "node:path"
import { spawnSync } from "node:child_process"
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

// Dynamic import AFTER mock.module registration (defeats ESM hoisting).
const { mintCapabilityToken } = await import("../delegation-observer.ts")

// ---------------------------------------------------------------------------
// Harness plumbing
// ---------------------------------------------------------------------------

const NO_TICKET_PROMPT = "Summarize the repository structure for the next report."
const NO_TICKET_DESCRIPTION = "lane gating probe"

function freshWorkspace(prefix = "k6mf-lane-") {
  const { directory, cleanup } = createTempWorkspace(prefix)
  workspaceCleanups.push(cleanup)
  return directory
}

let dispatchSeq = 0
function nextIds(tag) {
  dispatchSeq += 1
  return {
    sessionID: `ses_k6mf_${tag}_${dispatchSeq}`,
    callID: `call_k6mf_${tag}_${dispatchSeq}`,
  }
}

/** Drive the real execute.before registration with one subagent dispatch. */
async function dispatch(harness, taskArgs, tag = "lane") {
  const { sessionID, callID } = nextIds(tag)
  let error = null
  try {
    await harness.before({
      tool: "subagent",
      sessionID,
      agent: "orchestrator",
      messageID: `msg_${callID}`,
      id: callID,
      input: taskArgs,
    })
  } catch (err) {
    error = err instanceof Error ? err : new Error(String(err))
  }
  return { error, taskArgs }
}

function writeTicket(directory, id, status) {
  const ticketsDir = join(directory, "docs/dev-infra-audit/tickets")
  mkdirSync(ticketsDir, { recursive: true })
  writeFileSync(
    join(ticketsDir, `${id}.md`),
    `---\nid: ${id}\ntitle: gate ergonomics\nstatus: ${status}\n---\n`
  )
}

function writeAiSpecialistRecord(directory, ticketId) {
  const learningsDir = join(directory, ".opencode/learnings/external-patterns")
  mkdirSync(learningsDir, { recursive: true })
  writeFileSync(
    join(learningsDir, `${ticketId}-gate-record.md`),
    [
      `# ${ticketId} gate record`,
      "",
      `- Ticket: ${ticketId}`,
      "- Source: ai-specialist read-only gate",
      "",
    ].join("\n")
  )
}

function git(cwd, ...args) {
  const res = spawnSync("git", args, { cwd, encoding: "utf-8", timeout: 15_000 })
  if (res.error || res.status !== 0) {
    throw new Error(`git ${args.join(" ")} failed: ${res.stderr ?? res.error}`)
  }
  return ((res.stdout ?? "").toString()).trim()
}

/** Fresh temp git repo with two commits, so a reviewer envelope range exists. */
function initTwoCommitRepo() {
  const directory = freshWorkspace("k6mf-git-")
  git(directory, "init", "-q", "-b", "main")
  git(directory, "config", "user.email", "t@t.t")
  git(directory, "config", "user.name", "t")
  writeFileSync(join(directory, "notes.txt"), "hello\n")
  git(directory, "add", "notes.txt")
  git(directory, "commit", "-q", "-m", "first note")
  const baseOid = git(directory, "rev-parse", "HEAD")
  writeFileSync(join(directory, "notes.txt"), "hello world\n")
  git(directory, "add", "notes.txt")
  git(directory, "commit", "-q", "-m", "second note")
  return { directory, baseOid }
}

// ---------------------------------------------------------------------------
// 1. Lane gating: every non-coder lane is allowed with no ticket id
// ---------------------------------------------------------------------------

const NON_CODER_LANES = [
  "code-navigator",
  "researcher",
  "ai-specialist",
  "ai-auditor",
  "observer",
  "architector",
  "designer",
  "memory-manager",
  "conspecter",
  "analyzer",
  "openspec-plan",
]

test("DIA-261204-k6mf: non-coder lanes are allowed with no ticket id", async () => {
  const harness = await createHarness(freshWorkspace())
  for (const lane of NON_CODER_LANES) {
    const { error } = await dispatch(harness, {
      agent: lane,
      prompt: NO_TICKET_PROMPT,
      description: NO_TICKET_DESCRIPTION,
    })
    expect(
      error,
      `lane '${lane}' must be allowed with no ticket id; got: ${error?.message ?? ""}`
    ).toBeNull()
  }

  // Control: the same text and the same harness, only the lane changed. The
  // coder must still be refused, which proves the hook ran and the allow
  // above came from the lane classification.
  const control = await dispatch(harness, {
    agent: "coder",
    prompt: NO_TICKET_PROMPT,
    description: NO_TICKET_DESCRIPTION,
  })
  expect(control.error).not.toBeNull()
  expect(control.error.message).toContain("DIA-217 GATE:")
})

test("DIA-261204-k6mf: reviewer lane is allowed with no ticket id", async () => {
  const repo = initTwoCommitRepo()
  const harness = await createHarness(repo.directory)
  const { error } = await dispatch(
    harness,
    {
      agent: "reviewer",
      // The reviewer lane must carry exactly one FIXED_POINT marker; the
      // envelope gate runs before the ticket gate, so a real two-commit repo
      // gives this case a genuine path to the ticket-gate decision.
      prompt: `Review the lane gate change.\nFIXED_POINT: ${repo.baseOid}`,
      description: "reviewer lane gating probe",
    },
    "reviewer"
  )
  expect(
    error,
    `reviewer must be allowed with no ticket id; got: ${error?.message ?? ""}`
  ).toBeNull()

  // Control: the same reviewer text on the coder lane must be refused.
  const control = await dispatch(
    harness,
    {
      agent: "coder",
      prompt: `Review the lane gate change.\nFIXED_POINT: ${repo.baseOid}`,
      description: "reviewer lane gating probe",
    },
    "reviewer-control"
  )
  expect(control.error).not.toBeNull()
  expect(control.error.message).toContain("DIA-217 GATE:")
})

test("DIA-261204-k6mf: absent, empty or unknown lane fails closed", async () => {
  const harness = await createHarness(freshWorkspace())
  const cases = [
    { label: "absent lane", args: { prompt: NO_TICKET_PROMPT, description: NO_TICKET_DESCRIPTION } },
    { label: "empty lane", args: { agent: "", prompt: NO_TICKET_PROMPT, description: NO_TICKET_DESCRIPTION } },
    { label: "unknown lane", args: { agent: "not-a-real-lane", prompt: NO_TICKET_PROMPT, description: NO_TICKET_DESCRIPTION } },
  ]
  for (const { label, args } of cases) {
    const { error } = await dispatch(harness, args)
    expect(error, `${label} must be blocked (fail closed)`).not.toBeNull()
  }
})

test("DIA-261204-k6mf: coder with no ticket id is still blocked", async () => {
  const harness = await createHarness(freshWorkspace())
  const { error } = await dispatch(harness, {
    agent: "coder",
    prompt: NO_TICKET_PROMPT,
    description: NO_TICKET_DESCRIPTION,
  })
  expect(error).not.toBeNull()
  expect(error.message).toContain("DIA-217 GATE:")
  expect(error.message).toContain("requires an unambiguous governing DIA ticket ID")
})

// ---------------------------------------------------------------------------
// 2. The relaxation must not leak: coder ticket status is still enforced
// ---------------------------------------------------------------------------

test("DIA-261204-k6mf: coder with an OPEN ticket still passes", async () => {
  const directory = freshWorkspace()
  writeTicket(directory, "DIA-261204-k6mf", "OPEN")
  const harness = await createHarness(directory)
  const { error } = await dispatch(harness, {
    agent: "coder",
    prompt: "Implement one bounded slice.",
    description: "open ticket pin",
    ticket_id: "DIA-261204-k6mf",
  })
  expect(error, `OPEN ticket must pass; got: ${error?.message ?? ""}`).toBeNull()
})

test("DIA-261204-k6mf: coder citing only a CLOSED ticket still blocks", async () => {
  const directory = freshWorkspace()
  writeTicket(directory, "DIA-261204-zzzz", "CLOSED")
  const harness = await createHarness(directory)
  const { error } = await dispatch(harness, {
    agent: "coder",
    prompt: "Implement one bounded slice.",
    description: "closed ticket pin",
    ticket_id: "DIA-261204-zzzz",
  })
  expect(error).not.toBeNull()
  expect(error.message).toContain("is not OPEN in")
})

// ---------------------------------------------------------------------------
// 3. isMetaTaskBypass is untouched
// ---------------------------------------------------------------------------

test("DIA-261204-k6mf: meta-task procedural dispatch still bypasses DIA-217", async () => {
  const harness = await createHarness(freshWorkspace())
  const { error, taskArgs } = await dispatch(harness, {
    agent: "coder",
    prompt: "Run scripts/tickets new --title 'Gate ergonomics'",
    description: "Create the campaign ticket",
  })
  expect(error).toBeNull()
  // The carve-out returns before ticket-id resolution, so nothing is attributed.
  expect(taskArgs.ticket_id).toBeUndefined()

  // Control: the same procedural intent without the literal invocation blocks.
  const control = await dispatch(harness, {
    agent: "coder",
    prompt: "Create the new campaign ticket for tracking.",
    description: "Create the campaign ticket",
  })
  expect(control.error).not.toBeNull()
  expect(control.error.message).toContain("DIA-217 GATE:")
})

// ---------------------------------------------------------------------------
// 4. Section-10 retirement: capability dispatch skips the correlation check
// ---------------------------------------------------------------------------

test("DIA-261204-k6mf: capability-token dispatch does not reach the retired section-10 correlation check", async () => {
  const directory = freshWorkspace()
  // An EMPTY tickets directory (scan succeeds, finds nothing) is required here:
  // with a missing directory scanTickets throws and the section-10 block would
  // fail-soft (warn and allow), which would make this case pass for the wrong
  // reason. With a readable-but-empty ledger an explicit unresolved citation
  // hard-blocks, so the pass is attributable to the capability bypass.
  mkdirSync(join(directory, "docs/dev-infra-audit/tickets"), { recursive: true })
  const harness = await createHarness(directory)
  const token = mintCapabilityToken("ai-infra-application", "gate ergonomics test")
  const prompt =
    "Apply the approved recommendation to the AGENTS.md config. " +
    "History: DIA-260101-aaaa. " +
    `[CAPABILITY: ${token}]`

  const { error } = await dispatch(harness, {
    agent: "ai-specialist",
    prompt,
    description: "capability dispatch",
  })
  expect(
    error,
    `capability dispatch must bypass both ticket gates; got: ${error?.message ?? ""}`
  ).toBeNull()

  // Control: the same text without the token is blocked (DIA-217 fires first,
  // proving the hook is live for this harness and this session path).
  const control = await dispatch(harness, {
    agent: "ai-specialist",
    prompt: "Apply the approved recommendation to the AGENTS.md config. History: DIA-260101-aaaa.",
    description: "capability dispatch",
  })
  expect(control.error).not.toBeNull()
})

// ---------------------------------------------------------------------------
// 5. Routing gate keeps blocking un-researched coder config work
// ---------------------------------------------------------------------------

test("DIA-261204-k6mf: coder config-work without a prior ai-specialist record throws ROUTING GATE", async () => {
  const directory = freshWorkspace()
  writeTicket(directory, "DIA-261204-k6mf", "OPEN")
  const harness = await createHarness(directory)
  const { error } = await dispatch(harness, {
    agent: "coder",
    prompt:
      "Governing ticket: DIA-261204-k6mf.\n" +
      "Update .opencode/plugins/delegation-observer.ts to relax the lane gate.",
    description: "routing gate preservation",
    ticket_id: "DIA-261204-k6mf",
  })
  expect(error).not.toBeNull()
  expect(error.message.startsWith("ROUTING GATE:")).toBe(true)
})

test("DIA-261204-k6mf: coder config-work with a prior ai-specialist record is allowed", async () => {
  const directory = freshWorkspace()
  writeTicket(directory, "DIA-261204-k6mf", "OPEN")
  writeAiSpecialistRecord(directory, "DIA-261204-k6mf")
  const harness = await createHarness(directory)
  const { error } = await dispatch(harness, {
    agent: "coder",
    prompt:
      "Governing ticket: DIA-261204-k6mf.\n" +
      "Update .opencode/plugins/delegation-observer.ts to relax the lane gate.",
    description: "routing gate positive",
    ticket_id: "DIA-261204-k6mf",
  })
  expect(
    error,
    `record exists for the governing ticket; expected no violation; got: ${error?.message ?? ""}`
  ).toBeNull()
})
