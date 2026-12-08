import { mkdirSync, mkdtempSync, rmSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"

let _mock
try {
  _mock = (await import("bun:test")).mock
} catch {
  // bun:test not available (node run) - no-op
}

// Pristine snapshot of node:child_process fn refs, captured at helper load
// (before any mock.module call can exist: helper evaluates on first import,
// which precedes all mockChildProcess calls). mock.restore() does NOT undo
// mock.module() in Bun 1.3.14, so restore() re-registers this snapshot.
// NOTE: spread (not the namespace) - mock.module patches the live namespace
// in place, so only pre-mock fn refs restore real behavior.
let _realChildProcess = null
try {
  _realChildProcess = { ...(await import("node:child_process")) }
} catch {
  // unavailable - restore becomes no-op
}

const registry = new Set()
let exitHandlerRegistered = false

function ensureExitHandler() {
  if (exitHandlerRegistered) return
  exitHandlerRegistered = true
  process.on("exit", () => {
    for (const dir of registry) {
      try {
        rmSync(dir, { recursive: true, force: true })
      } catch {
        // best-effort fail-safe only
      }
    }
  })
}

export function createTempWorkspace(prefix) {
  ensureExitHandler()
  const directory = mkdtempSync(join(tmpdir(), prefix))
  mkdirSync(join(directory, ".opencode", "session"), { recursive: true })
  registry.add(directory)
  function cleanup() {
    registry.delete(directory)
    try {
      rmSync(directory, { recursive: true, force: true })
    } catch {
      // best-effort
    }
  }
  return { directory, cleanup }
}

// DIA-261204-l2kw: no live module imports @opencode-ai/plugin any more (the V1
// `tool()` file is retired and both plugins import TYPES only, which the loader
// strips), so the module mock this helper registered is dead. Kept as a no-op
// because the existing suites still call it before importing the plugin, and
// the import order they document is what keeps them honest.
export function mockOpencodePlugin() {}

// ---------------------------------------------------------------------------
// V2 plugin harness (DIA-261112-exon / DIA-261119-ui01)
// ---------------------------------------------------------------------------
// The 2.3.2 loader hands setup() a live ctx and the plugin REGISTERS its work:
// tool hooks are captured by name, bus events arrive from an async iterable,
// and tools are added through a transform editor. The setup return value is
// cleanup for plugin-OWNED resources only - it is not a hooks object.
//
// The fake ctx deliberately has NO `client` and no top-level `directory`:
// both are V1-only surfaces, so a plugin that still reaches for one fails
// loudly here instead of silently degrading.

function createEventStream() {
  const subscriptions = new Set()

  function finish(sub) {
    if (sub.done) return
    sub.done = true
    subscriptions.delete(sub)
    if (sub.waiter) {
      const resolve = sub.waiter
      sub.waiter = null
      resolve({ done: true, value: undefined })
    }
  }

  return {
    subscribe(options = {}) {
      const types =
        options.types === undefined
          ? undefined
          : Array.isArray(options.types)
            ? [...options.types]
            : [options.types]
      const sub = { queue: [], waiter: null, done: false, types }
      subscriptions.add(sub)
      if (options.signal) {
        if (options.signal.aborted) finish(sub)
        else options.signal.addEventListener("abort", () => finish(sub), { once: true })
      }
      return {
        [Symbol.asyncIterator]() {
          return {
            next() {
              if (sub.done) return Promise.resolve({ done: true, value: undefined })
              if (sub.queue.length > 0) {
                return Promise.resolve({ done: false, value: sub.queue.shift() })
              }
              return new Promise((resolve) => {
                sub.waiter = resolve
              })
            },
            return() {
              finish(sub)
              return Promise.resolve({ done: true, value: undefined })
            },
          }
        },
      }
    },
    emit(event) {
      let delivered = 0
      for (const sub of subscriptions) {
        if (sub.done) continue
        if (sub.types !== undefined && !sub.types.includes(event.type)) continue
        delivered += 1
        if (sub.waiter) {
          const resolve = sub.waiter
          sub.waiter = null
          resolve({ done: false, value: event })
        } else {
          sub.queue.push(event)
        }
      }
      return delivered
    },
    closeAll() {
      for (const sub of [...subscriptions]) finish(sub)
    },
  }
}

/**
 * Live 2.3.2 `ctx.worktree` surface: a SERVICE object, not a path string
 * (`worktreeKeys: ["list","create","remove","refresh","reload","transform"]`).
 * The workspace path lives on `ctx.location.directory`. Existing tests may
 * still pass a bare string through `{ worktree: "<path>" }`; both shapes are
 * accepted so the harness can model the live host without breaking the V1 seam.
 */
export function liveWorktreeService() {
  return {
    list: async () => [],
    create: async () => ({ data: undefined }),
    remove: async () => {},
    refresh: async () => {},
    reload: async () => {},
    transform: async () => ({ dispose: async () => {} }),
  }
}

export async function createHarness(directory, options = {}) {
  const hookHandlers = new Map()
  const subscriptions = []
  const transforms = []
  const tools = new Map()
  let eventSeq = 0

  const stream = createEventStream()

  const editor = {
    list: () => [...tools.values()],
    get: (id) => tools.get(id),
    namespace: () => {},
    add: (definition) => {
      tools.set(definition.name, definition)
    },
    update: (id, update) => {
      const definition = tools.get(id)
      if (definition) update(definition)
    },
    remove: (id) => {
      tools.delete(id)
    },
  }

  const ctx = {
    location: {
      directory,
      workspaceID: "wrk_plugin_harness",
      project: { id: "prj_plugin_harness", directory, canonical: directory },
    },
    options: {},
    event: {
      subscribe: (options) => {
        subscriptions.push(options ?? {})
        return stream.subscribe(options)
      },
    },
    tool: {
      reload: async () => {},
      list: async () => [...tools.values()],
      transform: (callback) => {
        transforms.push(callback)
        callback(editor)
        return Promise.resolve({ dispose: async () => {} })
      },
      hook: (name, callback) => {
        const handlers = hookHandlers.get(name) ?? []
        handlers.push(callback)
        hookHandlers.set(name, handlers)
        return Promise.resolve({
          dispose: async () => {
            const index = handlers.indexOf(callback)
            if (index >= 0) handlers.splice(index, 1)
          },
        })
      },
    },
    permission: {
      list: async () => [],
      get: async () => undefined,
      reply: async () => {},
      assert: async () => {},
      hook: () => Promise.resolve({ dispose: async () => {} }),
    },
    session: {
      list: async () => ({ data: [], cursor: {} }),
      create: async () => ({ data: { id: "ses_plugin_harness" } }),
      prompt: async () => ({ data: {} }),
    },
    provider: {
      list: async () => ({ data: { all: [] } }),
    },
    storage: {
      get: async () => undefined,
      set: async () => {},
      remove: async () => {},
      scan: async () => ({ data: [] }),
    },
  }

  // `options.worktree` accepts either shape: a path string (V1 seam, kept for
  // existing cases) or the live V2 SERVICE object from liveWorktreeService().
  // The real workspace path always comes from `location.directory` (the
  // createHarness directory argument), never from ctx.worktree.
  if (options.worktree !== undefined) {
    ctx.worktree = options.worktree
  }

  const mod = await import("../../delegation-observer.ts")
  // No shape guard here on purpose: a V1 bare-function default surfaces as
  // "setup is not a function", which is exactly the contract break the suite
  // must report.
  const cleanup = await mod.default.setup(ctx)

  function handlersFor(name) {
    return hookHandlers.get(name) ?? []
  }

  async function invoke(name, event) {
    const handlers = handlersFor(name)
    if (handlers.length === 0) {
      throw new Error(`no "${name}" handler was registered by setup`)
    }
    // Sequential await: a throw is the V2 block contract, so it must propagate.
    for (const handler of [...handlers]) await handler(event)
  }

  async function before(event) {
    return invoke("execute.before", event)
  }

  async function after(event) {
    return invoke("execute.after", event)
  }

  async function emit(kind, data) {
    eventSeq += 1
    const event = { id: `evt_${kind}_${eventSeq}`, type: kind, data }
    if (stream.emit(event) === 0) {
      throw new Error(`no live event subscription accepted "${kind}"`)
    }
    // Let the plugin's background drain reach the handler (handlers may await).
    await new Promise((resolve) => setTimeout(resolve, 0))
    return event
  }

  async function dispose() {
    stream.closeAll()
    if (typeof cleanup === "function") await cleanup()
    hookHandlers.clear()
  }

  const registrations = {
    get before() {
      return handlersFor("execute.before").length
    },
    get after() {
      return handlersFor("execute.after").length
    },
    get subscriptions() {
      return subscriptions.length
    },
    get transforms() {
      return transforms.length
    },
  }

  return {
    ctx,
    before,
    after,
    emit,
    tools: () => Object.fromEntries(tools),
    dispose,
    registrations,
  }
}

export function mockChildProcess(behavior) {
  if (behavior !== "porcelain" && behavior !== "needs-input") {
    throw new Error(`mockChildProcess: unknown behavior "${behavior}" (expected "porcelain" or "needs-input")`)
  }
  if (!_mock?.module) return { spawnCalls: [], setPorcelain: () => {}, restore: () => {} }
  const spawnCalls = []
  let porcelainProbeStdout = ""
  const isPorcelain = behavior === "porcelain"
  // Pinned to the production dirty-tree probe shape at
  // delegation-observer.ts:817-819:
  // spawnSync("git", ["-C", wtPath, "status", "--porcelain"], ...).
  // Near-miss arg shapes fall through to success-empty.
  const isPorcelainProbe = (cmd, args) =>
    cmd === "git" &&
    Array.isArray(args) &&
    args.length === 4 &&
    args[0] === "-C" &&
    args[2] === "status" &&
    args[3] === "--porcelain"
  _mock.module("node:child_process", () => ({
    spawn: isPorcelain
      ? () => {
          throw new Error("spawn not mocked in porcelain mode (production uses spawnSync)")
        }
      : (cmd, args, opts) => {
          const listeners = {}
          const call = {
            cmd,
            args,
            opts,
            emitError: (err) => {
              for (const cb of listeners.error ?? []) cb(err)
            },
          }
          spawnCalls.push(call)
          return {
            on: (ev, cb) => {
              ;(listeners[ev] ??= []).push(cb)
            },
          }
        },
    spawnSync: (cmd, args, opts) => {
      if (isPorcelain) {
        spawnCalls.push({ cmd, args, opts })
        if (isPorcelainProbe(cmd, args)) {
          return { status: 0, stdout: porcelainProbeStdout, stderr: "" }
        }
        return { status: 0, stdout: "", stderr: "" }
      }
      throw new Error("spawnSync not mocked")
    },
  }))
  return {
    spawnCalls,
    setPorcelain: (v) => {
      porcelainProbeStdout = v
    },
    restore: () => {
      if (_mock?.module && _realChildProcess) _mock.module("node:child_process", () => _realChildProcess)
    },
  }
}
