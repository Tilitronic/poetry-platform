// Offline fetch shim for harness-telemetry tests.
// The CLI loads this module when HARNESS_TELEMETRY_FETCH_SHIM is set and uses
// its default export as fetch. No test performs live HTTP.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));

function logRequest(url) {
  if (process.env.SHIM_LOG) {
    fs.appendFileSync(process.env.SHIM_LOG, String(url) + '\n');
  }
}

function response(body, contentType) {
  return new Response(body, {
    status: 200,
    headers: { 'content-type': contentType },
  });
}

export default async function shimFetch(input) {
  const url = typeof input === 'string' ? input : input && input.url ? input.url : String(input);
  logRequest(url);

  if (process.env.SHIM_MODE === 'fail') {
    throw new Error('synthetic offline network failure');
  }

  const parsed = new URL(url);

  if (parsed.hostname === 'models.dev' && parsed.pathname === '/api.json') {
    const file = process.env.SHIM_MODEL_API || path.join(here, 'models_dev_api.json');
    return response(fs.readFileSync(file, 'utf8'), 'application/json');
  }

  if (parsed.hostname === 'opencode.ai' && parsed.pathname === '/console/go') {
    const file = process.env.SHIM_CONSOLE_HTML || path.join(here, 'console_go.html');
    return response(fs.readFileSync(file, 'utf8'), 'text/html');
  }

  if (parsed.hostname === 'opencode.ai' && parsed.pathname === '/inference/go/v1/usage') {
    return response(
      JSON.stringify({
        usage: {
          rolling: { status: 'ok', percent: 30, resetsAt: '2026-12-30T15:00:00.000Z' },
          weekly: { status: 'ok', percent: 50, resetsAt: '2026-12-31T00:00:00.000Z' },
          monthly: { status: 'ok', percent: 42, resetsAt: '2027-01-01T00:00:00.000Z' },
        },
      }),
      'application/json',
    );
  }

  return new Response('not found', { status: 404 });
}
