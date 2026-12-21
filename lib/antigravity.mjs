import { execFile } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';
import { promisify } from 'node:util';
import { fileURLToPath } from 'node:url';
import { promises as fs, statSync } from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { billingCalendar, summarizeBilling } from './billing.mjs';
import { noticeContext, resolvePlan } from './plans.mjs';
import { cachePath, computeWindowPacing, observeAntigravityPools, poolKeyForModel, readProjectCache, usage, writeProjectCache } from './quota-pacing.mjs';

import { checkWindowsConHostDelegation, isWindowsCliProbeAllowed, parseConHostCheckResult, windowsProxy } from './codex.mjs';
export { checkWindowsConHostDelegation, isWindowsCliProbeAllowed, windowsProxy };

const ISOLATION_REQUIRED = 'Antigravity CLI probes require isolated desktop mode on Windows.';
const HOUR = 3600 * 1000;
const DAY = 24 * HOUR;
const transcriptCache = new Map();
const APP_ROOT = fileURLToPath(new URL('..', import.meta.url));
const DEFAULT_POLL_SEC = 300;
const ACTIVE_POLL_MS = 120_000;
const officialRefreshes = new Map();
const officialFailures = new Map();
const execFileAsync = promisify(execFile);
const OFFICIAL_SYNC_BUDGET_MS = 18_000;
const bucketSpecs = {
  'gemini-5h': { window: '5h', label: 'Gemini 5h' },
  'gemini-weekly': { window: 'weekly', label: 'Gemini 周' },
  '3p-5h': { window: '5h', label: '3P 5h' },
  '3p-weekly': { window: 'weekly', label: '3P 周' },
};
const absoluteWindowsPath = /^(?:[A-Za-z]:[\\/]|\\\\[^\\/]+[\\/][^\\/]+)/;

export function normalizeWindowsEnv(env) {
  return Object.fromEntries(Object.entries(env).map(([key, value]) => [key.toUpperCase(), value]));
}

function existingFile(candidate) {
  try {
    return statSync(candidate).isFile() ? path.resolve(candidate) : null;
  } catch {
    return null;
  }
}

export function findAgyBinary(env) {
  const directories = (env.PATH ?? '').split(';')
    .map(entry => entry.trim().replace(/^"(.*)"$/, '$1'))
    .filter(entry => absoluteWindowsPath.test(entry));
  const local = env.LOCALAPPDATA || path.join(os.homedir(), 'AppData', 'Local');
  const localBin = absoluteWindowsPath.test(local) ? path.join(local, 'agy', 'bin') : null;
  const file = (dir, name) => existingFile(path.join(dir, name));
  for (const dir of directories) {
    const launcher = file(dir, 'agy.exe');
    if (launcher) return file(dir, 'agy-real.exe') ?? launcher;
  }
  const installed = localBin && (file(localBin, 'agy-real.exe') ?? file(localBin, 'agy.exe'));
  if (installed) return installed;
  for (const dir of directories) {
    const binary = file(dir, 'agy-real.exe');
    if (binary) return binary;
  }
  return null;
}

function noOfficialQuota(status, error = null) {
  return { status, error, snapshotAt: null, planTier: null, buckets: [] };
}

function plainObject(value) {
  if (value === null || typeof value !== 'object') return false;
  const prototype = Object.getPrototypeOf(value);
  return prototype === Object.prototype || prototype === null;
}

function planTierOrNull(value) {
  return typeof value === 'string' && value.trim() ? value : null;
}

function quotaAccountFingerprint(payload) {
  const id = planTierOrNull(payload.account_id) ?? planTierOrNull(payload.account?.id);
  const email = planTierOrNull(payload.account_email) ?? planTierOrNull(payload.account?.email) ??
    planTierOrNull(payload.email);
  const account = id ? ['id', id.trim()] : email ? ['email', email.trim().toLowerCase()] : null;
  return account ? createHash('sha256').update(JSON.stringify(account)).digest('hex') : null;
}

export function normalizeOfficialQuota(payload, fallbackPlanTier = null) {
  if (!plainObject(payload) || payload.status !== 'SUCCESS' || payload.command?.name !== 'usage') return null;
  const groups = payload.command.data?.groups;
  if (!Array.isArray(groups)) return null;

  const snapshotAt = Date.now();
  const buckets = new Map();
  for (const group of groups) {
    if (!plainObject(group) || !Array.isArray(group.buckets)) return null;
    for (const bucket of group.buckets) {
      if (!plainObject(bucket) || typeof bucket.id !== 'string') return null;
      const { id, remaining_fraction: fraction, reset_time: reset } = bucket;
      if (!Object.hasOwn(bucketSpecs, id)) continue;
      const { label, window } = bucketSpecs[id];
      const disabled = bucket.disabled === true;
      const validFraction = Number.isFinite(fraction) && fraction >= 0 && fraction <= 1;
      if (buckets.has(id) || bucket.window !== window || (!validFraction && !(disabled && fraction == null))) return null;
      // Newer agy omits reset_time on standby and disabled windows.
      const noReset = disabled ? reset == null : reset === undefined && fraction === 1;
      if (!noReset && typeof reset !== 'string') return null;
      const resetTime = noReset ? 0 : Date.parse(reset);
      if (!Number.isFinite(resetTime)) return null;
      buckets.set(id, bucketAt({
        id, label, remainingPercent: disabled ? null : Number((fraction * 100).toFixed(1)),
        ...(disabled ? { disabled: true } : {}),
        resetsAt: resetTime > DAY ? resetTime : null,
      }, snapshotAt));
    }
  }
  if (!buckets.size) return null;
  return {
    status: 'ok', error: null, snapshotAt,
    planTier: planTierOrNull(payload.plan_tier) ?? planTierOrNull(fallbackPlanTier),
    accountFingerprint: quotaAccountFingerprint(payload),
    buckets: Object.keys(bucketSpecs).filter(id => buckets.has(id)).map(id => buckets.get(id)),
  };
}

