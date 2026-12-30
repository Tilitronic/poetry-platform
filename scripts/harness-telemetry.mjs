#!/usr/bin/env node
// Standalone OpenCode session telemetry reporter.
// Reads OpenCode's local SQLite storage (opencode.db) read-only, falling back
// to legacy JSON storage/ when no sessions are available from SQLite, and
// reports per-agent/per-model token usage, cache hit rates, per-session
// tool/subagent activity, and OpenCode Go plan quota usage. No project-specific
// coupling.
//
// Token semantics (OpenCode 2.6.1): session_v2.tokens_input excludes
// cache_read; tokens_output excludes reasoning. Costs bill uncached input at
// input rate, (output + reasoning) at output rate, cache_read at cache_read
// rate and cache_write at cache_write rate.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const MODELS_API_URL = 'https://models.dev/api.json';
const CONSOLE_GO_URL = 'https://opencode.ai/console/go';
const USAGE_API_URL = 'https://opencode.ai/inference/go/v1/usage';
const CACHE_VERSION = 1;
const LOW_CACHE_RATE = 0.8;
const LOW_CACHE_MIN_TOKENS = 4096;
const RATE_FIELDS = ['input', 'output', 'cache_read', 'cache_write'];
const PLAN_NAMES = ['go', 'go-plus', 'go-teams'];

// Bundled fallback rates per 1M tokens (models.dev opencode-go, 2026-12-30).
const BUNDLED_RATES = {
  'step-5': { input: 1, output: 2.7, cache_read: 0.1, cache_write: 0 },
  'glm-5.3': { input: 1.4, output: 4.4, cache_read: 0.26, cache_write: 0 },
  'deepseek-v4.1-flash': { input: 0.15, output: 0.6, cache_read: 0.003, cache_write: 0 },
  hy4: { input: 0.834, output: 2.501, cache_read: 0.042, cache_write: 0 },
  'glm-5.3-flash': { input: 0.15, output: 0.5, cache_read: 0.03, cache_write: 0 },
  'hy4-flash': { input: 0.07, output: 0.281, cache_read: 0.003, cache_write: 0 },
};

const BUNDLED_CAPS = {
  go: {
    'step-5': 15,
    'glm-5.3': 200,
    'deepseek-v4.1-flash': 100,
    hy4: 60,
    'glm-5.3-flash': 60,
    'hy4-flash': 100,
  },
  'go-plus': {
    'step-5': 60,
    'glm-5.3': 400,
    'deepseek-v4.1-flash': 200,
    hy4: 240,
    'glm-5.3-flash': 180,
    'hy4-flash': 200,
  },
  'go-teams': {
    'step-5': 20,
    'glm-5.3': 205,
    'deepseek-v4.1-flash': 105,
    hy4: 65,
    'glm-5.3-flash': 65,
    'hy4-flash': 105,
  },
};

const PLAN_USD = { go: 10, 'go-plus': 40, 'go-teams': 20 };
const EXPECTED_MODELS = Object.keys(BUNDLED_CAPS.go);

function parseArgs(argv) {
  const opts = {
    dataDir: null,
    limit: 10,
    session: null,
    since: null,
    json: false,
    sync: false,
    allowance: false,
    cacheFile: null,
    plan: 'go',
    capsJson: null,
  };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    const next = () => {
      if (i + 1 >= argv.length) throw new Error(`missing value for ${arg}`);
      return argv[++i];
    };
    switch (arg) {
      case '--data-dir':
        opts.dataDir = next();
        break;
      case '--limit':
        opts.limit = Number.parseInt(next(), 10);
        break;
      case '--session':
        opts.session = next();
        break;
      case '--since':
        opts.since = next();
        break;
      case '--json':
        opts.json = true;
        break;
      case '--sync':
        opts.sync = true;
        break;
      case '--allowance':
        opts.allowance = true;
        break;
      case '--cache-file':
        opts.cacheFile = next();
        break;
      case '--plan':
        opts.plan = next();
        break;
      case '--caps-json':
        opts.capsJson = next();
        break;
      case '--help':
      case '-h':
        printHelp();
        process.exit(0);
        break;
      default:
        throw new Error(`unknown option: ${arg}`);
    }
  }
  if (!Object.hasOwn(PLAN_USD, opts.plan)) {
    throw new Error(`unsupported plan: ${opts.plan} (expected go, go-plus, go-teams)`);
  }
  return opts;
}

function printHelp() {
  console.log(`Usage: harness-telemetry.mjs [options]

Options:
  --data-dir <dir>     OpenCode data dir (default ~/.local/share/opencode)
  --limit <n>          Most recent root sessions (default 10)
  --session <id>       Scope to one session plus its descendants
  --since <Nh|Nd|ISO>  Filter root sessions by creation time
  --plan <name>        go | go-plus | go-teams (default go)
  --caps-json <json|file>   Override per-model monthly caps
  --cache-file <path>  Pricing cache path (default XDG_CACHE_HOME)
  --sync               Refresh pricing cache from models.dev + console
  --allowance          Fetch live Go allowance meter (needs OPENCODE_API_KEY)
  --json               Emit JSON instead of human-readable text`);
}

function defaultCacheFile() {
  const base =
    process.env.XDG_CACHE_HOME && process.env.XDG_CACHE_HOME.trim()
      ? process.env.XDG_CACHE_HOME
      : path.join(process.env.HOME || os.homedir(), '.cache');
  return path.join(base, 'opencode', 'go-pricing-cache.json');
}

