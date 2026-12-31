/**
 * Plugin-local tolerant harness manifest loader (DIA-261231-1x6m).
 *
 * Why this module exists: plugins must read .harness.yaml (ticket prefix/dir,
 * runtime dir, paths) without importing scripts/harness-config.mjs, which runs
 * main(process.argv) and calls process.exit at module top level. This helper
 * is node:fs + node:path only, erasable TS, and never throws at call sites:
 * a missing manifest yields cloned fallback defaults, a bad manifest warns on
 * stderr once per path/message and yields cloned defaults, and a partial
 * manifest is merged key-by-key over the defaults.
 *
 * Cache: module-level Map keyed by resolved absolute manifest path storing
 * { mtimeMs, config }; each call stats the file and reuses the cached config
 * while mtimeMs is unchanged. HARNESS_MANIFEST overrides baseDir/.harness.yaml
 * (absolute stays absolute, relative resolves against baseDir).
 */

import { readFileSync, statSync } from "node:fs"
import { isAbsolute, resolve } from "node:path"

// HARNESS-FALLBACK-DEFAULTS-BEGIN
// Fallback defaults mirror .harness.yaml. This marked region is the only place
// in the plugin tree where repo-specific literals live (portability gate).
const FALLBACK_DEFAULTS = {
  schema_version: 1,
  project: {
    name: "poetry-platform",
    default_branch: "main",
    container: {
      service: "dev",
      name: "poetry-dev",
      workdir: "/workspace",
    },
  },
  tickets: {
    prefix: "DIA",
    dir: "docs/dev-infra-audit/tickets",
    readme: "docs/dev-infra-audit/tickets/README.md",
  },
  paths: {
    runtime_dir: ".opencode",
    changelog: ".opencode/CHANGELOG.yaml",
    memory_dir: ".opencode/memory",
    knowledge_dir: "knowledge",
    product_globs: ["apps/*", "packages/*"],
    harness_globs: ["scripts/**", ".husky/**", ".github/workflows/**", "Makefile"],
  },
  commands: {
    format_check: "pnpm verify:format",
    verify_fast: "make verify-fast",
    test_config: "make test-config",
    test_shell: "make test-shell",
  },
}
// HARNESS-FALLBACK-DEFAULTS-END

export interface HarnessConfig {
  schema_version: number
  project: {
    name: string
    default_branch: string
    container: { service: string; name: string; workdir: string }
  }
  tickets: { prefix: string; dir: string; readme: string }
  paths: {
    runtime_dir: string
    changelog: string
    memory_dir: string
    knowledge_dir: string
    product_globs: string[]
    harness_globs: string[]
  }
  commands: {
    format_check: string
    verify_fast: string
    test_config: string
    test_shell: string
  }
}

type ConfigCacheEntry = { mtimeMs: number; config: HarnessConfig }

const configCache = new Map<string, ConfigCacheEntry>()
const warnedKeys = new Set<string>()

function cloneConfig(config: HarnessConfig): HarnessConfig {
  return JSON.parse(JSON.stringify(config)) as HarnessConfig
}

export function defaultHarnessConfig(): HarnessConfig {
  return cloneConfig(FALLBACK_DEFAULTS as HarnessConfig)
}

function warnOnce(key: string, message: string): void {
  if (warnedKeys.has(key)) return
  warnedKeys.add(key)
  // console.warn writes to stderr in Node and Bun; never stdout.
  console.warn(`[harness] ${message}`)
}

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value)
}

function stripInlineComment(input: string): string {
  let inSingle = false
  let inDouble = false
  let escaped = false
  for (let i = 0; i < input.length; i += 1) {
    const ch = input[i]
    if (escaped) {
      escaped = false
      continue
    }
    if (inDouble && ch === "\\") {
      escaped = true
      continue
    }
    if (ch === "'" && !inDouble) {
      inSingle = !inSingle
      continue
    }
    if (ch === '"' && !inSingle) {
      inDouble = !inDouble
      continue
    }
    if (ch === "#" && !inSingle && !inDouble) {
      if (i === 0 || /\s/.test(input[i - 1])) return input.slice(0, i)
    }
  }
  return input
}

