#!/usr/bin/env node
/**
 * DIA-174 slice S2: persistent behavioral test suite for batch-D infra
 * hardening.
 *
 * Consolidates the DIA-172-era plugin/config assertions (which previously
 * lived in throwaway /tmp suites) plus the new DIA-174 targets (S3/S4
 * directive text, Makefile wiring).
 *
 * TRACKED since DIA-176 F2 (previously gitignored per design.md DD2; the
 * session-local-reconstruction rationale did not hold - the suite asserts
 * committed files only, so a fresh clone must be able to run it). Recreate
 * or regenerate the suite when the plugin/config invariants evolve.
 * The Makefile test-config wiring is the S2 GREEN phase (asserted RED in
 * section 3 below).
 *
 * Plain node ESM, zero npm deps. The only external bit is esbuild, invoked
 * as a subprocess to bundle the REAL delegation-observer plugin (which has
 * zero named exports) plus an export footer, mirroring the DIA-172
 * throwaway approach. NODE_PATH points at the OMO node_modules so the
 * @opencode-ai/plugin import resolves from any TEST_ROOT (worktrees have no
 * node_modules).
 *
 * Run: TEST_ROOT=/workspace node scripts/__tests__/batch-d-infra.test.mjs
 *   TEST_ROOT defaults to the repo root of the tree the suite is checked out
 *   in (DIA-184: host-aware since 2026-08-15 - the old hardcoded container
 *   default /workspace made host-side `make test-config` exit 2 with ENOENT
 *   /workspace); every file assertion resolves against it, so the same suite
 *   runs against the main tree or a worktree.
 *
 * Sections:
 *   1. PLUGIN CLASSIFICATION (batch D, post-DIA-172) - GREEN now
 *   2. CONFIG DRIFT (post-DIA-172)                   - GREEN now
 *   3. STRUCTURAL CHECKS (.sdd ADR invariants, DD5)  - GREEN now
 *   4. NEW DIA-174 TARGETS (S3/S4/Makefile wiring)   - RED until S3/S4 land
 *   5. DIA-139 SLICE C (F-3 single rebuild)          - GREEN since 795750b
 *   6. DIA-139 SLICE B (F-2 turbo default flip)      - GREEN since 6cf2db9
 */
