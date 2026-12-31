/**
 * Plugin-local shared harness manifest loader contract (DIA-261231-1x6m).
 *
 * Production module under test: .opencode/plugins/lib/harness.ts
 * Required surface: loadHarnessConfig(baseDir) returning at least
 *   { tickets: { prefix, dir }, paths: { runtime_dir, product_globs, harness_globs } }
 * plus the other merged .harness.yaml keys.
 *
 * Pinned properties:
 *   1. reads <baseDir>/.harness.yaml custom values
 *   2. HARNESS_MANIFEST override (absolute and baseDir-relative)
 *   3. clean fallback defaults when absent + partial-manifest tolerance
 *   4. mtimeMs-keyed cache per resolved path
 *   5. zero child_process / spawn / exec usage in the module source
 *   6. end-to-end ticket gate + bash write gate use manifest prefix/dir
 *
 * Hermetic: every fixture lives in a fresh mkdtemp workspace; the real repo
 * manifest and ticket ledger are never touched.
 *
 * DIA-079: ASCII-only file.
 */
import { test, expect, afterEach } from "bun:test"
import {
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  utimesSync,
  writeFileSync,
} from "node:fs"
import { tmpdir } from "node:os"
import { join, resolve } from "node:path"
import { fileURLToPath } from "node:url"
import { createTempWorkspace, createHarness } from "./helpers/plugin-harness.mjs"

const HERE = fileURLToPath(new URL(".", import.meta.url))
const HARNESS_MODULE_PATH = resolve(HERE, "../lib/harness.ts")
const HARNESS_MODULE_URL = new URL("../lib/harness.ts", import.meta.url).href

const savedManifestEnv = process.env.HARNESS_MANIFEST
const cleanups = []

afterEach(() => {
  if (savedManifestEnv === undefined) delete process.env.HARNESS_MANIFEST
  else process.env.HARNESS_MANIFEST = savedManifestEnv
  while (cleanups.length) {
    const fn = cleanups.pop()
    try {
      fn()
    } catch (err) {
      console.error(`[cleanup] failed: ${err?.message ?? err}`)
    }
  }
})

function makeTempDir(prefix) {
  const dir = mkdtempSync(join(tmpdir(), prefix))
  cleanups.push(() => rmSync(dir, { recursive: true, force: true }))
  return dir
}

function completeManifest({
  prefix = "DIA",
  dir = "docs/dev-infra-audit/tickets",
  runtime = ".opencode",
  productGlobs = ["apps/*", "packages/*"],
  harnessGlobs = ["scripts/**"],
  projectName = "sample-project",
} = {}) {
  const productLines = productGlobs.map((glob) => `    - ${glob}`).join("\n")
  const harnessLines = harnessGlobs.map((glob) => `    - ${glob}`).join("\n")
  return `schema_version: 1
project:
  name: ${projectName}
  default_branch: main
  container:
    service: dev
    name: sample-dev
    workdir: /workspace
tickets:
  prefix: ${prefix}
  dir: ${dir}
  readme: ${dir}/README.md
paths:
  runtime_dir: ${runtime}
  changelog: ${runtime}/CHANGELOG.yaml
  memory_dir: ${runtime}/memory
  knowledge_dir: knowledge
  product_globs:
${productLines}
  harness_globs:
${harnessLines}
commands:
  format_check: echo format
  verify_fast: echo verify
  test_config: echo config
  test_shell: echo shell
`
}

test("loadHarnessConfig reads custom values from baseDir/.harness.yaml", async () => {
  const { loadHarnessConfig } = await import(HARNESS_MODULE_URL)
  const baseDir = makeTempDir("harness-plugin-read-")
  writeFileSync(
    join(baseDir, ".harness.yaml"),
    completeManifest({
      prefix: "APR",
      dir: "docs/apr-tickets",
      runtime: ".apr-runtime",
      productGlobs: ["products/*", "shared/*"],
      harnessGlobs: ["tools/**", "hooks/**"],
      projectName: "apr-project",
    })
  )
  delete process.env.HARNESS_MANIFEST

  const config = loadHarnessConfig(baseDir)

  expect(config.tickets.prefix).toBe("APR")
  expect(config.tickets.dir).toBe("docs/apr-tickets")
  expect(config.paths.runtime_dir).toBe(".apr-runtime")
  expect(config.paths.product_globs).toEqual(["products/*", "shared/*"])
  expect(config.paths.harness_globs).toEqual(["tools/**", "hooks/**"])
  expect(config.project.name).toBe("apr-project")
  expect(config.commands.format_check).toBe("echo format")
})

