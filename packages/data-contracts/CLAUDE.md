# data-contracts

The poem data shared between modules. Today it is a JSON Schema (draft-07), `schemas/contract.json`.

- `architecture.md` section 4 targets Protobuf built with Buf: confirm which one a task means before changing the shape.
- `PoetryDataContract` is the type of the schema document, not of a poem (backlog TASK-2).
- A test pins the exact list of property keys.
- No other module imports this package yet.
