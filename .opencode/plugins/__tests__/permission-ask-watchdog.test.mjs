/**
 * TDD RED suite: V2 permission-ask timeout watchdog
 * (campaign DIA-261112-exon, slice DIA-261119-ui01).
 *
 * Contract under test. Source of truth:
 *   .opencode/learnings/external-patterns/2026-12-04-opencode-232-plugin-v2-contract.md
 *   - The default export is the OBJECT { id, setup(ctx) }. A bare function
 *     fails the 2.3.2 loader schema, and the legacy `server` key is gone.
 *   - Events arrive via ctx.event.subscribe() as an async iterable of
 *     { type, data }. V1 `properties` nesting no longer exists.
 *   - Arm on permission.asked (data {sessionID, id}); disarm on
 *     permission.replied (data {sessionID, requestID, reply}); clear one
 *     session on session.deleted (data {sessionID}).
 *   - Expiry: await ctx.permission.list({ sessionID }) FIRST, and only when the
 *     ask is still listed await ctx.permission.reply({ sessionID, requestID,
 *     decision: "reject" }) with exactly those keys.
 *   - setup returns the cleanup that stops the event drain and clears the
 *     plugin-owned timers. setup re-runs on hot reload, so a second run must
 *     not inherit the first run's timers or drain.
 *   - ctx.permission absent or partial -> inert: setup resolves, no timers.
 *
 * Reconcile contract (F1, live defect on 2.3.2). The host clears nothing on
 * reload: setup re-runs, the prior cleanup drops every armed timer, and without
 * a reconcile step a still-pending ask is orphaned and hangs forever. Setup must
 * therefore walk ctx.session.list() -> ctx.permission.list({ sessionID }) and
 * settle what is still pending. `PermissionRequest` carries no creation
 * timestamp (`id, sessionID, action, resources, save?, metadata?, source?,
 * message?`), so the deadline cannot be recomputed - a reconciled ask is
 * rejected during reconcile, never re-armed for a fresh full threshold (that
 * would look healthy while silently extending the deadline on every reload).
 *
 * RED basis: ../permission-ask-watchdog.ts takes over the singleton and clears
 * the prior timers but never reconciles against the permission service, so the
 * reconcile cases below fail. The implementation is written by a different
 * coder instance (DIA-175).
 *
 * The timer threshold keeps the existing operator knob:
 * PERMISSION_STALL_TIMEOUT_MINUTES (default 5, non-positive/non-numeric off).
 * It is read at ARM time, so tests set it after import.
 *
 * RUN (bun in the dev container):
 *   cd .opencode/plugins && bun test __tests__/permission-ask-watchdog.test.mjs
 *
 * DIA-079: ASCII-only.
 */
import { test, expect, describe, beforeEach, afterEach, jest } from "bun:test"

import watchdog from "../permission-ask-watchdog.ts"

const THRESHOLD_ENV = "PERMISSION_STALL_TIMEOUT_MINUTES"
const ORIGINAL_THRESHOLD = process.env[THRESHOLD_ENV]

// bun runs test FILES in one shared process: never leak the threshold to a
// sibling suite.
afterEach(() => {
  jest.useRealTimers()
  if (ORIGINAL_THRESHOLD === undefined) delete process.env[THRESHOLD_ENV]
  else process.env[THRESHOLD_ENV] = ORIGINAL_THRESHOLD
})

beforeEach(() => {
  jest.useFakeTimers()
  // Unset = the 5-minute default; each test opts into a threshold explicitly.
  delete process.env[THRESHOLD_ENV]
})

// The expiry callback awaits list() then reply(); both settle as microtasks,
// so draining is enough - no real time passes under fake timers.
async function drainMicrotasks(times = 100) {
  for (let i = 0; i < times; i += 1) await Promise.resolve()
}

async function advance(ms) {
  jest.advanceTimersByTime(ms)
  await drainMicrotasks()
}

/**
 * Minimal pull-based AsyncIterable emulating ctx.event.subscribe(). `emit`
 * delivers to every live subscription; a subscription ends when its AbortSignal
 * fires or the consumer breaks out of `for await` (iterator.return).
 */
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
      const sub = { queue: [], waiter: null, done: false }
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
      for (const sub of subscriptions) {
        if (sub.done) continue
        if (sub.waiter) {
          const resolve = sub.waiter
          sub.waiter = null
          resolve({ done: false, value: event })
        } else {
          sub.queue.push(event)
        }
      }
    },
  }
}