function parseDoubleQuoted(text: string): string {
  let out = ""
  for (let i = 1; i < text.length; i += 1) {
    const ch = text[i]
    if (ch === "\\") {
      const next = text[i + 1]
      if (next === undefined) throw new Error("unterminated escape in quoted scalar")
      out += next === "n" ? "\n" : next === "t" ? "\t" : next === "r" ? "\r" : next
      i += 1
      continue
    }
    if (ch === '"') return out
    out += ch
  }
  throw new Error("unterminated double-quoted scalar")
}

function parseSingleQuoted(text: string): string {
  let out = ""
  for (let i = 1; i < text.length; i += 1) {
    const ch = text[i]
    if (ch === "'") {
      if (text[i + 1] === "'") {
        out += "'"
        i += 1
        continue
      }
      return out
    }
    out += ch
  }
  throw new Error("unterminated single-quoted scalar")
}

function splitInlineList(inner: string): string[] {
  const parts: string[] = []
  let current = ""
  let inSingle = false
  let inDouble = false
  for (let i = 0; i < inner.length; i += 1) {
    const ch = inner[i]
    if (ch === "'" && !inDouble) {
      inSingle = !inSingle
      current += ch
      continue
    }
    if (ch === '"' && !inSingle) {
      inDouble = !inDouble
      current += ch
      continue
    }
    if (ch === "," && !inSingle && !inDouble) {
      parts.push(current)
      current = ""
      continue
    }
    current += ch
  }
  if (inSingle || inDouble) throw new Error("unterminated quote in inline list")
  parts.push(current)
  return parts
}

function parseScalar(raw: string): unknown {
  const cleaned = stripInlineComment(raw.trim()).trim()
  if (cleaned === "") return ""
  if (cleaned.startsWith("[")) {
    if (!cleaned.endsWith("]")) throw new Error("unterminated inline list")
    const inner = cleaned.slice(1, -1).trim()
    if (inner === "") return []
    return splitInlineList(inner).map((part) => parseScalar(part))
  }
  if (cleaned.startsWith('"')) return parseDoubleQuoted(cleaned)
  if (cleaned.startsWith("'")) return parseSingleQuoted(cleaned)
  if (/^-?\d+$/.test(cleaned)) return Number(cleaned)
  if (cleaned === "true") return true
  if (cleaned === "false") return false
  if (cleaned === "null" || cleaned === "~") return null
  return cleaned
}

function findKeyColon(content: string): number {
  let inSingle = false
  let inDouble = false
  for (let i = 0; i < content.length; i += 1) {
    const ch = content[i]
    if (ch === "'" && !inDouble) inSingle = !inSingle
    else if (ch === '"' && !inSingle) inDouble = !inDouble
    else if (ch === ":" && !inSingle && !inDouble) return i
  }
  throw new Error("expected 'key: value'")
}

type YamlLine = { indent: number; content: string }

function parseYaml(text: string): unknown {
  if (text.includes("\t")) throw new Error("tab characters are not allowed in YAML")
  const lines: YamlLine[] = []
  for (const raw of text.split(/\r?\n/)) {
    let indent = 0
    while (indent < raw.length && raw[indent] === " ") indent += 1
    const content = raw.slice(indent)
    const trimmed = content.trim()
    if (trimmed === "" || trimmed.startsWith("#")) continue
    lines.push({ indent, content })
  }
  if (lines.length === 0) throw new Error("empty manifest")

  let index = 0
  function parseBlock(indent: number): unknown {
    const first = lines[index]
    const isList = first.content === "-" || first.content.startsWith("- ")
    if (isList) {
      const arr: unknown[] = []
      while (
        index < lines.length &&
        lines[index].indent === indent &&
        (lines[index].content === "-" || lines[index].content.startsWith("- "))
      ) {
        const line = lines[index]
        index += 1
        const rest = line.content === "-" ? "" : line.content.slice(2).trim()
        if (rest === "") {
          if (index < lines.length && lines[index].indent > indent) {
            arr.push(parseBlock(lines[index].indent))
          } else {
            arr.push(null)
          }
        } else {
          arr.push(parseScalar(rest))
          if (index < lines.length && lines[index].indent > indent) {
            throw new Error("unexpected indentation")
          }
        }
      }
      return arr
    }
    const obj: Record<string, unknown> = {}
    while (index < lines.length && lines[index].indent === indent) {
      const line = lines[index]
      index += 1
      if (line.content === "-" || line.content.startsWith("- ")) {
        throw new Error("mixed list and mapping")
      }
      const colon = findKeyColon(line.content)
      const rawKey = line.content.slice(0, colon).trim()
      if (rawKey === "") throw new Error("empty key")
      const key = rawKey.replace(/^"(.*)"$/, "$1").replace(/^'(.*)'$/, "$1")
      const rest = line.content.slice(colon + 1).trim()
      if (rest === "" || rest.startsWith("#")) {
        if (index < lines.length && lines[index].indent > indent) {
          obj[key] = parseBlock(lines[index].indent)
        } else {
          obj[key] = null
        }
      } else {
        obj[key] = parseScalar(rest)
        if (index < lines.length && lines[index].indent > indent) {
          throw new Error("unexpected indentation")
        }
      }
    }
    return obj
  }

  const root = parseBlock(lines[0].indent)
  if (index !== lines.length) throw new Error("invalid indentation")
  return root
}

