/**
 * Plugin-load smoke test (DIA-260829-kxqu, V2 contract DIA-261119-ui01).
 *
 * Catches the class of failure where the plugin surface breaks at load time.
 * The 2.3.2 loader schema accepts only a default export of the shape
 * { id, setup(ctx) } (schema union {id, effect} | {id, setup}); a bare
 * function fails with SchemaError(Expected object at ["default"]), and the V1
 * `server` key is not part of the schema. V2 validates ONLY the default
 * export - helper exports are never invoked by the loader, so the old
 * "every export is Wy-compatible" rule no longer applies.
 *
 * This test imports the real plugin, asserts the V2 object shape, runs setup
 * against the shared fake ctx and asserts the registrations were captured.
 * It keeps the DIA-260829-kxqu guard: helper exports must stay non-throwing
 * if called with a non-string argument.
 *
 * Run (inside poetry-dev, Bun only - node --test hangs on active handles):
 *   bun test .opencode/plugins/__tests__/plugin-load-smoke.test.mjs
 */

import { describe, it } from "node:test"
import assert from "node:assert/strict"
import { createHarness, createTempWorkspace } from "./helpers/plugin-harness.mjs"

// DIA-261204-l2kw: the @opencode-ai/plugin module mock is gone with the V1
// `tool()` file it served - the plugin surface is type-only, so the real import
// below resolves against @opencode/plugin types (erased) and node builtins.
let mod
try {
  mod = await import("../delegation-observer.ts")
} catch (err) {
  // Fallback: try via file URL with experimental-strip-types
  throw new Error(`Failed to import delegation-observer.ts: ${err.message}\n${err.stack}`)
}

function freshCtx() {
  const { directory, cleanup } = createTempWorkspace("plugin-smoke-")
  return {
    directory,
    cleanup,
    client: {
      app: { log: async () => {} },
      session: { messages: async () => ({ data: [] }) },
      provider: { list: async () => ({ data: { all: [] } }) },
    },
    _tmpDir: directory,
  }
}

describe("plugin-load smoke (DIA-260829-kxqu)", () => {
  it("default export is a V2 plugin object (id/setup)", async () => {
    assert.ok(mod.default && typeof mod.default === "object", "default export must be an object")
    assert.equal(typeof mod.default.id, "string", "plugin id must be a string")
    assert.ok(mod.default.id.trim().length > 0, "plugin id must be non-empty")
    assert.equal(mod.default.id, mod.default.id.trim(), "plugin id must not carry surrounding whitespace")
    assert.equal(typeof mod.default.setup, "function", "plugin setup must be a function")
  })

  it("default export is the only plugin surface (no V1 server key, not callable)", async () => {
    assert.ok(!("server" in mod.default), "V2 schema has no server key")
    assert.notEqual(typeof mod.default, "function", "V2 default must be an object, not the V1 factory")
  })

  it("setup registers execute.before/execute.after and the event subscription", async () => {
    const ctx = freshCtx()
    try {
      const harness = await createHarness(ctx.directory)
      assert.ok(
        harness.registrations.before > 0,
        "setup must register an execute.before handler"
      )
      assert.ok(
        harness.registrations.after > 0,
        "setup must register an execute.after handler"
      )
      assert.ok(
        harness.registrations.subscriptions > 0,
        "setup must subscribe to session lifecycle events"
      )
      await harness.dispose()
    } finally {
      try { ctx.cleanup() } catch { /* ignore cleanup */ }
    }
  })

  it("helper exports remain non-throwing when invoked directly (V2 loader never calls them)", async () => {
    const ctx = freshCtx()
    const failures = []
    for (const [name, value] of Object.entries(mod)) {
      // `default` is the plugin object under V2 and is never invoked here.
      if (name === "default") continue
      if (typeof value !== "function") continue
      try {
        await value(ctx)
      } catch (err) {
        failures.push(`${name}: ${err.message}`)
      }
    }
    try { ctx.cleanup() } catch { /* ignore cleanup */ }
    assert.equal(failures.length, 0, `helper exports must not throw when invoked directly, failures: ${failures.join("; ")}`)
  })
})