function bucketAt(bucket, now) {
  const { id, resetsAt, remainingPercent } = bucket;
  return {
    ...bucket,
    isExpired: resetsAt !== null ? now >= resetsAt : id === '3p-5h' && remainingPercent === 100,
  };
}

const officialTimeout = () => noOfficialQuota('error', 'TIMEOUT: Timed out waiting for Antigravity official quota.');

async function captureOfficialQuota(appRoot, env, queryFn, options, deadlineAt) {
  if (process.platform !== 'win32') return noOfficialQuota('unavailable');
  const remaining = () => deadlineAt - Date.now();
  const checkConHost = () => checkWindowsConHostDelegation({
    env, queryFn, timeoutMs: Math.min(4000, remaining()), fresh: true,
  });
  if (!options.skipInitialConHost) {
    if (remaining() < 100) return officialTimeout();
    const conHost = await checkConHost();
    if (!conHost.ok) return { conHostError: conHost.error };
  }
  if (remaining() < 100) return officialTimeout();
  const binary = options.binaryPath == null ? findAgyBinary(env) : existingFile(options.binaryPath);
  if (!binary) return noOfficialQuota('unavailable', 'NO_EXE: Antigravity CLI was not found.');
  const sourceFile = fileURLToPath(new URL('./job-exec.cs', import.meta.url));
  const hash = createHash('sha256').update(await fs.readFile(sourceFile)).digest('hex').slice(0, 12);
  const validateDataBounds = async extraName => {
    const dll = cachePath(appRoot, 'agy-job-' + hash + '.dll');
    cachePath(appRoot, 'antigravity-quota.json');
    if (extraName) cachePath(appRoot, extraName);
    return dll;
  };
  let safeDllPath;
  try {
    safeDllPath = await validateDataBounds();
  } catch {
    return noOfficialQuota('error', 'DATA_DIR_ERR: Project data directory resolved outside application root.');
  }
  const dataDir = path.dirname(safeDllPath);
  await fs.mkdir(dataDir, { recursive: true });
  try {
    safeDllPath = await validateDataBounds();
  } catch {
    return noOfficialQuota('error', 'DATA_DIR_ERR: Project data directory resolved outside application root.');
  }
  const staleBefore = Date.now() - 5 * 60_000;
  for (const entry of await directoryEntries(dataDir)) {
    if (!entry.isDirectory() || !entry.name.startsWith('tmp-capture-')) continue;
    try {
      const safeDir = cachePath(appRoot, entry.name);
      const lstat = await fs.lstat(safeDir);
      if (lstat.isSymbolicLink() || !lstat.isDirectory()) continue;
      if (lstat.mtimeMs < staleBefore) {
        await fs.rm(safeDir, { recursive: true, force: true, maxRetries: 5 });
      }
    } catch (error) {
      if (error.code !== 'ENOENT' && !/Cache path|Invalid cache/.test(error.message)) throw error;
    }
  }
  let captureDir;
  let resultTag = '';
  let killedByOuterTimeout = false;
  try {
    safeDllPath = await validateDataBounds();
    captureDir = await fs.mkdtemp(path.join(dataDir, 'tmp-capture-'));
    cachePath(appRoot, path.basename(captureDir));
    const dirStat = await fs.lstat(captureDir);
    if (dirStat.isSymbolicLink() || !dirStat.isDirectory()) throw new Error('Invalid capture dir');
  } catch {
    if (captureDir) {
      try {
        const s = await fs.lstat(captureDir);
        if (!s.isSymbolicLink()) await fs.rm(captureDir, { recursive: true, force: true, maxRetries: 5 });
      } catch {}
    }
    return noOfficialQuota('error', 'DATA_DIR_ERR: Project data directory resolved outside application root.');
  }
  try {
    const captureFile = path.join(captureDir, 'quota.json');
    const helper = fileURLToPath(new URL('./run-agy.ps1', import.meta.url));
    const proxy = await windowsProxy(env, Math.min(2000, remaining()));
    if (remaining() < 100) return officialTimeout();
    const conHost = await checkConHost();
    if (!conHost.ok) return { conHostError: conHost.error };
    if (remaining() < 3500) return officialTimeout();
    let dllPath;
    try {
      dllPath = await validateDataBounds(path.basename(captureDir));
      const dirStat = await fs.lstat(captureDir);
      if (dirStat.isSymbolicLink() || !dirStat.isDirectory()) throw new Error('Invalid capture dir');
    } catch {
      return noOfficialQuota('error', 'DATA_DIR_ERR: Project data directory resolved outside application root.');
    }

    try {
      const { stdout } = await execFileAsync('powershell.exe', [
        '-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-File', helper,
        '-ExePath', binary, '-LogFile', path.join(captureDir, 'agy.log'), '-WorkDir', captureDir,
        '-StdoutFile', captureFile, '-DllPath', dllPath, '-SourceFile', sourceFile,
        '-DeadlineUtcMs', String(deadlineAt),
        ...(options.checkConHostScript ? ['-CheckConHostScript', options.checkConHostScript] : []),
      ], {
        windowsHide: true,
        timeout: Math.max(4000, remaining() + 2000),
        maxBuffer: 64 * 1024,
        env: { ...env, ...proxy },
      });
      resultTag = stdout.trim();
    } catch (error) {
      killedByOuterTimeout = Boolean(error.killed || error.code === 'ERR_CHILD_PROCESS_STDIO_MAXBUFFER');
      return killedByOuterTimeout ? officialTimeout()
        : noOfficialQuota('error', 'PROC_ERR: Unable to run the Antigravity capture helper.');
    }

    if (resultTag === 'CONHOST_POLICY_CONFLICT') {
      return { conHostError: parseConHostCheckResult('{"status":"policy_conflict"}').error };
    }
    if (resultTag === 'CONHOST_REQUIRED') {
      return { conHostError: parseConHostCheckResult('{"status":"not_conhost"}').error };
    }
    if (resultTag === 'NO_EXE') {
      return noOfficialQuota('unavailable', 'NO_EXE: Antigravity CLI was not found.');
    }
    if (resultTag === 'OK') {
      try {
        cachePath(appRoot, path.basename(captureDir));
        const fstat = await fs.lstat(captureFile);
        if (fstat.isSymbolicLink() || !fstat.isFile()) {
          return noOfficialQuota('error', 'DATA_DIR_ERR: Capture output escaped project data directory.');
        }
        const contents = await fs.readFile(captureFile, 'utf8');
        const snapshot = normalizeOfficialQuota(JSON.parse(contents));
        if (snapshot) return snapshot;
      } catch (error) {
        if (/Cache path|Invalid cache/.test(error.message)) {
          return noOfficialQuota('error', 'DATA_DIR_ERR: Capture output escaped project data directory.');
        }
        if (!(error instanceof SyntaxError)) throw error;
      }
      return noOfficialQuota('error', 'Antigravity CLI returned invalid official quota JSON.');
    }
    if (resultTag === 'TIMEOUT') return officialTimeout();
    if (/^CLEANUP_ERR(?::|$)/.test(resultTag)) {
      return noOfficialQuota('error', 'CLEANUP_ERR: Job processes remained active.');
    }
    if (resultTag === 'OVERFLOW' || resultTag === 'PIPE_ERR' ||
        /^(?:PIPE_ERR|JOB_ERR|PROC_ERR|EXIT):[0-9]+$/.test(resultTag)) {
      return noOfficialQuota('error', resultTag);
    }
    return noOfficialQuota('error', 'PROC_ERR: Unexpected Antigravity capture result.');
  } finally {
    if (!killedByOuterTimeout && !/^CLEANUP_ERR(?::|$)/.test(resultTag)) {
      try {
        const safeCap = cachePath(appRoot, path.basename(captureDir));
        const dstat = await fs.lstat(safeCap);
        if (!dstat.isSymbolicLink()) {
          await fs.rm(safeCap, { recursive: true, force: true, maxRetries: 5 });
        }
      } catch {}
    }
  }
}

