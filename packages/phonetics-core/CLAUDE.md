# phonetics-core

The FlatBuffers phonetic atlas with its TypeScript and Python loaders. Design: `architecture.md` section 5.
The ring buffer, IPA conversion and analysis described there are not built.

- Change `load-atlas.ts` and `load_atlas.py` together.
- `tests/fixtures/parity.json` ties the two loaders; `scripts/parity_dump.mjs` writes it from the TypeScript one.
- `codegen` needs `flatc` and writes `dist/`. The TypeScript loader imports `src/atlas/generated/`: copy new bindings there.
- The atlas generator needs `panphon`, which is not a declared dependency.
- The generator stores the current time in the atlas, so every run changes the binary.
- The atlas and its `.sha256` are committed twice, in `src/atlas/` and `dist/`: regenerate them together.
- `content_hash` inside the atlas covers the source data; the `.sha256` file covers the binary.
