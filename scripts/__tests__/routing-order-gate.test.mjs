#!/usr/bin/env node
/**
 * DIA-230: Routing-order gate tests (F1/F2/F3/F4 fixes).
 *
 * Tests the BLOCKING routing-order gate logic (hard throw, not advisory)
 * extracted from the delegation-observer plugin. These tests validate:
 *
 * F1: Routing check fires BEFORE ticket-gate early returns
 * F2: Prior ai-specialist gate completion is checked on disk, ticket-scoped
 * F3: Config-work pattern coverage. DIA-261112-exon B2 NARROWED the gate to
 * three path classes (.opencode/*.jsonc, .opencode/plugins/**,
 * .opencode/package.json); the prompt/doc trees (agents/, skills/, commands/,
 * rules/, AGENTS.md, practice-protected.md, orchestrator_append.md) are
 * asserted NEGATIVE so the new boundary stays visible.
 * F4: Integration tests simulating full hook control flow
 * DIA-261021-cs3v: verification-only marker exempts a coder dispatch that
 * merely names a config path; the same text without the marker still violates.
 *
 * DIA-261112-exon (Group 6): messages.jsonl is being deleted, so the gate no
 * longer scans a session-scoped paracrine row stream. ADR 16
 * (.sdd/dev-infra/architecture.md:167) re-points it at the on-disk corpus:
 * a learnings entry for the SAME ticket that names the ai-specialist lane
 * satisfies the gate. Fail-closed on a missing/unreadable learnings tree.
 *
 * Plain node ESM, zero npm deps. Imports the REAL production seam
 * (.opencode/plugins/lib/routing-gate.ts, shared with
 * delegation-observer.ts) - no local logic copies.
 *
 * Run: node scripts/__tests__/routing-order-gate.test.mjs
 * Wired into `make test-config` (DIA-260827-uv).
 */