export async function syncOfficialAntigravityQuota(appRoot = APP_ROOT, env = process.env, queryFn, options = {}) {
  return syncOfficialQuota(path.resolve(appRoot), normalizeWindowsEnv(env), queryFn, options);
}

async function syncOfficialQuota(appRoot, env, queryFn, options) {
  if (!isWindowsCliProbeAllowed(env)) {
    return readOfficialQuota(appRoot, noOfficialQuota('unavailable', ISOLATION_REQUIRED), false);
  }
  const deadlineAt = options.deadlineAt ?? Date.now() + (options.budgetMs ?? OFFICIAL_SYNC_BUDGET_MS);
  if (officialRefreshes.has(appRoot)) return officialRefreshes.get(appRoot);
  const refresh = (async () => {
    let snapshot;
    try {
      snapshot = await captureOfficialQuota(appRoot, env, queryFn, options, deadlineAt);
      if (snapshot.conHostError) {
        return readOfficialQuota(appRoot, noOfficialQuota('unavailable', snapshot.conHostError), false);
      }
      if (snapshot.status === 'ok') {
        if (!writeProjectCache(appRoot, 'antigravity-quota.json', snapshot)) {
          return noOfficialQuota('error', 'DATA_DIR_ERR: Unable to safely persist official quota cache.');
        }
        officialFailures.delete(appRoot);
        return snapshot;
      }
    } catch {
      snapshot = noOfficialQuota('error', 'Unable to refresh Antigravity official quota.');
    }
    officialFailures.set(appRoot, { snapshot, attemptedAt: Date.now() });
    return snapshot;
  })().finally(() => officialRefreshes.delete(appRoot));
  officialRefreshes.set(appRoot, refresh);
  return refresh;
}

