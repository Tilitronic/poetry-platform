#!/usr/bin/env node
/**
 * DIA-261217-2fgk Wave C RED suite (test-author lane, DIA-175 separation).
 *
 * Pins the final Wave C state: the designer subagent is mechanically
 * disabled/retired, the fleet lockstep drops designer while keeping the
 * 10-subagent roster and observer, UI craft lives in the coder skill
 * `.opencode/skills/ui-craft/SKILL.md`, stale *_append.md references are
 * gone from the config/plugin gate, and the dependent ticket + changelog
 * bookkeeping lands.
 *
 * Plain node ESM, zero npm deps (node:test + assert), same pattern as
 * scripts/__tests__/batch-d-infra.test.mjs.
 *
 * Run: node scripts/__tests__/dia261217-2fgk-retire-designer.test.mjs
 */
import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

function repoRootOf(moduleUrl) {
  return resolve(dirname(fileURLToPath(moduleUrl)), '../..');
}
const REPO_ROOT = repoRootOf(import.meta.url);
const TEST_ROOT = process.env.TEST_ROOT || REPO_ROOT;

const readRoot = (rel) => readFileSync(join(TEST_ROOT, rel), 'utf8');

/** JSONC comment/trailing-comma stripper that respects string literals. */
function stripJsonc(src) {
  let out = '';
  let inStr = false;
  let inLine = false;
  let inBlock = false;
  for (let i = 0; i < src.length; i += 1) {
    const ch = src[i];
    const next = src[i + 1];
    if (inLine) {
      if (ch === '\n') {
        inLine = false;
        out += ch;
      }
      continue;
    }
    if (inBlock) {
      if (ch === '*' && next === '/') {
        inBlock = false;
        i += 1;
      }
      continue;
    }
    if (inStr) {
      out += ch;
      if (ch === '\\') {
        out += next ?? '';
        i += 1;
        continue;
      }
      if (ch === '"') inStr = false;
      continue;
    }
    if (ch === '"') {
      inStr = true;
      out += ch;
      continue;
    }
    if (ch === '/' && next === '/') {
      inLine = true;
      i += 1;
      continue;
    }
    if (ch === '/' && next === '*') {
      inBlock = true;
      i += 1;
      continue;
    }
    if (ch === ',') {
      let j = i + 1;
      while (j < src.length && /\s/.test(src[j])) j += 1;
      if (src[j] === '}' || src[j] === ']') continue;
      out += ch;
      continue;
    }
    out += ch;
  }
  return out;
}

const parseJsonc = (rel) => JSON.parse(stripJsonc(readRoot(rel)));

/**
 * Minimal YAML frontmatter parser for SKILL.md/ticket frontmatter.
 * Supports top-level `key: value`, quoted scalars, and `>`/`|` blocks; a
 * non-indented line without a colon is a parse failure.
 */
function parseFrontmatter(markdown, label) {
  const lines = markdown.replace(/\r\n/g, '\n').split('\n');
  assert.equal(lines[0], '---', `${label}: frontmatter must start on line 1 with ---`);
  let end = -1;
  for (let i = 1; i < lines.length; i += 1) {
    if (lines[i] === '---') {
      end = i;
      break;
    }
  }
  assert.ok(end > 0, `${label}: closing frontmatter delimiter not found`);

  const data = {};
  let currentKey = null;
  let blockMode = null;
  let blockLines = [];
  const flushBlock = () => {
    if (currentKey !== null && blockMode) {
      data[currentKey] = blockLines.join(blockMode === '>' ? ' ' : '\n').trim();
      currentKey = null;
      blockMode = null;
      blockLines = [];
    }
  };

  for (let i = 1; i < end; i += 1) {
    const line = lines[i];
    if (!line.trim() || line.trim().startsWith('#')) continue;
    if (/^\s/.test(line)) {
      if (blockMode) blockLines.push(line.trim());
      continue;
    }
    flushBlock();
    const match = line.match(/^([A-Za-z0-9_-]+):(?:\s*(.*))?$/);
    assert.ok(match, `${label}: malformed frontmatter line ${JSON.stringify(line)}`);
    const key = match[1];
    let value = (match[2] ?? '').trim();
    if (value === '>' || value === '|') {
      currentKey = key;
      blockMode = value;
      blockLines = [];
      continue;
    }
    if (value === '') {
      data[key] = '';
      continue;
    }
    if (
      (value.startsWith('"') && value.endsWith('"')) ||
      (value.startsWith("'") && value.endsWith("'"))
    ) {
      value = value.slice(1, -1);
    }
    data[key] = value;
  }
  flushBlock();
  return { data, body: lines.slice(end + 1).join('\n') };
}

