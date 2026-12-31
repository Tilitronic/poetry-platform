/**
 * formatter seam — SRP extraction (Slice 6, DIA-260902-eqgg).
 *
 * Source of truth: .opencode/plugins/delegation-observer.ts
 * Move VERBATIM — no behavior change. Constants, isFormatterIgnoredPath,
 * extractPatchPaths, and runEditTimeFormatter logic are copied verbatim
 * from the monolith's DIA-105 formatter section.
 *
 * DI contract: lib is pure/DI'd — spawnSync and FS probes are injected.
 * Caller (shell) and tests inject fakes; lib never imports child_process.
 */

import { existsSync as realExistsSync, statSync as realStatSync } from "node:fs"
import { extname, isAbsolute, relative, resolve } from "node:path"
// Type-only: erased at load, so this lib stays child_process-free at runtime
// while FormatterDeps.spawnSync keeps node's own signature (no caller cast).
import type { spawnSync as nodeSpawnSync } from "node:child_process"
import { errorMessage } from "./errors.ts"
import { defaultHarnessConfig, loadHarnessConfig } from "./harness.ts"

// ── D2 constants — verbatim values ──────────────────────────────────────────

export const FORMATTER_MAX_BYTES = 1024 * 1024 // 1 MiB — bigger = generated/binary
export const FORMATTER_TIMEOUT_MS = 30_000 // prettier on one file is <1s; 30s is generous
export const FORMATTER_EXTENSIONS = new Set([
  ".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs", ".vue",
  ".css", ".scss", ".html", ".md", ".json", ".jsonc", ".yaml", ".yml",
])
// Default-shaped ignore prefixes for importers/tests. Runtime path checks
// call formatterIgnorePrefixesFor(workspaceRoot) so a live manifest
// (HARNESS_MANIFEST or <workspaceRoot>/.harness.yaml) can change the dirs.
const DEFAULT_HARNESS_PATHS = defaultHarnessConfig()
export const FORMATTER_IGNORE_PREFIXES = [
  `${DEFAULT_HARNESS_PATHS.paths.runtime_dir}/session/`,
  `${DEFAULT_HARNESS_PATHS.paths.knowledge_dir}/`,
  `${DEFAULT_HARNESS_PATHS.tickets.dir}/`,
  "openspec/changes/archive/",
]

function trimSlashes(value: string): string {
  return value.replace(/\/+$/, "")
}

/** Live ignore prefixes derived from the manifest for `workspaceRoot`. */
export function formatterIgnorePrefixesFor(workspaceRoot: string): string[] {
  const config = loadHarnessConfig(workspaceRoot)
  return [
    `${trimSlashes(config.paths.runtime_dir)}/session/`,
    `${trimSlashes(config.paths.knowledge_dir)}/`,
    `${trimSlashes(config.tickets.dir)}/`,
    "openspec/changes/archive/",
  ]
}

// ── isFormatterIgnoredPath — verbatim ───────────────────────────────────────

/**
 * True when `filePath` (absolute or relative) is under a no-format prefix.
 * Resolves against `workspaceRoot` (caller passes workspace directory).
 * Verbatim from delegation-observer.ts.
 */
export function isFormatterIgnoredPath(
  filePath: string,
  workspaceRoot: string = process.cwd()
): boolean {
  const absolute = isAbsolute(filePath)
    ? filePath
    : resolve(workspaceRoot, filePath)
  const rel = relative(workspaceRoot, absolute)
  return formatterIgnorePrefixesFor(workspaceRoot).some(
    (prefix) => rel === prefix.slice(0, -1) || rel.startsWith(prefix)
  )
}

// ── extractPatchPaths — verbatim ────────────────────────────────────────────

/**
 * Extract EVERY touched path from a `patch` payload.
 * Verbatim from delegation-observer.ts (7 markers, deduped via !includes).
 */
export function extractPatchPaths(patchText: string): string[] {
  const paths: string[] = []
  for (const line of patchText.split(/\r?\n/)) {
    const indexMatch = /^Index:\s*(\S+)/i.exec(line)
    const diffMatch = /^diff\s+--git\s+a\/\S+\s+b\/(\S+)/.exec(line)
    const plusPlusMatch = /^\+\+\+\s+b\/(\S+)/.exec(line)
    const addFileMatch = /^\*\*\*\s+Add File:\s*(.+)/.exec(line)
    const updateFileMatch = /^\*\*\*\s+Update File:\s*(.+)/.exec(line)
    const deleteFileMatch = /^\*\*\*\s+Delete File:\s*(.+)/.exec(line)
    const moveToMatch = /^\*\*\*\s+Move to:\s*(.+)/.exec(line)
    const matchedPath =
      indexMatch?.[1] ??
      diffMatch?.[1] ??
      plusPlusMatch?.[1] ??
      addFileMatch?.[1]?.trim() ??
      updateFileMatch?.[1]?.trim() ??
      deleteFileMatch?.[1]?.trim() ??
      moveToMatch?.[1]?.trim()
    if (matchedPath && !paths.includes(matchedPath)) paths.push(matchedPath)
  }
  return paths
}

// ── runEditTimeFormatter — verbatim logic, DI'd ─────────────────────────────

export interface FormatterDeps {
  /** Injected child_process.spawnSync (type-only import keeps the lib runtime-pure). */
  spawnSync: typeof nodeSpawnSync
  existsSync?: (p: string) => boolean
  statSync?: (p: string) => { size: number }
  workspaceRoot: string
  cwd?: string
}