async function readOfficialQuota(appRoot, refreshed, allowCli) {
  let snapshot = refreshed?.status === 'ok' ? refreshed : null;
  if (!snapshot) {
    const { records: cached } = readProjectCache(appRoot, 'antigravity-quota.json', null);
    if (cached?.status === 'ok' && Number.isFinite(cached.snapshotAt) &&
        Array.isArray(cached.buckets) && cached.buckets.length) {
      snapshot = cached;
    }
  }
  const failure = allowCli ? officialFailures.get(appRoot) : null;
  if (!snapshot) return failure?.snapshot ?? refreshed ?? noOfficialQuota('unavailable');
  if (refreshed?.status === 'unavailable' && refreshed.error) {
    return { ...snapshot, error: refreshed.error };
  }
  if (failure && failure.attemptedAt > snapshot.snapshotAt) {
    return { ...snapshot, status: failure.snapshot.status, error: failure.snapshot.error };
  }
  return snapshot;
}

async function directoryEntries(dir) {
  try {
    return await fs.readdir(dir, { withFileTypes: true });
  } catch (error) {
    if (error.code === 'ENOENT' || error.code === 'ENOTDIR') return [];
    throw error;
  }
}

function localDateYmd(ts) {
  const date = new Date(ts);
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');
  return date.getFullYear() + '-' + month + '-' + day;
}

function tokenCount(value) {
  return Number.isFinite(value) && value >= 0 ? value : 0;
}

async function readTranscript(file, stat, force, hostname) {
  const key = stat.mtimeMs + ':' + stat.size;
  const cached = transcriptCache.get(file);
  if (!force && cached?.key === key) return cached.events;
  const events = [];
  const contents = await fs.readFile(file, 'utf8');
  for (const line of contents.split('\n')) {
    let row;
    try {
      row = JSON.parse(line);
    } catch {
      continue;
    }
    const ts = Date.parse(row?.created_at);
    if (!Number.isFinite(ts) ||
        ![row.input_tokens, row.cache_read_tokens, row.output_tokens].some(Number.isFinite)) {
      continue;
    }
    events.push({
      ts,
      machine: hostname,
      dateYmd: localDateYmd(ts),
      model: String(row.model ?? ''),
      input: tokenCount(row.input_tokens),
      cacheRead: tokenCount(row.cache_read_tokens),
      output: tokenCount(row.output_tokens),
    });
  }
  transcriptCache.set(file, { key, events });
  return events;
}

function archiveEvent(bucket) {
  if (typeof bucket?.date !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(bucket.date) ||
      !Number.isInteger(bucket.hour) || bucket.hour < 0 || bucket.hour > 23) return null;
  const [year, month, day] = bucket.date.split('-').map(Number);
  const ts = new Date(year, month - 1, day, bucket.hour, 0, 0, 0).getTime();
  if (localDateYmd(ts) !== bucket.date) return null;
  return {
    ts,
    dateYmd: bucket.date,
    model: String(bucket.model ?? ''),
    input: tokenCount(bucket.input),
    cacheRead: tokenCount(bucket.cache_read),
    output: tokenCount(bucket.output),
    steps: Number.isFinite(bucket.steps) ? tokenCount(bucket.steps) : 1,
  };
}

