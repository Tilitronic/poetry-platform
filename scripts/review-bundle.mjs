#!/usr/bin/env node
// Review context bundle writer (DIA-261231-1x6m).
// Node 22+ and Bun 1.3+ compatible, zero external dependencies, zero stderr
// noise on success. Writes a deterministic supplemental review bundle:
// header metadata, active ticket body, git log, diff --stat, changed-file TOC
// with bundle-internal line numbers, and unified diff -U12 excluding the
// runtime tmp tree. The bundle is supplemental: the IMMUTABLE_GIT_ENVELOPE
// injected by the plugin remains the sole git truth for reviewers.

import { spawnSync } from 'node:child_process';
import {
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  realpathSync,
  statSync,
  writeFileSync,
} from 'node:fs';
import { dirname, isAbsolute, join, relative, resolve } from 'node:path';

// HARNESS-FALLBACK-DEFAULTS-BEGIN
// Fallback mirrors scripts/harness-config.mjs; this marked region is the only
// place in this portable script where repo-specific literals may live.
const FALLBACK_TICKETS_DIR = 'docs/dev-infra-audit/tickets';
// HARNESS-FALLBACK-DEFAULTS-END
const DEFAULT_OUT = '.opencode/.tmp/review-bundle.md';
const DEFAULT_MAX_FILE_LINES = 600;
const DEFAULT_MAX_BYTES = 5_000_000;
const EXCLUDE_PATHSPEC = ':(exclude).opencode/.tmp';

function fail(message) {
  process.stderr.write(`review-bundle: ${message}\n`);
  process.exit(1);
}

function parseArgs(argv) {
  const opts = {
    base: null,
    ticket: null,
    out: DEFAULT_OUT,
    maxFileLines: DEFAULT_MAX_FILE_LINES,
    maxBytes: DEFAULT_MAX_BYTES,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    const takeValue = () => {
      const value = argv[i + 1];
      if (value === undefined) fail(`${arg} requires a value`);
      i += 1;
      return value;
    };
    if (arg === '--base') opts.base = takeValue();
    else if (arg === '--ticket') opts.ticket = takeValue();
    else if (arg === '--out') opts.out = takeValue();
    else if (arg === '--max-file-lines') {
      const value = Number(takeValue());
      if (!Number.isInteger(value) || value <= 0)
        fail('--max-file-lines must be a positive integer');
      opts.maxFileLines = value;
    } else if (arg === '--max-bytes') {
      const value = Number(takeValue());
      if (!Number.isInteger(value) || value <= 0) fail('--max-bytes must be a positive integer');
      opts.maxBytes = value;
    } else {
      fail(`unknown argument: ${arg}`);
    }
  }
  if (!opts.base) fail('--base <ref> is required');
  return opts;
}

function runGit(args, cwd, allowFailure = false) {
  const result = spawnSync('git', args, {
    cwd,
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
  });
  if (result.error) {
    if (allowFailure)
      return { status: 1, stdout: '', stderr: String(result.error.message ?? result.error) };
    fail(`git ${args[0]} failed: ${result.error.message ?? result.error}`);
  }
  if (result.status !== 0 && !allowFailure) {
    const detail = (result.stderr || '').trim();
    fail(`git ${args.join(' ')} failed${detail ? `: ${detail}` : ''}`);
  }
  return { status: result.status ?? 0, stdout: result.stdout ?? '', stderr: result.stderr ?? '' };
}

function stripQuotes(value) {
  const trimmed = value.trim();
  if (
    (trimmed.startsWith('"') && trimmed.endsWith('"')) ||
    (trimmed.startsWith("'") && trimmed.endsWith("'"))
  ) {
    return trimmed.slice(1, -1);
  }
  return trimmed;
}

