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
 * Plain node ESM, zero npm deps.
 *
 * Run: TEST_ROOT=/workspace node scripts/__tests__/batch-d-infra.test.mjs
 *   TEST_ROOT defaults to the repo root of the tree the suite is checked out
 *   in (DIA-184: host-aware since 2026-08-15 - the old hardcoded container
 *   default /workspace made host-side `make test-config` exit 2 with ENOENT
 *   /workspace); every file assertion resolves against it, so the same suite
 *   runs against the main tree or a worktree.
 *
 * Sections:
 *   1. (retired) PLUGIN CLASSIFICATION - the A1 batch classifier it pinned was
 *      deleted with the rest of the V1 surface (DIA-261112-exon Commit A); its
 *      one surviving prompt-wording case moved into section 2.
 *   2. CONFIG DRIFT (post-DIA-172)                   - GREEN now
 *   3. STRUCTURAL CHECKS (.sdd ADR invariants, DD5)  - GREEN now
 *   4. NEW DIA-174 TARGETS (S3/S4/Makefile wiring)   - RED until S3/S4 land
 *   5. DIA-139 SLICE C (F-3 single rebuild)          - GREEN since 795750b
 *   6. DIA-139 SLICE B (F-2 turbo default flip)      - GREEN since 6cf2db9
 */
import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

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
 * ALLOW when nobody is at the keyboard (DIA-261204-bnr2).
 *
 * DIA-261119-yuv6: both schema generations are read. V2 is an ordered
 * `permissions` ruleset ({action, resource, effect}) - a bare verdict string on
 * most agents and a pattern map on coder / memory-manager / openspec-plan are
 * the V1 spellings. Reading only one generation would make this guard go
 * vacuous the moment the config flips, which is exactly what happened when the
 * tree went V2-native.
 */
function collectAskRules(config) {
  const asked = [];
  const collect = (label, perms) => {
    if (typeof perms === 'string') {
      if (perms === 'ask') asked.push(label);
      return;
    }
    if (Array.isArray(perms)) {
      for (const rule of perms) {
        if (rule && rule.effect === 'ask')
          asked.push(`${label} -> ${rule.action}:${rule.resource}`);
      }
      return;
    }
    for (const [pattern, verdict] of Object.entries(perms ?? {})) {
      if (verdict === 'ask') asked.push(`${label} -> ${pattern}`);
    }
  };
  collect('global', config?.permissions ?? config?.permission?.bash);
  for (const [agent, body] of Object.entries(config?.agents ?? config?.agent ?? {})) {
    collect(`agent:${agent}`, body?.permissions ?? body?.permission?.bash);
  }
  return asked;
}