function defaultDataDir() {
  const base =
    process.env.XDG_DATA_HOME && process.env.XDG_DATA_HOME.trim()
      ? process.env.XDG_DATA_HOME
      : path.join(os.homedir(), '.local', 'share');
  return path.join(base, 'opencode');
}

function readCache(cacheFile) {
  try {
    if (!fs.existsSync(cacheFile)) return null;
    const parsed = JSON.parse(fs.readFileSync(cacheFile, 'utf8'));
    if (!parsed || typeof parsed !== 'object') return null;
    return parsed;
  } catch {
    // Corrupt or unreadable cache: fall back to bundled defaults.
    return null;
  }
}

function parseCapsValue(value) {
  if (!value) return {};
  const text = value.trim();
  if (!text) return {};
  const raw = text.startsWith('{') ? text : fs.readFileSync(text, 'utf8');
  const parsed = JSON.parse(raw);
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return {};
  const out = {};
  for (const [model, cap] of Object.entries(parsed)) {
    const n = Number(cap);
    if (Number.isFinite(n)) out[model] = n;
  }
  return out;
}

function parseCapsValueSafe(value) {
  try {
    return parseCapsValue(value);
  } catch {
    return {};
  }
}

function resolveCaps(opts, cache) {
  const base = { ...(BUNDLED_CAPS[opts.plan] || {}) };
  const cachedCaps = cache?.caps?.[opts.plan];
  if (cachedCaps && typeof cachedCaps === 'object') {
    for (const [model, cap] of Object.entries(cachedCaps)) {
      const n = Number(cap);
      if (Number.isFinite(n)) base[model] = n;
    }
  }
  const envValue = process.env.HARNESS_TELEMETRY_CAPS;
  if (envValue) {
    Object.assign(base, parseCapsValueSafe(envValue));
  }
  if (opts.capsJson) {
    Object.assign(base, parseCapsValueSafe(opts.capsJson));
  }
  return base;
}

function parseRateNumber(value) {
  if (value === null || value === undefined || value === '') return undefined;
  const n = typeof value === 'number' ? value : Number(value);
  return Number.isFinite(n) ? n : undefined;
}

function completeRate(rate) {
  if (!rate || typeof rate !== 'object' || Array.isArray(rate)) return null;
  const out = {};
  for (const field of RATE_FIELDS) {
    const value = parseRateNumber(rate[field]);
    if (value === undefined) return null;
    out[field] = value;
  }
  return out;
}

function resolveRate(model, cache) {
  const cachedRates = cache?.rates || {};
  const candidates = [
    cachedRates['opencode-go']?.[model],
    cachedRates.opencode?.[model],
    BUNDLED_RATES[model],
  ];
  for (const candidate of candidates) {
    const rate = completeRate(candidate);
    if (rate) return rate;
  }
  return null;
}

function modelIdFrom(raw) {
  if (raw === null || raw === undefined || raw === '') return null;
  if (typeof raw === 'object') return raw.id || null;
  const text = String(raw);
  try {
    const parsed = JSON.parse(text);
    if (typeof parsed === 'string') return parsed;
    if (parsed && typeof parsed === 'object') return parsed.id || null;
  } catch {
    return text;
  }
  return text;
}

function parseSince(since) {
  if (!since) return null;
  const match = /^(\d+)([hd])$/.exec(since);
  if (match) {
    const n = Number(match[1]);
    const unitMs = match[2] === 'h' ? 3600 * 1000 : 86400 * 1000;
    return Date.now() - n * unitMs;
  }
  const iso = Date.parse(since);
  if (Number.isNaN(iso)) {
    throw new Error(`invalid --since value: ${since}`);
  }
  return iso;
}

async function getFetch() {
  const shim = process.env.HARNESS_TELEMETRY_FETCH_SHIM;
  if (shim) {
    const mod = await import(pathToFileURL(path.resolve(shim)).href);
    if (typeof mod.default === 'function') return mod.default;
  }
  return globalThis.fetch;
}

function parseRateObject(cost) {
  if (!cost || typeof cost !== 'object' || Array.isArray(cost)) return null;
  const rate = {};
  for (const field of RATE_FIELDS) {
    const value = parseRateNumber(cost[field]);
    if (value !== undefined) rate[field] = value;
  }
  return Object.keys(rate).length > 0 ? rate : null;
}

function parseModelsApi(api) {
  const rates = {};
  for (const providerId of ['opencode-go', 'opencode']) {
    const models = api?.[providerId]?.models;
    if (!models || typeof models !== 'object') continue;
    rates[providerId] = {};
    for (const [modelId, model] of Object.entries(models)) {
      const rate = parseRateObject(model?.cost);
      if (rate) rates[providerId][modelId] = rate;
    }
  }
  return rates;
}

