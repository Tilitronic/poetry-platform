#!/usr/bin/env node
// Declarative harness manifest reader (DIA-261230-2tlq).
// Node 22+ and Bun 1.3+ compatible, zero external dependencies.
// Parses a minimal YAML subset (nested maps, inline/block lists, quoted and
// unquoted scalars, comments) sufficient for .harness.yaml, validates the
// required schema shape, and emits JSON / shell exports.

import { readFileSync, existsSync } from 'fs';
import { dirname, resolve } from 'path';
import { fileURLToPath } from 'url';

// HARNESS-FALLBACK-DEFAULTS-BEGIN
// Fallback defaults match the current repository. Used only when the default
// manifest is absent (isolated copies / bootstrapping). This marked region is
// the only place outside .harness.yaml where repo-specific literals live.
const FALLBACK_DEFAULTS = {
  schema_version: 1,
  project: {
    name: 'poetry-platform',
    default_branch: 'main',
    container: {
      service: 'dev',
      name: 'poetry-dev',
      workdir: '/workspace',
    },
  },
  tickets: {
    prefix: 'DIA',
    dir: 'docs/dev-infra-audit/tickets',
    readme: 'docs/dev-infra-audit/tickets/README.md',
  },
  paths: {
    runtime_dir: '.opencode',
    changelog: '.opencode/CHANGELOG.yaml',
    memory_dir: '.opencode/memory',
    knowledge_dir: 'knowledge',
    product_globs: ['apps/*', 'packages/*'],
    harness_globs: ['scripts/**', '.husky/**', '.github/workflows/**', 'Makefile'],
  },
  commands: {
    format_check: 'pnpm verify:format',
    verify_fast: 'make verify-fast',
    test_config: 'make test-config',
    test_shell: 'make test-shell',
  },
};
// HARNESS-FALLBACK-DEFAULTS-END

function cloneDefaults() {
  return JSON.parse(JSON.stringify(FALLBACK_DEFAULTS));
}

function fail(msg) {
  process.stderr.write(`harness-config: ${msg}\n`);
  process.exit(1);
}

function stripInlineComment(input) {
  let inSingle = false;
  let inDouble = false;
  let escaped = false;
  for (let i = 0; i < input.length; i += 1) {
    const ch = input[i];
    if (escaped) {
      escaped = false;
      continue;
    }
    if (inDouble && ch === '\\') {
      escaped = true;
      continue;
    }
    if (ch === "'" && !inDouble) {
      inSingle = !inSingle;
      continue;
    }
    if (ch === '"' && !inSingle) {
      inDouble = !inDouble;
      continue;
    }
    if (ch === '#' && !inSingle && !inDouble) {
      if (i === 0 || /\s/.test(input[i - 1])) {
        return input.slice(0, i);
      }
    }
  }
  return input;
}

function parseDoubleQuoted(text, lineNo) {
  let out = '';
  let i = 1;
  let closed = false;
  while (i < text.length) {
    const ch = text[i];
    if (ch === '\\') {
      if (i + 1 >= text.length) {
        throw new Error(`line ${lineNo}: unterminated escape in quoted scalar`);
      }
      const next = text[i + 1];
      switch (next) {
        case 'n':
          out += '\n';
          break;
        case 't':
          out += '\t';
          break;
        case 'r':
          out += '\r';
          break;
        case '"':
          out += '"';
          break;
        case '\\':
          out += '\\';
          break;
        default:
          out += next;
          break;
      }
      i += 2;
      continue;
    }
    if (ch === '"') {
      closed = true;
      i += 1;
      break;
    }
    out += ch;
    i += 1;
  }
  if (!closed) {
    throw new Error(`line ${lineNo}: unterminated double-quoted scalar`);
  }
  if (text.slice(i).trim() !== '') {
    throw new Error(`line ${lineNo}: trailing content after quoted scalar`);
  }
  return out;
}

function parseSingleQuoted(text, lineNo) {
  let out = '';
  let i = 1;
  let closed = false;
  while (i < text.length) {
    const ch = text[i];
    if (ch === "'") {
      if (text[i + 1] === "'") {
        out += "'";
        i += 2;
        continue;
      }
      closed = true;
      i += 1;
      break;
    }
    out += ch;
    i += 1;
  }
  if (!closed) {
    throw new Error(`line ${lineNo}: unterminated single-quoted scalar`);
  }
  if (text.slice(i).trim() !== '') {
    throw new Error(`line ${lineNo}: trailing content after quoted scalar`);
  }
  return out;
}