function mergeValue(
  base: unknown,
  override: unknown,
  path: string,
  warnings: string[]
): unknown {
  if (Array.isArray(base)) {
    if (!Array.isArray(override)) {
      warnings.push(`wrong type for ${path}: expected list`)
      return base
    }
    if (
      base.length > 0 &&
      typeof base[0] === "string" &&
      !override.every((item) => typeof item === "string")
    ) {
      warnings.push(`wrong type for ${path}: expected list of strings`)
      return base
    }
    return override
  }
  if (isPlainObject(base)) {
    if (!isPlainObject(override)) {
      warnings.push(`wrong type for ${path || "<root>"}: expected mapping`)
      return base
    }
    const out: Record<string, unknown> = { ...base }
    for (const key of Object.keys(override)) {
      const childPath = path === "" ? key : `${path}.${key}`
      if (!(key in base)) {
        warnings.push(`unknown key: ${childPath}`)
        continue
      }
      out[key] = mergeValue(base[key], override[key], childPath, warnings)
    }
    return out
  }
  if (typeof base === "string") {
    if (typeof override !== "string" || override === "") {
      warnings.push(`wrong type for ${path}: expected non-empty string`)
      return base
    }
    return override
  }
  if (typeof base === "number") {
    if (typeof override !== "number") {
      warnings.push(`wrong type for ${path}: expected number`)
      return base
    }
    return override
  }
  if (typeof base === "boolean") {
    if (typeof override !== "boolean") {
      warnings.push(`wrong type for ${path}: expected boolean`)
      return base
    }
    return override
  }
  return base
}

function resolveManifestPath(baseDir: string): string {
  const fromEnv = process.env.HARNESS_MANIFEST
  if (fromEnv !== undefined && fromEnv !== "") {
    return isAbsolute(fromEnv) ? fromEnv : resolve(baseDir, fromEnv)
  }
  return resolve(baseDir, ".harness.yaml")
}

/**
 * Load the merged harness config for `baseDir`.
 * Never throws: missing/invalid manifests fall back to cloned defaults.
 */
export function loadHarnessConfig(baseDir: string): HarnessConfig {
  const manifestPath = resolveManifestPath(baseDir)
  let mtimeMs: number
  try {
    mtimeMs = statSync(manifestPath).mtimeMs
  } catch {
    return defaultHarnessConfig()
  }
  const cached = configCache.get(manifestPath)
  if (cached !== undefined && cached.mtimeMs === mtimeMs) {
    // Always hand callers a fresh clone so mutation cannot poison the cache.
    return cloneConfig(cached.config)
  }
  let config: HarnessConfig
  try {
    const parsed = parseYaml(readFileSync(manifestPath, "utf8"))
    const warnings: string[] = []
    const merged = mergeValue(FALLBACK_DEFAULTS, parsed, "", warnings)
    config = cloneConfig(merged as HarnessConfig)
    for (const message of warnings) {
      warnOnce(
        `${manifestPath}:${message}`,
        `manifest ${manifestPath}: ${message}`
      )
    }
  } catch (err) {
    config = defaultHarnessConfig()
    const message = err instanceof Error ? err.message : String(err)
    warnOnce(
      `${manifestPath}:${message}`,
      `failed to load manifest ${manifestPath}: ${message}; using fallback defaults`
    )
  }
  configCache.set(manifestPath, { mtimeMs, config })
  return cloneConfig(config)
}