// V2 ruleset helpers: the agent's OWN rules (global rules are prepended by the
// runtime, so effective coverage of a lane is global ∪ agent).
const agentRules = (name) => opencodeConfig.agents?.[name]?.permissions ?? [];
const hasRule = (name, action, resource, effect) =>
  agentRules(name).some(
    (rule) => rule.action === action && rule.resource === resource && rule.effect === effect,
  );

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
// DIA-261217-1xvb: the append prompt files were folded into the base prompt
// files (orchestrator_append.md -> orchestrator.md, coder_append.md ->
// coder.md) and deleted, so every prompt assertion audits the merged files.
const orchPrompt = readRoot('.opencode/oh-my-opencode-slim/orchestrator.md');
const coderPrompt = readRoot('.opencode/oh-my-opencode-slim/coder.md');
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
const a1NeverClause = (orchPrompt.match(NEVER_CLAUSE) || [null])[0];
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
// S2 CONFIG DRIFT (post-DIA-172) - GREEN now
// ============================================================================
describe('S2 CONFIG DRIFT (post-DIA-172)', () => {
  it('the config is V2-native: agents / permissions / mcp.servers, no V1 keys', () => {
    // DIA-261119-yuv6: this is the anti-vacuity guard for every V2 read below.
    // If the schema key drifts again, these assertions fail loudly instead of
    // letting the ask/coverage checks scan an empty set.
    assert.ok(opencodeConfig.agents, 'expected the V2 `agents` block');
    assert.ok(Array.isArray(opencodeConfig.permissions), 'expected the V2 `permissions` array');
    assert.ok(opencodeConfig.mcp?.servers, 'expected native `mcp.servers`');
    assert.equal(opencodeConfig.agent, undefined, 'the V1 `agent` block must not come back');
    assert.equal(
      opencodeConfig.permission,
      undefined,
      'the V1 `permission` block must not come back',
    );
  });

  it('code-navigator has shell: deny', () => {
    assert.ok(hasRule('code-navigator', 'shell', '*', 'deny'));
  });

  it('observer has shell: deny', () => {
    assert.ok(hasRule('observer', 'shell', '*', 'deny'));
  });

  // DIA-261204-bnr2: a headless `ask` verdict resolves to ALLOW, so an ask rule
  // is a silent blanket grant rather than a guard. No ask value may come back
  // ANYWHERE - global ruleset or any per-agent ruleset (F2: a per-agent rule
  // merges after the global one and last-match wins, so a global-only scan
  // would pass a config whose per-agent ask out-ranks the global deny).
  it('no ask rule anywhere: global ruleset or any per-agent ruleset (DIA-261204-bnr2)', () => {
    assert.deepEqual(
      collectAskRules(opencodeConfig),
      [],
      'ask resolves to ALLOW when unattended - use explicit deny or allow',
    );
  });

  // Guard self-test: a per-agent ask MUST be reported, in BOTH generations.
  // Without these cases the guard could silently degrade to one schema shape
  // and still pass.
  it('the ask guard finds a per-agent ask value (guard self-test)', () => {
    const syntheticV1 = {
      permission: { bash: { '*': 'deny' } },
      agent: {
        coder: { permission: { bash: { '*': 'deny', 'gh pr *': 'ask' } } },
        reviewer: { permission: { bash: 'ask' } },
      },
    };
    assert.deepEqual(collectAskRules(syntheticV1), ['agent:coder -> gh pr *', 'agent:reviewer']);
    assert.deepEqual(collectAskRules({ permission: { bash: { '*': 'deny' } } }), []);

    const syntheticV2 = {
      permissions: [{ action: 'shell', resource: '*', effect: 'allow' }],
      agents: {
        coder: {
          permissions: [
            { action: 'shell', resource: '*', effect: 'deny' },
            { action: 'shell', resource: 'gh pr *', effect: 'ask' },
          ],
        },
      },
    };
    assert.deepEqual(collectAskRules(syntheticV2), ['agent:coder -> shell:gh pr *']);
    assert.deepEqual(
      collectAskRules({ permissions: [{ action: '*', resource: '*', effect: 'ask' }] }),
      ['global -> *:*'],
    );
  });

  it('analyst edit allow is knowledge/* only (agent md + opencode config agree)', () => {
    assert.match(readRoot('.opencode/agents/analyst.md'), /knowledge\/\*/);
    const edit = agentRules('analyst').filter((rule) => rule.action === 'edit');
    // DIA-143 (VERIFIED) keeps memory-manager the SOLE memory-shelf writer;
    // DIA-190 reverted to direction B (delegation) on 2026-08-16 - the
    // analyst edit allow must stay knowledge/* only, no memory-shelf.yaml.
    assert.deepEqual(edit.map((rule) => rule.resource).sort(), ['*', 'knowledge/*']);
    assert.equal(edit.find((rule) => rule.resource === '*').effect, 'deny');
    assert.equal(edit.find((rule) => rule.resource === 'knowledge/*').effect, 'allow');
  });

  it('A1 NEVER clause byte-identical across A1 section and all prompt sources (whitespace-normalized)', () => {
    assert.ok(a1NeverClause, 'A1 NEVER clause must exist in orchestrator.md');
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
    assert.match(orchPrompt, /parallel coders -> reviewer/);
    assert.match(orchPrompt, /squash-merges to the main branch MUST be serialized/);
  });

  it('append prompt files are absent (merged into orchestrator.md / coder.md)', () => {
    for (const rel of [
      '.opencode/oh-my-opencode-slim/orchestrator_append.md',
      '.opencode/oh-my-opencode-slim/coder_append.md',
    ]) {
      assert.equal(
        existsSync(join(TEST_ROOT, rel)),
        false,
        `${rel} must be removed after folding into the merged prompt`,
      );
    }
    assert.ok(
      existsSync(join(TEST_ROOT, '.opencode/oh-my-opencode-slim/orchestrator.md')),
      'merged orchestrator.md must exist',
    );
    assert.ok(
      existsSync(join(TEST_ROOT, '.opencode/oh-my-opencode-slim/coder.md')),
      'merged coder.md must exist',
    );
  });

  // Relocated from the retired S1 plugin-classification describe
  // (DIA-261112-exon Commit A): the batch-classifier it used to sit beside is
  // gone, the prompt wording rule it asserts is not.
  it("presets contain zero literal 'two coders' (wording is 'multiple @coder lanes')", () => {
    for (const p of promptTexts) {
      assert.doesNotMatch(p, /two coders/i, "preset must not use 'two coders'");
    }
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

  // (b) coder.md S3 branch-ownership model (S3 AC 3.1 required phrases)
  it('coder.md: "worktree base"', () => {
    assert.match(coderPrompt, /worktree base/);
  });
  it('coder.md: "sibling branches own"', () => {
    assert.match(coderPrompt, /sibling branches own/);
  });
  it('coder.md: "edit ONLY your assigned files"', () => {
    assert.match(coderPrompt, /edit ONLY your assigned files/);
  });
  it('coder.md: "disjoint file sets"', () => {
    assert.match(coderPrompt, /disjoint file sets/);
  });
  it('coder.md: payloads name the owned files per slice (S3 5th phrase)', () => {
    assert.match(coderPrompt, /name the owned files/);
  });

  // (c) orchestrator.md S4 rules (S4 AC 4.1)
  // R1: ticket-ID token in every dispatch/resume prompt
  it('orchestrator.md R1: "every dispatch"', () => {
    assert.match(orchPrompt, /every dispatch/);
  });
  it('orchestrator.md R1: "every resume prompt"', () => {
    assert.match(orchPrompt, /every resume prompt/);
  });
  it('orchestrator.md R1: "literal ticket ID"', () => {
    assert.match(orchPrompt, /literal ticket ID/);
  });
  it('orchestrator.md R1: "DIA-063 gate"', () => {
    assert.match(orchPrompt, /DIA-063 gate/);
  });
  // R2: architector design persistence before implementation
  it('orchestrator.md R2: "persist the design text"', () => {
    assert.match(orchPrompt, /persist the design text/);
  });
  it('orchestrator.md R2: "DIA ticket"', () => {
    assert.match(orchPrompt, /DIA ticket/);
  });
  it('orchestrator.md R2: "before implementation"', () => {
    assert.match(orchPrompt, /before implementation/);
  });
  // R3: merge-gate container evidence
  it('orchestrator.md R3: "check-stack-ready.sh"', () => {
    assert.match(orchPrompt, /check-stack-ready\.sh/);
  });
  it('orchestrator.md R3: "STACK_READY"', () => {
    assert.match(orchPrompt, /STACK_READY/);
  });
  it('orchestrator.md R3: "before merge dispatch"', () => {
    assert.match(orchPrompt, /before merge dispatch/);
  });
  it('orchestrator.md R3: "session log"', () => {
    assert.match(orchPrompt, /session log/);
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

// ============================================================================
// S9 DIA-261216-tcp2: agent-consolidation Wave A (analyzer + conspecter ->
// analyst; researcher remains). Tests the live roster, runtime permission
// contract, OMO preset routing, AGENTS section 9 lockstep and the model
// registry live lane lists.
// ============================================================================
describe('S9 DIA-261216-tcp2 agent-consolidation Wave A (analyst merge)', () => {
  const agents = opencodeConfig.agents ?? {};
  const preset = omoConfig.presets?.['mimo-balanced'] ?? {};
  const omoAgents = omoConfig.agents ?? {};

  function wildcardMatcher(pattern, value) {
    const escaped = String(pattern)
      .replace(/[.+^${}()|[\]\\]/g, '\\$&')
      .replace(/\*/g, '.*')
      .replace(/\?/g, '.');
    return new RegExp(`^${escaped}$`).test(String(value));
  }

  function effectiveEffect(agentRuleset, tool) {
    let effect = 'allow';
    for (const rule of [...(opencodeConfig.permissions ?? []), ...agentRuleset]) {
      if (wildcardMatcher(rule.action, tool) && wildcardMatcher(rule.resource, '*')) {
        effect = rule.effect;
      }
    }
    return effect;
  }

  it('roster: analyst.md carries both mode markers and both output contracts; old definitions are gone', () => {
    assert.ok(
      existsSync(join(TEST_ROOT, '.opencode/agents/analyst.md')),
      '.opencode/agents/analyst.md must exist',
    );
    assert.ok(
      !existsSync(join(TEST_ROOT, '.opencode/agents/analyzer.md')),
      '.opencode/agents/analyzer.md must be removed',
    );
    assert.ok(
      !existsSync(join(TEST_ROOT, '.opencode/agents/conspecter.md')),
      '.opencode/agents/conspecter.md must be removed',
    );
    assert.ok(
      existsSync(join(TEST_ROOT, '.opencode/agents/researcher.md')),
      '.opencode/agents/researcher.md must remain',
    );
    const md = readRoot('.opencode/agents/analyst.md');
    assert.match(md, /ROLE:\s*analyze/, 'analyst.md must carry the ROLE: analyze mode marker');
    assert.match(md, /ROLE:\s*conspect/, 'analyst.md must carry the ROLE: conspect mode marker');
    assert.match(
      md,
      /ANALYZER-OUTPUT-CONTRACT/,
      'analyst.md must carry the analyzer contract block',
    );
    assert.match(md, /agent:\s*analyzer\b/, 'analyzer contract block must keep agent: analyzer');
    assert.match(
      md,
      /CONSPECTER-OUTPUT-CONTRACT/,
      'analyst.md must carry the conspecter contract block',
    );
    assert.match(
      md,
      /agent:\s*conspecter\b/,
      'conspecter contract block must keep agent: conspecter',
    );
  });

  it('runtime config: analyst exists with the mechanical network denial and knowledge-only edit scope', () => {
    assert.ok(agents.analyst, '.opencode/opencode.jsonc must define the analyst agent');
    assert.equal(agents.analyzer, undefined, 'old analyzer agent entry must be removed');
    assert.equal(agents.conspecter, undefined, 'old conspecter agent entry must be removed');

    const rules = agents.analyst.permissions ?? [];
    for (const tool of [
      'webfetch',
      'websearch',
      'fetch-source',
      'shell',
      'subagent',
      'ast_grep_search',
    ]) {
      assert.equal(effectiveEffect(rules, tool), 'deny', `analyst must mechanically deny ${tool}`);
    }
    for (const prefix of ['context7_', 'gh_grep_']) {
      const hasPrefixDeny = rules.some(
        (rule) =>
          rule.effect === 'deny' &&
          (String(rule.action).startsWith(prefix) || rule.action === `${prefix}*`),
      );
      assert.ok(
        hasPrefixDeny || effectiveEffect(rules, `${prefix}probe`) === 'deny',
        `analyst must mechanically deny ${prefix}*`,
      );
      const hasPrefixAllow = rules.some(
        (rule) =>
          rule.effect === 'allow' &&
          (String(rule.action).startsWith(prefix) || rule.action === `${prefix}*`),
      );
      assert.ok(!hasPrefixAllow, `analyst must not allow ${prefix}*`);
    }

    const editRules = rules.filter((rule) => rule.action === 'edit');
    const denyIndex = editRules.findIndex(
      (rule) => rule.resource === '*' && rule.effect === 'deny',
    );
    const allowIndices = editRules
      .map((rule, index) => ({ rule, index }))
      .filter(({ rule }) => rule.effect === 'allow');
    assert.ok(denyIndex >= 0, 'analyst must deny edit globally');
    assert.deepEqual(
      allowIndices.map(({ rule }) => rule.resource).sort(),
      ['knowledge/*'],
      'analyst edit allow must be knowledge/* only',
    );
    assert.ok(
      denyIndex < allowIndices[0].index,
      'analyst edit allow must follow the catch-all deny',
    );
  });

  it('runtime config: orchestrator delegates to analyst and researcher, not retired lanes', () => {
    const orchestratorRules = agents.orchestrator?.permissions ?? [];
    const subagentAllows = orchestratorRules
      .filter((rule) => rule.action === 'subagent' && rule.effect === 'allow')
      .map((rule) => rule.resource);
    assert.ok(subagentAllows.includes('analyst'), 'orchestrator must allow subagent analyst');
    assert.ok(subagentAllows.includes('researcher'), 'orchestrator must allow subagent researcher');
    assert.ok(
      !subagentAllows.includes('analyzer'),
      'orchestrator must not allow subagent analyzer',
    );
    assert.ok(
      !subagentAllows.includes('conspecter'),
      'orchestrator must not allow subagent conspecter',
    );
  });

  it('runtime config: researcher keeps fetch-source, knowledge edit allows and deny surface', () => {
    assert.ok(agents.researcher, 'researcher agent must remain');
    const rules = agents.researcher.permissions ?? [];
    assert.ok(
      rules.some(
        (rule) =>
          rule.action === 'fetch-source' && rule.resource === '*' && rule.effect === 'allow',
      ),
      'researcher must keep the fetch-source allow',
    );
    const editAllows = rules
      .filter((rule) => rule.action === 'edit' && rule.effect === 'allow')
      .map((rule) => rule.resource)
      .sort();
    assert.deepEqual(
      editAllows,
      ['.opencode/oh-my-opencode-slim/knowledge/*', 'knowledge/*'].sort(),
    );
    for (const action of ['edit', 'shell', 'subagent', 'webfetch']) {
      assert.ok(
        rules.some(
          (rule) => rule.action === action && rule.resource === '*' && rule.effect === 'deny',
        ),
        `researcher must deny ${action} catch-all`,
      );
    }
  });

  it('OMO preset: one analyst seat with approved EBDV V1 shape replaces analyzer and conspecter', () => {
    assert.ok(preset.analyst, 'mimo-balanced preset must carry the analyst seat');
    assert.equal(preset.analyzer, undefined, 'analyzer seat must be removed');
    assert.equal(preset.conspecter, undefined, 'conspecter seat must be removed');
    assert.deepEqual(
      preset.analyst.model,
      ['opencode-go/deepseek-v4.1-flash', 'opencode-go/glm-5.3-flash'],
      'analyst seat must use the ticket-approved primary model with glm-5.3-flash fallback',
    );
    assert.equal(preset.analyst.variant, 'high', 'analyst seat must pin variant high');
    assert.equal(preset.analyst.temperature, 0.1, 'analyst seat must pin temperature 0.1');
    assert.deepEqual(
      preset.analyst.skills,
      ['mermaid-diagramming'],
      'analyst seat must pin the mermaid-diagramming skill',
    );
    assert.deepEqual(preset.analyst.mcps, [], 'analyst seat must declare mcps: []');

    assert.ok(
      omoAgents.analyst && typeof omoAgents.analyst.orchestratorPrompt === 'string',
      'agents routing block must carry analyst orchestratorPrompt text',
    );
    assert.ok(
      omoAgents.analyst.orchestratorPrompt.trim().length > 0,
      'analyst routing text must be non-empty',
    );
    assert.equal(omoAgents.analyzer, undefined, 'agents routing block must drop analyzer');
    assert.equal(omoAgents.conspecter, undefined, 'agents routing block must drop conspecter');
    assert.deepEqual(
      preset.researcher?.mcps,
      ['context7', 'gh_grep'],
      'researcher external retrieval MCP seat must drop unresolved websearch (DIA-261217-j2xj)',
    );
  });

  it('AGENTS.md section 9 lists analyst and drops analyzer/conspecter rows', () => {
    const sectionStart = agentsMd.indexOf('## 9. Agent Naming Convention');
    assert.ok(sectionStart >= 0, 'AGENTS.md section 9 heading must exist');
    const section = agentsMd.slice(sectionStart);
    const names = section
      .split('\n')
      .filter((line) => line.trim().startsWith('|'))
      .map((line) => (line.split('|')[2] ?? '').replace(/`/g, '').trim());
    assert.ok(names.includes('analyst'), 'section 9 must list the analyst internal name');
    assert.ok(!names.includes('analyzer'), 'section 9 must drop the analyzer row');
    assert.ok(!names.includes('conspecter'), 'section 9 must drop the conspecter row');
  });

  it('model registry: lane lists and routing table use analyst, not analyzer/conspecter', () => {
    const registry = readRoot('knowledge/model-registry.yaml');
    const laneValues = registry
      .split('\n')
      .map((line) => {
        const match = line.match(/^\s+lane:\s*(.*)$/);
        if (!match) return null;
        return match[1].split('#')[0].trim();
      })
      .filter((value) => value !== null);
    assert.ok(laneValues.length > 0, 'model registry must carry lane entries');
    for (const value of laneValues) {
      assert.doesNotMatch(
        value,
        /"analyzer"|'analyzer'|\banalyzer\b/,
        `stale analyzer lane: ${value}`,
      );
      assert.doesNotMatch(
        value,
        /"conspecter"|'conspecter'|\bconspecter\b/,
        `stale conspecter lane: ${value}`,
      );
    }
    assert.ok(
      laneValues.some((value) => /["']analyst["']/.test(value)),
      'at least one live lane list must name analyst',
    );
    const routing = registry.slice(registry.indexOf('routing_table:'));
    assert.match(
      routing,
      /rung:\s*"Analyzer"[\s\S]*?lane:\s*"analyst"/,
      'routing table Analyzer rung must route the analyst lane',
    );
  });

  it('runtime config: analyst explicitly denies the envsitter mutator family', () => {
    assert.ok(agents.analyst, '.opencode/opencode.jsonc must define the analyst agent');
    const rules = agents.analyst.permissions ?? [];
    const envsitterMutators = [
      'envsitter_set',
      'envsitter_delete',
      'envsitter_format',
      'envsitter_reorder',
      'envsitter_unset',
      'envsitter_add',
      'envsitter_copy',
    ];
    const missing = envsitterMutators.filter(
      (action) =>
        !rules.some(
          (rule) =>
            rule.effect === 'deny' && rule.resource === '*' && wildcardMatcher(rule.action, action),
        ),
    );
    assert.deepEqual(
      missing,
      [],
      `analyst must explicitly deny envsitter mutators; missing: ${missing.join(', ')}`,
    );
  });

  it('analyst.md pins the dual-marker MODE_ERROR stop contract (immediate stop, no artifact)', () => {
    const md = readRoot('.opencode/agents/analyst.md');
    const modeErrorStart = md.indexOf('MODE_ERROR');
    assert.ok(modeErrorStart >= 0, 'analyst.md must name the MODE_ERROR stop contract');
    const modeErrorSection = md.slice(Math.max(0, modeErrorStart - 400), modeErrorStart + 800);
    assert.match(
      modeErrorSection,
      /ROLE:\s*analyze/,
      'MODE_ERROR contract must cover the ROLE: analyze dual-marker case',
    );
    assert.match(
      modeErrorSection,
      /ROLE:\s*conspect/,
      'MODE_ERROR contract must cover the ROLE: conspect dual-marker case',
    );
    assert.match(
      modeErrorSection,
      /stop immediately/i,
      'MODE_ERROR contract must require an immediate stop',
    );
    assert.match(
      modeErrorSection,
      /do not write any artifact|no artifact/i,
      'MODE_ERROR contract must forbid writing an artifact',
    );
  });

  it('analyst.md and orchestrator.md pin the mode-to-type ID mapping and both path shapes', () => {
    const analystMd = readRoot('.opencode/agents/analyst.md');
    const orchestratorMd = readRoot('.opencode/oh-my-opencode-slim/orchestrator.md');
    for (const [label, text] of [
      ['analyst.md', analystMd],
      ['orchestrator.md', orchestratorMd],
    ]) {
      assert.match(
        text,
        /ROLE:\s*analyze`?\s*->\s*`?scripts\/allocate-id ana\b/,
        `${label} must map ROLE: analyze to scripts/allocate-id ana`,
      );
      assert.match(
        text,
        /ROLE:\s*conspect`?\s*->\s*`?scripts\/allocate-id res\b/,
        `${label} must map ROLE: conspect to scripts/allocate-id res`,
      );
      assert.match(
        text,
        /knowledge\/ana-YYMMDD-<rand4>-<slug>\//,
        `${label} must name the analyze folder shape knowledge/ana-YYMMDD-<rand4>-<slug>/`,
      );
      assert.match(
        text,
        /knowledge\/res-YYMMDD-<rand4>-<slug>\//,
        `${label} must name the conspect folder shape knowledge/res-YYMMDD-<rand4>-<slug>/`,
      );
    }
    assert.match(
      analystMd,
      /knowledge\/ana\*\/\*-report\.md/,
      'analyst.md must cover the knowledge/ana*/*-report.md path shape',
    );
    assert.match(
      analystMd,
      /knowledge\/res\*\/\*-conspect\.md/,
      'analyst.md must cover the knowledge/res*/*-conspect.md path shape',
    );
  });

  it('orchestrator.md: analyst dispatch template uses a valid standalone mode marker, not a pipe placeholder', () => {
    const lines = orchPrompt.split('\n');
    const start = lines.findIndex((line) => /#\s*analyst dispatch/i.test(line));
    assert.ok(start >= 0, 'orchestrator.md must carry the analyst dispatch template');
    let end = start + 1;
    while (end < lines.length && lines[end].trim() !== '') end += 1;
    const blockLines = lines.slice(start, end);
    // Normalize markdown code-block indentation before asserting exact column-0 ROLE syntax.
    const indents = blockLines
      .filter((line) => line.trim() !== '')
      .map((line) => line.match(/^[ \t]*/)[0].length);
    const commonIndent = Math.min(...indents);
    const normalizedLines = blockLines.map((line) =>
      line.trim() === '' ? '' : line.slice(commonIndent),
    );
    const blockText = normalizedLines.join('\n');
    const markerLines = normalizedLines.filter((line) => /^ROLE:/.test(line));
    assert.equal(
      markerLines.length,
      1,
      `analyst dispatch template must have exactly one column-0 mode marker line; found ${markerLines.length}: ${JSON.stringify(markerLines)}`,
    );
    const markerLine = markerLines[0];
    assert.match(
      markerLine,
      /^ROLE:\s*(?:analyze|conspect)\s*$/,
      'analyst mode marker line must be a valid standalone column-0 ROLE: analyze or ROLE: conspect line',
    );
    assert.doesNotMatch(
      blockText,
      /^[ \t]+ROLE:/m,
      'analyst dispatch template must not indent the mode marker off column 0 after normalization',
    );
    assert.doesNotMatch(
      blockText,
      /\bROLE:\s*[<(]\s*(?:analyze\s*\|\s*conspect|conspect\s*\|\s*analyze)\s*[)>]/,
      'analyst dispatch template must not use an ambiguous pipe placeholder',
    );
    assert.match(
      blockText,
      /\banalyze\b/i,
      'analyst dispatch template must name the analyze choice',
    );
    assert.match(
      blockText,
      /\bconspect\b/i,
      'analyst dispatch template must name the conspect choice',
    );
    assert.match(
      blockText,
      /\b(?:choose|pick|select)\s+(?:exactly\s+)?one\b/i,
      'analyst dispatch template must state an explicit single-choice mode rule',
    );
    assert.match(
      blockText,
      /ACTIVE_MODE:/,
      'analyst dispatch template must keep the ACTIVE_MODE reporting requirement',
    );
  });

  it('REFERENCE-ONLY.md: retired-lane wording names the former analyzer lane, not retired analyzer lanes', () => {
    const refDoc = readRoot('.opencode/oh-my-opencode-slim/REFERENCE-ONLY.md');
    assert.doesNotMatch(
      refDoc,
      /retired analyzer lanes/i,
      'must not conflate Wave A analyzer merge with retired analyzer lanes',
    );
    assert.match(
      refDoc,
      /former analyzer(?:\s*\/\s*conspecter|\s+and\s+conspecter)?\s+lanes?/i,
      'must use former analyzer lane wording',
    );
  });
});

// ============================================================================
// S10 DIA-261216-lird: agent-consolidation Wave B (ai-auditor folded into
// reviewer as ROLE: review | audit). Tests the live roster lockstep,
// least-privilege read-only reviewer permissions, the new reviewer model seat,
// the DIA-260929-yanz websearch drift invariant, and the two-mode prompt
// contract. Historical tickets, archived learnings and old CHANGELOG entries
// are deliberately not scanned.
// ============================================================================
describe('S10 DIA-261216-lird agent-consolidation Wave B (ai-auditor -> reviewer)', () => {
  const agents = opencodeConfig.agents ?? {};
  const preset = omoConfig.presets?.['mimo-balanced'] ?? {};
  const omoAgents = omoConfig.agents ?? {};
  const reviewerMd = readRoot('.opencode/oh-my-opencode-slim/reviewer.md');
  const orchestratorMd = readRoot('.opencode/oh-my-opencode-slim/orchestrator.md');
  const registry = readRoot('knowledge/model-registry.yaml');

  function wildcardMatcher(pattern, value) {
    const escaped = String(pattern)
      .replace(/[.+^${}()|[\]\\]/g, '\\$&')
      .replace(/\*/g, '.*')
      .replace(/\?/g, '.');
    return new RegExp(`^${escaped}$`).test(String(value));
  }

  function effectiveEffect(agentRuleset, tool) {
    let effect = 'allow';
    for (const rule of agentRuleset) {
      if (wildcardMatcher(rule.action, tool) && wildcardMatcher(rule.resource, '*')) {
        effect = rule.effect;
      }
    }
    return effect;
  }

  function sectionOf(text, heading) {
    const start = text.indexOf(heading);
    assert.ok(start >= 0, `missing heading: ${heading}`);
    const rest = text.slice(start);
    const next = rest.slice(1).search(/\n## /);
    return next === -1 ? rest : rest.slice(0, next + 1);
  }

  it('runtime config: ai-auditor agent and orchestrator subagent allow are removed', () => {
    assert.ok(agents.reviewer, '.opencode/opencode.jsonc must keep the reviewer agent');
    assert.equal(
      agents['ai-auditor'],
      undefined,
      '.opencode/opencode.jsonc must drop the ai-auditor agent block',
    );
    const orchestratorRules = agents.orchestrator?.permissions ?? [];
    const subagentAllows = orchestratorRules
      .filter((rule) => rule.action === 'subagent' && rule.effect === 'allow')
      .map((rule) => rule.resource);
    assert.ok(subagentAllows.includes('reviewer'), 'orchestrator must allow subagent reviewer');
    assert.ok(
      !subagentAllows.includes('ai-auditor'),
      'orchestrator must drop the ai-auditor subagent allow',
    );
  });

  it('OMO config: ai-auditor preset/routing seats are removed and reviewer moves to glm-5.3 with minimax fallback', () => {
    assert.equal(
      preset['ai-auditor'],
      undefined,
      'mimo-balanced preset must drop the ai-auditor seat',
    );
    assert.equal(
      omoAgents['ai-auditor'],
      undefined,
      'OMO agents routing block must drop the ai-auditor entry',
    );
    assert.ok(preset.reviewer, 'mimo-balanced preset must keep the reviewer seat');
    assert.deepEqual(
      preset.reviewer.model,
      ['opencode-go/glm-5.3', 'opencode-go/minimax-m3.1-flash'],
      'reviewer seat must use glm-5.3 primary with minimax-m3.1-flash fallback',
    );
    assert.equal(
      Object.prototype.hasOwnProperty.call(preset.reviewer, 'variant'),
      false,
      'reviewer seat must omit the variant key because glm-5.3 declares no variants',
    );
    assert.deepEqual(preset.reviewer.mcps, [], 'reviewer seat must declare mcps: []');
    assert.ok(
      omoAgents.reviewer && typeof omoAgents.reviewer.orchestratorPrompt === 'string',
      'OMO agents routing block must keep the reviewer orchestratorPrompt',
    );
    for (const [lane, entry] of Object.entries(omoAgents)) {
      assert.ok(
        !String(entry?.orchestratorPrompt ?? '').includes('ai-auditor'),
        `OMO orchestratorPrompt for ${lane} must not mention retired ai-auditor`,
      );
    }
  });

  it('agent definitions directory: ai-auditor.md is removed while reviewer prompt remains', () => {
    assert.ok(
      !existsSync(join(TEST_ROOT, '.opencode/agents/ai-auditor.md')),
      '.opencode/agents/ai-auditor.md must be removed',
    );
    assert.ok(
      existsSync(join(TEST_ROOT, '.opencode/oh-my-opencode-slim/reviewer.md')),
      '.opencode/oh-my-opencode-slim/reviewer.md must remain the reviewer prompt',
    );
  });

  it('AGENTS.md sections 2.5 and 9 drop ai-auditor', () => {
    const section25 = sectionOf(agentsMd, '### 2.5 ');
    assert.doesNotMatch(
      section25,
      /ai-auditor/i,
      'AGENTS.md section 2.5 must drop ai-auditor from the config-change workflow',
    );
    const section9 = sectionOf(agentsMd, '## 9. Agent Naming Convention');
    const names = section9
      .split('\n')
      .filter((line) => line.trim().startsWith('|'))
      .map((line) => (line.split('|')[2] ?? '').replace(/`/g, '').trim());
    assert.ok(names.includes('reviewer'), 'section 9 must keep the reviewer internal name');
    assert.ok(!names.includes('ai-auditor'), 'section 9 must drop the ai-auditor row');
  });

  it('orchestrator.md and delegation directory drop ai-auditor', () => {
    assert.doesNotMatch(
      orchestratorMd,
      /ai-auditor/i,
      'orchestrator.md must not mention the retired ai-auditor lane',
    );
    const directoryStart = orchestratorMd.indexOf('## DELEGATION DIRECTORY');
    assert.ok(directoryStart >= 0, 'orchestrator.md must carry DELEGATION DIRECTORY');
    const directory = orchestratorMd.slice(directoryStart);
    assert.doesNotMatch(directory, /ai-auditor/i, 'DELEGATION DIRECTORY must drop ai-auditor');
    assert.match(directory, /\breviewer\s*:/i, 'DELEGATION DIRECTORY must keep the reviewer lane');
  });

  it('model registry: active lane fields drop ai-auditor and glm-5.3 carries the reviewer seat', () => {
    const laneValues = registry
      .split('\n')
      .map((line) => {
        const match = line.match(/^\s+lane:\s*(.*)$/);
        if (!match) return null;
        return match[1].split('#')[0].trim();
      })
      .filter((value) => value !== null);
    assert.ok(laneValues.length > 0, 'model registry must carry lane entries');
    for (const value of laneValues) {
      assert.doesNotMatch(
        value,
        /"ai-auditor"|'ai-auditor'|\bai-auditor\b/,
        `stale ai-auditor lane: ${value}`,
      );
    }
    assert.ok(
      laneValues.some((value) => /["']reviewer["']/.test(value)),
      'at least one live lane list must name reviewer',
    );
    const step5Start = registry.indexOf('model_id: "opencode-go/glm-5.3"');
    assert.ok(step5Start >= 0, 'model registry must keep the glm-5.3 model entry');
    const step5Rest = registry.slice(step5Start);
    const nextModel = step5Rest.slice(1).search(/\n {2}- model_id:/);
    const step5 = nextModel === -1 ? step5Rest : step5Rest.slice(0, nextModel + 1);
    assert.match(
      step5,
      /^\s+lane:\s*\[[^\]]*["']reviewer["'][^\]]*\]/m,
      'glm-5.3 lane list must include reviewer',
    );
    assert.match(
      step5,
      /^\s+fallback:\s*\[[^\]]*["']opencode-go\/minimax-m3\.1-flash["'][^\]]*\]/m,
      'glm-5.3 fallback must include opencode-go/minimax-m3.1-flash',
    );
  });

  it('reviewer permissions: least-privilege read-only map with wildcard network/env denies', () => {
    const rules = agents.reviewer?.permissions ?? [];
    for (const tool of ['edit', 'shell', 'subagent', 'ast_grep_replace', 'webfetch', 'websearch']) {
      assert.ok(
        rules.some(
          (rule) => rule.action === tool && rule.resource === '*' && rule.effect === 'deny',
        ),
        `reviewer must deny ${tool} catch-all`,
      );
      assert.equal(effectiveEffect(rules, tool), 'deny', `reviewer must effectively deny ${tool}`);
    }
    for (const prefix of ['context7_', 'gh_grep_', 'envsitter_']) {
      assert.ok(
        rules.some(
          (rule) => rule.action === `${prefix}*` && rule.resource === '*' && rule.effect === 'deny',
        ),
        `reviewer must deny ${prefix}* wildcard`,
      );
      assert.equal(
        effectiveEffect(rules, `${prefix}probe`),
        'deny',
        `reviewer must effectively deny ${prefix}*`,
      );
    }
    for (const tool of ['read', 'glob', 'grep', 'ast_grep_search']) {
      assert.equal(effectiveEffect(rules, tool), 'allow', `reviewer must allow ${tool}`);
    }
    const allowActions = rules.filter((rule) => rule.effect === 'allow').map((rule) => rule.action);
    assert.deepEqual(
      [...new Set(allowActions)].sort(),
      ['ast_grep_search', 'glob', 'grep', 'read'],
      'reviewer allow surface must be read/glob/grep/ast_grep_search only (no network/write grants)',
    );
  });

  it('DIA-260929-yanz invariant: reviewer has explicit websearch deny, no ai-auditor seat, empty mcps', () => {
    const rules = agents.reviewer?.permissions ?? [];
    assert.ok(
      rules.some(
        (rule) => rule.action === 'websearch' && rule.resource === '*' && rule.effect === 'deny',
      ),
      'reviewer must explicitly deny websearch (DIA-260929-yanz)',
    );
    assert.equal(
      preset['ai-auditor'],
      undefined,
      'the ai-auditor seat must be removed from the preset',
    );
    assert.deepEqual(preset.reviewer?.mcps, [], 'reviewer mcps must stay empty');
  });

  it('reviewer.md: both ROLE modes plus strict MODE_ERROR contract', () => {
    assert.match(reviewerMd, /ROLE:\s*review/, 'reviewer.md must expose ROLE: review');
    assert.match(reviewerMd, /ROLE:\s*audit/, 'reviewer.md must expose ROLE: audit');
    const modeErrorStart = reviewerMd.indexOf('MODE_ERROR');
    assert.ok(modeErrorStart >= 0, 'reviewer.md must name the MODE_ERROR stop contract');
    const modeErrorSection = reviewerMd.slice(
      Math.max(0, modeErrorStart - 400),
      modeErrorStart + 1200,
    );
    assert.match(modeErrorSection, /missing/i, 'MODE_ERROR must cover a missing ROLE marker');
    assert.match(modeErrorSection, /unknown/i, 'MODE_ERROR must cover an unknown ROLE marker');
    assert.match(
      modeErrorSection,
      /dual|both/i,
      'MODE_ERROR must cover dual/conflicting ROLE markers',
    );
    assert.match(modeErrorSection, /stop/i, 'MODE_ERROR must require stopping');
    assert.match(modeErrorSection, /ROLE:\s*review/, 'MODE_ERROR must name ROLE: review');
    assert.match(modeErrorSection, /ROLE:\s*audit/, 'MODE_ERROR must name ROLE: audit');
  });

  it('reviewer.md: ACTIVE_MODE reporting, two-axis review, audit section 2.5 advisory, ai-specialist separation', () => {
    assert.match(reviewerMd, /ACTIVE_MODE/, 'reviewer.md must require ACTIVE_MODE reporting');
    assert.match(
      reviewerMd,
      /two\s+(?:INDEPENDENT\s+)?axes/i,
      'ROLE: review must keep the two-axis review contract',
    );
    assert.match(reviewerMd, /Standards/, 'ROLE: review must keep the Standards axis');
    assert.match(reviewerMd, /Spec fidelity|## Spec\b/i, 'ROLE: review must keep the Spec axis');
    assert.match(
      reviewerMd,
      /section\s+2\.5/i,
      'ROLE: audit must expose the AGENTS.md section 2.5 audit mode',
    );
    assert.match(reviewerMd, /advisory/i, 'ROLE: audit must be advisory-not-binding');
    assert.match(reviewerMd, /ai-specialist/i, 'reviewer.md must name ai-specialist');
    assert.match(
      reviewerMd,
      /ai-specialist[\s\S]{0,400}(?:separate|distinct|retains|remains|Phases?|research)|(?:separate|distinct|retains|remains|Phases?|research)[\s\S]{0,400}ai-specialist/i,
      'reviewer.md must keep ai-specialist separate from the audit role',
    );
  });
});
