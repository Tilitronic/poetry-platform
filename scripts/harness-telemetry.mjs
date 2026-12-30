#!/usr/bin/env node
// Standalone OpenCode session telemetry reporter.
// Reads OpenCode's local SQLite storage (opencode.db) read-only and reports
// per-agent/per-model token usage, cache hit rates, per-session tool/subagent
// activity, and OpenCode Go plan quota burn. No project-specific coupling.
//
// Token semantics (OpenCode 2.6.1): session_v2.tokens_input excludes
// cache_read; tokens_output excludes reasoning. Costs bill uncached input at
// input rate, (output + reasoning) at output rate, cache_read at cache_read
// rate and cache_write at cache_write rate.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { DatabaseSync } from 'node:sqlite';

const MODELS_API_URL = 'https://models.dev/api.json';
const CONSOLE_GO_URL = 'https://opencode.ai/console/go';
const USAGE_API_URL = 'https://opencode.ai/inference/go/v1/usage';
const CACHE_VERSION = 1;
const LOW_CACHE_RATE = 0.8;
const LOW_CACHE_MIN_TOKENS = 4096;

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

function parseArgs(argv) {
  const opts = {
    dataDir: null,
    limit: 10,
    session: null,
    since: null,
    json: false,
    sync: false,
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

function resolveRate(model, cache) {
  const cachedRates = cache?.rates || {};
  const candidates = [
    cachedRates['opencode-go']?.[model],
    cachedRates.opencode?.[model],
    BUNDLED_RATES[model],
  ];
  for (const rate of candidates) {
    if (rate && typeof rate === 'object') {
      return {
        input: Number(rate.input) || 0,
        output: Number(rate.output) || 0,
        cache_read: Number(rate.cache_read) || 0,
        cache_write: Number(rate.cache_write) || 0,
      };
    }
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

function numberMoneyField(value) {
  const n = Number(value);
  return Number.isFinite(n) ? n : 0;
}

function parseModelsApi(api) {
  const rates = {};
  for (const providerId of ['opencode-go', 'opencode']) {
    const models = api?.[providerId]?.models;
    if (!models || typeof models !== 'object') continue;
    rates[providerId] = {};
    for (const [modelId, model] of Object.entries(models)) {
      const cost = model?.cost || {};
      rates[providerId][modelId] = {
        input: numberMoneyField(cost.input),
        output: numberMoneyField(cost.output),
        cache_read: numberMoneyField(cost.cache_read),
        cache_write: numberMoneyField(cost.cache_write),
      };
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

async function runSync(opts) {
  const cacheFile = opts.cacheFile || defaultCacheFile();
  try {
    const fetchFn = await getFetch();
    const [modelsRes, consoleRes] = await Promise.all([
      fetchFn(MODELS_API_URL),
      fetchFn(CONSOLE_GO_URL),
    ]);
    if (!modelsRes?.ok || !consoleRes?.ok) {
      throw new Error(`HTTP ${modelsRes?.status ?? '?'} / ${consoleRes?.status ?? '?'}`);
    }
    const [api, html] = await Promise.all([modelsRes.json(), consoleRes.text()]);
    const rates = parseModelsApi(api);
    const caps = parseConsoleCaps(html);
    fs.mkdirSync(path.dirname(cacheFile), { recursive: true });
    fs.writeFileSync(
      cacheFile,
      JSON.stringify({ version: CACHE_VERSION, rates, caps }, null, 2) + '\n',
    );
    console.log(`Synced pricing cache to ${cacheFile}`);
  } catch (err) {
    // Offline sync is non-fatal: reports fall back to bundled defaults.
    console.log(
      `Offline: failed to fetch pricing data (${err?.message || 'network error'}); ` +
        'falling back to bundled default rates and caps.',
    );
    process.exit(0);
  }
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

function buildReport(opts, cache) {
  const dataDir = opts.dataDir || defaultDataDir();
  if (!fs.existsSync(dataDir)) {
    console.log(`Data directory not found: ${dataDir}`);
    return null;
  }
  const dbPath = path.join(dataDir, 'opencode.db');
  if (!fs.existsSync(dbPath)) {
    console.log(`No sessions found: opencode.db not found at ${dbPath}`);
    return null;
  }

  let db;
  try {
    db = new DatabaseSync(dbPath, { readOnly: true });
  } catch (err) {
    console.log(`No sessions found: could not open ${dbPath} (${err.message})`);
    return null;
  }

  let sessionRows;
  let messageRows;
  let toolRows;
  let jobRows;
  try {
    sessionRows = db
      .prepare(
        `SELECT id, parent_id, agent, model, cost,
                tokens_input, tokens_output, tokens_reasoning,
                tokens_cache_read, tokens_cache_write, time_created
         FROM session_v2`,
      )
      .all();
    messageRows = db
      .prepare(
        `SELECT session_id,
                SUM(COALESCE(json_extract(data, '$.cost'), 0)) AS cost,
                MAX(json_extract(data, '$.agent')) AS agent,
                MAX(json_extract(data, '$.model.id')) AS model
         FROM session_message
         WHERE type = 'assistant'
         GROUP BY session_id`,
      )
      .all();
    toolRows = db.prepare(`SELECT session_id, data FROM session_part WHERE type = 'tool'`).all();
    jobRows = db.prepare(`SELECT session_id FROM job WHERE kind = 'subagent'`).all();
  } finally {
    db.close();
  }

  if (sessionRows.length === 0) {
    console.log(`No sessions found in ${dbPath}`);
    return null;
  }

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
    stats.tool_calls += 1;
    if (data?.state?.status === 'error') stats.tool_errors += 1;
    const name = data?.name;
    if (name === 'subagent' || name === 'task') stats.subagent_parts += 1;
    toolStats.set(row.session_id, stats);
  }

  const jobCounts = new Map();
  for (const row of jobRows) {
    jobCounts.set(row.session_id, (jobCounts.get(row.session_id) || 0) + 1);
  }

  const sessionsById = new Map(sessionRows.map((row) => [row.id, row]));
  const childrenByParent = new Map();
  for (const row of sessionRows) {
    if (!row.parent_id) continue;
    const list = childrenByParent.get(row.parent_id) || [];
    list.push(row.id);
    childrenByParent.set(row.parent_id, list);
  }

  let rootIds;
  if (opts.session) {
    if (!sessionsById.has(opts.session)) {
      console.log(`No sessions found for session id ${opts.session}`);
      return null;
    }
    rootIds = [opts.session];
  } else {
    const cutoff = parseSince(opts.since);
    let roots = sessionRows.filter((row) => !row.parent_id);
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

  const selectedIds = collectDescendants(rootIds, childrenByParent);
  if (selectedIds.length === 0) {
    console.log(`No sessions found in ${dbPath}`);
    return null;
  }

  const sessionsOut = [];
  const agentTotals = new Map();
  const modelTotals = new Map();
  const agentModels = new Map();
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
    if (cost === null) {
      costUnknown = true;
    } else {
      totalCost += cost;
    }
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
  const burn_percent = estimated_cost_usd === 'N/A' ? 'N/A' : (estimated_cost_usd / planUsd) * 100;

  return {
    agents: agentsOut,
    models: modelsOut,
    sessions: sessionsOut,
    quota: {
      plan,
      plan_usd: planUsd,
      estimated_cost_usd,
      burn_percent,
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
      `burn_percent=${q.burn_percent === 'N/A' ? 'N/A' : formatNumber(q.burn_percent) + '%'}`,
  );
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
  const report = buildReport(opts, cache);
  if (!report) return;

  const allowance = await fetchLiveAllowance();
  if (allowance) report.allowance = allowance;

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