async function readEvents(config, now, force) {
  const cutoff = Math.min(now - 8 * DAY, billingCalendar(now).month);
  const events = [];
  const machines = new Map();
  const hostname = os.hostname();
  const localMachine = hostname.toLowerCase();
  const liveFiles = new Set();

  for (const source of ['antigravity', 'antigravity-cli']) {
    const brain = path.join(os.homedir(), '.gemini', source, 'brain');
    for (const entry of await directoryEntries(brain)) {
      if (!entry.isDirectory()) continue;
      const file = path.join(brain, entry.name, '.system_generated', 'logs', 'transcript.jsonl');
      try {
        const stat = await fs.stat(file);
        if (!stat.isFile() || stat.mtimeMs < cutoff) continue;
        for (const event of await readTranscript(file, stat, force, hostname)) events.push(event);
        liveFiles.add(file);
      } catch (error) {
        if (error.code !== 'ENOENT') throw error;
      }
    }
  }
  for (const file of transcriptCache.keys()) {
    if (!liveFiles.has(file)) transcriptCache.delete(file);
  }
  if (liveFiles.size) machines.set(localMachine, hostname);

  let archiveError = null;
  let archiveSkipped = !config.dataDir;
  if (config.mergeCrossDevice && config.dataDir) {
    try {
      for (const entry of await fs.readdir(config.dataDir, { withFileTypes: true })) {
        if (!entry.isFile() || !entry.name.toLowerCase().endsWith('.json')) continue;
        let archive;
        try {
          const contents = await fs.readFile(path.join(config.dataDir, entry.name), 'utf8');
          archive = JSON.parse(contents.replace(/^\uFEFF/, ''));
        } catch (error) {
          if (error instanceof SyntaxError || error.code === 'ENOENT') {
            archiveSkipped = true;
            continue;
          }
          throw error;
        }
        const machineLabel = typeof archive?.machine === 'string' ? archive.machine.trim() : '';
        if (!machineLabel) {
          archiveSkipped = true;
          continue;
        }
        const machine = machineLabel.toLowerCase();
        if (machine === localMachine && liveFiles.size > 0) continue;
        if (archive.conversations != null && typeof archive.conversations !== 'object') {
          archiveSkipped = true;
          continue;
        }
        machines.set(machine, machineLabel);
        for (const conversation of Object.values(archive.conversations ?? {})) {
          if (conversation?.hourly_buckets != null && typeof conversation.hourly_buckets !== 'object') {
            archiveSkipped = true;
            continue;
          }
          for (const bucket of Object.values(conversation?.hourly_buckets ?? {})) {
            const event = archiveEvent(bucket);
            if (event) events.push({ ...event, machine: machineLabel });
            else archiveSkipped = true;
          }
        }
      }
    } catch {
      archiveError = 'Unable to read Antigravity cross-device archives.';
    }
  }
  return { events, machines: [...machines.values()].sort(), archiveError, archiveSkipped };
}

const FALLBACK_RATES = [3, 0.15, 15];

function modelRates({ model = '', dateYmd }) {
  const name = model.toLowerCase();
  if (name.includes('claude')) {
    if (/\b5[.-]5\b/.test(name)) {
      if (name.includes('opus')) return [5, 0.50, 25];
      if (name.includes('sonnet')) return [3, 0.30, 15];
    }
    return [4, 0.20, 20];
  }
  if (name.includes('neon')) return [3, 0.15, 15];
  if (name.includes('hydrogen')) return [1.5, 0.075, 7.5];
  if (name.includes('carbon') || name.includes('orchestrator') || name.includes('argon')) {
    return dateYmd <= '2026-11-30' ? [2, 0.10, 10] : [4, 0.20, 20];
  }
  if (name.includes('flash')) {
    return dateYmd <= '2026-12-31' ? [0.75, 0.0375, 3.75] : [1.5, 0.075, 7.5];
  }
  return FALLBACK_RATES;
}

function pricedEvent(event) {
  const rates = modelRates(event);
  const [base, read, out] = rates;
  const { input, cacheRead, output } = event;
  return { time: event.ts, model: event.model || 'unknown', input: input + cacheRead, cached: cacheRead, output,
    costUsd: (input * base + cacheRead * read + output * out) / 1e6,
    savingsUsd: cacheRead * (base - read) / 1e6, isFallbackRate: rates === FALLBACK_RATES };
}

function* pricedEvents(events, since) {
  for (const event of events) if (event.ts >= since) yield pricedEvent(event);
}