function parseConsoleCaps(html) {
  const caps = { go: {}, 'go-plus': {}, 'go-teams': {} };
  const rowRe = /<tr[^>]*\bdata-model="([^"]+)"[^>]*>([\s\S]*?)<\/tr>/g;
  for (const rowMatch of html.matchAll(rowRe)) {
    const model = rowMatch[1];
    const row = rowMatch[2];
    const planRe = /data-plan="([^"]+)"[\s\S]*?\$\s*([0-9][0-9,.]*)/g;
    for (const planMatch of row.matchAll(planRe)) {
      const plan = planMatch[1];
      if (plan !== 'go' && plan !== 'go-plus') continue;
      const amount = Number(planMatch[2].replace(/,/g, ''));
      if (Number.isFinite(amount)) caps[plan][model] = amount;
    }
  }
  for (const [model, goCap] of Object.entries(caps.go)) {
    // go-teams gives each member the Go caps plus $5/month per model.
    caps['go-teams'][model] = goCap + 5;
  }
  return caps;
}

function validateParsedPricing(rates, caps) {
  const errors = [];
  if (!rates || typeof rates !== 'object' || Array.isArray(rates)) {
    errors.push('rates must be an object');
  } else {
    let rateEntries = 0;
    for (const providerId of ['opencode-go', 'opencode']) {
      if (!(providerId in rates)) continue;
      const provider = rates[providerId];
      if (!provider || typeof provider !== 'object' || Array.isArray(provider)) {
        errors.push(`rates.${providerId} must be an object`);
        continue;
      }
      for (const [model, rate] of Object.entries(provider)) {
        if (!rate || typeof rate !== 'object' || Array.isArray(rate)) {
          errors.push(`rates.${providerId}.${model} invalid`);
          continue;
        }
        const fields = Object.entries(rate);
        if (fields.length === 0) {
          errors.push(`rates.${providerId}.${model} empty`);
          continue;
        }
        for (const [field, value] of fields) {
          if (!RATE_FIELDS.includes(field) || !Number.isFinite(value)) {
            errors.push(`rates.${providerId}.${model}.${field} invalid`);
          }
        }
        rateEntries += 1;
      }
    }
    if (rateEntries === 0) errors.push('no rate entries parsed');
  }
  if (!caps || typeof caps !== 'object' || Array.isArray(caps)) {
    errors.push('caps must be an object');
  } else {
    for (const plan of PLAN_NAMES) {
      const table = caps[plan];
      if (!table || typeof table !== 'object' || Array.isArray(table)) {
        errors.push(`caps.${plan} missing`);
        continue;
      }
      for (const [model, cap] of Object.entries(table)) {
        if (!Number.isFinite(cap) || cap < 0) {
          errors.push(`caps.${plan}.${model} invalid`);
        }
      }
      for (const model of EXPECTED_MODELS) {
        if (!(model in table)) errors.push(`caps.${plan} missing model ${model}`);
      }
    }
  }
  return errors;
}

async function loadSyncPricing() {
  let fetchFn;
  let modelsRes;
  let consoleRes;
  try {
    fetchFn = await getFetch();
    [modelsRes, consoleRes] = await Promise.all([fetchFn(MODELS_API_URL), fetchFn(CONSOLE_GO_URL)]);
    if (!modelsRes?.ok || !consoleRes?.ok) {
      throw new Error(`HTTP ${modelsRes?.status ?? '?'} / ${consoleRes?.status ?? '?'}`);
    }
  } catch (err) {
    return { kind: 'fetch', error: err };
  }

  let api;
  let html;
  try {
    [api, html] = await Promise.all([modelsRes.json(), consoleRes.text()]);
  } catch (err) {
    return { kind: 'parse', error: err };
  }

  const rates = parseModelsApi(api);
  const caps = parseConsoleCaps(html);
  const errors = validateParsedPricing(rates, caps);
  if (errors.length > 0) {
    return { kind: 'parse', error: new Error(errors.join('; ')) };
  }
  return { kind: 'ok', pricing: { version: CACHE_VERSION, rates, caps } };
}

async function runSync(opts) {
  const cacheFile = opts.cacheFile || defaultCacheFile();
  const result = await loadSyncPricing();

  if (result.kind === 'fetch') {
    // Offline fetch is non-fatal: reports read an existing cache or bundled defaults.
    console.log(
      `Offline: failed to fetch pricing data (${result.error?.message || 'network error'}); ` +
        'falling back to existing cache or bundled default rates and caps.',
    );
    return;
  }
  if (result.kind === 'parse') {
    // Keep any previous cache intact when the fresh payload is malformed.
    console.log(
      `Pricing parse failed (${result.error?.message || 'invalid payload'}); ` +
        'retaining existing cache if present, otherwise falling back to bundled defaults.',
    );
    return;
  }

  const payload = JSON.stringify(result.pricing, null, 2) + '\n';
  const tmpPath = `${cacheFile}.tmp-${process.pid}`;
  try {
    fs.mkdirSync(path.dirname(cacheFile), { recursive: true });
    fs.writeFileSync(tmpPath, payload);
    fs.renameSync(tmpPath, cacheFile);
  } catch (err) {
    try {
      fs.rmSync(tmpPath, { force: true });
    } catch {
      // best-effort temp cleanup; the write error below is the real failure
    }
    console.error(`Cache write failed for ${cacheFile}: ${err?.message || err}`);
    process.exit(1);
  }
  console.log(`Synced pricing cache to ${cacheFile}`);
}

function collectDescendants(rootIds, childrenByParent) {
  const selected = [];
  const seen = new Set();
  const visit = (id) => {
    if (seen.has(id)) return;
    seen.add(id);
    selected.push(id);
    for (const child of childrenByParent.get(id) || []) visit(child);
  };
  for (const id of rootIds) visit(id);
  return selected;
}