function splitInlineList(inner, lineNo) {
  const parts = [];
  let current = '';
  let inSingle = false;
  let inDouble = false;
  let escaped = false;
  for (let i = 0; i < inner.length; i += 1) {
    const ch = inner[i];
    if (escaped) {
      current += ch;
      escaped = false;
      continue;
    }
    if (inDouble && ch === '\\') {
      current += ch;
      escaped = true;
      continue;
    }
    if (ch === "'" && !inDouble) {
      inSingle = !inSingle;
      current += ch;
      continue;
    }
    if (ch === '"' && !inSingle) {
      inDouble = !inDouble;
      current += ch;
      continue;
    }
    if (ch === ',' && !inSingle && !inDouble) {
      parts.push(current);
      current = '';
      continue;
    }
    current += ch;
  }
  if (inSingle || inDouble) {
    throw new Error(`line ${lineNo}: unterminated quote in inline list`);
  }
  parts.push(current);
  return parts;
}

function parseScalar(raw, lineNo) {
  const cleaned = stripInlineComment(raw.trim()).trim();
  if (cleaned === '') {
    return '';
  }
  if (cleaned.startsWith('[')) {
    if (!cleaned.endsWith(']')) {
      throw new Error(`line ${lineNo}: unterminated inline list`);
    }
    const inner = cleaned.slice(1, -1).trim();
    if (inner === '') {
      return [];
    }
    return splitInlineList(inner, lineNo).map((part) => parseScalar(part, lineNo));
  }
  if (cleaned.startsWith('"')) {
    return parseDoubleQuoted(cleaned, lineNo);
  }
  if (cleaned.startsWith("'")) {
    return parseSingleQuoted(cleaned, lineNo);
  }
  if (/^-?\d+$/.test(cleaned)) {
    return Number(cleaned);
  }
  if (cleaned === 'true') return true;
  if (cleaned === 'false') return false;
  if (cleaned === 'null' || cleaned === '~') return null;
  return cleaned;
}

function findKeyColon(content, lineNo) {
  let inSingle = false;
  let inDouble = false;
  let escaped = false;
  for (let i = 0; i < content.length; i += 1) {
    const ch = content[i];
    if (escaped) {
      escaped = false;
      continue;
    }
    if (inDouble && ch === '\\') {
      escaped = true;
      continue;
    }
    if (ch === "'" && !inDouble) {
      inSingle = !inSingle;
      continue;
    }
    if (ch === '"' && !inSingle) {
      inDouble = !inDouble;
      continue;
    }
    if (ch === ':' && !inSingle && !inDouble) {
      return i;
    }
  }
  throw new Error(`line ${lineNo}: expected 'key: value'`);
}

function parseYaml(text) {
  if (text.includes('\t')) {
    throw new Error('tab characters are not allowed in YAML');
  }
  const lines = [];
  text.split(/\r?\n/).forEach((raw, idx) => {
    const lineNo = idx + 1;
    let indent = 0;
    while (indent < raw.length && raw[indent] === ' ') indent += 1;
    const content = raw.slice(indent);
    const trimmed = content.trim();
    if (trimmed === '' || trimmed.startsWith('#')) return;
    lines.push({ indent, content, lineNo });
  });
  if (lines.length === 0) {
    throw new Error('empty manifest');
  }

  let index = 0;
  function parseBlock(indent) {
    const first = lines[index];
    const isList = first.content === '-' || first.content.startsWith('- ');
    if (isList) {
      const arr = [];
      while (
        index < lines.length &&
        lines[index].indent === indent &&
        (lines[index].content === '-' || lines[index].content.startsWith('- '))
      ) {
        const line = lines[index];
        index += 1;
        const rest = line.content === '-' ? '' : line.content.slice(2).trim();
        if (rest === '') {
          if (index < lines.length && lines[index].indent > indent) {
            arr.push(parseBlock(lines[index].indent));
          } else {
            arr.push(null);
          }
        } else {
          arr.push(parseScalar(rest, line.lineNo));
          if (index < lines.length && lines[index].indent > indent) {
            throw new Error(`line ${lines[index].lineNo}: unexpected indentation`);
          }
        }
      }
      return arr;
    }
    const obj = {};
    while (index < lines.length && lines[index].indent === indent) {
      const line = lines[index];
      index += 1;
      if (line.content === '-' || line.content.startsWith('- ')) {
        throw new Error(`line ${line.lineNo}: mixed list and mapping`);
      }
      const colon = findKeyColon(line.content, line.lineNo);
      const rawKey = line.content.slice(0, colon).trim();
      if (rawKey === '') {
        throw new Error(`line ${line.lineNo}: empty key`);
      }
      const key = rawKey.replace(/^"(.*)"$/, '$1').replace(/^'(.*)'$/, '$1');
      if (Object.prototype.hasOwnProperty.call(obj, key)) {
        throw new Error(`line ${line.lineNo}: duplicate mapping key: ${key}`);
      }
      const rest = line.content.slice(colon + 1).trim();
      if (rest === '' || rest.startsWith('#')) {
        if (index < lines.length && lines[index].indent > indent) {
          obj[key] = parseBlock(lines[index].indent);
        } else {
          obj[key] = null;
        }
      } else {
        obj[key] = parseScalar(rest, line.lineNo);
        if (index < lines.length && lines[index].indent > indent) {
          throw new Error(`line ${lines[index].lineNo}: unexpected indentation`);
        }
      }
    }
    return obj;
  }

  const root = parseBlock(lines[0].indent);
  if (index !== lines.length) {
    throw new Error(`line ${lines[index].lineNo}: invalid indentation`);
  }
  return root;
}