test("HARNESS_MANIFEST override works for absolute and baseDir-relative paths", async () => {
  const { loadHarnessConfig } = await import(HARNESS_MODULE_URL)
  const baseDir = makeTempDir("harness-plugin-override-")
  const overrideDir = makeTempDir("harness-plugin-abs-")
  writeFileSync(
    join(baseDir, ".harness.yaml"),
    completeManifest({ prefix: "BASE", dir: "docs/base-tickets" })
  )

  const absManifest = join(overrideDir, "override.yaml")
  writeFileSync(
    absManifest,
    completeManifest({
      prefix: "ABS",
      dir: "docs/abs-tickets",
      runtime: ".abs-runtime",
      productGlobs: ["abs-products/*"],
      harnessGlobs: ["abs-tools/**"],
    })
  )
  process.env.HARNESS_MANIFEST = absManifest
  const absConfig = loadHarnessConfig(baseDir)
  expect(absConfig.tickets.prefix).toBe("ABS")
  expect(absConfig.tickets.dir).toBe("docs/abs-tickets")
  expect(absConfig.paths.runtime_dir).toBe(".abs-runtime")
  expect(absConfig.paths.product_globs).toEqual(["abs-products/*"])
  expect(absConfig.paths.harness_globs).toEqual(["abs-tools/**"])

  mkdirSync(join(baseDir, "alt"), { recursive: true })
  writeFileSync(
    join(baseDir, "alt", "rel.yaml"),
    completeManifest({
      prefix: "REL",
      dir: "docs/rel-tickets",
      runtime: ".rel-runtime",
      productGlobs: ["rel-products/*"],
      harnessGlobs: ["rel-tools/**"],
    })
  )
  process.env.HARNESS_MANIFEST = "alt/rel.yaml"
  const relConfig = loadHarnessConfig(baseDir)
  expect(relConfig.tickets.prefix).toBe("REL")
  expect(relConfig.tickets.dir).toBe("docs/rel-tickets")
  expect(relConfig.paths.runtime_dir).toBe(".rel-runtime")
  expect(relConfig.paths.product_globs).toEqual(["rel-products/*"])
  expect(relConfig.paths.harness_globs).toEqual(["rel-tools/**"])

  delete process.env.HARNESS_MANIFEST
})

test("clean fallback defaults apply and partial manifests keep path defaults", async () => {
  const { loadHarnessConfig } = await import(HARNESS_MODULE_URL)
  delete process.env.HARNESS_MANIFEST

  const cleanDir = makeTempDir("harness-plugin-clean-")
  const defaults = loadHarnessConfig(cleanDir)
  expect(defaults.tickets.prefix).toBe("DIA")
  expect(defaults.tickets.dir).toBe("docs/dev-infra-audit/tickets")
  expect(defaults.paths.runtime_dir).toBe(".opencode")
  expect(defaults.paths.product_globs).toContain("apps/*")
  expect(defaults.paths.harness_globs).toContain("scripts/**")

  const partialDir = makeTempDir("harness-plugin-partial-")
  writeFileSync(
    join(partialDir, ".harness.yaml"),
    "tickets:\n  prefix: PAR\n  dir: docs/par-tickets\n"
  )
  const partial = loadHarnessConfig(partialDir)
  expect(partial.tickets.prefix).toBe("PAR")
  expect(partial.tickets.dir).toBe("docs/par-tickets")
  expect(partial.paths.runtime_dir).toBe(".opencode")
  expect(partial.paths.product_globs).toContain("apps/*")
  expect(partial.paths.harness_globs).toContain("scripts/**")
})

test("loadHarnessConfig caches by resolved path and mtimeMs", async () => {
  const { loadHarnessConfig } = await import(HARNESS_MODULE_URL)
  delete process.env.HARNESS_MANIFEST
  const baseDir = makeTempDir("harness-plugin-cache-")
  const manifestPath = join(baseDir, ".harness.yaml")
  const stampSeconds = 1700000000

  writeFileSync(
    manifestPath,
    completeManifest({ prefix: "V1A", dir: "docs/v1-tickets" })
  )
  utimesSync(manifestPath, stampSeconds, stampSeconds)
  const first = loadHarnessConfig(baseDir)
  expect(first.tickets.prefix).toBe("V1A")
  expect(first.tickets.dir).toBe("docs/v1-tickets")

  writeFileSync(
    manifestPath,
    completeManifest({ prefix: "V2B", dir: "docs/v2-tickets" })
  )
  utimesSync(manifestPath, stampSeconds, stampSeconds)
  const cached = loadHarnessConfig(baseDir)
  expect(cached.tickets.prefix).toBe("V1A")
  expect(cached.tickets.dir).toBe("docs/v1-tickets")

  const bumpedSeconds = stampSeconds + 10
  utimesSync(manifestPath, bumpedSeconds, bumpedSeconds)
  const refreshed = loadHarnessConfig(baseDir)
  expect(refreshed.tickets.prefix).toBe("V2B")
  expect(refreshed.tickets.dir).toBe("docs/v2-tickets")
})