async function fetchLiveAllowance() {
  const key = process.env.OPENCODE_API_KEY;
  if (!key) return null;
  try {
    const fetchFn = await getFetch();
    const res = await fetchFn(USAGE_API_URL, {
      headers: { Authorization: `Bearer ${key}` },
    });
    if (!res?.ok) return null;
    const payload = await res.json();
    const usage = payload?.usage || payload;
    if (!usage || typeof usage !== 'object') return null;
    return {
      rolling: usage.rolling || null,
      weekly: usage.weekly || null,
      monthly: usage.monthly || null,
    };
  } catch {
    // Optional meter must never break a local report or expose the key.
    return null;
  }
}

function addGroupTotals(map, key, identity, tokens) {
  const current = map.get(key) || {
    ...identity,
    uncached_input: 0,
    cache_write: 0,
    cache_read: 0,
    output: 0,
    reasoning: 0,
  };
  current.uncached_input += tokens.uncached_input;
  current.cache_write += tokens.cache_write;
  current.cache_read += tokens.cache_read;
  current.output += tokens.output;
  current.reasoning += tokens.reasoning;
  map.set(key, current);
}

function placeholders(count) {
  return Array(count).fill('?').join(',');
}

function countToolPart(data, stats) {
  stats.tool_calls += 1;
  if (data?.state?.status === 'error') stats.tool_errors += 1;
  const name = typeof data?.name === 'string' ? data.name : data?.tool;
  if (name === 'subagent' || name === 'task') stats.subagent_parts += 1;
}

// Bun has no node:sqlite; Node 22 emits an ExperimentalWarning on node:sqlite.
// Load lazily and normalize both drivers to prepare()/close().
async function loadSqliteDriver() {
  if (process.versions.bun !== undefined) {
    const { Database } = await import('bun:sqlite');
    return {
      open(dbPath, { readOnly = false } = {}) {
        const db = new Database(dbPath, readOnly ? { readonly: true } : { create: true });
        return {
          prepare: (sql) => db.query(sql),
          close: () => db.close(),
        };
      },
    };
  }

  const originalEmitWarning = process.emitWarning;
  process.emitWarning = function (warning, ...args) {
    const type = typeof args[0] === 'string' ? args[0] : (args[0]?.type ?? warning?.name);
    const message = typeof warning === 'string' ? warning : warning?.message;
    if (type === 'ExperimentalWarning' && /sqlite/i.test(message || '')) return;
    return originalEmitWarning.call(this, warning, ...args);
  };
  try {
    const { DatabaseSync } = await import('node:sqlite');
    return {
      open(dbPath, { readOnly = false } = {}) {
        const db = new DatabaseSync(dbPath, readOnly ? { readOnly: true } : {});
        return {
          prepare: (sql) => db.prepare(sql),
          close: () => db.close(),
        };
      },
    };
  } finally {
    process.emitWarning = originalEmitWarning;
  }
}

async function loadSqliteSource(dbPath, opts) {
  let db;
  try {
    const driver = await loadSqliteDriver();
    db = driver.open(dbPath, { readOnly: true });
  } catch (err) {
    return { error: err };
  }
  try {
    const totalSessions = Number(db.prepare('SELECT COUNT(*) AS c FROM session_v2').get()?.c || 0);
    let rootIds = [];
    if (opts.session) {
      const found = db.prepare('SELECT id FROM session_v2 WHERE id = ?').get(opts.session);
      if (found) rootIds = [opts.session];
    } else {
      const cutoff = parseSince(opts.since);
      const limit = Number.isFinite(opts.limit) && opts.limit > 0 ? opts.limit : 10;
      const rootRows =
        cutoff !== null
          ? db
              .prepare(
                `SELECT id FROM session_v2
                 WHERE parent_id IS NULL AND time_created >= ?
                 ORDER BY time_created DESC, id DESC LIMIT ?`,
              )
              .all(cutoff, limit)
          : db
              .prepare(
                `SELECT id FROM session_v2
                 WHERE parent_id IS NULL
                 ORDER BY time_created DESC, id DESC LIMIT ?`,
              )
              .all(limit);
      rootIds = rootRows.map((row) => row.id);
    }
    if (rootIds.length === 0) {
      return {
        totalSessions,
        selectedIds: [],
        sessionsById: new Map(),
        messageBySession: new Map(),
        toolStats: new Map(),
        jobCounts: new Map(),
        label: dbPath,
      };
    }

    const rootPh = placeholders(rootIds.length);
    const treeRows = db
      .prepare(
        `WITH RECURSIVE tree(id) AS (
           SELECT id FROM session_v2 WHERE id IN (${rootPh})
           UNION
           SELECT s.id FROM session_v2 s JOIN tree t ON s.parent_id = t.id
         )
         SELECT id FROM tree`,
      )
      .all(...rootIds);
    const ids = treeRows.map((row) => row.id);
    const idPh = placeholders(ids.length);
    const details = db
      .prepare(
        `SELECT id, parent_id, agent, model, cost,
                tokens_input, tokens_output, tokens_reasoning,
                tokens_cache_read, tokens_cache_write, time_created
         FROM session_v2 WHERE id IN (${idPh})`,
      )
      .all(...ids);

    const sessionsById = new Map(details.map((row) => [row.id, row]));
    const childrenByParent = new Map();
    for (const row of details) {
      if (!row.parent_id) continue;
      const list = childrenByParent.get(row.parent_id) || [];
      list.push(row.id);
      childrenByParent.set(row.parent_id, list);
    }
    const selectedIds = collectDescendants(rootIds, childrenByParent);

    const selectedPh = placeholders(selectedIds.length);
    const messageRows = db
      .prepare(
        `SELECT session_id,
                SUM(COALESCE(json_extract(data, '$.cost'), 0)) AS cost,
                MAX(json_extract(data, '$.agent')) AS agent,
                MAX(json_extract(data, '$.model.id')) AS model
         FROM session_message
         WHERE type = 'assistant' AND session_id IN (${selectedPh})
         GROUP BY session_id`,
      )
      .all(...selectedIds);
    const toolRows = db
      .prepare(
        `SELECT session_id, data FROM session_part
         WHERE type = 'tool' AND session_id IN (${selectedPh})`,
      )
      .all(...selectedIds);
    const jobRows = db
      .prepare(
        `SELECT session_id FROM job
         WHERE kind = 'subagent' AND session_id IN (${selectedPh})`,
      )
      .all(...selectedIds);

    const messageBySession = new Map();
    for (const row of messageRows) {
      messageBySession.set(row.session_id, {
        cost: Number(row.cost) || 0,
        agent: row.agent || null,
        model: row.model || null,
      });
    }

    const toolStats = new Map();
    for (const row of toolRows) {
      let data;
      try {
        data = JSON.parse(row.data);
      } catch {
        continue;
      }
      const stats = toolStats.get(row.session_id) || {
        tool_calls: 0,
        tool_errors: 0,
        subagent_parts: 0,
      };
      countToolPart(data, stats);
      toolStats.set(row.session_id, stats);
    }

    const jobCounts = new Map();
    for (const row of jobRows) {
      jobCounts.set(row.session_id, (jobCounts.get(row.session_id) || 0) + 1);
    }

    return {
      totalSessions,
      selectedIds,
      sessionsById,
      messageBySession,
      toolStats,
      jobCounts,
      label: dbPath,
    };
  } catch (err) {
    return { error: err };
  } finally {
    try {
      db.close();
    } catch {
      // already closed or unopenable
    }
  }
}

