/**
 * permission-ask timeout watchdog - OpenCode 2.3.2 V2 plugin (ADR 16:171,
 * campaign DIA-261112-exon / slice DIA-261119-ui01).
 *
 * ADR 16 keeps exactly one piece of the V1 needs-input observer: the ask
 * timeout. V2 has no native ask expiry (a pending ask lives until it is
 * replied to), so an unattended ask would hang its session forever.
 *
 * Contract (.opencode/learnings/external-patterns/2026-12-04-opencode-232-plugin-v2-contract.md):
 * the default export is `{ id, setup }` (a bare factory fails the 2.3.2 loader
 * schema and `server` is not a key it knows); events arrive from
 * `ctx.event.subscribe` with payloads nested under `data` (V1 used
 * `properties`); setup returns the cleanup for plugin-OWNED resources - the
 * timers and the background event drain.
 *
 * RELOAD GAP: a hot reload drops the prior run's timers, and a
 * PermissionRequest carries no timestamp, so a deadline cannot be recomputed.
 * Setup therefore reconciles asks that are still pending by rejecting them
 * immediately; re-arming would silently extend the deadline (reconcile()).
 *
 * Reply contract (docs-build-plugins-server.md:615-621): a pending item carries
 * `id`, the reply call wants `requestID`. `reject` resolves that ask AND every
 * other pending ask of the session (docs-permissions.md:225), so expiry is a
 * session-wide action, never a per-ask reply loop.
 */
import type { Plugin } from "@opencode/plugin"

const DEFAULT_MINUTES = 5

// The three fields this plugin reads from the bus payloads. Declaring them
// structurally keeps the switch narrow: the real union is ~90 event members.
type WatchEvent = {
  type?: string
  data?: { sessionID?: unknown; id?: unknown; requestID?: unknown }
}

type Cleanup = () => Promise<void>

function thresholdMs(): number {
  const raw = process.env.PERMISSION_STALL_TIMEOUT_MINUTES
  // Read at ARM time (operator-tunable per session, never cached at load).
  // Unset = 5-minute default; 0, empty, negative or non-numeric = disabled
  // (Number("") is 0; NaN covers the rest).
  if (raw === undefined) return DEFAULT_MINUTES * 60_000
  const minutes = Number(raw)
  return Number.isFinite(minutes) && minutes > 0 ? minutes * 60_000 : 0
}

// 2.3.2 hot-reloads by re-running setup without awaiting the prior cleanup, so
// the live run's cleanup handle lives on globalThis (DIA-260821-5r03 pattern)
// and each setup takes it over before arming anything.
const RUN_KEY = Symbol.for("opencode.permission-ask-watchdog")
const runStore = globalThis as unknown as Record<symbol, Cleanup | undefined>