function billingInsights(events, weekly, now, config, monthlySubscriptionUsd, archiveError, archiveSkipped = false) {
  let periodStartMs = weekly.windowStart;
  let periodEndMs = Math.min(now, weekly.resetsAt ?? now);
  if (!Number.isFinite(periodStartMs) || !Number.isFinite(periodEndMs)) {
    periodStartMs = now - 7 * DAY;
    periodEndMs = now;
  }
  const periodDays = Math.max(1 / 24, (periodEndMs - periodStartMs) / DAY);
  const roundUsd = value => Number(value.toFixed(2));
  const rawPeriodSubscriptionUsd = monthlySubscriptionUsd * periodDays / 30;
  const periodSubscriptionUsd = monthlySubscriptionUsd == null ? null : roundUsd(rawPeriodSubscriptionUsd);
  const machines = new Map();
  const models = new Map();
  let totalCost = 0;
  let cacheSavings = 0;
  let inputTokens = 0;
  let cacheReads = 0;
  for (const event of events) {
    if (!Number.isFinite(event.ts) || event.ts < periodStartMs || event.ts > periodEndMs) continue;
    const { costUsd, savingsUsd, isFallbackRate } = pricedEvent(event);
    const { input, cacheRead, output, steps = 1 } = event;
    const netTokens = input + output;
    totalCost += costUsd;
    cacheSavings += savingsUsd;
    inputTokens += input;
    cacheReads += cacheRead;

    const machine = event.machine || 'unknown';
    const machineKey = machine.toLowerCase();
    const host = machines.get(machineKey) ?? { machine, costUsd: 0, netTokens: 0, fullTokens: 0, steps: 0 };
    host.costUsd += costUsd;
    host.netTokens += netTokens;
    host.fullTokens += netTokens + cacheRead;
    host.steps += steps;
    machines.set(machineKey, host);

    const model = event.model || 'unknown';
    const row = models.get(model) ?? { model, costUsd: 0, netTokens: 0, steps: 0, isFallbackRate: false };
    row.costUsd += costUsd;
    row.netTokens += netTokens;
    row.steps += steps;
    row.isFallbackRate ||= isFallbackRate;
    models.set(model, row);
  }
  const byCost = (a, b) => b.costUsd - a.costUsd;
  const withShare = row => ({
    ...row, costUsd: roundUsd(row.costUsd),
    sharePct: totalCost > 0 ? Number((row.costUsd / totalCost * 100).toFixed(1)) : 0,
  });
  const ranked = [...models.values()].sort(byCost);
  const modelBreakdown = ranked.slice(0, 5);
  if (ranked.length > 5) {
    const other = { model: '其他', costUsd: 0, netTokens: 0, steps: 0, isFallbackRate: false };
    for (const row of ranked.slice(5)) {
      other.costUsd += row.costUsd;
      other.netTokens += row.netTokens;
      other.steps += row.steps;
      other.isFallbackRate ||= row.isFallbackRate;
    }
    modelBreakdown.push(other);
  }
  const totalCostUsd = roundUsd(totalCost);
  return {
    periodStartMs, periodEndMs, periodDays, totalCostUsd, cacheSavingsUsd: roundUsd(cacheSavings),
    cacheHitRatePct: inputTokens + cacheReads > 0
      ? Number((cacheReads / (inputTokens + cacheReads) * 100).toFixed(1)) : 0,
    monthlySubscriptionUsd, periodSubscriptionUsd,
    roiMultiple: rawPeriodSubscriptionUsd > 0 ? Number((totalCost / rawPeriodSubscriptionUsd).toFixed(2)) : null,
    pricingBasis: 'estimated_api_with_cache_discount',
    machineBreakdown: [...machines.values()].sort(byCost).map(withShare),
    partialArchiveCoverage: Boolean(archiveError || archiveSkipped || !config.mergeCrossDevice),
    modelBreakdown: modelBreakdown.map(withShare),
  };
}

function windowUsage(events, start, end, now, capUsd) {
  const totals = usage(events, start, end, now, modelRates);
  const percent = (totals.estimatedCostUsd / capUsd) * 100;
  return {
    ...totals,
    capUsd,
    usedPercent: capUsd > 0 ? Math.min(999, Number(percent.toFixed(1))) : null,
    remainingPercent: capUsd > 0 ? Math.max(0, Number((100 - percent).toFixed(1))) : null,
  };
}

function calibratedReset(anchor, now, step) {
  const anchorMs = Date.parse(anchor);
  if (!Number.isFinite(anchorMs)) return null;
  return anchorMs + (Math.floor((now - anchorMs) / step) + 1) * step;
}

function officialWindow(events, now, step, bucket, localWindow, cycleStartMs) {
  const { resetsAt, remainingPercent } = bucket;
  const nominalStart = resetsAt === null ? localWindow.windowStart : resetsAt - step;
  const windowStart = Math.max(nominalStart, cycleStartMs ?? nominalStart);
  return {
    ...localWindow,
    ...windowUsage(events, windowStart, resetsAt ?? localWindow.resetsAt ?? now + 1, now, localWindow.capUsd),
    quotaSource: 'official',
    resetSource: 'official',
    isActive: resetsAt === null ? remainingPercent < 100 : resetsAt > now,
    windowStart,
    resetsAt: resetsAt ?? (step === 7 * DAY ? localWindow.resetsAt : null),
    usedPercent: Number((100 - remainingPercent).toFixed(1)),
    remainingPercent,
  };
}

function fiveHourWindow(events, config, now) {
  const step = 5 * HOUR;
  let resetsAt = calibratedReset(config.fiveHourResetAnchor, now, step);
  let resetSource = 'calibrated';
  if (resetsAt === null) {
    resetSource = 'estimated';
    const recent = events.filter(event => event.ts >= now - 8 * DAY && event.ts <= now)
      .sort((a, b) => a.ts - b.ts);
    let end = -Infinity;
    for (const event of recent) {
      if (event.ts >= end) end = event.ts + step;
    }
    if (end > now) resetsAt = end;
  }
  const isActive = resetsAt !== null;
  const windowStart = (resetsAt ?? now) - step;
  return {
    isActive, resetSource, windowStart, resetsAt,
    ...windowUsage(isActive ? events : [], windowStart, resetsAt, now, config.fiveHourCapUsd ?? 0),
  };
}