test("loadHarnessConfig returns clones so caller mutation cannot poison the cache", async () => {
  const { loadHarnessConfig } = await import(HARNESS_MODULE_URL)
  delete process.env.HARNESS_MANIFEST
  const baseDir = makeTempDir("harness-plugin-mutation-")
  writeFileSync(
    join(baseDir, ".harness.yaml"),
    completeManifest({ prefix: "MUT", dir: "docs/mut-tickets" })
  )
  const first = loadHarnessConfig(baseDir)
  first.tickets.prefix = "HACK"
  first.paths.product_globs.push("evil/*")
  const second = loadHarnessConfig(baseDir)
  expect(second.tickets.prefix).toBe("MUT")
  expect(second.paths.product_globs).toEqual(["apps/*", "packages/*"])
})

test("partial manifest emits no warning for absent keys", async () => {
  const { loadHarnessConfig } = await import(HARNESS_MODULE_URL)
  delete process.env.HARNESS_MANIFEST
  const baseDir = makeTempDir("harness-plugin-silent-")
  writeFileSync(
    join(baseDir, ".harness.yaml"),
    "tickets:\n  prefix: SIL\n  dir: docs/sil-tickets\n"
  )
  const warnings = []
  const originalWarn = console.warn
  console.warn = (...args) => {
    warnings.push(args.join(" "))
  }
  try {
    loadHarnessConfig(baseDir)
  } finally {
    console.warn = originalWarn
  }
  expect(warnings).toEqual([])
})

test("wrong-typed known keys and unknown keys warn once and keep defaults", async () => {
  const { loadHarnessConfig } = await import(HARNESS_MODULE_URL)
  delete process.env.HARNESS_MANIFEST
  const baseDir = makeTempDir("harness-plugin-warn-")
  writeFileSync(
    join(baseDir, ".harness.yaml"),
    [
      "tickets:",
      "  prefix: WRN",
      "  dir: 123",
      "paths:",
      "  runtime_dir:",
      "    - bad",
      "  product_globs: not-a-list",
      "unknown_section:",
      "  x: 1",
      "",
    ].join("\n")
  )
  const warnings = []
  const originalWarn = console.warn
  console.warn = (...args) => {
    warnings.push(args.join(" "))
  }
  let config
  try {
    config = loadHarnessConfig(baseDir)
  } finally {
    console.warn = originalWarn
  }
  expect(config.tickets.prefix).toBe("WRN")
  expect(config.tickets.dir).toBe("docs/dev-infra-audit/tickets")
  expect(config.paths.runtime_dir).toBe(".opencode")
  expect(config.paths.product_globs).toEqual(["apps/*", "packages/*"])
  const joined = warnings.join("\n")
  expect(joined).toContain("wrong type for tickets.dir")
  expect(joined).toContain("wrong type for paths.runtime_dir")
  expect(joined).toContain("wrong type for paths.product_globs")
  expect(joined).toContain("unknown key: unknown_section")

  const countBefore = warnings.length
  console.warn = (...args) => {
    warnings.push(args.join(" "))
  }
  try {
    loadHarnessConfig(baseDir)
  } finally {
    console.warn = originalWarn
  }
  expect(warnings.length).toBe(countBefore)
})

test("formatter derives ignore prefixes from the live HARNESS_MANIFEST", async () => {
  const { isFormatterIgnoredPath } = await import(
    new URL("../lib/formatter.ts", import.meta.url).href
  )
  const baseDir = makeTempDir("harness-plugin-formatter-")
  const manifestPath = join(baseDir, ".harness.yaml")
  const manifest = completeManifest({
    prefix: "FMT",
    dir: "docs/fmt-tickets",
    runtime: ".fmt-runtime",
  }).replace("knowledge_dir: knowledge", "knowledge_dir: kb")
  writeFileSync(manifestPath, manifest)
  process.env.HARNESS_MANIFEST = manifestPath

  expect(isFormatterIgnoredPath(".fmt-runtime/session/note.md", baseDir)).toBe(true)
  expect(isFormatterIgnoredPath(".opencode/session/note.md", baseDir)).toBe(false)
  expect(isFormatterIgnoredPath("docs/fmt-tickets/FMT-001.md", baseDir)).toBe(true)
  expect(isFormatterIgnoredPath("kb/note.md", baseDir)).toBe(true)
  expect(isFormatterIgnoredPath("knowledge/note.md", baseDir)).toBe(false)
  expect(isFormatterIgnoredPath("src/app.ts", baseDir)).toBe(false)
})

