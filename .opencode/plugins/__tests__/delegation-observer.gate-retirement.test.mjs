/**
 * DIA-261119-ui01: pre-port fixes for delegation-observer.
 *
 * Item 1 retires the orphaned section-10 edit gate (no writer can mint the
 * token file), so an edit/write/apply_patch on .opencode/** or AGENTS.md must
 * pass the before hook again. Item 2 sinks diagnostics to stderr because the
 * V2 plugin context has no `client` member; these tests call the factory with
 * a ctx that has NO client and drive a path that used to log through it.
 *
 * Run (inside poetry-dev, Bun only):
 *   bun test .opencode/plugins/__tests__/delegation-observer.gate-retirement.test.mjs
 */
import { describe, it } from "node:test"
import assert from "node:assert/strict"
import { spawnSync } from "node:child_process"
import { createTempWorkspace, mockOpencodePlugin } from "./helpers/plugin-harness.mjs"

try {
  const { mock } = await import("bun:test")
  if (mock && typeof mock.module === "function") mockOpencodePlugin()
} catch {
  // node run: the real @opencode-ai/plugin module resolves normally
}

const { default: createDelegationObserver } = await import(
  "../delegation-observer.ts"
)

describe("DIA-261119-ui01 item 1: section-10 edit gate retired", () => {
  it("edit/write/apply_patch on .opencode/ or AGENTS.md are not blocked", async () => {
    const { directory, cleanup } = createTempWorkspace("observer-gate-retired-")
    try {
      // No `client` member on purpose: the gate must not need one.
      const hooks = await createDelegationObserver({ directory })
      const before = hooks["tool.execute.before"]

      await before(
        { tool: "edit", sessionID: "ses_ui01_edit", callID: "call_ui01_edit" },
        { args: { filePath: ".opencode/agents/coder.md" } }
      )
      await before(
        { tool: "write", sessionID: "ses_ui01_write", callID: "call_ui01_write" },
        { args: { filePath: "AGENTS.md" } }
      )
      await before(
        {
          tool: "apply_patch",
          sessionID: "ses_ui01_patch",
          callID: "call_ui01_patch",
        },
        {
          args: {
            patchText:
              "*** Begin Patch\n" +
              "*** Update File: .opencode/opencode.jsonc\n" +
              "@@\n" +
              "-{}\n" +
              "+{}\n" +
              "*** End Patch",
          },
        }
      )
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
    const script = `
const mod = await import(${JSON.stringify(
      new URL("../delegation-observer.ts", import.meta.url).pathname
    )})
const { mkdtempSync, mkdirSync } = await import("node:fs")
const { tmpdir } = await import("node:os")
const { join } = await import("node:path")
const directory = mkdtempSync(join(tmpdir(), "observer-no-client-"))
mkdirSync(join(directory, ".opencode", "session"), { recursive: true })
const hooks = await mod.default({ directory })
const token = mod.mintCapabilityToken("ticket-creation", "ui01 logger test")
const before = hooks["tool.execute.before"]
await before(
  { tool: "task", sessionID: "ses_ui01_logger", callID: "call_ui01_logger_1" },
  { args: { subagent_type: "custom-lane", description: "ui01", prompt: "[CAPABILITY: " + token + "] first" } }
)
await before(
  { tool: "task", sessionID: "ses_ui01_logger", callID: "call_ui01_logger_2" },
  { args: { subagent_type: "custom-lane", description: "ui01", prompt: "[CAPABILITY: " + token + "] second" } }
)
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