function readTicketsDir(repoRoot) {
  const fromEnv = process.env.HARNESS_MANIFEST;
  const manifestPath =
    fromEnv !== undefined && fromEnv !== ''
      ? isAbsolute(fromEnv)
        ? fromEnv
        : resolve(repoRoot, fromEnv)
      : resolve(repoRoot, '.harness.yaml');
  if (!existsSync(manifestPath)) return FALLBACK_TICKETS_DIR;
  try {
    const lines = readFileSync(manifestPath, 'utf8').split(/\r?\n/);
    let inTickets = false;
    for (const raw of lines) {
      if (raw.trim() === '' || raw.trim().startsWith('#')) continue;
      if (!/^\s/.test(raw)) {
        inTickets = /^tickets:\s*(#.*)?$/.test(raw.trim());
        continue;
      }
      if (!inTickets) continue;
      const match = /^\s+dir\s*:\s*(.+)$/.exec(raw);
      if (match) {
        const value = stripQuotes(match[1].replace(/\s+#.*$/, ''));
        if (value) return value;
      }
    }
  } catch {
    // tolerant read: fall through to the fallback tickets dir
  }
  return FALLBACK_TICKETS_DIR;
}

function resolveTicketFile(repoRoot, ticketArg) {
  const ticketsDir = resolve(repoRoot, readTicketsDir(repoRoot));
  if (!existsSync(ticketsDir)) {
    fail(`tickets directory not found: ${relative(repoRoot, ticketsDir) || ticketsDir}`);
  }
  let realTicketsDir;
  try {
    realTicketsDir = realpathSync(ticketsDir);
  } catch {
    fail(`cannot resolve tickets directory: ${relative(repoRoot, ticketsDir) || ticketsDir}`);
  }
  const insideTickets = (candidate) => {
    const rel = relative(realTicketsDir, candidate);
    return rel !== '' && !rel.startsWith('..') && !isAbsolute(rel);
  };
  const looksLikeId =
    !ticketArg.includes('/') && !ticketArg.includes('\\') && !ticketArg.endsWith('.md');
  if (looksLikeId) {
    const entries = readdirSorted(ticketsDir);
    const match = entries.find(
      (entry) =>
        entry === `${ticketArg}.md` ||
        entry.startsWith(`${ticketArg}-`) ||
        entry.toLowerCase().startsWith(`${ticketArg.toLowerCase()}-`),
    );
    if (!match) fail(`ticket '${ticketArg}' not found in ${relative(repoRoot, ticketsDir) || '.'}`);
    const candidate = realpathSync(join(ticketsDir, match));
    if (!insideTickets(candidate)) fail(`ticket path escapes the tickets directory: ${ticketArg}`);
    return { path: candidate, rel: relative(repoRoot, candidate) };
  }
  const unresolved = isAbsolute(ticketArg) ? ticketArg : resolve(repoRoot, ticketArg);
  if (!existsSync(unresolved)) fail(`ticket file not found: ${ticketArg}`);
  const candidate = realpathSync(unresolved);
  if (!insideTickets(candidate)) fail(`ticket path is outside the tickets directory: ${ticketArg}`);
  if (!statSync(candidate).isFile()) fail(`ticket path is not a file: ${ticketArg}`);
  return { path: candidate, rel: relative(repoRoot, candidate) };
}

function readdirSorted(dir) {
  try {
    return readdirSync(dir).sort();
  } catch {
    return [];
  }
}

// Slice by UTF-8 bytes without splitting a multi-byte code point.
function utf8Slice(text, maxBytes) {
  const buf = Buffer.from(text, 'utf8');
  if (buf.length <= maxBytes) return text;
  let end = maxBytes;
  while (end > 0 && (buf[end] & 0xc0) === 0x80) end -= 1;
  return buf.subarray(0, end).toString('utf8');
}

function lineCount(text) {
  if (text === '') return 0;
  const matches = text.match(/\n/g);
  return matches ? matches.length : 0;
}

function truncateFileDiff(file, diffText, maxLines) {
  if (diffText === '') return `### File: ${file}\n(no diff output)\n`;
  const lines = diffText.split('\n');
  if (lines.length > 0 && lines[lines.length - 1] === '') lines.pop();
  const notice = `[... truncated: ${file} diff exceeded --max-file-lines=${maxLines}; read ${file} directly if the full hunk is needed]`;
  if (lines.length <= maxLines) {
    return `### File: ${file}\n${lines.join('\n')}\n`;
  }
  const kept = lines.slice(0, maxLines);
  return `### File: ${file}\n${kept.join('\n')}\n${notice}\n`;
}

function main() {
  const opts = parseArgs(process.argv.slice(2));
  const cwd = process.cwd();

  const topLevel = runGit(['rev-parse', '--show-toplevel'], cwd, true);
  if (topLevel.status !== 0 || !topLevel.stdout.trim()) {
    fail('not inside a git work tree');
  }
  const repoRoot = topLevel.stdout.trim();

  const resolvedBase = runGit(
    ['rev-parse', '--verify', '--quiet', `${opts.base}^{commit}`],
    repoRoot,
    true,
  );
  const baseOid = resolvedBase.stdout.trim();
  if (resolvedBase.status !== 0 || !baseOid) {
    fail(`invalid --base '${opts.base}': cannot resolve to a commit`);
  }
  const headOid = runGit(['rev-parse', '--verify', 'HEAD'], repoRoot).stdout.trim();
  const branch = runGit(['rev-parse', '--abbrev-ref', 'HEAD'], repoRoot).stdout.trim();

  let ticket = null;
  if (opts.ticket) {
    ticket = resolveTicketFile(repoRoot, opts.ticket);
  }

  const range = `${baseOid}...${headOid}`;
  const excludeArgs = ['--', '.', EXCLUDE_PATHSPEC];
  const logText = runGit(['log', '--oneline', `${baseOid}..${headOid}`], repoRoot).stdout.trimEnd();
  const statText = runGit(['diff', '--stat', range, ...excludeArgs], repoRoot).stdout.trimEnd();
  const namedOutput = runGit(['diff', '--name-only', range, ...excludeArgs], repoRoot).stdout;
  const changedFiles = namedOutput
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => line !== '');

  let ticketSection = '';
  if (ticket) {
    const body = readFileSync(ticket.path, 'utf8').trimEnd();
    ticketSection = `## Active ticket\nPath: ${ticket.rel}\n\n${body}\n\n`;
  }

  let header = [
    '# Review Bundle',
    'NOTE: supplemental context only; the IMMUTABLE_GIT_ENVELOPE remains the sole git truth.',
    `FIXED_POINT: ${opts.base} (${baseOid})`,
    `HEAD: ${headOid}`,
    `BRANCH: ${branch}`,
    `TICKET: ${ticket ? ticket.rel : '(none)'}`,
    '',
    '',
  ].join('\n');

  let logSection = `## Git log (FIXED_POINT..HEAD)\n${logText || '(none)'}\n\n`;
  let statSection = `## Diff stat (FIXED_POINT...HEAD)\n${statText || '(none)'}\n\n`;

  const fileSections = changedFiles.map((file) => {
    const diffText = runGit(['diff', '-U12', range, '--', file], repoRoot).stdout;
    // Git appends a heuristic function-context label to hunk headers; it can
    // quote a line just outside the -U12 window, so strip only that suffix.
    const sanitized = diffText.replace(/^(@@ -\d+(?:,\d+)? \+\d+(?:,\d+)? @@).*$/gm, '$1');
    return truncateFileDiff(file, sanitized, opts.maxFileLines);
  });

  const tocHeading = `## Changed files\n`;
  const diffHeading = `## Unified diff (-U12)\n`;
  const prelude = `${header}${ticketSection}${logSection}${statSection}`;
  const preludeLines = lineCount(prelude);
  // TOC section = heading + N entries (or "(none)") + one trailing blank line.
  const tocLineCount = changedFiles.length > 0 ? changedFiles.length + 2 : 3;
  const diffHeadingLines = lineCount(diffHeading);
  let offset = preludeLines + tocLineCount + diffHeadingLines;
  const tocLines = [];
  for (let i = 0; i < changedFiles.length; i += 1) {
    tocLines.push(`- ${changedFiles[i]} (bundle line ${offset + 1})`);
    offset += lineCount(fileSections[i]);
  }
  const tocSection = `${tocHeading}${tocLines.length > 0 ? `${tocLines.join('\n')}\n` : '(none)\n'}\n`;

  let body = `${prelude}${tocSection}${diffHeading}${fileSections.join('')}`;
  if (Buffer.byteLength(body, 'utf8') > opts.maxBytes) {
    const notice = `\n[... truncated bundle: exceeded --max-bytes=${opts.maxBytes}; read individual files from git for the remainder]\n`;
    const sliced = utf8Slice(body, opts.maxBytes);
    body = `${sliced}\n${notice}`;
  }

  const outPath = isAbsolute(opts.out) ? opts.out : resolve(cwd, opts.out);
  mkdirSync(dirname(outPath), { recursive: true });
  writeFileSync(outPath, body, 'utf8');
}

main();