test("lib/harness.ts source contains no child_process spawn/exec usage", () => {
  const source = readFileSync(HARNESS_MODULE_PATH, "utf8")
  // Strip comments so documentation notes cannot trip the usage assertions.
  const code = source
    .replace(/\/\*[\s\S]*?\*\//g, "")
    .replace(/(^|[^:])\/\/.*$/gm, "$1")
  expect(code).not.toMatch(/child_process/)
  expect(code).not.toMatch(/\b(?:spawnSync|execSync|execFileSync)\s*\(/)
  expect(code).not.toMatch(/(?<![.\w])(?:spawn|exec)\s*\(/)
})

// ---------------------------------------------------------------------------
// End-to-end plugin gate wiring with a custom manifest
// ---------------------------------------------------------------------------

function setupCustomWorkspace({ prefix = "APP", ticketsDir = "docs/tickets", tickets = [] }) {
  const { directory, cleanup } = createTempWorkspace("harness-plugin-e2e-")
  cleanups.push(cleanup)
  const manifestPath = join(directory, ".harness.yaml")
  writeFileSync(
    manifestPath,
    completeManifest({
      prefix,
      dir: ticketsDir,
      runtime: ".opencode",
      productGlobs: ["apps/*"],
      harnessGlobs: ["scripts/**"],
      projectName: "app-project",
    })
  )
  mkdirSync(join(directory, ticketsDir), { recursive: true })
  for (const ticket of tickets) {
    writeFileSync(
      join(directory, ticketsDir, ticket.file),
      `---\nid: ${ticket.id}\ntitle: ${ticket.title}\nstatus: ${ticket.status}\n---\n`
    )
  }
  process.env.HARNESS_MANIFEST = manifestPath
  return { directory, manifestPath }
}

async function runTaskDispatch(harness, taskArgs, callID) {
  let error = null
  try {
    await harness.before({
      tool: "subagent",
      sessionID: "ses_harness_manifest_test",
      agent: "orchestrator",
      messageID: `msg_${callID}`,
      id: callID,
      input: taskArgs,
    })
  } catch (err) {
    error = err instanceof Error ? err : new Error(String(err))
  }
  return error
}

test("ticket gate honors manifest tickets.prefix APP and tickets.dir docs/tickets", async () => {
  const { directory } = setupCustomWorkspace({
    prefix: "APP",
    ticketsDir: "docs/tickets",
    tickets: [
      { id: "APP-001", title: "Custom prefix open", status: "OPEN", file: "APP-001-example.md" },
      { id: "APP-002", title: "Custom prefix closed", status: "CLOSED", file: "APP-002-closed.md" },
    ],
  })
  const harness = await createHarness(directory)

  const allowed = await runTaskDispatch(
    harness,
    {
      agent: "coder",
      prompt: "Implement one bounded slice.\nGoverning ticket: APP-001",
      description: "Custom prefix dispatch",
    },
    "call_app_allow"
  )
  expect(allowed).toBeNull()

  const foreign = await runTaskDispatch(
    harness,
    {
      agent: "coder",
      prompt: "Implement one bounded slice.\nGoverning ticket: DIA-999",
      description: "Foreign prefix dispatch",
    },
    "call_app_foreign"
  )
  expect(foreign).not.toBeNull()
  expect(foreign.message).toContain("DIA-217 GATE:")

  const closed = await runTaskDispatch(
    harness,
    {
      agent: "coder",
      prompt: "Implement one bounded slice.\nGoverning ticket: APP-002",
      description: "Closed custom ticket dispatch",
    },
    "call_app_closed"
  )
  expect(closed).not.toBeNull()
  expect(closed.message).toContain("DIA-217 GATE:")
  expect(closed.message).toContain("APP-002")
})

test("bash-write-gate protects manifest tickets.dir docs/tickets", async () => {
  const { directory } = setupCustomWorkspace({
    prefix: "APP",
    ticketsDir: "docs/tickets",
    tickets: [
      { id: "APP-001", title: "Custom prefix open", status: "OPEN", file: "APP-001-example.md" },
    ],
  })
  const harness = await createHarness(directory)
  const sessionID = "ses_harness_manifest_tripwire"
  await harness.emit("session.created", {
    sessionID,
    parentID: "ses_harness_manifest_parent",
    agent: "coder",
  })

  let error = null
  try {
    await harness.before({
      tool: "shell",
      sessionID,
      agent: "coder",
      messageID: "msg_harness_manifest_tripwire",
      id: "call_harness_manifest_tripwire",
      input: { command: "echo tamper > docs/tickets/APP-001-example.md" },
    })
  } catch (err) {
    error = err instanceof Error ? err : new Error(String(err))
  }

  expect(error).not.toBeNull()
  expect(String(error.message)).toContain("TRIPWIRE")
  expect(String(error.message)).toContain("docs/tickets")
})