function weeklyWindow(events, config, now) {
  const step = 7 * DAY;
  let resetsAt = calibratedReset(config.weeklyResetAnchor, now, step);
  let windowStart;
  let resetSource;
  if (resetsAt !== null) {
    windowStart = resetsAt - step;
    resetSource = 'calibrated';
  } else {
    const monday = new Date(now);
    monday.setHours(0, 0, 0, 0);
    monday.setDate(monday.getDate() - (monday.getDay() + 6) % 7);
    windowStart = monday.getTime();
    monday.setDate(monday.getDate() + 7);
    resetsAt = monday.getTime();
    resetSource = 'natural_week';
  }
  return {
    resetSource, windowStart, resetsAt,
    ...windowUsage(events, windowStart, resetsAt, now, config.weeklyCapUsd ?? 0),
  };
}

function quotaWindow(events, now, step, bucket, localWindow, usable, cycleStartMs) {
  // Keep a reset official quota as a stale snapshot until the provider reports the next cycle.
  const expired = bucket?.isExpired && !bucket.disabled && Number.isFinite(bucket.resetsAt);
  const totals = usable || expired
    ? officialWindow(events, now, step, bucket, localWindow, cycleStartMs)
    : { ...localWindow, quotaSource: localWindow.capUsd > 0 ? 'cap' : 'tokens' };
  return {
    ...totals,
    ...(expired ? { isExpired: true } : {}),
    ...(bucket?.disabled ? { officialDisabled: true } : {}),
    officialRemainingPercent: bucket?.remainingPercent ?? null,
    officialResetsAt: bucket?.resetsAt ?? null,
  };
}

function maybeScheduleOfficialSync(appRoot, official, officialBuckets, pollSec, now, latestEventTs = 0, env = process.env, queryFn) {
  if (!isWindowsCliProbeAllowed(env) || process.platform !== 'win32') return;
  const sec = Number.isFinite(pollSec) ? pollSec : DEFAULT_POLL_SEC;
  if (sec <= 0 || officialRefreshes.has(appRoot)) return;
  const intervalMs = Math.max(60, sec) * 1000;
  const snapshotAt = Number.isFinite(official.snapshotAt) ? official.snapshotAt : 0;
  const failureAt = officialFailures.get(appRoot)?.attemptedAt ?? 0;
  const lastAttempt = Math.max(snapshotAt, failureAt);
  const hasExpired = officialBuckets.some(entry => entry.resetsAt !== null && entry.isExpired);
  const hasNewActivity = snapshotAt > 0 && latestEventTs > snapshotAt;
  const activeIntervalMs = Math.min(intervalMs, ACTIVE_POLL_MS);
  if (now - lastAttempt >= intervalMs ||
      (hasExpired && now - lastAttempt >= 60_000) ||
      (hasNewActivity && now - lastAttempt >= activeIntervalMs && now - failureAt >= ACTIVE_POLL_MS)) {
    void syncOfficialQuota(appRoot, env, queryFn, {});
  }
}

