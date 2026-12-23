import { describe, it, expect } from 'vitest';
import { Orchestrator } from './Orchestrator';

// ---------------------------------------------------------------------------
// DIA-170: contract test for Orchestrator.acceptWorkerResult.
//
// Enforces the revision-ordering and priority contract from architecture.md
// section 1 ("Orchestrator — single write point"):
//   - compares incoming revision_id against the current revision and
//     discards stale responses;
//   - priority order: user input > MarkPoetry command > worker result,
//     so equal-revision workers cannot clobber stronger overrides.
//
// Zero mocks: the Orchestrator is instantiated directly and driven through
// its public API.
// ---------------------------------------------------------------------------

/** Snapshot the worker-relevant fields of a line's current state. */
function lineState(o: Orchestrator, id: string) {
  const v = o.state.getLine(id)!.value;
  return {
    marks: v.marks,
    stress: v.stress,
    ipa: v.ipa,
    revisionId: v.revisionId,
    annotationSource: v.annotationSource,
  };
}

describe('Orchestrator annotation writes - revision and priority contract', () => {
  it('discards a stale result (workerRevisionId older than current revision)', () => {
    const o = new Orchestrator();
    o.insertLine('L1', 'Весна', 0);

    // Current revision advances to 5 via a newer worker result.
    o.acceptWorkerResult('L1', { marks: 'stressful' }, 5);
    expect(lineState(o, 'L1').revisionId).toBe(5);

    // A result computed against revision 3 is stale: must not overwrite.
    o.acceptWorkerResult('L1', { marks: 'stale', stress: 'stale', ipa: 'stale' }, 3);

    expect(lineState(o, 'L1')).toEqual({
      marks: 'stressful',
      stress: '',
      ipa: '',
      revisionId: 5,
      annotationSource: 'worker',
    });
  });

  it('applies a result computed against the current revision (equal is not stale)', () => {
    const o = new Orchestrator();
    o.insertLine('L1', 'Весна', 0);

    o.acceptWorkerResult('L1', { marks: 'stressful' }, 4);
    // Same revision arriving again (e.g. consolidated payload retry): applied.
    o.acceptWorkerResult('L1', { marks: 'stressful', stress: 'syllabic' }, 4);

    expect(lineState(o, 'L1')).toEqual({
      marks: 'stressful',
      stress: 'syllabic',
      ipa: '',
      revisionId: 4,
      annotationSource: 'worker',
    });
  });

  it('applies a newer result and advances the revision', () => {
    const o = new Orchestrator();
    o.insertLine('L1', 'Весна', 0);

    o.acceptWorkerResult('L1', { marks: 'stressful' }, 2);
    o.acceptWorkerResult('L1', { ipa: 'vesˈna' }, 7);

    expect(lineState(o, 'L1')).toEqual({
      marks: 'stressful',
      stress: '',
      ipa: 'vesˈna',
      revisionId: 7,
      annotationSource: 'worker',
    });
  });

  it('accepts a worker result on a line with only its initial text', () => {
    const o = new Orchestrator();
    o.insertLine('L1', 'Весна', 0);

    o.acceptWorkerResult('L1', { marks: 'stressful' }, 0);

    expect(lineState(o, 'L1')).toEqual({
      marks: 'stressful',
      stress: '',
      ipa: '',
      revisionId: 0,
      annotationSource: 'worker',
    });
  });

  it('does not replace a user edit at the same revision with a worker result', () => {
    const o = new Orchestrator();
    o.insertLine('L1', 'Весна', 0);

    o.acceptWorkerResult('L1', { stress: 'worker-stress' }, 4);
    o.acceptAnnotationOverride('L1', { stress: 'user-stress' }, 4, 'user');

    o.acceptWorkerResult('L1', { stress: 'worker-retry' }, 4);

    expect(lineState(o, 'L1').stress).toBe('user-stress');
    expect(lineState(o, 'L1').annotationSource).toBe('user');
  });

  it('lets a user edit replace a worker result at the same revision', () => {
    const o = new Orchestrator();
    o.insertLine('L1', 'Весна', 0);

    o.acceptWorkerResult('L1', { stress: 'worker-stress' }, 4);
    o.acceptAnnotationOverride('L1', { stress: 'user-stress' }, 4, 'user');

    expect(lineState(o, 'L1').stress).toBe('user-stress');
    expect(lineState(o, 'L1').annotationSource).toBe('user');
  });

  it('keeps a MarkPoetry command over a worker result at the same revision', () => {
    const o = new Orchestrator();
    o.insertLine('L1', 'Весна', 0);

    o.acceptAnnotationOverride('L1', { stress: 'command-stress' }, 4, 'mark-poetry');
    o.acceptWorkerResult('L1', { stress: 'worker-stress' }, 4);

    expect(lineState(o, 'L1').stress).toBe('command-stress');
    expect(lineState(o, 'L1').annotationSource).toBe('mark-poetry');
  });

  it('lets a MarkPoetry command replace a worker result at the same revision', () => {
    const o = new Orchestrator();
    o.insertLine('L1', 'Весна', 0);

    o.acceptWorkerResult('L1', { stress: 'worker-stress' }, 4);
    o.acceptAnnotationOverride('L1', { stress: 'command-stress' }, 4, 'mark-poetry');

    expect(lineState(o, 'L1').stress).toBe('command-stress');
    expect(lineState(o, 'L1').annotationSource).toBe('mark-poetry');
  });

  it('keeps a user edit over a MarkPoetry command at the same revision', () => {
    const o = new Orchestrator();
    o.insertLine('L1', 'Весна', 0);

    o.acceptAnnotationOverride('L1', { stress: 'user-stress' }, 4, 'user');
    o.acceptAnnotationOverride('L1', { stress: 'command-stress' }, 4, 'mark-poetry');

    expect(lineState(o, 'L1').stress).toBe('user-stress');
    expect(lineState(o, 'L1').annotationSource).toBe('user');
  });

  it('lets a newer worker result replace an older user edit', () => {
    const o = new Orchestrator();
    o.insertLine('L1', 'Весна', 0);

    o.acceptAnnotationOverride('L1', { stress: 'older-user-stress' }, 4, 'user');
    o.acceptWorkerResult('L1', { stress: 'newer-worker-stress' }, 5);

    expect(lineState(o, 'L1').stress).toBe('newer-worker-stress');
    expect(lineState(o, 'L1').revisionId).toBe(5);
    expect(lineState(o, 'L1').annotationSource).toBe('worker');
  });

  it('is a no-op for an unknown lineId (no crash, no state change)', () => {
    const o = new Orchestrator();
    o.insertLine('L1', 'Весна', 0);
    o.acceptWorkerResult('L1', { marks: 'stressful' }, 1);

    expect(() => o.acceptWorkerResult('nope', { marks: 'x' }, 9)).not.toThrow();
    // Existing line untouched by the unknown-line call.
    expect(lineState(o, 'L1').marks).toBe('stressful');
  });

  it('keeps a user override over a stale worker result', () => {
    const o = new Orchestrator();
    o.insertLine('L1', 'Весна', 0);

    // Worker result computed against revision 2.
    o.acceptWorkerResult('L1', { stress: 'worker-stress' }, 2);

    // User override bumps the line to revision 5.
    o.acceptAnnotationOverride('L1', { stress: 'user-override' }, 5, 'user');

    // Background recomputation that STARTED before the override (rev 2)
    // must not silently clobber the user's explicit choice.
    o.acceptWorkerResult('L1', { stress: 'stale-worker' }, 2);

    expect(lineState(o, 'L1').stress).toBe('user-override');
    expect(lineState(o, 'L1').revisionId).toBe(5);
    expect(lineState(o, 'L1').annotationSource).toBe('user');
  });
});