/**
 * Fake V2 ctx. `options.permission`:
 *   undefined -> full list/reply recorder (default)
 *   null      -> no ctx.permission at all (V1 host / feature detection)
 *   object    -> that object verbatim (partial surface)
 *
 * `options.session` follows the same shape and defaults to a recorder over
 * `state.sessions` (initially empty). Setup-time reconcile walks that list, so
 * the surface is present by default; an EMPTY list keeps the pre-reconcile
 * cases inert without hiding the real ctx shape.
 */
function fakeCtx(options = {}) {
  const stream = createEventStream()
  const calls = []
  const sessionCalls = []
  const state = { pending: [], sessions: [] }
  const ctx = {
    location: { directory: "permission-ask-watchdog-fixture" },
    event: { subscribe: (subscribeOptions) => stream.subscribe(subscribeOptions) },
  }
  if (options.session !== null) {
    ctx.session = options.session ?? {
      // Real promise-client shape (client.d.ts: session.list -> SessionsResponse
      // = { data: SessionInfo[], cursor }); the session id lives on each item.
      list: async (args) => {
        sessionCalls.push({ op: "list", args })
        return { data: state.sessions, cursor: {} }
      },
    }
  }
  if (options.permission !== null) {
    ctx.permission = options.permission ?? {
      list: async (args) => {
        calls.push({ op: "list", args })
        return state.pending.filter((ask) => ask.sessionID === args?.sessionID)
      },
      reply: async (args) => {
        calls.push({ op: "reply", args })
        // Real V2 semantics: a reject clears every pending ask of the session.
        state.pending = state.pending.filter((ask) => ask.sessionID !== args?.sessionID)
      },
    }
  }
  return { ctx, stream, state, calls, sessionCalls }
}

// V2 bus events: payload nesting is event.data.X, and the top-level `id` is the
// EVENT id - not the permission id - so a wrong read shows up in the reply args.
function permissionAsked(sessionID, requestID) {
  return {
    id: `evt_asked_${requestID}`,
    type: "permission.asked",
    data: {
      sessionID,
      id: requestID,
      action: "bash",
      resources: ["git push"],
    },
  }
}

function permissionReplied(sessionID, requestID, reply = "once") {
  return {
    id: `evt_replied_${requestID}`,
    type: "permission.replied",
    data: { sessionID, requestID, reply },
  }
}

function sessionDeleted(sessionID) {
  return { id: `evt_deleted_${sessionID}`, type: "session.deleted", data: { sessionID } }
}

function pendingAsk(sessionID, requestID) {
  return { id: requestID, sessionID, action: "bash", resources: ["git push"] }
}

// Fails with the contract violation instead of an opaque TypeError, so every
// behavioural RED failure names the missing V2 shape.
async function startPlugin(ctx) {
  if (watchdog === null || typeof watchdog !== "object" || typeof watchdog.setup !== "function") {
    throw new Error(
      `V2 contract violation: default export must be { id, setup(ctx) }, got ${typeof watchdog}`
    )
  }
  return watchdog.setup(ctx)
}

/**
 * F1 fixture: run 1 arms one ask while no session is enumerable yet, then the
 * session becomes visible and setup runs a second time on the SAME ctx - the
 * host hot-reload sequence, where the ask is still pending across the reload.
 * Both runs share one ctx because a reload replaces the plugin, not the host's
 * services.
 */
async function reloadWithPendingAsk({ sessionID = "ses_wd_reload", requestID = "per_ask_R" } = {}) {
  const fixture = fakeCtx()
  fixture.state.pending = [pendingAsk(sessionID, requestID)]

  const firstCleanup = await startPlugin(fixture.ctx)
  fixture.stream.emit(permissionAsked(sessionID, requestID))
  await drainMicrotasks()
  // Still pending, and run 1 owns its timer until the reload takes it over.
  expect(fixture.calls).toEqual([])

  fixture.state.sessions = [{ id: sessionID }]
  const secondCleanup = await startPlugin(fixture.ctx)
  await drainMicrotasks()

  return { ...fixture, sessionID, requestID, firstCleanup, secondCleanup }
}