import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import {
  appendFileSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

// DIA-184: host-aware root defaults. The previous defaults hardcoded the
// CONTAINER mount path /workspace, which does not exist on the host, so a
// host-side `make test-config` false-failed with ENOENT /workspace (exit 2).
// The suite is tracked at <tree>/scripts/__tests__/batch-d-infra.test.mjs, so
// the tree root is always two levels above the file - derive it from
// import.meta.url (cwd-independent: correct in-container at /workspace and on
// the host for both the main tree and worktrees). Env overrides still win.
function repoRootOf(moduleUrl) {
  return resolve(dirname(fileURLToPath(moduleUrl)), '../..');
}
const REPO_ROOT = repoRootOf(import.meta.url);
const TEST_ROOT = process.env.TEST_ROOT || REPO_ROOT;

// DIA-184: esbuild + OMO node_modules live in the MAIN tree, which a worktree
// (no node_modules of its own - see the header note) reaches by walking up the
// physical path. Walk from TEST_ROOT upward until the path exists; fall back
// to the TEST_ROOT-relative path (matching the old /workspace-relative
// semantics) once the filesystem root is reached.
function findUp(startDir, relPath) {
  let dir = startDir;
  for (;;) {
    const candidate = join(dir, relPath);
    if (existsSync(candidate)) return candidate;
    const parent = dirname(dir);
    if (parent === dir) return join(startDir, relPath);
    dir = parent;
  }
}
const ESBUILD_BIN = process.env.ESBUILD_BIN || findUp(TEST_ROOT, 'node_modules/.bin/esbuild');
const OMO_NODE_MODULES =
  process.env.OMO_NODE_MODULES || findUp(TEST_ROOT, '.opencode/node_modules');

const readRoot = (rel) => readFileSync(join(TEST_ROOT, rel), 'utf8');

/** Minimal JSONC comment stripper - respects string literals and escapes. */
function stripJsonc(src) {
  let out = '';
  let inStr = false;
  let i = 0;
  while (i < src.length) {
    const ch = src[i];
    const next = src[i + 1];
    if (inStr) {
      out += ch;
      if (ch === '\\') {
        out += next ?? '';
        i += 2;
        continue;
      }
      if (ch === '"') inStr = false;
      i += 1;
      continue;
    }
    if (ch === '"') {
      inStr = true;
      out += ch;
      i += 1;
      continue;
    }
    if (ch === '/' && next === '/') {
      while (i < src.length && src[i] !== '\n') i += 1;
      continue;
    }
    if (ch === '/' && next === '*') {
      i += 2;
      while (i < src.length && !(src[i] === '*' && src[i + 1] === '/')) i += 1;
      i += 2;
      continue;
    }
    out += ch;
    i += 1;
  }
  return out;
}

const parseJsonc = (rel) => JSON.parse(stripJsonc(readRoot(rel)));

// Shared fixtures (read once so every section asserts the same snapshot).
const opencodeConfig = parseJsonc('.opencode/opencode.jsonc');
const omoConfig = parseJsonc('.opencode/oh-my-opencode-slim.jsonc');

/**
 * DIA-261204-k6mf F2: every ask rule in the WHOLE config, not only the global
 * shell map. A per-agent bash map merges AFTER the global one and last match
 * wins, so an `ask` there out-ranks the global `deny` - and `ask` resolves to
 * ALLOW when nobody is at the keyboard (DIA-261204-bnr2). Both config shapes
 * are handled because the live tree uses both: a bare verdict string on most
 * agents, a pattern map on coder / memory-manager / openspec-plan.
 */
function collectAskRules(config) {
  const asked = [];
  const collect = (label, map) => {
    if (typeof map === 'string') {
      if (map === 'ask') asked.push(label);
      return;
    }
    for (const [pattern, verdict] of Object.entries(map ?? {})) {
      if (verdict === 'ask') asked.push(`${label} -> ${pattern}`);
    }
  };
  collect('global', config?.permission?.bash);
  for (const [agent, body] of Object.entries(config?.agent ?? {})) {
    collect(`agent:${agent}`, body?.permission?.bash);
  }
  return asked;
}

const presetPrompts = Object.values(omoConfig.presets)
  .map((p) => (p.orchestrator ? p.orchestrator.prompt : undefined))
  .filter(Boolean);
// DIA-261126-q9r9 (ADR 16): the orchestrator prompt is hoisted to a single md
// file and the presets carry NO inline copy (an inline copy silently overrides
// the file in OMO 3.0.7). When the inline prompts are absent, audit the hoisted
// file instead - the single source the runtime now resolves.
const promptTexts =
  presetPrompts.length > 0
    ? presetPrompts
    : [readRoot('.opencode/oh-my-opencode-slim/orchestrator.md')];
const orchAppend = readRoot('.opencode/oh-my-opencode-slim/orchestrator_append.md');
const coderAppend = readRoot('.opencode/oh-my-opencode-slim/coder_append.md');
const agentsMd = readRoot('AGENTS.md');
const makefile = readRoot('Makefile');
const turbo = parseJsonc('turbo.json');

// A1 NEVER clause: presets carry it as one JSON string line; the A1 section
// wraps it across md lines. Whitespace normalization before compare is
// intentional - the lockstep invariant is semantic byte-identity, not layout.
// The clause ends at the ".yaml" filename's trailing sentence period, so the
// regex spans to "yaml." (a naive /[^.]*\./ would stop inside the filename).
const NEVER_CLAUSE = /NEVER batch:[\s\S]*?yaml\./;
const norm = (s) => (s === null ? null : s.replace(/\s+/g, ' ').trim());
const a1NeverClause = (orchAppend.match(NEVER_CLAUSE) || [null])[0];
const presetNeverClauses = promptTexts.map((p) => (p.match(NEVER_CLAUSE) || [null])[0]);

// Makefile test-config recipe block: from the target line up to the next
// target definition (scoped so a reference to scripts/__tests__ elsewhere in
// the file - e.g. the bats wrapper at line ~112 - cannot false-pass).
function testConfigRecipe() {
  const lines = makefile.split('\n');
  const idx = lines.findIndex((l) => /^test-config:/.test(l));
  if (idx === -1) return '';
  let end = idx + 1;
  while (end < lines.length && !/^[a-zA-Z0-9_.-]+:/.test(lines[end])) end += 1;
  return lines.slice(idx, end).join('\n');
}

// Makefile test-infra recipe block: same scoping as testConfigRecipe, so a
// reference to `docker compose up -d --build` in a comment above the target
// (or in the smoke script, which lives in a different file) cannot false-pass.
function testInfraRecipe() {
  const lines = makefile.split('\n');
  const idx = lines.findIndex((l) => /^test-infra:/.test(l));
  if (idx === -1) return '';
  let end = idx + 1;
  while (end < lines.length && !/^[a-zA-Z0-9_.-]+:/.test(lines[end])) end += 1;
  return lines.slice(idx, end).join('\n');
}

// ============================================================================
// S1 PLUGIN CLASSIFICATION (batch D, post-DIA-172) - GREEN now
// ============================================================================
describe('S1 PLUGIN CLASSIFICATION (batch D, post-DIA-172)', async () => {
  // Bundle the REAL plugin (zero named exports by design) with esbuild and an
  // export footer, exactly like the DIA-172 throwaway suite did.
  const tmpDir = mkdtempSync(join(tmpdir(), 'dia134-suite-'));
  process.on('exit', () => rmSync(tmpDir, { recursive: true, force: true }));
  const bundlePath = join(tmpDir, 'delegation-observer.bundle.mjs');
  execFileSync(
    ESBUILD_BIN,
    [
      join(TEST_ROOT, '.opencode/plugins/delegation-observer.ts'),
      '--bundle',
      '--platform=node',
      '--format=esm',
      `--outfile=${bundlePath}`,
      '--log-level=error',
    ],
    {
      env: { ...process.env, NODE_PATH: OMO_NODE_MODULES },
      stdio: ['ignore', 'pipe', 'pipe'],
    },
  );
  appendFileSync(bundlePath, '\nexport { isSafeTaskBatch, READ_ONLY_LANES, WRITER_LANES }\n');
  const { isSafeTaskBatch, READ_ONLY_LANES } = await import(pathToFileURL(bundlePath).href);

  it('READ_ONLY_LANES includes architector (DIA-172 F5)', () => {
    assert.ok(READ_ONLY_LANES.has('architector'), 'architector must be read-only by config');
  });

  // DIA-172 tasks.md 5.1 cases (a)-(i), reconstructed from the spec.
  it('batch A: [architector, researcher] classified SAFE (read-only fan-out)', () => {
    assert.equal(isSafeTaskBatch([{ agent: 'architector' }, { agent: 'researcher' }]), true);
  });

  it('batch A: full read-only fan-out (all 6 lanes) classified SAFE', () => {
    const fanOut = [
      'researcher',
      'ai-specialist',
      'ai-auditor',
      'code-navigator',
      'observer',
      'architector',
    ].map((agent) => ({ agent }));
    assert.equal(isSafeTaskBatch(fanOut), true);
  });

  it('batch B: single writer + read-only reader classified SAFE', () => {
    assert.equal(isSafeTaskBatch([{ agent: 'analyzer' }, { agent: 'researcher' }]), true);
  });

  it('batch C: reviewer + ai-auditor pair classified SAFE (post-fix review)', () => {
    assert.equal(isSafeTaskBatch([{ agent: 'reviewer' }, { agent: 'ai-auditor' }]), true);
  });

  it('batch D: two coders with distinct worktrees classified SAFE', () => {
    assert.equal(
      isSafeTaskBatch([
        { agent: 'coder', worktree: '/workspace/.worktrees/feature-s1' },
        { agent: 'coder', worktree: '/workspace/.worktrees/feature-s2' },
      ]),
      true,
    );
  });

  it('batch D: two coders sharing one worktree classified UNSAFE', () => {
    assert.equal(
      isSafeTaskBatch([
        { agent: 'coder', worktree: '/workspace/.worktrees/feature-s1' },
        { agent: 'coder', worktree: '/workspace/.worktrees/feature-s1' },
      ]),
      false,
    );
  });

  it('batch D: two coders with missing worktrees classified UNSAFE', () => {
    assert.equal(isSafeTaskBatch([{ agent: 'coder' }, { agent: 'coder' }]), false);
  });

  it('batch D: coder + analyzer classified UNSAFE (analyzer is a writer lane)', () => {
    assert.equal(
      isSafeTaskBatch([
        { agent: 'coder', worktree: '/workspace/.worktrees/feature-s1' },
        { agent: 'analyzer' },
      ]),
      false,
    );
  });

  it('F4: singleton coder is not a batch shape - call-site guard prevents A1', () => {
    // A lone delegation satisfies no approved-batch predicate, so
    // isSafeTaskBatch returns false...
    assert.equal(
      isSafeTaskBatch([{ agent: 'coder', worktree: '/workspace/.worktrees/solo' }]),
      false,
    );
    // ...and the call site only runs A1 when the turn holds MORE than one
    // task() call (DIA-172 F4 singleton exemption - silent otherwise).
    // Structural pin on the REAL plugin source so dropping the guard fails.
    const src = readRoot('.opencode/plugins/delegation-observer.ts');
    assert.match(src, /taskCalls\.length > 1/, 'F4 singleton guard must gate the A1 check');
    assert.match(src, /F4 singleton exemption/, 'F4 exemption must be documented');
  });

  it("presets contain zero literal 'two coders' (wording is 'multiple @coder lanes')", () => {
    for (const p of promptTexts) {
      assert.doesNotMatch(p, /two coders/i, "preset must not use 'two coders'");
    }
  });
});

// ============================================================================
// S2 CONFIG DRIFT (post-DIA-172) - GREEN now
// ============================================================================
describe('S2 CONFIG DRIFT (post-DIA-172)', () => {
  it('code-navigator has bash: deny', () => {
    assert.equal(opencodeConfig.agent['code-navigator'].permission.bash, 'deny');
  });

  it('observer has bash: deny', () => {
    assert.equal(opencodeConfig.agent['observer'].permission.bash, 'deny');
  });

  // DIA-261204-bnr2: a headless `ask` verdict resolves to ALLOW, so an ask rule
  // is a silent blanket grant rather than a guard. No ask value may come back
  // ANYWHERE - global shell map or any per-agent bash map (F2: a per-agent map
  // merges after the global one and last-match wins, so a global-only scan
  // would pass a config whose per-agent ask out-ranks the global deny).
  it('no ask rule anywhere: global shell map or any per-agent bash map (DIA-261204-bnr2)', () => {
    assert.deepEqual(
      collectAskRules(opencodeConfig),
      [],
      'ask resolves to ALLOW when unattended - use explicit deny or allow',
    );
  });

  // Guard self-test: a per-agent ask MUST be reported. Without this case the
  // guard could silently degrade to the global map again and still pass.
  it('the ask guard finds a per-agent ask value (guard self-test)', () => {
    const synthetic = {
      permission: { bash: { '*': 'deny' } },
      agent: {
        coder: { permission: { bash: { '*': 'deny', 'gh pr *': 'ask' } } },
        reviewer: { permission: { bash: 'ask' } },
      },
    };
    assert.deepEqual(collectAskRules(synthetic), ['agent:coder -> gh pr *', 'agent:reviewer']);
    assert.deepEqual(collectAskRules({ permission: { bash: { '*': 'deny' } } }), []);
  });

  it('conspecter edit allow is knowledge/* only (agent md + opencode config agree)', () => {
    assert.match(readRoot('.opencode/agents/conspecter.md'), /knowledge\/\*/);
    const edit = opencodeConfig.agent['conspecter'].permission.edit;
    // DIA-143 (VERIFIED) keeps memory-manager the SOLE memory-shelf writer;
    // DIA-190 reverted to direction B (delegation) on 2026-08-16 - the
    // conspecter edit allow must stay knowledge/* only, no memory-shelf.yaml.
    assert.deepEqual(Object.keys(edit).sort(), ['*', 'knowledge/*']);
    assert.equal(edit['*'], 'deny');
    assert.equal(edit['knowledge/*'], 'allow');
  });

  it('A1 NEVER clause byte-identical across A1 section and all prompt sources (whitespace-normalized)', () => {
    assert.ok(a1NeverClause, 'A1 NEVER clause must exist in orchestrator_append.md');
    assert.ok(
      presetNeverClauses.length >= 1,
      'the orchestrator prompt(s) must carry a NEVER clause',
    );
    assert.ok(presetNeverClauses.every(Boolean), 'every prompt source must carry a NEVER clause');
    const normalized = [a1NeverClause, ...presetNeverClauses].map(norm);
    assert.equal(
      new Set(normalized).size,
      1,
      'A1 + preset NEVER clauses must agree after whitespace normalization',
    );
    assert.match(a1NeverClause, /memory-shelf\.yaml/, 'writer-pair ban must be covered');
  });

  it('A6 item 6 (per-worktree review + serialized squash-merge) is present', () => {
    assert.match(orchAppend, /parallel coders -> reviewer/);
    assert.match(orchAppend, /squash-merges to the main branch MUST be serialized/);
  });
});

// ============================================================================
// S2 STRUCTURAL CHECKS (DD5) - .sdd ADR invariants
// ============================================================================
describe('S2 STRUCTURAL CHECKS (.sdd ADR invariants, DD5)', () => {
  // DD5 structural class. First assertion: the DD1 husky-shim ADR. DD1's 'ADR
  // placement' note (design.md line 97) left the ADR unowned in the spec
  // ownership table, so S2 owns appending it to the dev-infra sdd; this
  // assertion stays RED until that ADR exists. Second: the DIA-172
  // opencode-config ADRs must stay intact (tasks.md 2.1 structural checks).
  it('.sdd/dev-infra/architecture.md contains the DD1 ADR (Worktree husky shim materialization)', () => {
    const sdd = readRoot('.sdd/dev-infra/architecture.md');
    assert.match(
      sdd,
      /### ADR \d+: Worktree husky shim materialization/i,
      'DD1 ADR heading must exist in the dev-infra sdd',
    );
    assert.match(sdd, /- \*\*Status:\*\* Accepted/, 'DD1 ADR must carry Status Accepted');
  });

  it('.sdd/opencode-config/architecture.md ADR 1 + ADR 2 intact (headings + Status Accepted)', () => {
    const sdd = readRoot('.sdd/opencode-config/architecture.md');
    // heading level differs across sdd docs (## vs ###) - match any level
    assert.match(sdd, /#{2,} ADR 1:/, 'ADR 1 heading must be intact');
    assert.match(sdd, /#{2,} ADR 2:/, 'ADR 2 heading must be intact');
    const accepted = (sdd.match(/- \*\*Status:\*\* Accepted/g) || []).length;
    assert.ok(accepted >= 2, 'both ADRs must carry Status Accepted (found ' + accepted + ')');
  });
});

// ============================================================================
// S3 NEW DIA-174 TARGETS - RED until S3/S4 land and the Makefile is wired
// ============================================================================
describe('S3 NEW DIA-174 TARGETS (RED now)', () => {
  // (a) Makefile wiring (S2 GREEN phase adds the step; AC 2.2)
  it('Makefile: test-config target exists', () => {
    assert.match(makefile, /^test-config:/m, 'test-config target must exist');
  });

  it('Makefile: test-config recipe references the S2 suite (batch-d-infra.test.mjs or scripts/__tests__)', () => {
    assert.match(
      testConfigRecipe(),
      /batch-d-infra\.test\.mjs|scripts\/__tests__/,
      'test-config must run the S2 suite',
    );
  });

  // (b) coder_append.md S3 branch-ownership model (S3 AC 3.1 required phrases)
  it('coder_append.md: "worktree base"', () => {
    assert.match(coderAppend, /worktree base/);
  });
  it('coder_append.md: "sibling branches own"', () => {
    assert.match(coderAppend, /sibling branches own/);
  });
  it('coder_append.md: "edit ONLY your assigned files"', () => {
    assert.match(coderAppend, /edit ONLY your assigned files/);
  });
  it('coder_append.md: "disjoint file sets"', () => {
    assert.match(coderAppend, /disjoint file sets/);
  });
  it('coder_append.md: payloads name the owned files per slice (S3 5th phrase)', () => {
    assert.match(coderAppend, /name the owned files/);
  });

  // (c) orchestrator_append.md S4 rules (S4 AC 4.1)
  // R1: ticket-ID token in every dispatch/resume prompt
  it('orchestrator_append.md R1: "every dispatch"', () => {
    assert.match(orchAppend, /every dispatch/);
  });
  it('orchestrator_append.md R1: "every resume prompt"', () => {
    assert.match(orchAppend, /every resume prompt/);
  });
  it('orchestrator_append.md R1: "literal ticket ID"', () => {
    assert.match(orchAppend, /literal ticket ID/);
  });
  it('orchestrator_append.md R1: "DIA-063 gate"', () => {
    assert.match(orchAppend, /DIA-063 gate/);
  });
  // R2: architector design persistence before implementation
  it('orchestrator_append.md R2: "persist the design text"', () => {
    assert.match(orchAppend, /persist the design text/);
  });
  it('orchestrator_append.md R2: "DIA ticket"', () => {
    assert.match(orchAppend, /DIA ticket/);
  });
  it('orchestrator_append.md R2: "before implementation"', () => {
    assert.match(orchAppend, /before implementation/);
  });
  // R3: merge-gate container evidence
  it('orchestrator_append.md R3: "check-stack-ready.sh"', () => {
    assert.match(orchAppend, /check-stack-ready\.sh/);
  });
  it('orchestrator_append.md R3: "STACK_READY"', () => {
    assert.match(orchAppend, /STACK_READY/);
  });
  it('orchestrator_append.md R3: "before merge dispatch"', () => {
    assert.match(orchAppend, /before merge dispatch/);
  });
  it('orchestrator_append.md R3: "session log"', () => {
    assert.match(orchAppend, /session log/);
  });

  // (c) AGENTS.md S4 codification (S4 AC 4.2 required phrases)
  it('AGENTS.md S4: "ticket ID"', () => {
    assert.match(agentsMd, /ticket ID/);
  });
  it('AGENTS.md S4: "every dispatch"', () => {
    assert.match(agentsMd, /every dispatch/);
  });
  it('AGENTS.md S4: "every resume prompt"', () => {
    assert.match(agentsMd, /every resume prompt/);
  });
  it('AGENTS.md S4: "persist the design text"', () => {
    assert.match(agentsMd, /persist the design text/);
  });
  it('AGENTS.md S4: "check-stack-ready"', () => {
    assert.match(agentsMd, /check-stack-ready/);
  });
  it('AGENTS.md S4: "before merge dispatch"', () => {
    assert.match(agentsMd, /before merge dispatch/);
  });
});

// ============================================================================
// S4 DIA-139 SLICE C (F-3) - RED until the single-rebuild fix lands
// ============================================================================
describe('S4 DIA-139 SLICE C (F-3): single docker stack rebuild in make test-infra (RED now)', () => {
  const smokeScript = readRoot('scripts/test-docker-smoke.sh');

  // F-3 (tasks.md 3.2): the test-infra recipe must NOT run its own
  // `docker compose up -d --build` - the smoke test is the sole bring-up.
  // Comment lines are filtered out first so a `# docker compose up ...` note
  // above the target (documenting the fix) cannot false-positive the match.
  it('Makefile: test-infra recipe contains no docker compose up -d --build (smoke test is the sole bring-up)', () => {
    const recipeLines = testInfraRecipe()
      .split('\n')
      .filter((l) => !l.trim().startsWith('#'))
      .join('\n');
    assert.doesNotMatch(
      recipeLines,
      /docker compose up -d --build/,
      'test-infra must not rebuild the stack a second time (F-3)',
    );
  });

  // F-3 (tasks.md 3.2): the recipe must opt the smoke test into leave-up
  // mode so test-python runs against the stack the smoke test brought up.
  it('Makefile: test-infra recipe invokes the smoke test with SMOKE_LEAVE_UP=1', () => {
    assert.match(
      testInfraRecipe(),
      /SMOKE_LEAVE_UP=1/,
      'test-infra must set SMOKE_LEAVE_UP=1 when calling test-docker-smoke.sh (F-3)',
    );
  });

  // F-3 (tasks.md 3.1): the smoke script must support the SMOKE_LEAVE_UP
  // env var (leave the stack running on success). Absent today - RED.
  it('test-docker-smoke.sh: supports SMOKE_LEAVE_UP=1 to leave the stack up on success', () => {
    assert.match(
      smokeScript,
      /SMOKE_LEAVE_UP/,
      'test-docker-smoke.sh must read SMOKE_LEAVE_UP (F-3)',
    );
  });

  // F-3 (tasks.md 3.1): the env var is checked at the teardown step, not at
  // bring-up - the smoke test's validation logic is unchanged. The teardown
  // is the cleanup trap; the guard must live there. Line-anchored match so a
  // comment mentioning "cleanup()" earlier in the script cannot shift the
  // scanned region off the real function.
  it('test-docker-smoke.sh: SMOKE_LEAVE_UP guard lives in the teardown (cleanup trap) step', () => {
    const cleanupMatch = smokeScript.match(/^cleanup\(\)/m);
    assert.ok(cleanupMatch, 'test-docker-smoke.sh must define a cleanup() teardown function');
    const teardownRegion = smokeScript.slice(cleanupMatch.index, cleanupMatch.index + 500);
    assert.match(
      teardownRegion,
      /SMOKE_LEAVE_UP/,
      'SMOKE_LEAVE_UP must be checked in the teardown step',
    );
  });
});

// ============================================================================
// S5 DIA-139 SLICE B (F-2) - turbo base `test` default flip - GREEN since
// 6cf2db9. Moved here in the slice B fix loop (cycle 1): review finding said
// the F-2 assertions must live in THIS persistent suite (wired into make
// test-config per ADR 10), not a standalone file. Reuses parseJsonc above.
// ============================================================================
describe('S5 DIA-139 SLICE B (F-2): turbo base test task default', () => {
  // The four packages DIA-168 verified to run standalone (no build artifacts);
  // their overrides became dead once the base default flipped to dependsOn: [].
  const LEGACY_OVERRIDES = [
    '@poetry/editor-engine#test',
    '@poetry/data-contracts#test',
    '@poetry/phonetics-core#test',
    'author-studio#test',
  ];

  it('base test task must not depend on build (dependsOn: [] or key absent)', () => {
    const deps = turbo.tasks.test.dependsOn;
    assert.ok(
      deps === undefined || (Array.isArray(deps) && deps.length === 0),
      `expected dependsOn: [] or no dependsOn key, got ${JSON.stringify(deps)}`,
    );
  });

  it('base test task must include package.json in its cache inputs', () => {
    const inputs = turbo.tasks.test.inputs;
    assert.ok(
      Array.isArray(inputs) && inputs.includes('package.json'),
      `expected package.json in test task inputs, got ${JSON.stringify(inputs)}`,
    );
  });

  it('per-package #test override block for the four verified packages is removed', () => {
    for (const key of LEGACY_OVERRIDES) {
      assert.equal(
        key in turbo.tasks,
        false,
        `${key} override must be removed (new base default covers it)`,
      );
    }
  });
});

// ============================================================================
// S6 DIA-184 - host-aware root defaults. Regression pin for the container-only
// /workspace hardcode that made host-side `make test-config` exit 2 with
// ENOENT /workspace (observed cod-7/8/9, fixed 2026-08-15). The resolution
// helpers (repoRootOf, findUp) stay module-scope and are asserted directly
// here, so the fix logic itself is pinned, not just the end state.
// ============================================================================
describe('S6 DIA-184: host-aware root defaults', () => {
  it('TEST_ROOT resolves to a real repo root containing AGENTS.md + Makefile (no ENOENT /workspace)', () => {
    assert.equal(
      existsSync(join(TEST_ROOT, 'AGENTS.md')),
      true,
      'TEST_ROOT must contain AGENTS.md',
    );
    assert.equal(existsSync(join(TEST_ROOT, 'Makefile')), true, 'TEST_ROOT must contain Makefile');
  });

  it('repoRootOf derives the tree root two levels above scripts/__tests__ (container layout)', () => {
    assert.equal(
      repoRootOf('file:///workspace/scripts/__tests__/batch-d-infra.test.mjs'),
      '/workspace',
    );
  });

  it('repoRootOf derives the tree root two levels above scripts/__tests__ (host main-tree layout)', () => {
    assert.equal(
      repoRootOf('file:///home/dev/poetry-platform/scripts/__tests__/batch-d-infra.test.mjs'),
      '/home/dev/poetry-platform',
    );
  });

  it('repoRootOf derives the tree root two levels above scripts/__tests__ (host worktree layout)', () => {
    assert.equal(
      repoRootOf(
        'file:///home/dev/poetry-platform/.worktrees/omos-dia-184/scripts/__tests__/batch-d-infra.test.mjs',
      ),
      '/home/dev/poetry-platform/.worktrees/omos-dia-184',
    );
  });

  it('findUp walks up to the nearest ancestor holding the path (worktree has no node_modules)', () => {
    const tmpDir = mkdtempSync(join(tmpdir(), 'dia184-findup-'));
    process.on('exit', () => rmSync(tmpDir, { recursive: true, force: true }));
    // Simulate a main tree with node_modules and a nested worktree without.
    const mainTree = join(tmpDir, 'repo');
    const worktree = join(mainTree, '.worktrees', 'omos-dia-184');
    mkdirSync(join(mainTree, 'node_modules', '.bin'), { recursive: true });
    writeFileSync(join(mainTree, 'node_modules', '.bin', 'esbuild'), '');
    mkdirSync(worktree, { recursive: true });
    assert.equal(
      findUp(worktree, 'node_modules/.bin/esbuild'),
      join(mainTree, 'node_modules', '.bin', 'esbuild'),
    );
  });

  it('findUp falls back to the start-relative path when no ancestor holds it', () => {
    const tmpDir = mkdtempSync(join(tmpdir(), 'dia184-findup-miss-'));
    process.on('exit', () => rmSync(tmpDir, { recursive: true, force: true }));
    const emptyTree = join(tmpDir, 'empty');
    mkdirSync(emptyTree, { recursive: true });
    assert.equal(
      findUp(emptyTree, 'node_modules/.bin/esbuild'),
      join(emptyTree, 'node_modules', '.bin', 'esbuild'),
    );
  });

  it('findUp returns the path when TEST_ROOT itself holds it (container / main-tree layout)', () => {
    const tmpDir = mkdtempSync(join(tmpdir(), 'dia184-findup-hit-'));
    process.on('exit', () => rmSync(tmpDir, { recursive: true, force: true }));
    mkdirSync(join(tmpDir, '.opencode'), { recursive: true });
    mkdirSync(join(tmpDir, '.opencode', 'node_modules'), { recursive: true });
    assert.equal(
      findUp(tmpDir, '.opencode/node_modules'),
      join(tmpDir, '.opencode', 'node_modules'),
    );
  });
});

// ============================================================================
// S7 DIA-260821-5r03 - local observer plugins are auto-discovered by OpenCode.
// Explicitly listing the same files in the project plugin array initializes a
// second copy of every hook and duplicates lifecycle side effects.
// ============================================================================
describe('S7 DIA-260821-5r03: project observer plugins have one registration source', () => {
  it('does not explicitly register auto-discovered .opencode/plugins files', () => {
    const configuredPlugins = opencodeConfig.plugins ?? opencodeConfig.plugin ?? [];
    // S7 manifest. Only delegation-observer remains a project observer plugin:
    // the V1 needs-input observer left with its tier (DIA-261119-ud0v), and a
    // manifest entry for a deleted file can only ever pass vacuously.
    for (const pluginPath of ['./.opencode/plugins/delegation-observer.ts']) {
      assert.equal(
        configuredPlugins.includes(pluginPath),
        false,
        `${pluginPath} is auto-discovered and must not also appear in the plugin array`,
      );
    }
  });
});

// ============================================================================
// S8 DIA-260927-vmpa - test-infra log wrapper wiring (review FIX 2a).
// The exit-code-carrying wrapper body (truncate, fd/tee juggle, trailer line,
// bash pinning) lives in scripts/test-infra-log.sh; the ^test-infra: recipe
// delegates to it, because a wrapper that rests on the recipe's /bin/sh
// honouring `set -o pipefail` can log a green 0 over a FAILED run (FIX 1).
// These assertions pin BOTH ends of that seam: the recipe must route through
// the helper with the canonical log path, and the helper - the code that
// actually runs - must hold every mechanic the recipe no longer spells out
// inline (the S4 assertions above keep covering the recipe-side invariants).
// ============================================================================
describe('S8 DIA-260927-vmpa: test-infra log wrapper (review FIX 1/2a)', () => {
  const recipe = testInfraRecipe();
  const wrapper = readRoot('scripts/test-infra-log.sh');

  it('Makefile: test-infra recipe invokes scripts/test-infra-log.sh as its shell command (call-site shell pin)', () => {
    assert.match(
      recipe,
      /^\t@bash scripts\/test-infra-log\.sh /m,
      'test-infra recipe must run the wrapper helper under an explicit bash',
    );
  });

  it('Makefile: test-infra recipe references the canonical log path', () => {
    assert.match(
      recipe,
      /\.opencode\/session\/test-infra\.log/,
      'test-infra recipe must pass the canonical log path to the wrapper',
    );
  });

  it('helper: truncates the log before writing (a rerun never appends to the old evidence)', () => {
    assert.match(
      wrapper,
      /: >"\$log" \|\| exit 1/,
      'test-infra-log.sh must truncate the log before the run',
    );
  });

  it('helper: emits the trailing "==> test-infra exit code:" line', () => {
    assert.match(
      wrapper,
      /==> test-infra exit code: \$rc/,
      'test-infra-log.sh must record the final exit code in the log',
    );
  });

  it('helper: pins bash + pipefail so the exit code cannot depend on /bin/sh (FIX 1)', () => {
    assert.match(wrapper, /^#!\/usr\/bin\/env bash$/m, 'wrapper must be a bash script');
    assert.match(
      wrapper,
      /^\[ -n "\$\{BASH_VERSION:-\}" \] \|\| /m,
      'wrapper must fail loud if invoked through a non-bash shell',
    );
    assert.match(wrapper, /^set -o pipefail$/m, 'wrapper must carry the exit code via pipefail');
  });

  it('helper: inner tee closes fd 3 so it cannot hold the outer tee pipe open (FIX 3)', () => {
    assert.match(
      wrapper,
      /tee -a "\$log" 3>&- >&2/,
      'inner tee must not inherit the outer tee pipe write end',
    );
  });
});