function sectionAfter(text, heading) {
  const start = text.indexOf(heading);
  assert.ok(start >= 0, `missing section heading ${JSON.stringify(heading)}`);
  const rest = text.slice(start + heading.length);
  const next = rest.search(/\n## /);
  return next >= 0 ? rest.slice(0, next) : rest;
}

describe('DIA-261217-2fgk Wave C: designer mechanically disabled', () => {
  const omoConfig = parseJsonc('.opencode/oh-my-opencode-slim.jsonc');
  const opencodeConfig = parseJsonc('.opencode/opencode.jsonc');
  const preset = omoConfig.presets['mimo-balanced'];

  it('oh-my-opencode-slim disabled_agents includes designer and keeps the native aliases', () => {
    const disabled = omoConfig.disabled_agents;
    assert.ok(Array.isArray(disabled), 'disabled_agents must be an array');
    assert.ok(disabled.includes('designer'), 'disabled_agents must include "designer"');
    assert.ok(!disabled.includes('observer'), 'disabled_agents must NOT include "observer"');
    for (const lane of ['oracle', 'fixer', 'explorer', 'librarian']) {
      assert.ok(disabled.includes(lane), `disabled_agents must still include "${lane}"`);
    }
  });

  it('mimo-balanced preset has no designer key and still has observer', () => {
    assert.ok(preset && typeof preset === 'object', 'missing mimo-balanced');
    assert.ok(
      !Object.prototype.hasOwnProperty.call(preset, 'designer'),
      'mimo-balanced must have no designer key',
    );
    assert.ok(
      Object.prototype.hasOwnProperty.call(preset, 'observer'),
      'mimo-balanced must retain observer',
    );
  });

  it('opencode.jsonc has no designer agent block and no designer subagent allow', () => {
    const agents = opencodeConfig.agents;
    assert.ok(agents && typeof agents === 'object', 'missing agents block');
    assert.ok(
      !Object.prototype.hasOwnProperty.call(agents, 'designer'),
      'opencode.jsonc must have no designer agent block',
    );
    assert.ok(
      Object.prototype.hasOwnProperty.call(agents, 'observer'),
      'opencode.jsonc must retain observer agent block',
    );
    const orchestratorPermissions = agents.orchestrator?.permissions;
    assert.ok(Array.isArray(orchestratorPermissions), 'orchestrator permissions ruleset missing');
    const allowFor = (resource) =>
      orchestratorPermissions.some(
        (rule) =>
          rule &&
          rule.action === 'subagent' &&
          rule.resource === resource &&
          rule.effect === 'allow',
      );
    assert.ok(!allowFor('designer'), 'orchestrator must have no subagent allow for designer');
    assert.ok(allowFor('observer'), 'orchestrator must retain the subagent allow for observer');
  });

  it('no designer agent definition file or slim top-level agents.designer entry exists', () => {
    assert.equal(
      existsSync(join(TEST_ROOT, '.opencode/agents/designer.md')),
      false,
      '.opencode/agents/designer.md must not exist after designer retirement',
    );
    const slimAgents = omoConfig.agents;
    assert.ok(slimAgents && typeof slimAgents === 'object', 'missing slim agents block');
    assert.ok(
      !Object.prototype.hasOwnProperty.call(slimAgents, 'designer'),
      'slim config top-level agents.designer must not exist',
    );
    assert.ok(
      Object.prototype.hasOwnProperty.call(preset, 'observer'),
      'observer must remain active after designer retirement',
    );
  });
});

describe('DIA-261217-2fgk Wave C: fleet lockstep (10 subagents)', () => {
  const omoConfig = parseJsonc('.opencode/oh-my-opencode-slim.jsonc');
  const preset = omoConfig.presets['mimo-balanced'];

  it('mimo-balanced preset has exactly the 10 active subagent keys', () => {
    const subagentKeys = Object.keys(preset).filter((k) => k !== 'orchestrator');
    assert.equal(
      subagentKeys.length,
      10,
      `expected 10 subagent keys, got ${subagentKeys.length}: ${subagentKeys.join(', ')}`,
    );
    assert.deepEqual(
      new Set(subagentKeys),
      new Set([
        'openspec-plan',
        'coder',
        'reviewer',
        'analyst',
        'observer',
        'ai-specialist',
        'memory-manager',
        'code-navigator',
        'researcher',
        'architector',
      ]),
    );
  });

  it('AGENTS.md section 9 keeps the designer row but marks it disabled, observer stays active', () => {
    const section = sectionAfter(readRoot('AGENTS.md'), '## 9. Agent Naming Convention');
    const designerRow = section
      .split('\n')
      .find((line) => /^\|/.test(line) && /`designer`/.test(line));
    assert.ok(designerRow, 'section 9 must retain the designer row');
    assert.match(designerRow, /disabled/i, 'designer row must be marked disabled');
    const observerRow = section
      .split('\n')
      .find((line) => /^\|/.test(line) && /`observer`/.test(line));
    assert.ok(observerRow, 'section 9 must retain the observer row');
    assert.doesNotMatch(observerRow, /disabled/i, 'observer row must stay active (not disabled)');
  });

  it('orchestrator.md DELEGATION DIRECTORY drops designer and keeps observer', () => {
    const directory = sectionAfter(
      readRoot('.opencode/oh-my-opencode-slim/orchestrator.md'),
      '## DELEGATION DIRECTORY',
    );
    assert.doesNotMatch(
      directory,
      /^\s*-\s*designer\b/m,
      'DELEGATION DIRECTORY must have no designer line',
    );
    assert.match(directory, /^\s*-\s*observer\b/m, 'DELEGATION DIRECTORY must retain observer');
  });

  it('delegation-observer.ts NO_TICKET_REQUIRED_LANES excludes designer and includes observer', () => {
    const src = readRoot('.opencode/plugins/delegation-observer.ts');
    const match = src.match(/const NO_TICKET_REQUIRED_LANES = new Set\(\[([\s\S]*?)\]\)/);
    assert.ok(match, 'NO_TICKET_REQUIRED_LANES Set literal not found');
    const lanes = [...match[1].matchAll(/"([^"]+)"/g)].map((m) => m[1]);
    assert.ok(!lanes.includes('designer'), 'NO_TICKET_REQUIRED_LANES must exclude designer');
    assert.ok(lanes.includes('observer'), 'NO_TICKET_REQUIRED_LANES must include observer');
  });

  it('knowledge/model-registry.yaml has no active designer lane membership', () => {
    const lines = readRoot('knowledge/model-registry.yaml').split(/\r?\n/);
    const laneArrays = [];
    for (const line of lines) {
      const match = line.match(/^\s*lane:\s*\[([^\]]*)\]/);
      if (!match) continue;
      const lanes = [...match[1].matchAll(/"([^"]+)"/g)].map((m) => m[1]);
      laneArrays.push(lanes);
    }
    assert.ok(laneArrays.length > 0, 'no lane arrays parsed from model-registry.yaml');
    assert.ok(
      laneArrays.some((lanes) => lanes.includes('observer')),
      'observer lane membership must remain in the registry',
    );
    for (const lanes of laneArrays) {
      assert.ok(
        !lanes.includes('designer'),
        `lane array still contains designer: ${JSON.stringify(lanes)}`,
      );
    }
  });
});