function readJsonTree(dir) {
  const out = [];
  if (!fs.existsSync(dir)) return out;
  const stack = [dir];
  while (stack.length > 0) {
    const current = stack.pop();
    let entries;
    try {
      entries = fs.readdirSync(current, { withFileTypes: true });
    } catch {
      continue;
    }
    for (const entry of entries) {
      const full = path.join(current, entry.name);
      if (entry.isDirectory()) {
        stack.push(full);
      } else if (entry.isFile() && entry.name.endsWith('.json')) {
        try {
          const data = JSON.parse(fs.readFileSync(full, 'utf8'));
          if (data && typeof data === 'object' && !Array.isArray(data)) {
            out.push({ file: full, parent: path.basename(current), data });
          }
        } catch {
          // Skip malformed storage records; the rest of storage may be valid.
        }
      }
    }
  }
  return out;
}

function storageTokensFromSession(data) {
  const tokens = data.tokens;
  if (tokens && typeof tokens === 'object' && !Array.isArray(tokens)) {
    return {
      input: Number(tokens.input) || 0,
      output: Number(tokens.output) || 0,
      reasoning: Number(tokens.reasoning) || 0,
      cache_read: Number(tokens.cache?.read ?? tokens.cache_read) || 0,
      cache_write: Number(tokens.cache?.write ?? tokens.cache_write) || 0,
    };
  }
  const hasSnake =
    data.tokens_input !== undefined ||
    data.tokens_output !== undefined ||
    data.tokens_reasoning !== undefined ||
    data.tokens_cache_read !== undefined ||
    data.tokens_cache_write !== undefined;
  const hasCamel =
    data.tokensInput !== undefined ||
    data.tokensOutput !== undefined ||
    data.tokensReasoning !== undefined ||
    data.tokensCacheRead !== undefined ||
    data.tokensCacheWrite !== undefined;
  if (!hasSnake && !hasCamel) return null;
  return {
    input: Number(data.tokens_input ?? data.tokensInput) || 0,
    output: Number(data.tokens_output ?? data.tokensOutput) || 0,
    reasoning: Number(data.tokens_reasoning ?? data.tokensReasoning) || 0,
    cache_read: Number(data.tokens_cache_read ?? data.tokensCacheRead) || 0,
    cache_write: Number(data.tokens_cache_write ?? data.tokensCacheWrite) || 0,
  };
}

function storageMessageModel(data) {
  const raw = data.modelID ?? data.modelId ?? data.model;
  if (typeof raw === 'string' && raw.trim()) {
    return modelIdFrom(raw);
  }
  return modelIdFrom(raw);
}

