/**
 * DIA-261119-ui01: pre-port fixes for delegation-observer.
 *
 * Item 1 retires the orphaned section-10 edit gate (no writer can mint the
 * token file), so an edit/write/apply_patch on .opencode/** or AGENTS.md must
 * pass the before hook again. Item 2 sinks diagnostics to stderr because the
 * V2 plugin context has no `client` member; these tests drive a ctx with NO
 * client and a path that used to log through it.
 *
 * V2 migration (DIA-261119-ui01): the default export is { id, setup(ctx) } and
 * hooks are registered through ctx.tool.hook. Both cases now drive the shared
 * harness, whose fake ctx has no `client` (and no top-level `directory`).
 *
 * Run (inside poetry-dev, Bun only):
 *   bun test .opencode/plugins/__tests__/delegation-observer.gate-retirement.test.mjs
 */
import { describe, it } from "node:test"
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import {
  createHarness,
  createTempWorkspace,
  mockOpencodePlugin,
} from "./helpers/plugin-harness.mjs"

try {
  const { mock } = await import("bun:test")
  if (mock && typeof mock.module === "function") mockOpencodePlugin()
} catch {
  // node run: the real @opencode-ai/plugin module resolves normally
}

describe("DIA-261119-ui01 item 1: section-10 edit gate retired", () => {
  it("edit/write/apply_patch on .opencode/ or AGENTS.md are not blocked", async () => {
    const { directory, cleanup } = createTempWorkspace("observer-gate-retired-")
    try {
      // No `client` member on purpose: the gate must not need one.
      const harness = await createHarness(directory)
      const before = (tool, id, input) =>
        harness.before({
          tool,
          sessionID: `ses_ui01_${id}`,
          agent: "coder",
          messageID: `msg_${id}`,
          id,
          input,
        })

      await before("edit", "call_ui01_edit", {
        filePath: ".opencode/agents/coder.md",
      })
      await before("write", "call_ui01_write", { filePath: "AGENTS.md" })
      await before("patch", "call_ui01_patch", {
        patchText:
          "*** Begin Patch\n" +
          "*** Update File: .opencode/opencode.jsonc\n" +
          "@@\n" +
          "-{}\n" +
          "+{}\n" +
          "*** End Patch",
      })
    } finally {
      cleanup()
    }
  })
})

describe("DIA-261119-ui01 item 2: diagnostics sink works without ctx.client", () => {
  it("warns to stderr, never stdout, and does not throw when client is absent", () => {
    // Run in a child process so the stdout/stderr split is observable at the
    // fd level: Bun's console writes straight to fd 2 and bypasses a
    // process.stderr.write override, so an in-process capture would be blind.
    const harnessPath = new URL("./helpers/plugin-harness.mjs", import.meta.url).pathname
    const pluginPath = new URL("../delegation-observer.ts", import.meta.url).pathname
    const script = `
const { createHarness } = await import(${JSON.stringify(harnessPath)})
const mod = await import(${JSON.stringify(pluginPath)})
const { mkdtempSync, mkdirSync } = await import("node:fs")
const { tmpdir } = await import("node:os")
const { join } = await import("node:path")
const directory = mkdtempSync(join(tmpdir(), "observer-no-client-"))
mkdirSync(join(directory, ".opencode", "session"), { recursive: true })
const harness = await createHarness(directory)
const token = mod.mintCapabilityToken("ticket-creation", "ui01 logger test")
const dispatch = (id, prompt) => ({
  tool: "subagent",
  sessionID: "ses_ui01_logger",
  agent: "orchestrator",
  messageID: "msg_" + id,
  id,
  input: { agent: "custom-lane", description: "ui01", prompt },
})
await harness.before(dispatch("call_ui01_logger_1", "[CAPABILITY: " + token + "] first"))
await harness.before(dispatch("call_ui01_logger_2", "[CAPABILITY: " + token + "] second"))
console.error("UI01_NO_THROW")
`

    const result = spawnSync("bun", ["-e", script], {
      cwd: new URL("..", import.meta.url).pathname,
      encoding: "utf-8",
    })

    assert.equal(result.status, 0, `hook run failed: ${result.stderr}`)
    assert.match(result.stderr, /A1 VIOLATION/)
    assert.match(result.stderr, /\[delegation-observer\]/)
    assert.match(result.stderr, /UI01_NO_THROW/)
    assert.equal(result.stdout, "", "diagnostics must never write to stdout")
  })
})