describe('DIA-261217-2fgk Wave C: coder ui-craft skill contract', () => {
  const skillPath = join(TEST_ROOT, '.opencode/skills/ui-craft/SKILL.md');
  const readSkill = () => {
    assert.ok(existsSync(skillPath), '.opencode/skills/ui-craft/SKILL.md must exist');
    return readFileSync(skillPath, 'utf8');
  };

  it('ui-craft SKILL.md exists with valid frontmatter and activation line', () => {
    const { data, body } = parseFrontmatter(readSkill(), '.opencode/skills/ui-craft/SKILL.md');
    assert.equal(data.name, 'ui-craft', 'frontmatter name must be "ui-craft"');
    assert.ok(
      typeof data.description === 'string' && data.description.trim().length > 0,
      'frontmatter description must be non-empty',
    );
    const firstNonBlank = body
      .split('\n')
      .map((line) => line.trim())
      .find((line) => line.length > 0);
    assert.ok(firstNonBlank, 'skill body must be non-empty');
    assert.match(
      firstNonBlank,
      /^(use when|invoke when)\b/i,
      `first non-blank body line must start with "Use when" or "Invoke when"; got ${JSON.stringify(firstNonBlank)}`,
    );
  });

  it('ui-craft SKILL.md body covers the UI contract and omits forbidden copy', () => {
    const { body } = parseFrontmatter(readSkill(), '.opencode/skills/ui-craft/SKILL.md');
    assert.match(body, /token/i, 'body must cover design tokens');
    assert.match(body, /component/i, 'body must cover components');
    assert.match(body, /typograph|font/i, 'body must cover typography');
    assert.match(body, /colou?r/i, 'body must cover color');
    assert.match(body, /spacing|padding|margin/i, 'body must cover spacing');
    assert.match(body, /responsive/i, 'body must cover responsive design');
    assert.match(body, /accessibilit|a11y/i, 'body must cover accessibility');
    assert.match(
      body,
      /playwright-browser/,
      'body must reference playwright-browser for visual verification',
    );
    assert.match(body, /visual/i, 'body must cover visual verification');
    assert.ok(
      !body.toLowerCase().includes('code perfection comes second'),
      'body must not contain the retired "code perfection comes second" copy',
    );
    const forbiddenMention = String.fromCharCode(64) + 'observer';
    assert.ok(
      !body.includes(forbiddenMention),
      'body must not contain a literal at-sign observer mention',
    );
  });

  it('oh-my-opencode-slim coder skills array includes ui-craft', () => {
    const omoConfig = parseJsonc('.opencode/oh-my-opencode-slim.jsonc');
    const coderSkills = omoConfig.presets['mimo-balanced'].coder?.skills;
    assert.ok(Array.isArray(coderSkills), 'coder skills array missing');
    assert.ok(coderSkills.includes('ui-craft'), 'coder skills array must include "ui-craft"');
  });
});