describe("DIA-261119-ui01: V2 permission-ask watchdog", () => {
  test("shape: default export is a { id, setup } plugin object, not callable, no V1 server key", () => {
    expect(typeof watchdog).toBe("object")
    expect(watchdog).not.toBeNull()
    expect(typeof watchdog.id).toBe("string")
    expect(typeof watchdog.setup).toBe("function")
    expect("server" in watchdog).toBe(false)
  })

  test("shape: id is a non-empty stable string", () => {
    expect(typeof watchdog.id).toBe("string")
    expect(watchdog.id.trim().length).toBeGreaterThan(0)
    // A plugin id with surrounding whitespace is not a valid stable key.
    expect(watchdog.id).toBe(watchdog.id.trim())
  })

  test("arm: permission.asked arms one timer from event.data.sessionID and event.data.id", async () => {
    process.env[THRESHOLD_ENV] = "1"
    const { ctx, stream, state, calls } = fakeCtx()
    state.pending = [pendingAsk("ses_wd_arm", "per_ask_A")]

    const cleanup = await startPlugin(ctx)
    expect(jest.getTimerCount()).toBe(0)

    stream.emit(permissionAsked("ses_wd_arm", "per_ask_A"))
    await drainMicrotasks()

    expect(jest.getTimerCount()).toBe(1)
    // Armed, not already settled: nothing is listed or replied before the
    // threshold elapses.
    expect(calls).toEqual([])
    if (typeof cleanup === "function") await cleanup()
  })

  test("disarm: permission.replied with the matching requestID clears the timer and prevents expiry", async () => {
    process.env[THRESHOLD_ENV] = "1"
    const { ctx, stream, state, calls } = fakeCtx()
    state.pending = [pendingAsk("ses_wd_disarm", "per_ask_A")]

    const cleanup = await startPlugin(ctx)
    stream.emit(permissionAsked("ses_wd_disarm", "per_ask_A"))
    await drainMicrotasks()
    expect(jest.getTimerCount()).toBe(1)

    stream.emit(permissionReplied("ses_wd_disarm", "per_ask_A"))
    await drainMicrotasks()
    // Cleared, not merely ignored at expiry.
    expect(jest.getTimerCount()).toBe(0)

    await advance(5 * 60_000)
    expect(calls).toEqual([])
    if (typeof cleanup === "function") await cleanup()
  })

  test("session clear: session.deleted clears only that session's timers", async () => {
    process.env[THRESHOLD_ENV] = "1"
    const { ctx, stream, state, calls } = fakeCtx()
    state.pending = [
      pendingAsk("ses_wd_del_A", "per_ask_A1"),
      pendingAsk("ses_wd_del_A", "per_ask_A2"),
      pendingAsk("ses_wd_del_B", "per_ask_B1"),
    ]

    const cleanup = await startPlugin(ctx)
    stream.emit(permissionAsked("ses_wd_del_A", "per_ask_A1"))
    stream.emit(permissionAsked("ses_wd_del_A", "per_ask_A2"))
    stream.emit(permissionAsked("ses_wd_del_B", "per_ask_B1"))
    await drainMicrotasks()
    expect(jest.getTimerCount()).toBe(3)

    stream.emit(sessionDeleted("ses_wd_del_A"))
    await drainMicrotasks()
    expect(jest.getTimerCount()).toBe(1)

    await advance(60_000)
    expect(calls).toEqual([
      { op: "list", args: { sessionID: "ses_wd_del_B" } },
      {
        op: "reply",
        args: { sessionID: "ses_wd_del_B", requestID: "per_ask_B1", decision: "reject" },
      },
    ])
    if (typeof cleanup === "function") await cleanup()
  })

  test("expiry: list({sessionID}) runs first, then reply({sessionID, requestID, decision}) exactly once", async () => {
    process.env[THRESHOLD_ENV] = "1"
    const { ctx, stream, state, calls } = fakeCtx()
    state.pending = [pendingAsk("ses_wd_expiry", "per_ask_A")]

    const cleanup = await startPlugin(ctx)
    stream.emit(permissionAsked("ses_wd_expiry", "per_ask_A"))
    await drainMicrotasks()
    expect(jest.getTimerCount()).toBe(1)

    await advance(59_000)
    expect(calls).toEqual([])

    await advance(1_000)
    expect(calls).toEqual([
      { op: "list", args: { sessionID: "ses_wd_expiry" } },
      {
        op: "reply",
        args: { sessionID: "ses_wd_expiry", requestID: "per_ask_A", decision: "reject" },
      },
    ])
    if (typeof cleanup === "function") await cleanup()
  })

  test("expiry no-op: when the ask is no longer listed, list runs but no reply is sent", async () => {
    process.env[THRESHOLD_ENV] = "1"
    const { ctx, stream, calls } = fakeCtx() // pending stays []
    const cleanup = await startPlugin(ctx)

    stream.emit(permissionAsked("ses_wd_gone", "per_ask_GONE"))
    await drainMicrotasks()
    expect(jest.getTimerCount()).toBe(1)

    await advance(60_000)
    expect(calls).toEqual([{ op: "list", args: { sessionID: "ses_wd_gone" } }])
    if (typeof cleanup === "function") await cleanup()
  })

  test("cleanup: the function returned by setup stops the drain and clears outstanding timers", async () => {
    process.env[THRESHOLD_ENV] = "1"
    const { ctx, stream, state, calls } = fakeCtx()
    state.pending = [
      pendingAsk("ses_wd_cleanup", "per_ask_A"),
      pendingAsk("ses_wd_cleanup", "per_ask_B"),
    ]

    const cleanup = await startPlugin(ctx)
    expect(typeof cleanup).toBe("function")
    stream.emit(permissionAsked("ses_wd_cleanup", "per_ask_A"))
    stream.emit(permissionAsked("ses_wd_cleanup", "per_ask_B"))
    await drainMicrotasks()
    expect(jest.getTimerCount()).toBe(2)

    await cleanup()
    expect(jest.getTimerCount()).toBe(0)

    // Drain stopped: a later event must not be handled or re-arm a timer.
    stream.emit(permissionAsked("ses_wd_cleanup", "per_ask_C"))
    await drainMicrotasks()
    expect(jest.getTimerCount()).toBe(0)

    await advance(10 * 60_000)
    expect(calls).toEqual([])
  })

  test("re-run safety: a second setup leaves none of the first run's timers or drain active", async () => {
    process.env[THRESHOLD_ENV] = "1"
    const first = fakeCtx()
    first.state.pending = [pendingAsk("ses_wd_first", "per_ask_first")]

    await startPlugin(first.ctx)
    first.stream.emit(permissionAsked("ses_wd_first", "per_ask_first"))
    await drainMicrotasks()
    expect(jest.getTimerCount()).toBe(1)

    // Hot reload: setup runs again, without the host having called run 1's
    // cleanup first.
    const second = fakeCtx()
    second.state.pending = [pendingAsk("ses_wd_second", "per_ask_second")]
    const secondCleanup = await startPlugin(second.ctx)
    expect(jest.getTimerCount()).toBe(0)

    // The first run's drain must be stopped too, or the next event re-arms it.
    first.stream.emit(permissionAsked("ses_wd_first", "per_ask_late"))
    await drainMicrotasks()
    expect(jest.getTimerCount()).toBe(0)

    second.stream.emit(permissionAsked("ses_wd_second", "per_ask_second"))
    await drainMicrotasks()
    expect(jest.getTimerCount()).toBe(1)

    await advance(60_000)
    expect(second.calls).toEqual([
      { op: "list", args: { sessionID: "ses_wd_second" } },
      {
        op: "reply",
        args: { sessionID: "ses_wd_second", requestID: "per_ask_second", decision: "reject" },
      },
    ])
    expect(first.calls).toEqual([])
    if (typeof secondCleanup === "function") await secondCleanup()
  })

  test("feature detection: absent or partial ctx.permission is inert and setup still resolves", async () => {
    process.env[THRESHOLD_ENV] = "1"
    const variants = [
      { label: "absent", permission: null },
      { label: "list only", permission: { list: async () => [] } },
      { label: "reply only", permission: { reply: async () => {} } },
    ]

    for (const variant of variants) {
      const { ctx, stream, calls } = fakeCtx({ permission: variant.permission })
      const cleanup = await startPlugin(ctx) // must not throw
      expect(jest.getTimerCount(), variant.label).toBe(0)

      stream.emit(permissionAsked("ses_wd_inert", "per_ask_A"))
      await drainMicrotasks()
      expect(jest.getTimerCount(), variant.label).toBe(0)

      await advance(10 * 60_000)
      expect(calls, variant.label).toEqual([])
      if (typeof cleanup === "function") await cleanup()
    }
  })

  // Retained V1-suite coverage that still holds under V2.

  test("one reject per session: two pending asks produce a single reply", async () => {
    process.env[THRESHOLD_ENV] = "1"
    const { ctx, stream, state, calls } = fakeCtx()
    state.pending = [
      pendingAsk("ses_wd_multi", "per_ask_A"),
      pendingAsk("ses_wd_multi", "per_ask_B"),
    ]

    const cleanup = await startPlugin(ctx)
    stream.emit(permissionAsked("ses_wd_multi", "per_ask_A"))
    stream.emit(permissionAsked("ses_wd_multi", "per_ask_B"))
    await drainMicrotasks()

    // Both timers come due together. Whichever fires first rejects the whole
    // session, so the sibling must stay silent.
    await advance(60_000)
    await advance(60_000)

    const replies = calls.filter((call) => call.op === "reply")
    expect(replies).toHaveLength(1)
    expect(replies[0].args.sessionID).toBe("ses_wd_multi")
    expect(replies[0].args.decision).toBe("reject")
    if (typeof cleanup === "function") await cleanup()
  })

  test("disabled threshold (0, empty, negative, non-numeric) arms no timer", async () => {
    for (const value of ["0", "", "-3", "abc"]) {
      process.env[THRESHOLD_ENV] = value
      const { ctx, stream, state, calls } = fakeCtx()
      state.pending = [pendingAsk("ses_wd_off", "per_ask_A")]

      const cleanup = await startPlugin(ctx)
      stream.emit(permissionAsked("ses_wd_off", "per_ask_A"))
      await drainMicrotasks()
      const label = `threshold ${JSON.stringify(value)}`
      expect(jest.getTimerCount(), label).toBe(0)

      await advance(10 * 60_000)
      expect(calls, label).toEqual([])
      if (typeof cleanup === "function") await cleanup()
    }
  })

  test("default threshold is 5 minutes when the env is unset", async () => {
    const { ctx, stream, state, calls } = fakeCtx()
    state.pending = [pendingAsk("ses_wd_default", "per_ask_A")]

    const cleanup = await startPlugin(ctx)
    stream.emit(permissionAsked("ses_wd_default", "per_ask_A"))
    await drainMicrotasks()
    expect(jest.getTimerCount()).toBe(1)

    await advance(4 * 60_000 + 59_000)
    expect(calls).toEqual([])

    await advance(1_000)
    expect(calls).toHaveLength(2)
    expect(calls[0].op).toBe("list")
    expect(calls[1].op).toBe("reply")
    expect(calls[1].args.decision).toBe("reject")
    if (typeof cleanup === "function") await cleanup()
  })

  describe("reconcile across hot reload (F1)", () => {
    test("A: a still-pending ask is reconciled on the second setup and still gets rejected", async () => {
      process.env[THRESHOLD_ENV] = "1"
      const run = await reloadWithPendingAsk({ sessionID: "ses_wd_rec", requestID: "per_ask_A" })

      // Run 1's timer died with its cleanup, so reconcile is the only path left
      // that can settle the ask. Allow at most one threshold of grace from the
      // reload: never a hang.
      await advance(60_000)

      const replies = run.calls.filter((call) => call.op === "reply")
      expect(replies).toHaveLength(1)
      expect(replies[0].args).toEqual({
        sessionID: "ses_wd_rec",
        requestID: "per_ask_A",
        decision: "reject",
      })
      // list-before-reply: the ask is re-checked against the service, not
      // rejected from remembered state.
      expect(run.calls[0]).toEqual({ op: "list", args: { sessionID: "ses_wd_rec" } })

      // Settled once. A surviving timer would fire a second reject.
      await advance(5 * 60_000)
      expect(run.calls.filter((call) => call.op === "reply")).toHaveLength(1)
      if (typeof run.secondCleanup === "function") await run.secondCleanup()
    })

    test("B: reconcile never extends the deadline - the pending ask is rejected with zero fake time", async () => {
      process.env[THRESHOLD_ENV] = "1"
      const run = await reloadWithPendingAsk({
        sessionID: "ses_wd_noextend",
        requestID: "per_ask_OLD",
      })

      // No advance() on purpose: reconciliation is part of setup, so the reply
      // must already exist when setup resolves. A fresh full-threshold timer
      // instead would pass a naive "it expires eventually" check while moving
      // the deadline out by a threshold on every reload.
      const replies = run.calls.filter((call) => call.op === "reply")
      expect(replies).toHaveLength(1)
      expect(replies[0].args).toEqual({
        sessionID: "ses_wd_noextend",
        requestID: "per_ask_OLD",
        decision: "reject",
      })
      expect(jest.getTimerCount()).toBe(0)
      if (typeof run.secondCleanup === "function") await run.secondCleanup()
    })

    test("C: reconcile enumerates sessions and lists permissions per session", async () => {
      process.env[THRESHOLD_ENV] = "1"
      const fixture = fakeCtx()
      fixture.state.pending = [pendingAsk("ses_wd_rec_a", "per_ask_A")]

      await startPlugin(fixture.ctx)
      // Sessions are only enumerable on the second setup: without a walk, the
      // pending ask is invisible.
      fixture.state.sessions = [{ id: "ses_wd_rec_a" }, { id: "ses_wd_rec_b" }]
      const cleanup = await startPlugin(fixture.ctx)
      await drainMicrotasks()

      expect(fixture.sessionCalls.length).toBeGreaterThanOrEqual(1)
      const listedSessions = fixture.calls
        .filter((call) => call.op === "list")
        .map((call) => call.args.sessionID)
      expect(listedSessions.sort()).toEqual(["ses_wd_rec_a", "ses_wd_rec_b"])

      // Discovery feeds the reply: only the session that is actually pending.
      const replies = fixture.calls.filter((call) => call.op === "reply")
      expect(replies).toHaveLength(1)
      expect(replies[0].args.sessionID).toBe("ses_wd_rec_a")
      if (typeof cleanup === "function") await cleanup()
    })

    test("D: disabled threshold makes reconcile inert (and the enabled control rejects)", async () => {
      for (const value of ["0", "", "-3", "abc"]) {
        process.env[THRESHOLD_ENV] = value
        const run = await reloadWithPendingAsk({
          sessionID: "ses_wd_off_reload",
          requestID: "per_ask_OFF",
        })
        const label = `threshold ${JSON.stringify(value)}`
        expect(jest.getTimerCount(), label).toBe(0)
        await advance(10 * 60_000)
        expect(run.calls, label).toEqual([])
        if (typeof run.secondCleanup === "function") await run.secondCleanup()
      }

      // Positive control: the same fixture rejects once the threshold is live,
      // so the silence above proves the guard instead of an inert plugin.
      process.env[THRESHOLD_ENV] = "1"
      const enabled = await reloadWithPendingAsk({
        sessionID: "ses_wd_on_reload",
        requestID: "per_ask_ON",
      })
      await drainMicrotasks()
      expect(enabled.calls.filter((call) => call.op === "reply")).toHaveLength(1)
      if (typeof enabled.secondCleanup === "function") await enabled.secondCleanup()
    })

    test("E: a throwing permission.list during reconcile is fail-soft - setup resolves and the drain survives", async () => {
      process.env[THRESHOLD_ENV] = "1"
      const fixture = fakeCtx()
      fixture.state.pending = [pendingAsk("ses_wd_soft", "per_ask_A")]
      await startPlugin(fixture.ctx)

      // The host service errors once, exactly during reconcile.
      const recordingList = fixture.ctx.permission.list
      let listAttempts = 0
      fixture.ctx.permission.list = async (args) => {
        listAttempts += 1
        if (listAttempts === 1) throw new Error("transient permission.list failure")
        return recordingList(args)
      }
      fixture.state.sessions = [{ id: "ses_wd_soft" }]

      const cleanup = await startPlugin(fixture.ctx) // must not reject
      await drainMicrotasks()
      expect(listAttempts).toBeGreaterThanOrEqual(1) // reconcile really ran
      expect(fixture.calls.filter((call) => call.op === "reply")).toHaveLength(0)

      // The drain survived the reconcile failure: a later ask arms and expires.
      fixture.state.pending = [...fixture.state.pending, pendingAsk("ses_wd_soft", "per_ask_B")]
      fixture.stream.emit(permissionAsked("ses_wd_soft", "per_ask_B"))
      await drainMicrotasks()
      expect(jest.getTimerCount()).toBe(1)

      await advance(60_000)
      const replies = fixture.calls.filter((call) => call.op === "reply")
      expect(replies).toHaveLength(1)
      expect(replies[0].args.sessionID).toBe("ses_wd_soft")
      expect(replies[0].args.requestID).toBe("per_ask_B")
      if (typeof cleanup === "function") await cleanup()
    })
  })
})
