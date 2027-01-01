# editor-engine

CodeMirror 6 editor, plus the `Orchestrator` over Signia line atoms. Design: `architecture.md` section 1.

- Other modules import the source, `src/index.ts`; there is no build step.
- `Orchestrator` is the only writer of line state. Every annotation write names its source, which sets its priority.
- The priority is stored per line, not per field (backlog TASK-13).
- Nothing copies editor text into `OpusState` yet: `handleDocumentUpdate` is empty and no worker is connected.
- `LineAtomValue.text` duplicates the editor text, against `architecture.md`: do not build on it.
- No MarkPoetry parser exists. `poetryViewPlugin` is exported, but `OpusEditorView` does not install it.
- `DecorationType` values differ from the ones in `architecture.md`.
- One test file: `pnpm --filter @poetry/editor-engine exec vitest run <path inside the package>`.