import { describe, it, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

// --- Production imports (DIA-260827-uv a): single source of truth lives in
// .opencode/plugins/lib/routing-gate.ts, shared with delegation-observer.ts.
// No local copies of the pattern, scan, coder check, gate flow, or error text.
import {
  isConfigWorkDispatch,
  hasPriorAiSpecialistGate,
  isCoderAgent,
  evaluateRoutingGate as simulateRoutingGate,
  ROUTING_GATE_PREFIX,
  buildRoutingGateError,
} from '../../.opencode/plugins/lib/routing-gate.ts';

// Canonical gate-record header as it exists in the real corpus, e.g.
// .opencode/learnings/external-patterns/2026-09-09-dia-260909-sazr-ai-specialist-gate.md:
// a title naming the ticket, a "Ticket:" header field, and a "Source:" line
// naming the lane. The "Ticket:" bullet form ("- Ticket: DIA-...") also occurs
// in the corpus and is matched by the same predicate.
function makeGateRecord(ticketId) {
  return [
    `# AI-Specialist Gate - ${ticketId}`,
    '',
    `Ticket: ${ticketId}`,
    'Source: ai-specialist session ses_test',
    'Verdict: GO conditional',
    'Date: 2026-12-03',
    '',
  ].join('\n');
}

// --- Test suite ---
describe('DIA-230: Config-work path detection (F3)', () => {
  it('detects .opencode/plugins/ paths', () => {
    assert.ok(isConfigWorkDispatch('Edit .opencode/plugins/delegation-observer.ts'));
  });

  it('detects .opencode/*.jsonc paths (oh-my-opencode-slim.jsonc)', () => {
    assert.ok(isConfigWorkDispatch('Update .opencode/oh-my-opencode-slim.jsonc'));
  });

  // DIA-261112-exon B2: the gate covers exactly three path classes -
  // .opencode/*.jsonc, .opencode/plugins/**, .opencode/package.json. Markdown
  // prompts and docs follow the standard coder -> reviewer route, so these
  // assertions are NEGATIVE on purpose: they document the new boundary.
  it('does NOT detect orchestrator_append.md (prompt, standard route)', () => {
    assert.ok(!isConfigWorkDispatch('Add orchestrator_append.md'));
  });

  it('does NOT detect .opencode/agents/ paths (prompt, standard route)', () => {
    assert.ok(!isConfigWorkDispatch('Create .opencode/agents/new-agent.md'));
  });

  it('does NOT detect .opencode/skills/ paths (prompt, standard route)', () => {
    assert.ok(!isConfigWorkDispatch('Add .opencode/skills/new-skill/SKILL.md'));
  });

  it('does NOT detect .opencode/commands/ paths (prompt, standard route)', () => {
    assert.ok(!isConfigWorkDispatch('Create .opencode/commands/new-command.md'));
    assert.ok(!isConfigWorkDispatch('Edit .opencode/commands/deploy.sh'));
  });

  it('does NOT detect .opencode/rules/ paths (prompt, standard route)', () => {
    assert.ok(!isConfigWorkDispatch('Add .opencode/rules/new-rule.md'));
    assert.ok(!isConfigWorkDispatch('Update .opencode/rules/lint-config'));
  });

  it('detects .opencode/*.jsonc and .opencode/package.json, not a bare opencode.jsonc', () => {
    assert.ok(isConfigWorkDispatch('Update .opencode/opencode.jsonc agent config'));
    assert.ok(isConfigWorkDispatch('Add a dep in .opencode/package.json'));
    // The three gated classes are PATHS; a bare filename is not one.
    assert.ok(!isConfigWorkDispatch('Update opencode.jsonc agent config'));
  });

  it('does NOT detect AGENTS.md (prompt, standard route)', () => {
    assert.ok(!isConfigWorkDispatch('Edit AGENTS.md section 2.5'));
  });

  it('does NOT detect practice-protected.md (prompt, standard route)', () => {
    assert.ok(!isConfigWorkDispatch('Change practice-protected.md zones'));
  });

  it('does not detect non-config-work paths', () => {
    assert.ok(!isConfigWorkDispatch('Implement user profile in apps/author-studio/'));
    assert.ok(!isConfigWorkDispatch('Fix src/components/Button.tsx'));
    assert.ok(!isConfigWorkDispatch('Update packages/data-contracts'));
  });

  it('does not detect .opencode/session/ paths (runtime artifacts)', () => {
    assert.ok(!isConfigWorkDispatch('Read .opencode/session/registry.jsonl'));
  });

  it('does not detect .opencode/learnings/ paths (runtime artifacts)', () => {
    assert.ok(!isConfigWorkDispatch('Update .opencode/learnings/external-patterns/'));
  });

  it('is case-insensitive for the three gated path classes', () => {
    assert.ok(isConfigWorkDispatch('Edit .OPENCODE/OPENCODE.JSONC'));
    assert.ok(isConfigWorkDispatch('Add a dep in .OPENCODE/PACKAGE.JSON'));
    assert.ok(isConfigWorkDispatch('Fix .OPENCODE/PLUGINS/test.ts'));
    // Case-insensitivity does not resurrect a path class outside the gate.
    assert.ok(!isConfigWorkDispatch('Update .OPENCODE/AGENTS.MD'));
    assert.ok(!isConfigWorkDispatch('Update agents.md'));
  });

  it('handles empty text', () => {
    assert.ok(!isConfigWorkDispatch(''));
  });
});

describe('DIA-230: Coder agent detection', () => {
  it('detects coder', () => {
    assert.ok(isCoderAgent('coder'));
  });

  it('does not detect other agents', () => {
    assert.ok(!isCoderAgent('ai-specialist'));
    assert.ok(!isCoderAgent('reviewer'));
    assert.ok(!isCoderAgent('architector'));
    assert.ok(!isCoderAgent(''));
  });
});

describe('DIA-261112-exon: Prior ai-specialist gate predicate is exported', () => {
  it('exposes hasPriorAiSpecialistGate (renamed from hasPriorAiSpecialistDispatch)', () => {
    assert.equal(typeof hasPriorAiSpecialistGate, 'function');
  });
});

describe('DIA-230: Full routing gate simulation (F4)', () => {
  const TICKET = 'DIA-261112-exon';
  const OTHER_TICKET = 'DIA-260101-aaaa';

  let testDir;
  let learningsDir;
  let learningsIndexPath;

  beforeEach(() => {
    testDir = mkdtempSync(join(tmpdir(), 'routing-gate-'));
    learningsDir = join(testDir, 'external-patterns');
    learningsIndexPath = join(testDir, 'index.md');
    mkdirSync(learningsDir, { recursive: true });
    writeFileSync(learningsIndexPath, '# Learnings Index\n');
  });

  afterEach(() => {
    if (existsSync(testDir)) rmSync(testDir, { recursive: true, force: true });
  });

  // Default: coder lane, config-work path, and a resolvable ticket id.
  function gateInput(overrides) {
    return {
      subagentType: 'coder',
      dispatchText: 'Update .opencode/plugins/delegation-observer.ts (DIA-261112-exon)',
      learningsDir,
      learningsIndexPath,
      ...overrides,
    };
  }

  it('VIOLATION: coder + config-work + no ai-specialist gate record', () => {
    const result = simulateRoutingGate(gateInput());
    assert.ok(result.violation, result.reason);
  });

  it('NO VIOLATION: coder + config-work + matching-ticket gate record', () => {
    writeFileSync(
      join(learningsDir, '2026-12-03-dia-261112-exon-ai-specialist-gate.md'),
      makeGateRecord(TICKET),
    );
    const result = simulateRoutingGate(gateInput());
    assert.equal(result.violation, false, result.reason);
  });

  it('VIOLATION: gate record for a DIFFERENT ticket does not satisfy the gate', () => {
    writeFileSync(
      join(learningsDir, '2026-12-03-dia-260101-aaaa-ai-specialist-gate.md'),
      makeGateRecord(OTHER_TICKET),
    );
    const result = simulateRoutingGate(gateInput());
    assert.ok(result.violation, result.reason);
  });

  it('VIOLATION: learnings entry naming the ticket but not the ai-specialist lane', () => {
    // A real reviewer-findings file for the same ticket must not satisfy the
    // gate; only a record whose source/gate line names the ai-specialist lane.
    writeFileSync(
      join(learningsDir, '2026-12-03-dia-261112-exon-reviewer-findings.md'),
      [
        `# Reviewer findings - ${TICKET}`,
        '',
        `Ticket: ${TICKET}`,
        'Source: reviewer session ses_test',
        'Verdict: CHANGES REQUESTED',
        '',
      ].join('\n'),
    );
    const result = simulateRoutingGate(gateInput());
    assert.ok(result.violation, result.reason);
  });

  it('VIOLATION: reviewer findings citing the gate do not satisfy it (F1)', () => {
    // F1 regression: the old predicate matched the ticket id and a
    // Source:/Gate: line naming ai-specialist on INDEPENDENT header lines, so
    // any record that merely cites the gate satisfied it. A gate record must
    // be authored BY the ai-specialist lane, not be about it.
    writeFileSync(
      join(learningsDir, '2026-12-03-dia-261112-exon-review-cites-gate.md'),
      [
        `# Reviewer findings - ${TICKET}`,
        '',
        `Ticket: ${TICKET}`,
        'Source: reviewer session ses_test',
        'Gate: ai-specialist gate record cited (external-patterns corpus)',
        'Verdict: CHANGES REQUESTED',
        '',
      ].join('\n'),
    );
    const result = simulateRoutingGate(gateInput());
    assert.ok(result.violation, result.reason);
  });

  it('VIOLATION: a Gate: line that CITES the lane is not an attribution (F1 citation shape)', () => {
    // The Gate: fallback fires only when no Source: is declared, so the lane
    // name inside the Gate: value is the sole evidence. It counts only in the
    // attribution position (start of the value): "Gate: ai-specialist, ..."
    // attributes; "Gate: confirms the ai-specialist record" merely cites.
    writeFileSync(
      join(learningsDir, '2026-12-03-dia-261112-exon-gate-cites-lane.md'),
      [
        `# ${TICKET} routing preset recon`,
        '',
        `Ticket: ${TICKET}`,
        'Gate: confirms the ai-specialist record',
        '',
      ].join('\n'),
    );
    const result = simulateRoutingGate(gateInput());
    assert.ok(result.violation, result.reason);
  });

  it('VIOLATION: a Source: value that MENTIONS the lane in prose is not an attribution (F1 source shape)', () => {
    // Symmetric to the Gate: citation case above. The Source: value counts only
    // in the attribution position, exactly like Gate: does: a reviewer record
    // that narrates an earlier ai-specialist gate ("reviewer session; the
    // ai-specialist gate ran earlier") cites the lane, it is not authored by it.
    writeFileSync(
      join(learningsDir, '2026-12-03-dia-261112-exon-source-mentions-lane.md'),
      [
        `# Reviewer findings - ${TICKET}`,
        '',
        `Ticket: ${TICKET}`,
        'Source: reviewer session; the ai-specialist gate ran earlier',
        'Verdict: CHANGES REQUESTED',
        '',
      ].join('\n'),
    );
    const result = simulateRoutingGate(gateInput());
    assert.ok(result.violation, result.reason);
  });

  it('NO VIOLATION: Source: values that OPEN with an attribution still satisfy (corpus shapes)', () => {
    // The anchor must not cut genuine records: the corpus writes the lane after
    // a scope qualifier ("read-only ai-specialist ...") or as a co-author
    // ("architector + ai-specialist"), both of which are attributions.
    const record = join(learningsDir, '2026-12-03-dia-261112-exon-corpus-source-shape.md');
    for (const source of [
      'Source: read-only ai-specialist section-2.5 gate, 2026-08-27.',
      'Source: architector + ai-specialist (read-only)',
    ]) {
      writeFileSync(
        record,
        [`# ${TICKET} routing preset recon`, '', `Ticket: ${TICKET}`, source, ''].join('\n'),
      );
      const result = simulateRoutingGate(gateInput());
      assert.equal(result.violation, false, `${source} -> ${result.reason}`);
    }
  });

  it('VIOLATION: body mention of the ticket + ai-specialist Source is not a gate record (F1)', () => {
    // The other half of the old bypass: the ticket id only appears in body
    // prose, never in the title or a Ticket: field.
    writeFileSync(
      join(learningsDir, '2026-12-03-reviewer-mentions-ticket.md'),
      [
        '# Reviewer findings - dispatch ordering review',
        '',
        'Source: ai-specialist gate session ses_test (cited for context)',
        `Context: reviewed the ${TICKET} dispatch payload.`,
        '',
      ].join('\n'),
    );
    const result = simulateRoutingGate(gateInput());
    assert.ok(result.violation, result.reason);
  });

  it('NO VIOLATION: gate-only record (no Source field) still satisfies (corpus shape)', () => {
    // Corpus compatibility guard: real gate records declare the lane on a
    // Gate: line only (no Source field), so a Gate: line must still count
    // when the record declares no source at all.
    writeFileSync(
      join(learningsDir, '2026-12-03-dia-261112-exon-gate-only.md'),
      [
        `# ${TICKET} routing preset recon`,
        '',
        `Ticket: ${TICKET}`,
        'Gate: ai-specialist (AGENTS.md 2.5 step 1, docs only)',
        '',
      ].join('\n'),
    );
    const result = simulateRoutingGate(gateInput());
    assert.equal(result.violation, false, result.reason);
  });

  it('NO VIOLATION: coder + non-config-work + no gate record', () => {
    const result = simulateRoutingGate(
      gateInput({
        dispatchText: 'Implement user profile in apps/author-studio/ (DIA-261112-exon)',
      }),
    );
    assert.equal(result.violation, false, result.reason);
  });

  it('NO VIOLATION: coder + config path + verification-only marker (DIA-261021-cs3v)', () => {
    const result = simulateRoutingGate(
      gateInput({
        dispatchText:
          'verification-only: run the test suite under .opencode/plugins/ and report exit codes. No file edits. (DIA-261112-exon)',
      }),
    );
    assert.equal(result.violation, false, result.reason);
  });

  it('VIOLATION: same config-path text WITHOUT the verification-only marker (DIA-261021-cs3v)', () => {
    const result = simulateRoutingGate(
      gateInput({
        dispatchText:
          'Run the test suite under .opencode/plugins/ and report exit codes. No file edits. (DIA-261112-exon)',
      }),
    );
    assert.ok(result.violation, result.reason);
  });

  it('NO VIOLATION: ai-specialist lane + config-work + no gate record', () => {
    const result = simulateRoutingGate(
      gateInput({
        subagentType: 'ai-specialist',
        dispatchText: 'Research .opencode/plugins/ best practices (DIA-261112-exon)',
      }),
    );
    assert.equal(result.violation, false, result.reason);
  });

  it('NO VIOLATION: reviewer lane + config-work + no gate record', () => {
    const result = simulateRoutingGate(
      gateInput({
        subagentType: 'reviewer',
        dispatchText: 'Review .opencode/agents/coder.md changes (DIA-261112-exon)',
      }),
    );
    assert.equal(result.violation, false, result.reason);
  });

  it('NO VIOLATION: gate record indexed in learningsIndexPath (index-only)', () => {
    // The "or is indexed" half of the predicate: no learnings file on disk,
    // but the index names the ticket and the ai-specialist lane.
    writeFileSync(
      learningsIndexPath,
      [
        '# Learnings Index',
        '',
        `- [2026-12-03](external-patterns/2026-12-03-gate.md): ai-specialist gate for ${TICKET} (GO conditional)`,
        '',
      ].join('\n'),
    );
    const result = simulateRoutingGate(gateInput());
    assert.equal(result.violation, false, result.reason);
  });

  it('VIOLATION: missing learnings directory fails closed', () => {
    const result = simulateRoutingGate(
      gateInput({
        learningsDir: join(testDir, 'does-not-exist'),
        learningsIndexPath: join(testDir, 'does-not-exist-index.md'),
      }),
    );
    assert.ok(result.violation, result.reason);
  });

  it('VIOLATION: unreadable learnings tree fails closed', () => {
    // learningsDir pointing at a regular file makes readdirSync throw ENOTDIR.
    const asFile = join(testDir, 'learnings-is-a-file');
    writeFileSync(asFile, makeGateRecord(TICKET));
    const result = simulateRoutingGate(gateInput({ learningsDir: asFile }));
    assert.ok(result.violation, result.reason);
  });

  it('VIOLATION: dispatch text with no DIA ticket id satisfies nothing', () => {
    writeFileSync(
      join(learningsDir, '2026-12-03-dia-261112-exon-ai-specialist-gate.md'),
      makeGateRecord(TICKET),
    );
    const result = simulateRoutingGate(
      gateInput({ dispatchText: 'Update .opencode/plugins/delegation-observer.ts' }),
    );
    assert.ok(result.violation, result.reason);
  });

  it('F1: routing check fires before ticket-gate returns (control flow test)', () => {
    // A real ticket file on disk does not stand in for the ai-specialist gate:
    // the routing check fires regardless of ticket-gate state. The gate no
    // longer accepts a tickets directory at all (PART 4), so the fixture only
    // proves the ticket file is present and ignored.
    const ticketFixtureDir = join(testDir, 'ticket-files');
    mkdirSync(ticketFixtureDir, { recursive: true });
    writeFileSync(join(ticketFixtureDir, `${TICKET}.md`), `# ${TICKET}\n\nStatus: OPEN\n`);
    const result = simulateRoutingGate(
      gateInput({ dispatchText: 'Update .opencode/opencode.jsonc agent config (DIA-261112-exon)' }),
    );
    assert.ok(result.violation, 'routing check fires independently of ticket gate');
  });

  it('B2 boundary: commands/ and rules/ are NOT config-work paths', () => {
    // DIA-261112-exon B2 flipped these from positive to negative: prompt and
    // doc trees left the gate. The assertion stays so the boundary is visible.
    const testCases = [
      'Create .opencode/commands/new-command.md (DIA-261112-exon)',
      'Edit .opencode/rules/lint-config (DIA-261112-exon)',
    ];

    for (const text of testCases) {
      const result = simulateRoutingGate(gateInput({ dispatchText: text }));
      assert.equal(result.violation, false, `expected no violation for: ${text}`);
    }
  });

  it('F4b: ROUTING GATE error prefix matches catch-block re-throw condition', () => {
    // Verify the PRODUCTION routing gate error starts with "ROUTING GATE:"
    // so it matches the catch-block re-throw condition. Uses the real
    // production builder, not a local copy.
    const routingError = buildRoutingGateError();

    // Must match the re-throw condition
    assert.ok(
      routingError.message.startsWith(ROUTING_GATE_PREFIX),
      'ROUTING GATE: error must start with ROUTING GATE:',
    );
    // The remediation pointer must not drift off the on-disk corpus.
    assert.ok(
      routingError.message.includes('.opencode/learnings/external-patterns/'),
      'error must point at .opencode/learnings/external-patterns/',
    );
  });
});