function loadStorageSource(dataDir, opts) {
  const storageDir = path.join(dataDir, 'storage');
  if (!fs.existsSync(storageDir)) return null;
  const sessionFiles = readJsonTree(path.join(storageDir, 'session'));
  if (sessionFiles.length === 0) {
    return {
      totalSessions: 0,
      selectedIds: [],
      sessionsById: new Map(),
      messageBySession: new Map(),
      toolStats: new Map(),
      jobCounts: new Map(),
      label: storageDir,
    };
  }

  const directTokenSessions = new Set();
  const allSessions = sessionFiles.map(({ file, data }) => {
    const id = data.id || path.basename(file, '.json');
    const direct = storageTokensFromSession(data);
    if (direct) directTokenSessions.add(id);
    const parentId = data.parentID ?? data.parent_id ?? data.parentId ?? null;
    const timeCreated =
      Number(data.time?.created ?? data.time_created ?? data.timeCreated ?? 0) || 0;
    return {
      id,
      parent_id: parentId,
      agent: data.agent || data.mode || null,
      model: data.model ?? data.modelID ?? data.modelId ?? null,
      cost: Number(data.cost) || 0,
      tokens_input: direct?.input || 0,
      tokens_output: direct?.output || 0,
      tokens_reasoning: direct?.reasoning || 0,
      tokens_cache_read: direct?.cache_read || 0,
      tokens_cache_write: direct?.cache_write || 0,
      time_created: timeCreated,
    };
  });

  const allSessionsById = new Map(allSessions.map((row) => [row.id, row]));
  const childrenByParentAll = new Map();
  for (const row of allSessions) {
    if (!row.parent_id) continue;
    const list = childrenByParentAll.get(row.parent_id) || [];
    list.push(row.id);
    childrenByParentAll.set(row.parent_id, list);
  }

  let rootIds = [];
  if (opts.session) {
    if (allSessionsById.has(opts.session)) rootIds = [opts.session];
  } else {
    const cutoff = parseSince(opts.since);
    let roots = allSessions.filter((row) => !row.parent_id);
    if (cutoff !== null) {
      roots = roots.filter((row) => Number(row.time_created) >= cutoff);
    }
    roots.sort((a, b) => {
      const diff = Number(b.time_created) - Number(a.time_created);
      return diff !== 0 ? diff : String(b.id).localeCompare(String(a.id));
    });
    const limit = Number.isFinite(opts.limit) && opts.limit > 0 ? opts.limit : 10;
    rootIds = roots.slice(0, limit).map((row) => row.id);
  }

  const selectedIds = collectDescendants(rootIds, childrenByParentAll);
  const selectedSet = new Set(selectedIds);
  const sessionsById = new Map(
    selectedIds.filter((id) => allSessionsById.has(id)).map((id) => [id, allSessionsById.get(id)]),
  );

  const messageToSession = new Map();
  const messageAgg = new Map();
  for (const { file, parent, data } of readJsonTree(path.join(storageDir, 'message'))) {
    const messageId = data.id || path.basename(file, '.json');
    const sessionId = data.sessionID || data.session_id || parent;
    if (messageId && sessionId) messageToSession.set(messageId, sessionId);
    if (!selectedSet.has(sessionId)) continue;
    const role = data.role || data.type;
    const isAssistant = role === 'assistant' || (!role && (data.tokens || data.cost !== undefined));
    if (!isAssistant) continue;
    const agg = messageAgg.get(sessionId) || {
      input: 0,
      output: 0,
      reasoning: 0,
      cache_read: 0,
      cache_write: 0,
      cost: 0,
      agent: null,
      model: null,
    };
    const tokens = data.tokens || {};
    agg.input += Number(tokens.input ?? data.tokens_input ?? 0) || 0;
    agg.output += Number(tokens.output ?? data.tokens_output ?? 0) || 0;
    agg.reasoning += Number(tokens.reasoning ?? data.tokens_reasoning ?? 0) || 0;
    agg.cache_read +=
      Number(tokens.cache?.read ?? tokens.cache_read ?? data.tokens_cache_read ?? 0) || 0;
    agg.cache_write +=
      Number(tokens.cache?.write ?? tokens.cache_write ?? data.tokens_cache_write ?? 0) || 0;
    agg.cost += Number(data.cost) || 0;
    if (!agg.agent && (data.agent || data.mode)) agg.agent = data.agent || data.mode;
    if (!agg.model) agg.model = storageMessageModel(data);
    messageAgg.set(sessionId, agg);
  }

  const messageBySession = new Map();
  for (const id of selectedIds) {
    const row = sessionsById.get(id);
    const agg = messageAgg.get(id);
    if (row && !directTokenSessions.has(id) && agg) {
      row.tokens_input = agg.input;
      row.tokens_output = agg.output;
      row.tokens_reasoning = agg.reasoning;
      row.tokens_cache_read = agg.cache_read;
      row.tokens_cache_write = agg.cache_write;
    }
    messageBySession.set(id, {
      cost: agg?.cost || 0,
      agent: agg?.agent || null,
      model: agg?.model || null,
    });
  }

  const toolStats = new Map();
  for (const { data } of readJsonTree(path.join(storageDir, 'part'))) {
    if (data.type && data.type !== 'tool') continue;
    const toolName = typeof data.name === 'string' ? data.name : data.tool;
    if (!data.type && !toolName) continue;
    const sessionId =
      data.sessionID ||
      data.session_id ||
      messageToSession.get(data.messageID || data.messageId || data.message_id);
    if (!selectedSet.has(sessionId)) continue;
    const stats = toolStats.get(sessionId) || {
      tool_calls: 0,
      tool_errors: 0,
      subagent_parts: 0,
    };
    countToolPart(
      {
        name: typeof toolName === 'string' ? toolName : toolName?.name,
        state: { status: data.state?.status || data.status },
      },
      stats,
    );
    toolStats.set(sessionId, stats);
  }

  return {
    totalSessions: allSessions.length,
    selectedIds,
    sessionsById,
    messageBySession,
    toolStats,
    jobCounts: new Map(),
    label: storageDir,
  };
}