async function setup(context: Plugin.Context): Promise<Cleanup> {
  const prior = runStore[RUN_KEY]
  runStore[RUN_KEY] = undefined
  if (prior !== undefined) {
    try {
      await prior()
    } catch {
      // A dead run must never block its replacement.
    }
  }

  const permission = context.permission
  // Feature detection is a conjunction: a V1 host (or a partial surface) must
  // leave the plugin inert rather than half-armed.
  if (typeof permission?.list !== "function" || typeof permission?.reply !== "function") {
    return async () => {}
  }
  const { list, reply } = permission

  // `${sessionID}:${askID}` -> timer plus the owning session, so session-wide
  // clearing never depends on ":" not appearing inside an id.
  const timers = new Map<string, { sessionID: string; timer: ReturnType<typeof setTimeout> }>()
  // Sessions with an expiry in flight: sibling asks of one session can come
  // due in the same tick, and only the first may reject.
  const settling = new Set<string>()
  let stopped = false

  function clearAsk(sessionID: string, askID: string): void {
    const key = `${sessionID}:${askID}`
    const entry = timers.get(key)
    if (entry === undefined) return
    clearTimeout(entry.timer)
    timers.delete(key)
  }

  function clearSession(sessionID: string): void {
    for (const [key, entry] of timers) {
      if (entry.sessionID !== sessionID) continue
      clearTimeout(entry.timer)
      timers.delete(key)
    }
  }

  async function expire(sessionID: string, askID: string): Promise<void> {
    clearAsk(sessionID, askID)
    if (stopped || settling.has(sessionID)) return
    settling.add(sessionID)
    try {
      const pending = await list({ sessionID })
      const ask = Array.isArray(pending) ? pending.find((entry) => entry?.id === askID) : undefined
      // Gone from the pending list = already answered or rejected.
      if (ask === undefined) return
      await reply({ sessionID, requestID: askID, decision: "reject" })
      // One reject resolves the whole session: sibling timers must stay silent.
      clearSession(sessionID)
    } finally {
      settling.delete(sessionID)
    }
  }

  function arm(sessionID: string, askID: string): void {
    const delayMs = thresholdMs()
    if (delayMs <= 0) return
    const key = `${sessionID}:${askID}`
    if (timers.has(key)) return
    const timer = setTimeout(() => {
      void expire(sessionID, askID).catch((error: unknown) => {
        // Fail-soft: a watchdog must never take the host down on an SDK error.
        console.warn(`[permission-ask-watchdog] expiry failed for ${sessionID}: ${error instanceof Error ? error.message : String(error)}`)
      })
    }, delayMs)
    timers.set(key, { sessionID, timer })
  }

  // 2.3.2 emits only these three names: the V1 dotted aliases and
  // `permission.rejected` are gone, so there is nothing left to switch on.
  function handle(event: WatchEvent): void {
    const data = event?.data
    const sessionID = data?.sessionID
    if (typeof sessionID !== "string" || !sessionID) return
    if (event.type === "permission.asked") {
      const askID = data?.id
      if (typeof askID === "string" && askID) arm(sessionID, askID)
      return
    }
    if (event.type === "permission.replied") {
      const askID = data?.requestID
      if (typeof askID === "string" && askID) clearAsk(sessionID, askID)
      return
    }
    if (event.type === "session.deleted") clearSession(sessionID)
  }

  // Reconcile a reload: the prior run's timers are gone and an ask carries no
  // timestamp, so the only correct recovery is an immediate reject. Never arm
  // here - a fresh timer would pass for healthy while pushing the deadline out
  // by a threshold on every reload.
  async function rejectReconciled(sessionID: string, askID: string): Promise<void> {
    if (stopped || settling.has(sessionID)) return
    settling.add(sessionID)
    try {
      await reply({ sessionID, requestID: askID, decision: "reject" })
      // One reject resolves the whole session: later asks of this session were
      // settled by it, so the pass must not reply to them again.
      clearSession(sessionID)
    } finally {
      settling.delete(sessionID)
    }
  }

  async function reconcileSession(sessionID: string): Promise<void> {
    try {
      const pending = await list({ sessionID })
      // list() is already session-filtered and a reject clears the whole
      // session, so the first pending ask settles this session's pass.
      const ask = Array.isArray(pending) ? pending[0] : undefined
      if (ask === undefined) return
      await rejectReconciled(sessionID, ask.id)
    } catch (error) {
      // Fail-soft: one unreachable session must not starve the other sessions.
      console.warn(`[permission-ask-watchdog] reconcile failed for ${sessionID}: ${error instanceof Error ? error.message : String(error)}`)
    }
  }

  async function reconcile(): Promise<void> {
    if (thresholdMs() <= 0) return
    // Session enumeration is an independent host surface from permission; a
    // host may expose the permission API without it, in which case reload
    // recovery is skipped rather than half-done.
    if (typeof context.session?.list !== "function") return
    try {
      const sessions = await context.session.list()
      for (const session of sessions?.data ?? []) {
        if (stopped) return
        const sessionID = session?.id
        if (typeof sessionID !== "string" || !sessionID) continue
        await reconcileSession(sessionID)
      }
    } catch (error) {
      console.warn(`[permission-ask-watchdog] reconcile walk failed: ${error instanceof Error ? error.message : String(error)}`)
    }
  }

  // The drain is background work: setup must resolve, so it is never awaited
  // here. `stop` plus the cleanup's iterator.return() ends it on reload.
  const iterator = context.event
    .subscribe({ types: ["permission.asked", "permission.replied", "session.deleted"] })
    [Symbol.asyncIterator]()
  void (async () => {
    try {
      while (!stopped) {
        const next = await iterator.next()
        // A pending next() resolves with `done` when cleanup returns the
        // iterator; re-check the flag for iterators that resolve with a value.
        if (stopped || next.done) return
        handle(next.value)
      }
    } catch (error) {
      // Fail-soft: a broken stream must not surface as an unhandled rejection.
      if (!stopped) {
        console.warn(`[permission-ask-watchdog] event drain failed: ${error instanceof Error ? error.message : String(error)}`)
      }
    }
  })()

  let closed = false
  const cleanup: Cleanup = async () => {
    if (closed) return
    closed = true
    stopped = true
    try {
      await iterator.return?.()
    } catch {
      // The drain may already have finished; nothing left to unwind.
    }
    for (const { timer } of timers.values()) clearTimeout(timer)
    timers.clear()
    settling.clear()
    // Only the live run may clear the handle: an overtaken run's cleanup must
    // not wipe its replacement.
    if (runStore[RUN_KEY] === cleanup) runStore[RUN_KEY] = undefined
  }
  runStore[RUN_KEY] = cleanup
  // Awaited so a reload's reconcile is deterministic: once setup resolves, any
  // ask that survived the prior run has been rejected. The drain above is
  // already live, so new asks during the walk are armed normally.
  await reconcile()
  return cleanup
}

const permissionAskWatchdog = {
  id: "permission-ask-watchdog",
  setup,
} satisfies Plugin.Plugin

export default permissionAskWatchdog
