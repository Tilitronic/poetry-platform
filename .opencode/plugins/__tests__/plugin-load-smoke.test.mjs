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
import {
  createHarness,
  createTempWorkspace,
  mockOpencodePlugin,
} from "./helpers/plugin-harness.mjs"

// Try to mock @opencode-ai/plugin for bun; for node the real module is fine.
// We attempt bun's mock.module if available, otherwise skip.
let mocked = false
try {
  const { mock } = await import("bun:test")
  if (mock && typeof mock.module === "function") {
    mockOpencodePlugin()
    mocked = true
  }
} catch {
  // bun:test not available or mock failed - fall through to real import
}

if (!mocked) {
  // For node:test, ensure @opencode-ai/plugin can be resolved via .opencode/node_modules
  // The plugin file imports from "@opencode-ai/plugin" which is available under
  // .opencode/node_modules but not necessarily in node's resolution. We rely on
  // import map via NODE_PATH or direct path. If import fails, the test will
  // report it clearly.
}

// Dynamic import after mock attempt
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

  it("setup registers execute.before/execute.after and an event or tool registration", async () => {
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
        harness.registrations.subscriptions + harness.registrations.transforms > 0,
        "setup must subscribe to events or register tools"
      )
      await harness.dispose()
    } finally {
      try { ctx.cleanup() } catch { /* ignore cleanup */ }
    }
  })

  it("verifyCapabilityToken remains callable with string token and does not throw", async () => {
    assert.equal(typeof mod.verifyCapabilityToken, "function")
    const token = mod.mintCapabilityToken("test-scope", "smoke")
    assert.ok(typeof token === "string" && token.startsWith("CAP-"), "mint must produce CAP- token")
    const result = mod.verifyCapabilityToken(token)
    assert.equal(result.valid, true, "valid token must verify")
  })

  it("verifyCapabilityToken does NOT throw when called with a non-string PluginInput-shaped value (helper guard)", async () => {
    assert.equal(typeof mod.verifyCapabilityToken, "function")
    const ctx = freshCtx()
    let result
    let threw = null
    try {
      result = mod.verifyCapabilityToken(ctx)
    } catch (err) {
      threw = err
    } finally {
      try { ctx.cleanup() } catch { /* ignore cleanup */ }
    }
    if (threw) {
      assert.fail(`verifyCapabilityToken threw when called with PluginInput: ${threw.message} - this is the DIA-260829-kxqu crash`)
    }
    // The helper guard returns an object (valid:false) for a non-string value.
    assert.ok(result && typeof result === "object", "loader-guarded call must return object, not throw")
    assert.ok(!String(result).includes("token.startsWith"), "must not contain token.startsWith")
  })

  it("mintCapabilityToken does NOT throw when called with a non-string PluginInput-shaped value", async () => {
    assert.equal(typeof mod.mintCapabilityToken, "function")
    const ctx = freshCtx()
    let threw = null
    try {
      const result = mod.mintCapabilityToken(ctx)
      assert.ok(result !== undefined, "mint guard must return something")
    } catch (err) {
      threw = err
    } finally {
      try { ctx.cleanup() } catch { /* ignore cleanup */ }
    }
    if (threw) {
      assert.fail(`mintCapabilityToken threw when called with PluginInput: ${threw.message}`)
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