async function buildReport(opts, cache) {
  const dataDir = opts.dataDir || defaultDataDir();
  if (!fs.existsSync(dataDir)) {
    console.log(`Data directory not found: ${dataDir}`);
    return null;
  }
  const dbPath = path.join(dataDir, 'opencode.db');
  let source = null;

  if (fs.existsSync(dbPath)) {
    const sqliteSource = await loadSqliteSource(dbPath, opts);
    if (!sqliteSource.error && sqliteSource.totalSessions > 0) {
      source = sqliteSource;
    } else {
      const storageSource = loadStorageSource(dataDir, opts);
      if (storageSource && storageSource.totalSessions > 0) {
        source = storageSource;
      } else if (sqliteSource.error) {
        console.log(`No sessions found: could not open ${dbPath} (${sqliteSource.error.message})`);
        return null;
      } else {
        source = sqliteSource;
      }
    }
  } else {
    const storageSource = loadStorageSource(dataDir, opts);
    if (storageSource) {
      source = storageSource;
    } else {
      console.log(`No sessions found: opencode.db not found at ${dbPath}`);
      return null;
    }
  }

  if (source.totalSessions === 0) {
    console.log(`No sessions found in ${source.label}`);
    return null;
  }
  if (source.selectedIds.length === 0) {
    if (opts.session) {
      console.log(`No sessions found for session id ${opts.session}`);
    } else {
      console.log(`No sessions found in ${source.label}`);
    }
    return null;
  }

  const { selectedIds, sessionsById, messageBySession, toolStats, jobCounts } = source;
  const sessionsOut = [];
  const agentTotals = new Map();
  const modelTotals = new Map();
  const agentModels = new Map();
  const modelCosts = new Map();
  let totalCost = 0;
  let costUnknown = false;

  for (const id of selectedIds) {
    const row = sessionsById.get(id);
    if (!row) continue;
    const msg = messageBySession.get(id);
    const agent = row.agent || msg?.agent || 'unknown';
    const model = modelIdFrom(row.model) || modelIdFrom(msg?.model) || 'unknown';

    const uncached_input = Number(row.tokens_input) || 0;
    const cache_write = Number(row.tokens_cache_write) || 0;
    const cache_read = Number(row.tokens_cache_read) || 0;
    const output = Number(row.tokens_output) || 0;
    const reasoning = Number(row.tokens_reasoning) || 0;

    const tools = toolStats.get(id) || {
      tool_calls: 0,
      tool_errors: 0,
      subagent_parts: 0,
    };
    // ponytail: max(tool parts, job rows) avoids double counting across schemas, replace with one authoritative dispatch source when the schema exposes it
    const subagent_dispatches = Math.max(tools.subagent_parts, jobCounts.get(id) || 0);

    sessionsOut.push({
      session_id: id,
      agent,
      model,
      subagent_dispatches,
      tool_calls: tools.tool_calls,
      tool_errors: tools.tool_errors,
    });

    const tokens = { uncached_input, cache_write, cache_read, output, reasoning };
    addGroupTotals(agentTotals, agent, { agent }, tokens);
    const models = agentModels.get(agent) || new Set();
    models.add(model);
    agentModels.set(agent, models);
    addGroupTotals(modelTotals, model, { model }, tokens);

    const sessionCost = Number(row.cost) || 0;
    const recordedCost = sessionCost > 0 ? sessionCost : (msg?.cost || 0) > 0 ? msg.cost : null;
    let cost;
    if (recordedCost !== null) {
      cost = recordedCost;
    } else {
      const rate = resolveRate(model, cache);
      if (!rate) {
        cost = null;
      } else {
        cost =
          (uncached_input * rate.input +
            (output + reasoning) * rate.output +
            cache_read * rate.cache_read +
            cache_write * rate.cache_write) /
          1e6;
      }
    }
    const modelCost = modelCosts.get(model) || { cost: 0, unknown: false };
    if (cost === null) {
      costUnknown = true;
      modelCost.unknown = true;
    } else {
      totalCost += cost;
      modelCost.cost += cost;
    }
    modelCosts.set(model, modelCost);
  }

  const finalizeGroup = (group, identity) => {
    const totalInput = group.cache_read + group.cache_write + group.uncached_input;
    const cache_hit_rate = totalInput > 0 ? group.cache_read / totalInput : 0;
    const low_cache = totalInput > LOW_CACHE_MIN_TOKENS && cache_hit_rate < LOW_CACHE_RATE;
    return { ...identity, ...group, cache_hit_rate, low_cache };
  };

  const agentsOut = [...agentTotals.entries()].map(([agent, totals]) => {
    const modelList = [...(agentModels.get(agent) || [])];
    return finalizeGroup(totals, { agent, model: modelList.join(', ') });
  });
  const modelsOut = [...modelTotals.entries()].map(([model, totals]) =>
    finalizeGroup(totals, { model }),
  );

  const plan = opts.plan;
  const planUsd = PLAN_USD[plan];
  const modelCaps = resolveCaps(opts, cache);
  const estimated_cost_usd = costUnknown ? 'N/A' : totalCost;

  const modelUsage = {};
  for (const [model, mc] of modelCosts) {
    const cap = modelCaps[model];
    const capKnown = typeof cap === 'number' && Number.isFinite(cap) && cap > 0;
    const costKnown = !mc.unknown;
    modelUsage[model] = {
      cost_usd: costKnown ? mc.cost : 'N/A',
      cap_usd: capKnown ? cap : 'N/A',
      burn_percent: costKnown && capKnown ? (mc.cost / cap) * 100 : 'N/A',
    };
  }

  const usageValues = Object.values(modelUsage);
  let burn_percent;
  if (
    estimated_cost_usd === 'N/A' ||
    usageValues.length === 0 ||
    usageValues.some((entry) => entry.burn_percent === 'N/A')
  ) {
    burn_percent = 'N/A';
  } else {
    burn_percent = Math.max(...usageValues.map((entry) => entry.burn_percent));
  }
  const plan_value_x = estimated_cost_usd === 'N/A' ? 'N/A' : estimated_cost_usd / planUsd;

  return {
    agents: agentsOut,
    models: modelsOut,
    sessions: sessionsOut,
    quota: {
      plan,
      plan_usd: planUsd,
      estimated_cost_usd,
      burn_percent,
      plan_value_x,
      model_usage: modelUsage,
      model_caps: modelCaps,
    },
  };
}

