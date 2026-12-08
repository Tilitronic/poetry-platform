/**
 * DIA-261119-ui01: V2 tool surface RED (test-author lane).
 *
 * R1. retirement guard: the context_usage tool (deleted with the whole
 *     context-usage / auto-compaction surface) is NOT registered by setup.
 *
 * DIA-261112-exon removed the C2 case with the surface it tested: the plugin
 * registers no tools at all any more, so there is no tool result to shape.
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

test("R1: the retired context_usage tool is not registered by setup", async () => {
  const harness = await createHarness(freshDirectory())
  const tools = harness.tools()

  // Retirement guard: the tool and its counters are deleted, not disabled.
  expect(tools.context_usage).toBeUndefined()
  expect(Object.keys(tools)).not.toContain("context_usage")
})
