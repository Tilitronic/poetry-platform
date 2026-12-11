/**
 * RED slice for DIA-261204-k6mf Part B: deterministic handoff discovery and
 * the orchestrator read map (test-author lane, DIA-175 instance separation).
 *
 * These are STATIC config assertions - no plugin is loaded.
 *
 * Contract this slice pins (ticket Part B):
 *   - the orchestrator read map in the ROOT jsonc config carries an
 *     exact-path allow for the session root directory `.opencode/session`, so
 *     a handoff read works without a wildcard match (the handoff directory is
 *     gitignored, so glob is not a resolution path);
 *   - both handoff command files reference the deterministic dateless mirror
 *     `LATEST.md` and describe a resolution order that STARTS with a single
 *     read of it (make-handoff: to learn the previous handoff; read-handoff:
 *     to resolve the file before any fallback).
 *
 * Interpretation note for the GREEN lane: "resolution order" is the ordered
 * step list in each command file, so the FIRST numbered step is asserted.
 * LATEST.md lives at `.opencode/session/handoffs/LATEST.md`.
 *
 * JSONC is parsed with the repo's single canonical stripper
 * (scripts/jsonc_strip.py) rather than a second JS implementation.
 *
 * DIA-079: ASCII only. No literal at-sign agent mention.
 *
 * RUN: cd .opencode/plugins/__tests__ && bun test opencode-config.handoff-discovery.test.mjs
 */
import { describe, it } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { join } from "node:path"
import { fileURLToPath } from "node:url"
import { spawnSync } from "node:child_process"

const REPO_ROOT = fileURLToPath(new URL("../../../", import.meta.url))
const JSONC_FILE = ".opencode/opencode.jsonc"
const SESSION_ROOT = ".opencode/session"

function readRepoFile(relativePath) {
  return readFileSync(join(REPO_ROOT, relativePath), "utf-8")
}

function readRootConfig() {
  const source = [
    "import sys, json",
    "sys.path.insert(0, 'scripts')",
    "from jsonc_strip import strip_jsonc",
    "src = open('.opencode/opencode.jsonc', encoding='utf-8').read()",
    "print(json.dumps(json.loads(strip_jsonc(src))))",
  ].join("; ")
  const res = spawnSync("python3", ["-c", source], {
    cwd: REPO_ROOT,
    encoding: "utf-8",
    timeout: 30_000,
  })
  assert.equal(
    res.status,
    0,
    `could not parse ${JSONC_FILE}: ${res.error ?? res.stderr}`
  )
  return JSON.parse(res.stdout)
}

describe("DIA-261204-k6mf: orchestrator read map covers the session root", () => {
  it("carries an exact-path allow for .opencode/session", () => {
    const config = readRootConfig()
    // V2-native read (DIA-261119-yuv6): the per-agent permission surface is an
    // ordered `permissions` ruleset. A V1-only read (`agent.orchestrator
    // .permission.read`) now resolves to undefined, so the shape assert below
    // is also the fail-closed guard against a vacuous pass.
    const ruleset = config?.agents?.orchestrator?.permissions
    assert.ok(
      Array.isArray(ruleset),
      "agents.orchestrator.permissions must be the V2 ordered ruleset array"
    )
    const readRules = ruleset.filter((rule) => rule && rule.action === "read")
    assert.ok(
      readRules.length > 0,
      "agents.orchestrator.permissions must carry read rules"
    )
    const exactRules = readRules.filter(
      (rule) => rule.resource.replace(/\/+$/, "") === SESSION_ROOT
    )
    assert.ok(
      exactRules.length > 0,
      "read ruleset must contain an exact-path entry for '.opencode/session' " +
        `(a wildcard such as '.opencode/session/*' does not cover the root); got resources: ${readRules.map((rule) => rule.resource).join(", ")}`
    )
    for (const rule of exactRules) {
      assert.equal(rule.effect, "allow", `read rule '${rule.resource}' must be allow`)
    }
  })
})

describe("DIA-261204-k6mf: handoff commands use the dateless mirror", () => {
  const commandFiles = ["make-handoff.md", "read-handoff.md"]

  for (const file of commandFiles) {
    it(`${file} references LATEST.md`, () => {
      const body = readRepoFile(join(".opencode/commands", file))
      assert.match(
        body,
        /LATEST\.md/,
        `${file} must reference the dateless mirror LATEST.md`
      )
    })

    it(`${file} resolution order starts with a single read of LATEST.md`, () => {
      const body = readRepoFile(join(".opencode/commands", file))
      const firstStep =
        body.split(/\r?\n/).find((line) => /^\s*1\.\s/.test(line)) ?? ""
      assert.ok(firstStep.length > 0, `${file} must use a numbered step list`)
      assert.match(
        firstStep,
        /LATEST\.md/,
        `${file}: the FIRST numbered step must resolve via LATEST.md, got: ${firstStep.trim()}`
      )
      assert.match(
        firstStep,
        /\bread\b/i,
        `${file}: the first step must be a single read of LATEST.md, got: ${firstStep.trim()}`
      )
      assert.doesNotMatch(
        firstStep,
        /\bglob\b/i,
        `${file}: the first step must not depend on glob (the handoff directory is gitignored)`
      )
    })
  }
})