function formatNumber(value, digits = 2) {
  if (typeof value !== 'number' || !Number.isFinite(value)) return 'N/A';
  return value.toFixed(digits);
}

function formatPercent(rate) {
  if (typeof rate !== 'number' || !Number.isFinite(rate)) return 'N/A';
  return (rate * 100).toFixed(1) + '%';
}

function printHuman(report, allowance) {
  console.log('Agents:');
  for (const a of report.agents) {
    const flags = a.low_cache ? ` LOW_CACHE <${LOW_CACHE_RATE.toFixed(2)}>` : '';
    console.log(
      `  ${a.agent} [${a.model}] input=${a.uncached_input} cache_write=${a.cache_write} ` +
        `cache_read=${a.cache_read} output=${a.output} reasoning=${a.reasoning} ` +
        `cache_hit_rate=${formatPercent(a.cache_hit_rate)}${flags}`,
    );
  }
  console.log('Models:');
  for (const m of report.models) {
    const flags = m.low_cache ? ` LOW_CACHE <${LOW_CACHE_RATE.toFixed(2)}>` : '';
    console.log(
      `  ${m.model} input=${m.uncached_input} cache_write=${m.cache_write} ` +
        `cache_read=${m.cache_read} output=${m.output} reasoning=${m.reasoning} ` +
        `cache_hit_rate=${formatPercent(m.cache_hit_rate)}${flags}`,
    );
  }
  console.log('Sessions:');
  for (const s of report.sessions) {
    console.log(
      `  ${s.session_id} agent=${s.agent} model=${s.model} ` +
        `subagent_dispatches=${s.subagent_dispatches} ` +
        `tool_calls=${s.tool_calls} tool_errors=${s.tool_errors}`,
    );
  }
  const q = report.quota;
  console.log('Quota:');
  console.log(
    `  plan=${q.plan} plan_usd=${formatNumber(q.plan_usd)} ` +
      `estimated_cost_usd=${
        q.estimated_cost_usd === 'N/A' ? 'N/A' : '$' + formatNumber(q.estimated_cost_usd, 4)
      } ` +
      `burn_percent=${q.burn_percent === 'N/A' ? 'N/A' : formatNumber(q.burn_percent) + '%'} ` +
      `plan_value_x=${q.plan_value_x === 'N/A' ? 'N/A' : formatNumber(q.plan_value_x) + 'x'}`,
  );
  for (const [model, usage] of Object.entries(q.model_usage || {})) {
    const cost = usage.cost_usd === 'N/A' ? 'N/A' : '$' + formatNumber(usage.cost_usd, 4);
    const cap = usage.cap_usd === 'N/A' ? 'N/A' : '$' + formatNumber(usage.cap_usd);
    const burn = usage.burn_percent === 'N/A' ? 'N/A' : formatNumber(usage.burn_percent) + '%';
    console.log(`  model_usage: ${model} cost=${cost} cap=${cap} burn_percent=${burn}`);
  }
  const capEntries = Object.entries(q.model_caps)
    .map(([model, cap]) => `${model}=$${cap}`)
    .join(' ');
  if (capEntries) console.log(`  model_caps: ${capEntries}`);
  if (allowance?.monthly && typeof allowance.monthly.percent === 'number') {
    console.log(
      `  live_allowance: monthly=${allowance.monthly.percent}%` +
        (allowance.monthly.resetsAt ? ` resets=${allowance.monthly.resetsAt}` : ''),
    );
  }
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));

  if (opts.sync) {
    await runSync(opts);
    return;
  }

  const cacheFile = opts.cacheFile || defaultCacheFile();
  const cache = readCache(cacheFile);
  const report = await buildReport(opts, cache);
  if (!report) return;

  let allowance = null;
  if (opts.allowance) {
    allowance = await fetchLiveAllowance();
    if (allowance) report.allowance = allowance;
  }

  if (opts.json) {
    console.log(JSON.stringify(report, null, 2));
  } else {
    printHuman(report, allowance);
  }
}

main().catch((err) => {
  console.error(`harness-telemetry: ${err?.message || err}`);
  process.exit(1);
});