export async function getAntigravityStatus(
  config, force = false, appRoot = APP_ROOT, pollSec = DEFAULT_POLL_SEC, officialSnapshot, warnPct = 20,
  env = process.env, queryFn,
) {
  env = normalizeWindowsEnv(env);
  const allowCli = isWindowsCliProbeAllowed(env);
  appRoot = path.resolve(appRoot);
  const deadlineAt = force && allowCli ? Date.now() + OFFICIAL_SYNC_BUDGET_MS : null;
  const conHost = allowCli ? await checkWindowsConHostDelegation({
    env, queryFn, fresh: deadlineAt !== null,
  }) : null;
  const refresh = officialSnapshot ?? (force && conHost?.ok ? syncOfficialQuota(appRoot, env, queryFn, {
    deadlineAt, skipInitialConHost: true,
  }) : null);
  let events = [];
  let machines = [];
  let error = null;
  let archiveError = null;
  let archiveSkipped = !config.dataDir;
  try {
    ({ events, machines, archiveError, archiveSkipped } = await readEvents(config, Date.now(), force));
  } catch {
    error = 'Unable to read Antigravity usage data.';
  }
  const refreshed = await refresh;
  const blocked = conHost?.error && refreshed?.status !== 'ok'
    ? noOfficialQuota('unavailable', conHost.error) : refreshed;
  const official = await readOfficialQuota(appRoot, blocked, Boolean(conHost?.ok));
  const { status: officialStatus, error: officialError, snapshotAt: officialSnapshotAt,
    buckets } = official;
  const planTier = planTierOrNull(official.planTier);
  const plan = resolvePlan('antigravity', planTier, config);
  const now = Date.now();
  const officialBuckets = buckets.map(entry => bucketAt(entry, now));
  const bucket = id => officialBuckets.find(entry => entry.id === id);
  const fiveHourBucket = bucket('gemini-5h');
  const weeklyBucket = bucket('gemini-weekly');
  const windowNames = { fiveHour: '5h', weekly: 'weekly' };
  // A missing Gemini bucket still has a local estimate. A disabled bucket explicitly has no official window.
  const activeWindows = Object.keys(windowNames).filter(name => !bucket('gemini-' + windowNames[name])?.disabled);
  const thirdPartyActiveWindows = Object.keys(windowNames).filter(name => {
    const entry = bucket('3p-' + windowNames[name]);
    return Boolean(entry && !entry.disabled);
  });
  const freshSnapshot = now - officialSnapshotAt < Math.max(pollSec || DEFAULT_POLL_SEC, DEFAULT_POLL_SEC) * 2000;
  const usable = entry => Boolean(officialStatus === 'ok' && entry && !entry.disabled && !entry.isExpired &&
    (entry.resetsAt !== null || (entry.remainingPercent === 100 && freshSnapshot)));
  const fiveHourUsable = usable(fiveHourBucket);
  const weeklyUsable = usable(weeklyBucket);
  const stale = entry => entry?.disabled ? !freshSnapshot : !usable(entry);
  const officialStale = officialStatus !== 'ok' || stale(fiveHourBucket) || stale(weeklyBucket) ||
    officialBuckets.some(entry => !entry.disabled && entry.resetsAt !== null && entry.isExpired);
  if (conHost?.ok && !force && !officialSnapshot) {
    let latestEventTs = 0;
    for (const event of events) {
      if (event.ts <= now && event.ts > latestEventTs) latestEventTs = event.ts;
    }
    maybeScheduleOfficialSync(appRoot, official, officialBuckets, pollSec, now, latestEventTs, env, queryFn);
  }
  const { fullTokens, netTokens, estimatedCostUsd, steps } = usage(events, now - HOUR, now + 1, now, modelRates);
  const scopeKey = planTier || official.accountFingerprint
    ? JSON.stringify([planTier?.trim().toLowerCase() ?? null, official.accountFingerprint ?? null])
    : null;
  const pacing = officialBuckets.length ? observeAntigravityPools({
    appRoot, buckets: officialBuckets, events, modelRatesFn: modelRates,
    now, warnPct, snapshotAt: officialSnapshotAt, scopeKey,
  }) : new Map();
  const fiveHourPacing = fiveHourUsable ? pacing.get('gemini-5h') : null;
  const weeklyPacing = weeklyUsable ? pacing.get('gemini-weekly') : null;
  const geminiEvents = events.filter(event => poolKeyForModel(event.model) === 'gemini');
  const thirdPartyEvents = events.filter(event => poolKeyForModel(event.model) === '3p');
  const thirdPartyWindow = id => {
    const entry = bucket(id);
    if (!entry || entry.disabled) return null;
    const forecast = pacing.get(id);
    const totals = entry.resetsAt === null || forecast?.cycleStartMs == null ? null
      : usage(thirdPartyEvents, forecast.cycleStartMs, entry.resetsAt, now, modelRates);
    return {
      ...entry, netTokens: totals?.netTokens ?? null, estimatedCostUsd: totals?.estimatedCostUsd ?? null, pacing: forecast,
    };
  };
  const fiveHour = quotaWindow(geminiEvents, now, 5 * HOUR, fiveHourBucket,
    fiveHourWindow(geminiEvents, config, now), fiveHourUsable, fiveHourPacing?.cycleStartMs);
  const localWeekly = weeklyWindow(geminiEvents, config, now);
  const weekly = quotaWindow(geminiEvents, now, 7 * DAY, weeklyBucket,
    localWeekly, weeklyUsable, weeklyPacing?.cycleStartMs);
  fiveHour.pacing = fiveHourPacing ??
    computeWindowPacing({ ...fiveHour, cycleStartMs: fiveHour.windowStart, windowMs: 5 * HOUR, now, warnPct });
  weekly.pacing = weeklyPacing ??
    computeWindowPacing({ ...weekly, cycleStartMs: weekly.windowStart, windowMs: 7 * DAY, now, warnPct });
  const insights = billingInsights(events, weekly.isExpired ? localWeekly : weekly, now, config,
    plan.monthlyUsd, archiveError, archiveSkipped);
  const since = Math.min(billingCalendar(now).month, now - 8 * DAY, insights.periodStartMs);
  const billing = summarizeBilling(pricedEvents(events, since), insights.monthlySubscriptionUsd, now,
    Boolean(error || insights.partialArchiveCoverage), insights);
  return {
    status: error ? 'error' : (events.length || officialStatus === 'ok' || fiveHour.isExpired || weekly.isExpired) ? 'ok' : 'no_data',
    error, archiveError,
    planTier, planLabel: plan.label, suggestedMonthlyUsd: plan.suggestedMonthlyUsd, autoMonthly: plan.autoMonthly,
    noticeContext: noticeContext('antigravity', official.accountFingerprint, planTier, activeWindows),
    officialSnapshotAt, officialStatus, officialError, officialStale, officialBuckets, activeWindows,
    thirdParty: {
      ...(officialBuckets.length ? { activeWindows: thirdPartyActiveWindows } : {}),
      fiveHour: thirdPartyWindow('3p-5h'), weekly: thirdPartyWindow('3p-weekly'),
    },
    machines,
    mergeCrossDevice: config.mergeCrossDevice,
    dataDir: config.dataDir,
    last1h: { fullTokens, netTokens, estimatedCostUsd, steps },
    fiveHour, weekly, insights, billing,
  };
}
