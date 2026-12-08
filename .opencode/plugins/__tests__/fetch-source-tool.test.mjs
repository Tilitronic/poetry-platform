/**
 * fetch-source-tool plugin (DIA-261204-l2kw): V2 registration contract for the
 * researcher lane's typed fetch tool.
 *
 * Covers the four review-required seams:
 *   a) the exported { id, setup } shape the 2.3.2 loader accepts;
 *   b) a hot-reload takeover: a SECOND setup disposes the FIRST Registration,
 *      so repeated file edits do not accumulate transform registrations;
 *   c) the researcher-only execution guard rejects any other caller;
 *   d) execute returns the V2 `{ content }` result shape.
 *
 * (d) drives the already-aborted-signal branch: the tier loop stops before any
 * fetch or spawn, so the suite never touches the network.
 *
 * RUN: cd .opencode/plugins && bun test __tests__/fetch-source-tool.test.mjs
 */
import { test, expect, afterEach } from "bun:test"
import { createHarness, createTempWorkspace } from "./helpers/plugin-harness.mjs"

const cleanups = []
afterEach(async () => {
  // LIFO: plugin cleanup, then the harness (delegation-observer run), then the
  // temp workspace.
  while (cleanups.length) {
    const fn = cleanups.pop()
    try {
      await fn()
    } catch {
      // best-effort test cleanup only
    }
  }
})

// The subject plugin reuses the delegation-observer harness for the fake ctx:
// same `location.directory` + `tool.transform` editor surface the daemon gives.
async function setUpPlugin() {
  const { directory, cleanup } = createTempWorkspace("fetch-source-tool-")
  cleanups.push(cleanup)
  const harness = await createHarness(directory)
  cleanups.push(() => harness.dispose())
  const mod = await import("../fetch-source-tool.ts")
  const runCleanup = await mod.default.setup(harness.ctx)
  cleanups.push(runCleanup)
  return { directory, harness, mod }
}

test("(a) default export is the V2 plugin object { id, setup }", async () => {
  const mod = await import("../fetch-source-tool.ts")
  expect(mod.default.id).toBe("fetch-source-tool")
  expect(typeof mod.default.setup).toBe("function")
  expect("server" in mod.default).toBe(false)
  expect(typeof mod.default).not.toBe("function")
})

test("(b) a second setup disposes the first Registration (no accumulation)", async () => {
  const { harness, mod } = await setUpPlugin()
  expect(harness.registrations.transformDisposals).toBe(0)
  expect(harness.tools()["fetch-source"]).toBeDefined()

  const secondCleanup = await mod.default.setup(harness.ctx)
  cleanups.push(secondCleanup)

  // The takeover disposed exactly the prior Registration, and the registry
  // still holds one tool definition (editor.add is keyed by name).
  expect(harness.registrations.transformDisposals).toBe(1)
  expect(harness.registrations.transforms).toBe(2)
  expect(Object.keys(harness.tools())).toEqual(["fetch-source"])
})

test("(c) the execution guard rejects a non-researcher caller", async () => {
  const { harness } = await setUpPlugin()
  const tool = harness.tools()["fetch-source"]
  expect(tool).toBeDefined()

  await expect(
    tool.execute(
      { url: "https://example.com/article", output_path: "knowledge/guard-test/out.md" },
      { agent: "coder", signal: new AbortController().signal }
    )
  ).rejects.toThrow(/agent-guard/)
})

test("(d) execute returns the { content } result shape", async () => {
  const { harness } = await setUpPlugin()
  const tool = harness.tools()["fetch-source"]
  const controller = new AbortController()
  controller.abort()

  const result = await tool.execute(
    {
      url: "https://registry.npmjs.org/left-pad",
      output_path: "knowledge/fetch-source-test/source.json",
    },
    { agent: "researcher", signal: controller.signal }
  )

  expect(typeof result.content).toBe("string")
  const parsed = JSON.parse(result.content)
  expect(parsed.status).toBe("failed")
  expect(parsed.reason).toContain("aborted")
  // Destination policy accepted the path; no partial artifact is left behind.
  expect(parsed.resolved_path).toContain("knowledge/fetch-source-test/source.json")
})
