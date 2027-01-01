# visualizer-3d

Three.js view of a poem, exported as a Vue component.

- The app loads it with `defineAsyncComponent`: never import it statically, so Three.js stays out of the first load.
- It uses Three.js directly, although `architecture.md` names TresJS.
- It draws a placeholder and the `orchestrator` prop is unused.
- Unmount disposes only the renderer (backlog TASK-8): dispose any new geometry or material yourself.
- There are no tests and no `test` script.
