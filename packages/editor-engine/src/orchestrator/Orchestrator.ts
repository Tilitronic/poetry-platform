import { OpusState } from '../state/PoetryState';
import type { AnnotationSource, LineAtomValue } from '../state/atoms';
import { CommandBus } from './command-bus';
import type { ViewUpdate } from '@codemirror/view';

type AnnotationData = Partial<Pick<LineAtomValue, 'marks' | 'stress' | 'ipa'>>;
type AnnotationOverrideSource = Exclude<AnnotationSource, 'worker'>;

// Architecture section 1 fixes this order; a larger rank wins at equal revisions.
const ANNOTATION_SOURCE_PRIORITY: Record<AnnotationSource, number> = {
  worker: 0,
  'mark-poetry': 1,
  user: 2,
};

export class Orchestrator {
  readonly state: OpusState;
  readonly commands: CommandBus;

  constructor() {
    this.state = new OpusState();
    this.commands = new CommandBus();
  }

  handleDocumentUpdate(update: ViewUpdate): void {
    if (!update.docChanged) return;

    // Keep this callback seam until worker processing consumes document changes.
  }

  acceptWorkerResult(lineId: string, data: AnnotationData, workerRevisionId: number): void {
    this.writeAnnotations(lineId, data, workerRevisionId, 'worker');
  }

  /** Applies a user or MarkPoetry annotation while respecting revision priority. */
  acceptAnnotationOverride(
    lineId: string,
    data: AnnotationData,
    revisionId: number,
    source: AnnotationOverrideSource,
  ): void {
    this.writeAnnotations(lineId, data, revisionId, source);
  }

  private writeAnnotations(
    lineId: string,
    data: AnnotationData,
    revisionId: number,
    source: AnnotationSource,
  ): void {
    const line = this.state.getLine(lineId);
    if (!line) return;

    const current = line.value;
    if (revisionId < current.revisionId) return;
    if (
      revisionId === current.revisionId &&
      current.annotationSource !== null &&
      ANNOTATION_SOURCE_PRIORITY[source] < ANNOTATION_SOURCE_PRIORITY[current.annotationSource]
    ) {
      return;
    }

    line.update({ ...data, revisionId, annotationSource: source });
  }

  insertLine(id: string, text: string, index?: number): void {
    this.state.addLine(id, text, index);
  }

  removeLine(id: string): void {
    this.state.removeLine(id);
  }
}
