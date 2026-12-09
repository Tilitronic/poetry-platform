#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# DIA-260829-kxqu regression guard: plugin must be Bun-parseable.
# Node masks the bug (experimental-strip-types accepts the file), so we assert under Bun.
# Uses dynamic import (the same path OpenCode's Wy loader uses).
#
# DIA-261119-ui01: assert the OpenCode 2.3.2 V2 loader shape. The default export
# must be the object { id, setup }: a bare function fails
# SchemaError(Expected object at ["default"]), and `server` is not a schema key.
# Only the default export is validated. The export loop that used to live here
# required every export to be a function or carry `.server`; that rule is gone
# in V2 and is exactly why lib/ticket-gate.ts grew `.server` guards. Do NOT
# re-add it.
#
# DIA-261204-l2kw: the same assertion now covers every hand-written plugin file
# in .opencode/plugins. WHAT THIS PROVES: the module loads at top level under
# Bun and its default export is the V2 { id, setup } object (no V1 `server`
# key). WHAT IT DOES NOT PROVE: any setup(ctx) behaviour - dynamic tool
# registration, the hot-reload takeover and tool execution are covered by the
# unit suites under .opencode/plugins/__tests__/ (e.g. fetch-source-tool.test.mjs).
PLUGIN_FILES=(
  ".opencode/plugins/delegation-observer.ts"
  ".opencode/plugins/fetch-source-tool.ts"
  ".opencode/plugins/permission-ask-watchdog.ts"
)
if command -v bun >/dev/null 2>&1; then
  BUN_BIN="$(command -v bun)"
elif [ -x "$HOME/.bun/bin/bun" ]; then
  BUN_BIN="$HOME/.bun/bin/bun"
elif [ -x "/tmp/bun-1.4.2" ]; then
  BUN_BIN="/tmp/bun-1.4.2"
else
  echo "bun not found; running node fallback check"
  for rel in "${PLUGIN_FILES[@]}"; do
    node --experimental-strip-types -e "import('$(pwd)/$rel').then(m=>{const d=m.default;if(!d||typeof d!=='object'){console.error('FAIL: $rel: default export is not a plugin object (V2 expects { id, setup })');process.exit(1)};if(typeof d.id!=='string'||d.id.length===0){console.error('FAIL: $rel: default.id must be a non-empty string');process.exit(1)};if(typeof d.setup!=='function'){console.error('FAIL: $rel: default.setup must be a function');process.exit(1)};if('server' in d){console.error('FAIL: $rel: default export has the V1 server key');process.exit(1)};console.log('OK (node): $rel V2 plugin object')}).catch(e=>{console.error('FAIL: import error',e.message);process.exit(1)})"
  done
  exit 0
fi
# resolve each plugin path relative to repo root for both host and container
for rel in "${PLUGIN_FILES[@]}"; do
  PLUGIN_PATH="$(pwd)/$rel"
  "$BUN_BIN" -e "
import('$PLUGIN_PATH').then(m=>{
  const d=m.default
  if(!d||typeof d!=='object'){console.error('FAIL: $rel: default export is not a plugin object (V2 expects { id, setup })');process.exit(1)}
  if(typeof d.id!=='string'||d.id.length===0){console.error('FAIL: $rel: default.id must be a non-empty string');process.exit(1)}
  if(typeof d.setup!=='function'){console.error('FAIL: $rel: default.setup must be a function');process.exit(1)}
  if('server' in d){console.error('FAIL: $rel: default export has the V1 server key');process.exit(1)}
  console.log('OK: $rel loads under Bun (V2 plugin object { id, setup })')
}).catch(e=>{console.error('FAIL: import error', e.message);process.exit(1)})
"
done