function isPlainObject(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function requireMap(parent, key, path) {
  const value = parent[key];
  if (!isPlainObject(value)) {
    throw new Error(`missing or invalid mapping: ${path}`);
  }
  return value;
}

function requireString(parent, key, path) {
  if (!(key in parent)) {
    throw new Error(`missing required key: ${path}`);
  }
  const value = parent[key];
  if (typeof value !== 'string' || value === '') {
    throw new Error(`invalid scalar: ${path}`);
  }
}

function requireArray(parent, key, path) {
  if (!(key in parent)) {
    throw new Error(`missing required key: ${path}`);
  }
  if (!Array.isArray(parent[key])) {
    throw new Error(`expected list: ${path}`);
  }
}

function validateConfig(config) {
  if (!isPlainObject(config)) {
    throw new Error('manifest root must be a mapping');
  }
  if (String(config.schema_version) !== '1') {
    throw new Error('unsupported schema_version (expected 1)');
  }
  const project = requireMap(config, 'project', 'project');
  requireString(project, 'name', 'project.name');
  requireString(project, 'default_branch', 'project.default_branch');
  const container = requireMap(project, 'container', 'project.container');
  requireString(container, 'service', 'project.container.service');
  requireString(container, 'name', 'project.container.name');
  requireString(container, 'workdir', 'project.container.workdir');
  const tickets = requireMap(config, 'tickets', 'tickets');
  requireString(tickets, 'prefix', 'tickets.prefix');
  requireString(tickets, 'dir', 'tickets.dir');
  requireString(tickets, 'readme', 'tickets.readme');
  const paths = requireMap(config, 'paths', 'paths');
  requireString(paths, 'runtime_dir', 'paths.runtime_dir');
  requireString(paths, 'changelog', 'paths.changelog');
  requireString(paths, 'memory_dir', 'paths.memory_dir');
  requireString(paths, 'knowledge_dir', 'paths.knowledge_dir');
  requireArray(paths, 'product_globs', 'paths.product_globs');
  requireArray(paths, 'harness_globs', 'paths.harness_globs');
  const commands = requireMap(config, 'commands', 'commands');
  requireString(commands, 'format_check', 'commands.format_check');
  requireString(commands, 'verify_fast', 'commands.verify_fast');
  requireString(commands, 'test_config', 'commands.test_config');
  requireString(commands, 'test_shell', 'commands.test_shell');
  return config;
}

function getByPath(config, dotPath) {
  const parts = dotPath.split('.');
  let current = config;
  for (const part of parts) {
    if (!isPlainObject(current) && !Array.isArray(current)) {
      throw new Error(`unknown key: ${dotPath}`);
    }
    if (!(part in current)) {
      throw new Error(`unknown key: ${dotPath}`);
    }
    current = current[part];
  }
  return current;
}

function shQuote(value) {
  return `'${String(value).replace(/'/g, "'\\''")}'`;
}

function deriveGlobRoot(glob) {
  if (typeof glob !== 'string') return '';
  return glob.replace(/\/\*+$/, '');
}

function exportEnvironment(config) {
  const productGlobs = config.paths.product_globs;
  const appRoot = productGlobs.length >= 1 ? deriveGlobRoot(productGlobs[0]) : '';
  const pkgRoot = productGlobs.length >= 2 ? deriveGlobRoot(productGlobs[1]) : '';
  const lines = [
    ['HARNESS_PROJECT_NAME', config.project.name],
    ['HARNESS_DEFAULT_BRANCH', config.project.default_branch],
    ['HARNESS_CONTAINER_SERVICE', config.project.container.service],
    ['HARNESS_CONTAINER_NAME', config.project.container.name],
    ['HARNESS_CONTAINER_WORKDIR', config.project.container.workdir],
    ['HARNESS_TICKET_PREFIX', config.tickets.prefix],
    ['HARNESS_TICKETS_DIR', config.tickets.dir],
    ['HARNESS_TICKETS_README', config.tickets.readme],
    ['HARNESS_RUNTIME_DIR', config.paths.runtime_dir],
    ['HARNESS_CHANGELOG', config.paths.changelog],
    ['HARNESS_MEMORY_DIR', config.paths.memory_dir],
    ['HARNESS_KNOWLEDGE_DIR', config.paths.knowledge_dir],
    ['HARNESS_PRODUCT_GLOBS', productGlobs.join(' ')],
    ['HARNESS_APP_ROOT', appRoot],
    ['HARNESS_PKG_ROOT', pkgRoot],
    ['HARNESS_HARNESS_GLOBS', config.paths.harness_globs.join(' ')],
    ['HARNESS_COMMAND_FORMAT_CHECK', config.commands.format_check],
    ['HARNESS_COMMAND_VERIFY_FAST', config.commands.verify_fast],
    ['HARNESS_COMMAND_TEST_CONFIG', config.commands.test_config],
    ['HARNESS_COMMAND_TEST_SHELL', config.commands.test_shell],
  ];
  return lines.map(([name, value]) => `export ${name}=${shQuote(value)}`).join('\n') + '\n';
}

function resolveManifestPath(flagManifest) {
  const scriptDir = dirname(fileURLToPath(import.meta.url));
  const repoRoot = resolve(scriptDir, '..');
  const defaultPath = resolve(repoRoot, '.harness.yaml');
  if (flagManifest !== undefined) {
    return { path: resolve(process.cwd(), flagManifest), explicit: true };
  }
  const envManifest = process.env.HARNESS_MANIFEST;
  if (envManifest !== undefined && envManifest !== '') {
    return { path: resolve(process.cwd(), envManifest), explicit: true };
  }
  return { path: defaultPath, explicit: false };
}

function main(argv) {
  const args = argv.slice(2);
  let mode = null;
  let getKey = null;
  let manifestFlag;
  for (let i = 0; i < args.length; i += 1) {
    const arg = args[i];
    if (arg === '--validate') {
      mode = 'validate';
    } else if (arg === '--json') {
      mode = 'json';
    } else if (arg === '--export-sh') {
      mode = 'export-sh';
    } else if (arg === '--get') {
      if (i + 1 >= args.length) {
        fail('--get requires a key');
      }
      mode = 'get';
      getKey = args[i + 1];
      i += 1;
    } else if (arg === '--manifest') {
      if (i + 1 >= args.length) {
        fail('--manifest requires a path');
      }
      manifestFlag = args[i + 1];
      i += 1;
    } else {
      fail(`unknown argument: ${arg}`);
    }
  }
  if (mode === null) {
    fail(
      'usage: harness-config.mjs --validate | --json | --get <path> | --export-sh [--manifest <path>]',
    );
  }

  const resolved = resolveManifestPath(manifestFlag);
  let config;
  if (!existsSync(resolved.path)) {
    if (resolved.explicit) {
      fail(`manifest not found: ${resolved.path}`);
    }
    config = cloneDefaults();
  } else {
    let text;
    try {
      text = readFileSync(resolved.path, 'utf8');
    } catch {
      fail(`cannot read manifest: ${resolved.path}`);
    }
    let parsed;
    try {
      parsed = parseYaml(text);
    } catch (err) {
      fail(`${resolved.path}: ${err.message}`);
    }
    config = parsed;
  }

  let validated;
  try {
    validated = validateConfig(config);
  } catch (err) {
    fail(`${resolved.path}: ${err.message}`);
  }

  if (mode === 'validate') {
    return;
  }
  if (mode === 'json') {
    process.stdout.write(JSON.stringify(validated, null, 2) + '\n');
    return;
  }
  if (mode === 'export-sh') {
    process.stdout.write(exportEnvironment(validated));
    return;
  }
  if (mode === 'get') {
    let value;
    try {
      value = getByPath(validated, getKey);
    } catch (err) {
      fail(err.message);
    }
    if (Array.isArray(value) || isPlainObject(value)) {
      process.stdout.write(JSON.stringify(value) + '\n');
    } else {
      process.stdout.write(String(value) + '\n');
    }
  }
}

try {
  main(process.argv);
} catch (err) {
  fail(err && err.message ? err.message : String(err));
}
