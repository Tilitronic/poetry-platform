# visualizer-2d

D3 view of a poem's structure, with a separate entry for server rendering.

- `src/interactive/` runs in the browser, `src/ssr/` in Node: `ssr` must not import D3 or touch the DOM.
- Both draw a placeholder, `update()` does nothing and the orchestrator is unused.
- There are no tests and no `test` script.