export interface FormatterInput {
  tool: string
  args?: unknown
}

export interface FormatterResult {
  formatted: string[]
  skipped: string[]
  warnNote?: string
  results: Array<{ file: string; ok: boolean; warnNote?: string }>
}

/**
 * DI'd edit-time formatter. Mirrors delegation-observer.ts runEditTimeFormatter
 * steps 1-6 verbatim, but instead of writing registry rows it returns a
 * structured result. Never throws — fail-soft contract: spawn throw / non-zero
 * exit / result.error all produce warnNote per file and collective warnNote.
 */
export function runEditTimeFormatter(
  input: FormatterInput,
  deps: FormatterDeps
): FormatterResult {
  const formatted: string[] = []
  const skipped: string[] = []
  const results: Array<{ file: string; ok: boolean; warnNote?: string }> = []
  const warnNotes: string[] = []

  // Never throw — outer guard for any unexpected error
  try {
    const workspaceRoot = deps.cwd ?? deps.workspaceRoot
    if (!workspaceRoot) {
      return { formatted, skipped, results }
    }

    const existsSyncFn = deps.existsSync ?? realExistsSync
    const statSyncFn = deps.statSync ?? realStatSync
    const spawnSyncFn = deps.spawnSync

    const args = (input.args ?? {}) as Record<string, unknown>

    // Step 1 - resolve touched paths from the live 2.3.2 ids and arg keys
    // (edit/write -> path, patch -> patchText).
    let touchedPaths: string[] = []
    if (input.tool === "edit" || input.tool === "write") {
      const editedPath =
        typeof args.path === "string" && args.path ? args.path : undefined
      if (editedPath) touchedPaths = [editedPath]
    } else if (input.tool === "patch") {
      touchedPaths = extractPatchPaths(
        typeof args.patchText === "string" ? args.patchText : ""
      )
    }
    if (touchedPaths.length === 0) return { formatted, skipped, results }

    for (const rawPath of touchedPaths) {
      const absPath = isAbsolute(rawPath)
        ? rawPath
        : resolve(workspaceRoot, rawPath)
      const relPath = relative(workspaceRoot, absPath)

      // Step 2 — ignore set (silent)
      if (isFormatterIgnoredPath(absPath, workspaceRoot)) {
        skipped.push(relPath)
        continue
      }

      // Step 3 — extension allow-list (silent)
      if (!FORMATTER_EXTENSIONS.has(extname(absPath).toLowerCase())) {
        skipped.push(relPath)
        continue
      }

      // Step 4 — perf guard: missing or too large
      try {
        if (!existsSyncFn(absPath)) {
          skipped.push(relPath)
          continue
        }
        if (statSyncFn(absPath).size > FORMATTER_MAX_BYTES) {
          skipped.push(relPath)
          continue
        }
      } catch {
        skipped.push(relPath)
        continue
      }

      // Step 5-6 — deterministic formatter invocation
      let result: ReturnType<typeof nodeSpawnSync>
      try {
        result = spawnSyncFn(
          "npx",
          ["--no-install", "prettier", "--write", absPath],
          {
            cwd: workspaceRoot,
            encoding: "utf-8",
            timeout: FORMATTER_TIMEOUT_MS,
          }
        )
      } catch (err) {
        const note = `prettier spawn failed: ${errorMessage(err)}`
        warnNotes.push(note)
        results.push({ file: relPath, ok: false, warnNote: note })
        continue
      }

      if ((result as { error?: unknown }).error || result.status !== 0) {
        // errorMessage is total for a non-nullish value, so there is no
        // fallback text to add here; String() only feeds the string[] sink.
        const why = (result as { error?: unknown }).error
          ? String(errorMessage((result as { error: unknown }).error))
          : `prettier exit ${result.status}${result.signal ? ` (${result.signal})` : ""}`
        warnNotes.push(why)
        results.push({ file: relPath, ok: false, warnNote: why })
        continue
      }

      formatted.push(relPath)
      results.push({ file: relPath, ok: true })
    }
  } catch (err) {
    // Absolute never-throw guarantee — surface as collective warnNote
    const note = String(errorMessage(err))
    warnNotes.push(note)
  }

  const out: FormatterResult = { formatted, skipped, results }
  if (warnNotes.length > 0) out.warnNote = warnNotes.join("; ")
  return out
}

// ── DI factory ──────────────────────────────────────────────────────────────

/**
 * Factory DI seam — captures deps so callers can use single-arg runEditTimeFormatter.
 * Exposes constants and pure helpers alongside the bound formatter.
 */
export function createFormatter(deps: FormatterDeps) {
  const workspaceRoot = deps.cwd ?? deps.workspaceRoot
  return {
    FORMATTER_MAX_BYTES,
    FORMATTER_TIMEOUT_MS,
    FORMATTER_EXTENSIONS,
    FORMATTER_IGNORE_PREFIXES,
    isFormatterIgnoredPath: (filePath: string, wsRoot?: string) =>
      isFormatterIgnoredPath(filePath, wsRoot ?? workspaceRoot),
    extractPatchPaths,
    runEditTimeFormatter: (input: FormatterInput) =>
      runEditTimeFormatter(input, deps),
  }
}

// Default export for factory probe flexibility
