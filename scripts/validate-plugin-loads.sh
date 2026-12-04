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
# in V2 and is exactly why lib/capability.ts and lib/ticket-gate.ts grew
# `.server` guards. Do NOT re-add it.
if command -v bun >/dev/null 2>&1; then
  BUN_BIN="$(command -v bun)"
elif [ -x "$HOME/.bun/bin/bun" ]; then
  BUN_BIN="$HOME/.bun/bin/bun"
elif [ -x "/tmp/bun-1.4.2" ]; then
  BUN_BIN="/tmp/bun-1.4.2"
else
  echo "bun not found; running node fallback check"
  node --experimental-strip-types -e "import('$(pwd)/.opencode/plugins/delegation-observer.ts').then(m=>{const d=m.default;if(!d||typeof d!=='object'){console.error('FAIL: default export is not a plugin object (V2 expects { id, setup })');process.exit(1)};if(typeof d.id!=='string'||d.id.length===0){console.error('FAIL: default.id must be a non-empty string');process.exit(1)};if(typeof d.setup!=='function'){console.error('FAIL: default.setup must be a function');process.exit(1)};if('server' in d){console.error('FAIL: default export has the V1 server key');process.exit(1)};console.log('OK (node): V2 plugin object')}).catch(e=>{console.error('FAIL: import error',e.message);process.exit(1)})"
  exit 0
fi
# resolve plugin path relative to repo root for both host and container
PLUGIN_PATH="$(pwd)/.opencode/plugins/delegation-observer.ts"
"$BUN_BIN" -e "
import('$PLUGIN_PATH').then(m=>{
  const d=m.default
  if(!d||typeof d!=='object'){console.error('FAIL: default export is not a plugin object (V2 expects { id, setup })');process.exit(1)}
  if(typeof d.id!=='string'||d.id.length===0){console.error('FAIL: default.id must be a non-empty string');process.exit(1)}
  if(typeof d.setup!=='function'){console.error('FAIL: default.setup must be a function');process.exit(1)}
  if('server' in d){console.error('FAIL: default export has the V1 server key');process.exit(1)}
  console.log('OK: delegation-observer loads under Bun (V2 plugin object { id, setup })')
}).catch(e=>{console.error('FAIL: import error', e.message);process.exit(1)})
"