describe('DIA-261217-2fgk Wave C: *_append.md comment hygiene', () => {
  for (const rel of ['.opencode/opencode.jsonc', '.opencode/plugins/lib/routing-gate.ts']) {
    it(`${rel} contains no orchestrator_append.md or _append.md reference`, () => {
      const text = readRoot(rel);
      assert.ok(
        !text.includes('orchestrator_append.md'),
        `${rel} must contain no orchestrator_append.md reference`,
      );
      assert.ok(!text.includes('_append.md'), `${rel} must contain no _append.md reference`);
    });
  }
});

describe('DIA-261217-2fgk Wave C: ticket + changelog bookkeeping', () => {
  it('DIA-260827-ld2l ticket frontmatter status is CLOSED', () => {
    const ticketsDir = join(TEST_ROOT, 'docs/dev-infra-audit/tickets');
    const files = readdirSync(ticketsDir).filter(
      (name) => name.startsWith('DIA-260827-ld2l') && name.endsWith('.md'),
    );
    assert.equal(
      files.length,
      1,
      `expected exactly one DIA-260827-ld2l ticket file, found ${files.join(', ') || 'none'}`,
    );
    const content = readFileSync(join(ticketsDir, files[0]), 'utf8');
    const fmMatch = content.match(/^---[ \t]*\n([\s\S]*?)\n---[ \t]*$/m);
    assert.ok(fmMatch, 'DIA-260827-ld2l ticket frontmatter block not found');
    const statusMatch = fmMatch[1].match(/^status:\s*['"]?([A-Za-z_]+)['"]?\s*(?:#.*)?$/m);
    assert.ok(statusMatch, 'DIA-260827-ld2l ticket has no status field');
    assert.equal(
      statusMatch[1],
      'CLOSED',
      `DIA-260827-ld2l ticket status must be CLOSED, got ${statusMatch[1]}`,
    );
  });

  it('.opencode/CHANGELOG.yaml contains an entry naming DIA-261217-2fgk', () => {
    const changelog = readRoot('.opencode/CHANGELOG.yaml');
    assert.match(
      changelog,
      /^\s*ticket:\s*['"]?DIA-261217-2fgk['"]?\s*(?:#.*)?$/m,
      '.opencode/CHANGELOG.yaml must contain a ticket: DIA-261217-2fgk entry',
    );
  });
});
