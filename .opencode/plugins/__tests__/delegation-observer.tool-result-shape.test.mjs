/**
 * DIA-261119-ui01: V2 tool surface RED (test-author lane).
 *
 * Two independent assertions:
 *   C2. mint_capability returns a host-accepted object, not a bare string.
 *   R1. retirement guard: the context_usage tool (deleted with the whole
 *       context-usage / auto-compaction surface) is NOT registered by setup.
 *
 * Live host behaviour (verified): the tool-result wrapper is
 *   if (e.output === void 0) { if ("output" in a) throw; return { output:
 *   void 0, content: Tj(a.content), ... } }
 * A bare string makes `"output" in a` throw
 * `a is not an Object. (evaluating '"output" in a')`, so mint_capability
 * fails on 2.3.2 even though the token is correct. The accepted return is an
 * object with a string `content`, or an object with `output` when the tool
 * declares an output schema.
 *
 * RED basis: ../delegation-observer.ts:2176 (mint_capability) returns a
 * string; :2013 still registers context_usage.
 *
 * DIA-079: this file is ASCII-only.
 *
 * RUN:
 *   cd .opencode/plugins && bun test __tests__/delegation-observer.tool-result-shape.test.mjs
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
  const { directory, cleanup } = createTempWorkspace("ui01-tool-shape-")
  workspaceCleanups.push(cleanup)
  return directory
}

/**
 * Replays the host's acceptance check. A primitive (string) fails: the host
 * evaluates `"output" in a`, which throws for non-objects. With no declared
 * output schema the accepted shape is an object carrying a non-empty string
 * `content`; a declared schema makes `output` acceptable instead.
 */
function hostAccepts(tool, result) {
  if (result === null || typeof result !== "object") return false
  const declared = tool.output !== undefined
  // With no declared output schema the wrapper throws on `"output" in a`.
  if (!declared && "output" in result) return false
  if (typeof result.content === "string" && result.content.length > 0) {
    return true
  }
  return declared && "output" in result
}

test("C2: mint_capability returns a host-accepted object, not a bare string", async () => {
  const harness = await createHarness(freshDirectory())
  const tool = harness.tools().mint_capability
  expect(tool).toBeDefined()

  const result = await tool.execute(
    { scope: "ticket-creation", reason: "tool-result shape check" },
    {}
  )

  expect(typeof result).toBe("object")
  expect(result).not.toBeNull()
  expect(hostAccepts(tool, result)).toBe(true)
})

test("R1: the retired context_usage tool is not registered by setup", async () => {
  const harness = await createHarness(freshDirectory())
  const tools = harness.tools()

  // Retirement guard: the tool and its counters are deleted, not disabled.
  expect(tools.context_usage).toBeUndefined()
  expect(Object.keys(tools)).not.toContain("context_usage")
})
