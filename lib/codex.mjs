import { execFile, spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import { noticeContext } from './plans.mjs';
import { computeWindowPacing, normalizeQuotaSeries, readProjectCache, writeProjectCache } from './quota-pacing.mjs';

const APP_ROOT = fileURLToPath(new URL('..', import.meta.url));
const DEFAULT_CODEX_POLL_SEC = 180;
const MIN_CODEX_POLL_SEC = 30;
const LIVE_TIMEOUT_MS = 10_000;
const FAILURE_BACKOFF_MS = 60_000;
const BINARY_CACHE_MS = 5 * 60_000;
const MAX_STDERR_BYTES = 4096;

const execFileAsync = promisify(execFile);
const snapshotCache = new Map();
const backfills = new Map();
const displayedSnapshots = new Map();
const WINDOW_MINUTES = { primary: 300, secondary: 10080 };
const WINDOW_IDS = Object.keys(WINDOW_MINUTES);
const WEEKLY_PLANS = new Set(['prolite', 'pro', 'promax', 'pro100', 'pro200', 'pro500', 'businesspremium', 'selfservebusinessprolite']);
const DUAL_WINDOW_PLANS = new Set(['plus', 'team', 'businessstandard']);
const DAY = 86400_000;
const BACKFILL_BYTES = 8 * 1024 * 1024;
const LIVE_FILE = 'codex-quota.json';
const HISTORY_FILE = 'codex-history.json';
const CONTEXT_FILE = 'codex-context.json';
const liveRefreshes = new Map();
const liveFailures = new Map();
const liveCache = new Map();
const contextCache = new Map();
const disablePluginsSupport = new Map();
let cachedBinary = null;
let conHostInFlight = null;

export function isWindowsCliProbeAllowed(env = process.env) {
  return process.platform !== 'win32' || env.AI_QUOTA_ISOLATED_DESKTOP === '1';
}

export const CHECK_CONHOST_SCRIPT = fileURLToPath(new URL('./check-conhost.ps1', import.meta.url));

const CONHOST_REQUIRED =
  'CLI probe paused to prevent flashes. In Windows Settings, set the default terminal to Windows Console Host (Windows 控制台主机).';
const CONHOST_POLICY_CONFLICT =
  'A Windows Console policy selects another default terminal; CLI probe paused to prevent flashes.';

export function parseConHostCheckResult(stdout) {
  try {
    const parsed = typeof stdout === 'string' ? JSON.parse(stdout) : null;
    if (parsed?.status === 'ok') return { ok: true };
    if (parsed?.status === 'policy_conflict') return { ok: false, error: CONHOST_POLICY_CONFLICT };
  } catch {
    // Invalid output cannot authorize a CLI probe.
  }
  return { ok: false, error: CONHOST_REQUIRED };
}

export async function checkWindowsConHostDelegation({ env = process.env, queryFn, timeoutMs = 4000, fresh = false } = {}) {
  if (process.platform !== 'win32') return { ok: true };

  const check = async () => {
    try {
      const result = await (queryFn ?? execFileAsync)('powershell.exe', [
        '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', CHECK_CONHOST_SCRIPT,
      ], { windowsHide: true, timeout: Math.max(100, Math.min(4000, timeoutMs)), ...(env !== process.env ? { env } : {}) });
      return parseConHostCheckResult(typeof result === 'string' ? result : result.stdout);
    } catch {
      return { ok: false, error: CONHOST_REQUIRED };
    }
  };

  if (fresh || queryFn) return check();
  conHostInFlight ??= check().finally(() => { conHostInFlight = null; });
  return conHostInFlight;
}

function snapshotFile(appRoot) {
  return path.join(appRoot, 'data', 'codex-quota.json');
}

function fileExists(filePath) {
  try {
    return Boolean(filePath) && fs.statSync(filePath).isFile();
  } catch {
    return false;
  }
}

export async function windowsProxy(env = process.env, timeout = 2000, query = execFileAsync) {
  if ((process.platform !== 'win32' && query === execFileAsync) || timeout <= 0) return {};
  if (['HTTP_PROXY', 'HTTPS_PROXY', 'http_proxy', 'https_proxy'].some(k => Object.hasOwn(env, k))) return {};
  try {
    const { stdout } = await query('reg.exe', [
      'query', 'HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Internet Settings',
    ], { windowsHide: true, timeout, env });
    if (!/^\s*ProxyEnable\s+REG_DWORD[ \t]+0x1\s*$/im.test(stdout)) return {};
    const server = stdout.match(/^\s*ProxyServer\s+REG_SZ[ \t]+([^\r\n]+)/im)?.[1].trim();
    if (!server) return {};
    const proxyUrl = value => /^\w+:\/\//.test(value) ? value : 'http://' + value;
    const proxy = {};
    if (!Object.hasOwn(env, 'NO_PROXY') && !Object.hasOwn(env, 'no_proxy')) {
      proxy.NO_PROXY = 'localhost,127.0.0.1,::1,.localhost';
    }
    if (!server.includes('=')) {
      proxy.HTTP_PROXY = proxy.HTTPS_PROXY = proxyUrl(server);
      return proxy;
    }
    for (const entry of server.split(';')) {
      const [protocol, address] = entry.split('=').map(part => part.trim());
      if (address && /^(http|https)$/i.test(protocol)) {
        proxy[protocol.toUpperCase() + '_PROXY'] = proxyUrl(address);
      }
    }
    return proxy;
  } catch {
    return {};
  }
}

async function whereFirst(command, args) {
  try {
    const { stdout } = await execFileAsync(command, args, { windowsHide: true, timeout: 2000 });
    for (const line of stdout.split(/\r?\n/)) {
      const candidate = line.trim();
      if (fileExists(candidate)) return candidate;
    }
  } catch {
    // Missing binary on PATH is expected when Codex Desktop installs privately.
  }
  return null;
}

async function findCodexBinary() {
  if (cachedBinary && Date.now() - cachedBinary.checkedAt < BINARY_CACHE_MS && fileExists(cachedBinary.exe)) {
    return { exe: cachedBinary.exe, isCmd: cachedBinary.isCmd };
  }

  let found = null;
  if (process.platform === 'win32') {
    if (fileExists(process.env.CODEX_CLI_PATH)) {
      found = { exe: process.env.CODEX_CLI_PATH, isCmd: /\.cmd$/i.test(process.env.CODEX_CLI_PATH) };
    }
    if (!found) {
      const exe = await whereFirst('where.exe', ['codex.exe']);
      if (exe) found = { exe, isCmd: false };
    }
    if (!found) {
      const binDir = path.join(process.env.LOCALAPPDATA || path.join(os.homedir(), 'AppData', 'Local'), 'OpenAI', 'Codex', 'bin');
      try {
        const entries = await fs.promises.readdir(binDir, { withFileTypes: true });
        let newest = null;
        for (const entry of entries) {
          if (!entry.isDirectory()) continue;
          const candidate = path.join(binDir, entry.name, 'codex.exe');
          try {
            const stat = await fs.promises.stat(candidate);
            if (stat.isFile() && (!newest || stat.mtimeMs > newest.mtimeMs)) {
              newest = { exe: candidate, mtimeMs: stat.mtimeMs };
            }
          } catch {
            // Skip unreadable or incomplete version folders.
          }
        }
        if (newest) found = { exe: newest.exe, isCmd: false };
      } catch {
        // Codex Desktop runtime folder is optional.
      }
    }
    if (!found) {
      try {
        const toml = await fs.promises.readFile(path.join(os.homedir(), '.codex', 'config.toml'), 'utf8');
        const match = toml.match(/^\s*CODEX_CLI_PATH\s*=\s*(['"])([^'"]+)\1/m);
        if (match && fileExists(match[2])) {
          found = { exe: match[2], isCmd: /\.cmd$/i.test(match[2]) };
        }
      } catch {
        // config.toml is optional.
      }
    }
    if (!found) {
      const cmd = await whereFirst('where.exe', ['codex.cmd']);
      if (cmd) found = { exe: cmd, isCmd: true };
    }
  } else {
    const exe = await whereFirst('which', ['codex']);
    if (exe) found = { exe, isCmd: false };
  }

  if (found) {
    cachedBinary = { ...found, checkedAt: Date.now() };
  }
  return found;
}

function rateWindow(window, now = Date.now()) {
  if (!window) return null;
  const used = window.usedPercent ?? window.used_percent;
  const resetsSec = window.resetsAt ?? window.resets_at;
  const resetsAt = Number.isFinite(resetsSec) ? resetsSec * 1000 : null;
  return {
    windowMinutes: window.windowDurationMins ?? window.window_minutes ?? null,
    usedPercent: Number.isFinite(used) ? used : null,
    remainingPercent: Number.isFinite(used)
      ? Math.max(0, Math.min(100, Number((100 - used).toFixed(1))))
      : null,
    resetsAt,
    isExpired: resetsAt !== null && now >= resetsAt,
  };
}

function accountKey(...sources) {
  for (const source of sources) {
    const id = source?.accountId ?? source?.account_id;
    if (typeof id === 'string' && id.trim()) {
      return createHash('sha256').update(id).digest('hex');
    }
  }
  return null;
}

function codexHome(env) {
  return env.CODEX_HOME ? path.resolve(env.CODEX_HOME) : path.join(os.homedir(), '.codex');
}

// Only the selected ChatGPT account ID can join an unlabelled live response to a log.
// Never copy login data into a snapshot, diagnostic or project cache.
async function localAccountKey(home) {
  try {
    const file = path.join(home, 'auth.json');
    const stat = await fs.promises.lstat(file);
    if (!stat.isFile() || stat.size > 1024 * 1024) return null;
    const login = JSON.parse(await fs.promises.readFile(file, 'utf8'));
    if (login.auth_mode != null && login.auth_mode !== 'chatgpt') return null;
    if (!login.auth_mode && login.OPENAI_API_KEY) return null;
    return accountKey(login.tokens);
  } catch {
    // Keyring-only logins and unavailable files provide no local evidence.
    return null;
  }
}

function planKey(planType) {
  return typeof planType === 'string' ? planType.toLowerCase().replace(/[\s_-]+/g, '') : null;
}

function normalizeWindows(snapshot) {
  const windows = { primary: null, secondary: null };
  const plan = planKey(snapshot.planType);
  const knownWeekly = WEEKLY_PLANS.has(plan);
  const unplaced = [];
  for (const id of WINDOW_IDS) {
    const win = snapshot[id];
    if (!win) continue;
    if (knownWeekly && win.windowMinutes == null && !(snapshot.primary && snapshot.secondary)) {
      windows.secondary = { ...win, windowMinutes: WINDOW_MINUTES.secondary };
      continue;
    }
    const target = WINDOW_IDS.find(key => WINDOW_MINUTES[key] === win.windowMinutes);
    if (target) {
      if (!windows[target] || id === target) windows[target] = win;
    } else {
      unplaced.push([id, win]);
    }
  }
  for (const [id, win] of unplaced) {
    const target = windows[id] ? WINDOW_IDS.find(key => !windows[key]) : id;
    if (target) windows[target] = win;
  }

  const present = WINDOW_IDS.filter(id => windows[id]);
  const weeklyOnly = windows.secondary?.windowMinutes === WINDOW_MINUTES.secondary &&
    (snapshot.primary?.windowMinutes === WINDOW_MINUTES.secondary || knownWeekly);
  const unknownOnly = present.length === 1 && Number.isFinite(windows[present[0]].windowMinutes) &&
    windows[present[0]].windowMinutes > 0 && windows[present[0]].windowMinutes !== WINDOW_MINUTES[present[0]];
  let activeWindows = Array.isArray(snapshot.activeWindows)
    ? WINDOW_IDS.filter(id => snapshot.activeWindows.includes(id))
    : undefined;
  if (!activeWindows?.length) activeWindows = undefined;
  // A partial response on a dual-window plan can place the week in either slot.
  if (present.length === 1 && !unknownOnly && DUAL_WINDOW_PLANS.has(plan)) activeWindows = WINDOW_IDS;
  else if (present.length === 2 || unknownOnly || (present.length === 1 && weeklyOnly)) activeWindows = present;
  return { ...snapshot, ...windows, activeWindows };
}

export function liveRateLimitsSnapshot(result, now) {
  const limits = result?.rateLimitsByLimitId?.codex ?? result?.rateLimits;
  if (!limits || (!limits.primary && !limits.secondary)) return null;
  return normalizeWindows({
    status: 'ok', error: null, source: 'live', liveError: null,
    planType: limits.planType ?? limits.plan_type ?? result.planType ?? result.plan_type ?? null,
    accountKey: accountKey(limits, result),
    snapshotAt: now, sourceFile: 'app-server',
    primary: rateWindow(limits.primary, now),
    secondary: rateWindow(limits.secondary, now),
    credits: normalizeCredits(limits.credits),
    resetCardExpiries: resetCardExpiries(result.rateLimitResetCredits, now),
  });
}

export function resetCardExpiries(value, now) {
  if (!Array.isArray(value?.credits)) return null;
  const cards = value.credits.filter(c => c?.status === 'available' && c.resetType === 'codexRateLimits');
  if (cards.length !== value.availableCount ||
      cards.some(c => !Number.isSafeInteger(c.expiresAt) || c.expiresAt <= 0 || c.expiresAt > 253402300799)) return null;
  return cards.map(c => c.expiresAt * 1000).filter(t => t > now).sort((a, b) => a - b);
}

function normalizeCredits(credits) {
  if (!credits) return null;
  return {
    hasCredits: credits.hasCredits ?? credits.has_credits ?? false,
    unlimited: credits.unlimited ?? false,
    balance: credits.balance == null ? null : String(credits.balance),
  };
}

function binaryCacheKey(exe) {
  try {
    return `${exe}\x00${fs.statSync(exe).mtimeMs}`;
  } catch {
    return `${exe}\x000`;
  }
}

export function isDisablePluginsUnsupportedError(stderr) {
  if (!stderr) return false;
  return (
    /unknown feature(?: flag)?[:\s'"]+plugins\b/i.test(stderr) ||
    /(?:unexpected|unknown|unrecognized)\s+(?:argument|option|flag)[^\r\n]*--disable\b/i.test(stderr) ||
    /found argument\s+['"`]?--disable['"`]?\s+which wasn't expected/i.test(stderr)
  );
}

export function buildAppServerSpawn(binary, disablePlugins) {
  const subArgs = disablePlugins ? ['app-server', '--disable', 'plugins'] : ['app-server'];
  if (binary.isCmd) {
    return { cmd: process.env.ComSpec || 'cmd.exe', args: ['/d', '/c', binary.exe, ...subArgs] };
  }
  return { cmd: binary.exe, args: subArgs };
}

function queryCodexAppServerOnce(binary, proxy, disablePlugins, timeoutMs) {
  const { cmd, args } = buildAppServerSpawn(binary, disablePlugins);

  return new Promise(resolve => {
    let settled = false;
    let initialized = false;
    let buffer = '';
    let stderrText = '';
    let child;
    const finish = result => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      try { child?.stdin?.end(); } catch {}
      try {
        if (child && !child.killed) child.kill();
      } catch {}
      resolve(result);
    };

    const timer = setTimeout(() => {
      finish({ ok: false, error: 'Timed out querying live Codex rate limits.' });
    }, timeoutMs);

    try {
      child = spawn(cmd, args, {
        stdio: ['pipe', 'pipe', 'pipe'],
        windowsHide: true,
        env: { ...process.env, ...proxy },
      });
    } catch {
      finish({ ok: false, error: 'Unable to start Codex app-server.' });
      return;
    }

    child.stdin.on('error', () => {});

    child.stderr.on('data', chunk => {
      if (stderrText.length < MAX_STDERR_BYTES) {
        stderrText += chunk.toString('utf8').slice(0, MAX_STDERR_BYTES - stderrText.length);
      }
    });

    child.on('error', error => {
      if (error?.code === 'ENOENT') cachedBinary = null;
      finish({ ok: false, error: 'Unable to start Codex app-server.' });
    });

    child.on('close', code => {
      if (code !== 0 && !initialized && disablePlugins && isDisablePluginsUnsupportedError(stderrText)) {
        finish({
          ok: false,
          unsupportedFlag: true,
          error: stderrText.trim() || `Codex app-server rejected --disable plugins (${code ?? 'null'}).`,
        });
        return;
      }
      finish({ ok: false, error: `Codex app-server exited (${code ?? 'null'}) before returning rate limits.` });
    });

    child.stdout.on('data', chunk => {
      buffer += chunk.toString('utf8');
      const lines = buffer.split('\n');
      buffer = lines.pop() ?? '';
      for (const line of lines) {
        if (!line.trim()) continue;
        let msg;
        try {
          msg = JSON.parse(line);
        } catch {
          continue;
        }
        if (msg.id === 1) {
          if (msg.error) {
            finish({ ok: false, error: msg.error.message || 'Codex app-server initialize failed.' });
            return;
          }
          initialized = true;
          try {
            child.stdin.write(JSON.stringify({ jsonrpc: '2.0', method: 'initialized' }) + '\n');
            child.stdin.write(JSON.stringify({ jsonrpc: '2.0', id: 2, method: 'account/rateLimits/read', params: {} }) + '\n');
          } catch {
            finish({ ok: false, error: 'Unable to write to Codex app-server.' });
            return;
          }
        } else if (msg.id === 2) {
          if (msg.error) {
            finish({ ok: false, error: msg.error.message || 'Codex rate limits request failed.' });
            return;
          }
          const snapshot = liveRateLimitsSnapshot(msg.result, Date.now());
          finish(snapshot ? { ok: true, snapshot }
            : { ok: false, error: 'Codex app-server returned no rate limit windows.' });
          return;
        }
      }
    });

    try {
      child.stdin.write(JSON.stringify({
        jsonrpc: '2.0',
        id: 1,
        method: 'initialize',
        params: { clientInfo: { name: 'ai-quota-monitor', version: '1.0.0' } },
      }) + '\n');
    } catch {
      finish({ ok: false, error: 'Unable to initialize Codex app-server.' });
    }
  });
}

export async function fetchLiveCodexRateLimits({ binary, proxy, timeoutMs = LIVE_TIMEOUT_MS, env = process.env, queryFn } = {}) {
  if (!isWindowsCliProbeAllowed(env)) {
    return { ok: false, error: 'Codex CLI probes require isolated desktop mode on Windows.' };
  }
  const targetBinary = binary ?? await findCodexBinary();
  if (!targetBinary) {
    return { ok: false, error: 'Codex CLI was not found.' };
  }
  const resolvedProxy = proxy ?? await windowsProxy();
  const cacheKey = binaryCacheKey(targetBinary.exe);
  const tryDisablePlugins = disablePluginsSupport.get(cacheKey) !== false;
  const conHost = await checkWindowsConHostDelegation({ env, queryFn });
  if (!conHost.ok) return conHost;
  const deadline = Date.now() + timeoutMs;

  const first = await queryCodexAppServerOnce(targetBinary, resolvedProxy, tryDisablePlugins, timeoutMs);
  if (first.ok) {
    if (tryDisablePlugins) disablePluginsSupport.set(cacheKey, true);
    return first;
  }
  if (!first.unsupportedFlag) {
    return first;
  }

  disablePluginsSupport.set(cacheKey, false);
  const retryConHost = await checkWindowsConHostDelegation({ env, queryFn });
  if (!retryConHost.ok) return retryConHost;
  const remainingMs = deadline - Date.now();
  if (remainingMs <= 100) {
    return { ok: false, error: 'Timed out querying live Codex rate limits.' };
  }
  return queryCodexAppServerOnce(targetBinary, resolvedProxy, false, remainingMs);
}

function syncLiveCodexQuota(appRoot, env, queryFn, fetchRateLimits) {
  appRoot = path.resolve(appRoot);
  if (liveRefreshes.has(appRoot)) return liveRefreshes.get(appRoot);
  const refresh = (async () => {
    try {
      const home = codexHome(env);
      const before = await localAccountKey(home);
      const result = await fetchRateLimits({ env, queryFn });
      if (result.ok) {
        let snapshot = result.snapshot;
        if (!snapshot.accountKey && before && before === await localAccountKey(home)) {
          snapshot = { ...snapshot, accountKey: before };
        }
        if (!writeProjectCache(appRoot, LIVE_FILE, snapshot)) {
          throw new Error('Unable to persist Codex quota.');
        }
        liveCache.set(appRoot, snapshot);
        liveFailures.delete(appRoot);
        return snapshot;
      }
      liveFailures.set(appRoot, { error: result.error, attemptedAt: Date.now() });
      return null;
    } catch {
      liveFailures.set(appRoot, { error: 'Unable to query live Codex rate limits.', attemptedAt: Date.now() });
      return null;
    }
  })().finally(() => liveRefreshes.delete(appRoot));
  liveRefreshes.set(appRoot, refresh);
  return refresh;
}

function readCachedLiveCodex(appRoot) {
  const cached = liveCache.get(appRoot) ?? readProjectCache(appRoot, LIVE_FILE, null).records;
  return cached?.status === 'ok' && validAt(cached.snapshotAt, Date.now()) ? normalizeWindows(cached) : null;
}

function validAt(t, now) {
  return Number.isFinite(t) && t > 0 && t <= now + 60_000;
}

async function sessionFiles(dir, files, cutoff, expired) {
  if (expired()) return;
  try {
    for await (const entry of await fs.promises.opendir(dir)) {
      if (expired()) break;
      const file = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        await sessionFiles(file, files, cutoff, expired);
      } else if (entry.isFile() && entry.name.endsWith('.jsonl')) {
        const stat = await fs.promises.stat(file).catch(() => null);
        if (!stat || stat.mtimeMs < cutoff) continue;
        files.push({ file, mtimeMs: stat.mtimeMs, size: stat.size });
        files.sort((a, b) => b.mtimeMs - a.mtimeMs);
        if (files.length > 40) files.pop();
      }
    }
  } catch {
    // A missing or inaccessible folder can be skipped.
  }
}

async function backfillSessions(home, snapshots, expired) {
  const files = [];
  const cutoff = Date.now() - 7 * DAY;
  for (const dir of ['sessions', 'archived_sessions']) {
    await sessionFiles(path.join(home, dir), files, cutoff, expired);
  }
  if (expired()) return;
  const selected = new Set(files.map(({ file }) => file));
  for (const file of snapshotCache.keys()) {
    if (!selected.has(file)) snapshotCache.delete(file);
  }
  let remaining = BACKFILL_BYTES;
  for (let i = 0; i < files.length; i++) {
    const { file, mtimeMs, size } = files[i];
    if (expired()) break;
    const key = mtimeMs + ':' + size;
    let cached = snapshotCache.get(file);
    if (cached?.key !== key) {
      if (!remaining) continue;
      let remNonEmpty = 0;
      for (let j = i; j < files.length; j++) {
        const tail = files[j];
        if (tail.size > 0 && snapshotCache.get(tail.file)?.key !== (tail.mtimeMs + ':' + tail.size)) {
          remNonEmpty += 1;
        }
      }
      const perFileReserve = Math.floor(remaining / Math.max(1, remNonEmpty));
      let reservedTail = 0;
      for (let j = i + 1; j < files.length; j++) {
        const tail = files[j];
        if (tail.size > 0 && snapshotCache.get(tail.file)?.key !== (tail.mtimeMs + ':' + tail.size)) {
          reservedTail += Math.min(tail.size, perFileReserve);
        }
      }
      const maxForFile = Math.max(Math.min(size, perFileReserve), remaining - reservedTail);
      const length = Math.min(size, remaining, maxForFile);
      const offset = size - length;
      const buffer = Buffer.allocUnsafe(length);
      remaining -= length;
      let bytesRead = 0;
      try {
        const handle = await fs.promises.open(file, 'r');
        try {
          while (bytesRead < length && !expired()) {
            const read = await handle.read(buffer, bytesRead, length - bytesRead, offset + bytesRead);
            if (!read.bytesRead) break;
            bytesRead += read.bytesRead;
          }
        } finally {
          await handle.close();
        }
      } catch { continue; }
      if (expired()) break;
      const data = buffer.subarray(0, bytesRead);
      const checkpoints = [];
      let start = offset ? data.indexOf(10) + 1 : 0;
      if (!offset || start > 0) {
        while (start < data.length && !expired()) {
          const newline = data.indexOf(10, start);
          const end = newline === -1 ? data.length : newline;
          if (end - start <= 256 * 1024 && (newline !== -1 || bytesRead === length)) {
            try {
              const event = JSON.parse(data.toString('utf8', start, end));
              const limits = event?.payload?.rate_limits;
              if (event?.type === 'event_msg' && event.payload?.type === 'token_count' &&
                  (limits?.primary || limits?.secondary) && (!limits.limit_id || limits.limit_id === 'codex')) {
                const snapshotAt = Date.parse(event.timestamp);
                if (Number.isFinite(snapshotAt)) {
                  checkpoints.push(normalizeWindows({
                    status: 'ok', error: null, source: 'session_log', planType: limits.plan_type ?? limits.planType ?? null,
                    accountKey: accountKey(limits, event.payload, event),
                    snapshotAt, sourceFile: path.basename(file), credits: normalizeCredits(limits.credits),
                    primary: rateWindow(limits.primary, snapshotAt), secondary: rateWindow(limits.secondary, snapshotAt),
                  }));
                }
              }
            } catch {
              // A session can end with an incomplete JSON line.
            }
          }
          start = end + 1;
        }
      }
      if (expired()) break;
      cached = { key, checkpoints };
      if (bytesRead === length && length === Math.min(size, BACKFILL_BYTES)) snapshotCache.set(file, cached);
    }
    for (const snapshot of cached.checkpoints) snapshots.push(snapshot);
  }
}

function readSessionBackfill(home) {
  if (backfills.has(home)) return backfills.get(home);
  const snapshots = [];
  const deadline = performance.now() + 1200;
  let timer;
  const timeout = new Promise(resolve => { timer = setTimeout(resolve, 1200); });
  const work = backfillSessions(home, snapshots, () => performance.now() >= deadline);
  const request = Promise.race([work, timeout]).then(() => snapshots.slice()).finally(() => {
    clearTimeout(timer);
    backfills.delete(home);
  });
  backfills.set(home, request);
  return request;
}

function cycleStart({ windowMinutes, resetTimeMs }) {
  return resetTimeMs - windowMinutes * 60_000;
}

function cycleKey({ id, windowMinutes, resetTimeMs }) {
  return id + ':' + windowMinutes + ':' + resetTimeMs;
}

function accountContext(snapshot) {
  return JSON.stringify([snapshot?.accountKey ?? null, planKey(snapshot?.planType)]);
}

function windowLayout(snapshot) {
  return (snapshot.activeWindows ?? WINDOW_IDS).map(id => snapshot[id]?.windowMinutes ?? WINDOW_MINUTES[id]);
}

function readContext(appRoot, now) {
  const state = contextCache.get(appRoot) ?? readProjectCache(appRoot, CONTEXT_FILE, null).records;
  const saved = state?.current;
  if (!/^[a-f0-9]{64}$/.test(saved?.accountKey ?? '') || !validAt(saved.snapshotAt, now)) return null;
  const activeWindows = WINDOW_IDS.filter(id => Number.isFinite(saved.windows?.[id]) && saved.windows[id] > 0);
  if (!activeWindows.length) return null;
  const current = {
    status: 'ok', error: null, source: 'session_log', sourceFile: null, credits: null,
    snapshotAt: saved.snapshotAt, accountKey: saved.accountKey, planType: saved.planType, activeWindows,
  };
  for (const id of activeWindows) current[id] = { windowMinutes: saved.windows[id], remainingPercent: null };
  return { current, exited: Array.isArray(state.exited) ? state.exited : [] };
}

function rememberContext(appRoot, prior, selected, state, now) {
  if (!selected?.accountKey || !prior?.accountKey || accountContext(prior) === accountContext(selected)) return;
  const latest = readContext(appRoot, now);
  if (latest?.current.snapshotAt > selected.snapshotAt) return;
  const current = {
    accountKey: selected.accountKey, planType: selected.planType ?? null, snapshotAt: selected.snapshotAt,
    windows: Object.fromEntries(selected.activeWindows.map(id =>
      [id, selected[id]?.windowMinutes ?? WINDOW_MINUTES[id]])),
  };
  const exited = (latest?.exited ?? state?.exited ?? []).filter(context =>
    accountContext(context) !== accountContext(selected) && accountContext(context) !== accountContext(prior));
  exited.push({ accountKey: prior.accountKey, planType: planKey(prior.planType) });
  const saved = { current, exited };
  contextCache.set(appRoot, saved);
  writeProjectCache(appRoot, CONTEXT_FILE, saved);
}

function historyScope(snapshot) {
  if (!snapshot) return null;
  const layout = windowLayout(snapshot);
  if (!snapshot.accountKey && !snapshot.planType && JSON.stringify(layout) === JSON.stringify(Object.values(WINDOW_MINUTES))) {
    return null;
  }
  return JSON.stringify([accountContext(snapshot), layout]);
}

function inferActiveWindows(current, previous, candidates, savedRecords, now) {
  if (!current || current.activeWindows || DUAL_WINDOW_PLANS.has(planKey(current.planType))) return current;
  const present = WINDOW_IDS.filter(id => current[id]);
  if (present.length !== 1 || current[present[0]].windowMinutes !== WINDOW_MINUTES[present[0]]) return current;
  const missing = WINDOW_IDS.find(id => !current[id]);
  const context = accountContext(current);
  const priorCandidate = candidates.some(candidate => accountContext(candidate) === context &&
    candidate[missing]?.windowMinutes === WINDOW_MINUTES[missing] &&
    (!candidate.activeWindows || candidate.activeWindows.length === 2));
  const priorDisplayed = accountContext(previous?.snapshot) === context && Boolean(previous?.windows[missing]);
  const dualScope = historyScope({ ...current, activeWindows: WINDOW_IDS });
  const priorHistory = savedRecords.some(record => (record?.scope ?? null) === dualScope &&
    record?.id === missing && record.windowMinutes === WINDOW_MINUTES[missing] &&
    record.resetTimeMs > now && validAt(record.lastAt, now) && record.points?.length);
  return priorCandidate || priorDisplayed || priorHistory ? current : { ...current, activeWindows: present };
}

function mergeHistory(appRoot, candidates, now, warnPct, preferred, official) {
  const previous = displayedSnapshots.get(appRoot);
  candidates = candidates.filter(candidate => validAt(candidate?.snapshotAt, now));
  // A temporary missing plan can use prior metadata only with a matching account ID.
  const prior = previous?.snapshot;
  const withPlan = candidate => candidate && !candidate.planType && candidate.accountKey === prior?.accountKey &&
    prior?.accountKey && prior.planType ? { ...candidate, planType: prior.planType } : candidate;
  const officialSnapshot = withPlan(official);
  if (prior?.accountKey && prior.planType) {
    candidates = candidates.map(candidate => candidate === official ? officialSnapshot : withPlan(candidate));
  }
  const latest = candidates.sort((a, b) => a.snapshotAt - b.snapshotAt).at(-1);
  let current = withPlan(preferred) ?? latest;
  if (!preferred && (!current || prior?.snapshotAt > current.snapshotAt)) current = prior;
  if (!current?.activeWindows && previous?.snapshot.activeWindows &&
      accountContext(current) === accountContext(previous.snapshot) &&
      WINDOW_IDS.every(id => !current[id] || previous.snapshot.activeWindows.includes(id))) {
    current = { ...current, activeWindows: previous.snapshot.activeWindows };
  }
  const saved = readProjectCache(appRoot, HISTORY_FILE);
  const savedRecords = Array.isArray(saved.records) ? saved.records : [];
  current = inferActiveWindows(current, previous, candidates, savedRecords, now);
  const scope = historyScope(current);
  const activeWindows = current?.activeWindows ?? WINDOW_IDS;
  const currentContext = accountContext(current);
  const allowed = candidate => accountContext(candidate) === currentContext &&
    (!candidate.activeWindows || historyScope(candidate) === scope);
  const records = new Map();
  const otherRecords = [];
  for (const record of savedRecords) {
    if (!Object.hasOwn(WINDOW_MINUTES, record?.id) || !Array.isArray(record.points) ||
        !validAt(record.lastAt, now) || record.lastAt < now - 14 * DAY ||
        !Number.isFinite(record.windowMinutes) || record.windowMinutes <= 0 ||
        !Number.isFinite(record.resetTimeMs)) continue;
    const points = normalizeQuotaSeries(record.points, Math.max(cycleStart(record), now - 14 * DAY),
      Math.min(record.resetTimeMs, record.lastAt));
    if (!points.length) continue;
    if ((record.scope ?? null) !== scope) {
      otherRecords.push({ ...record, points });
      continue;
    }
    records.set(cycleKey(record), { ...record, points });
  }
  const authoritative = officialSnapshot && accountContext(officialSnapshot) === currentContext;
  let snapshot = authoritative || scope ? current : previous?.scope === scope ? previous.snapshot : null;
  // Two absent account IDs are not evidence that a missing cycle belongs to this login.
  const anonymousLive = current?.source === 'live' && !current.accountKey;
  const usableWindows = anonymousLive
    ? activeWindows.filter(id => Number.isFinite(current[id]?.remainingPercent))
    : activeWindows;
  const windows = !anonymousLive && previous?.scope === scope ? { ...previous.windows } : {};
  for (const candidate of candidates.filter(allowed)) {
    const t = candidate.snapshotAt;
    let accepted = false;
    for (const id of usableWindows) {
      const win = candidate[id];
      if (!Number.isFinite(win?.remainingPercent)) continue;
      const expectedMinutes = current?.[id]?.windowMinutes ?? WINDOW_MINUTES[id];
      const windowMinutes = win.windowMinutes ?? expectedMinutes;
      if (windowMinutes !== expectedMinutes || !Number.isFinite(windowMinutes) || windowMinutes <= 0) continue;
      const cycle = Number.isFinite(win.resetsAt) ? { id, windowMinutes, resetTimeMs: win.resetsAt } : null;
      if (cycle && (t < cycleStart(cycle) || t > cycle.resetTimeMs)) continue;
      const prior = windows[id];
      const officialWindow = authoritative && officialSnapshot[id];
      const officialCycleValid = !Number.isFinite(officialWindow?.resetsAt) ||
        (officialSnapshot.snapshotAt <= officialWindow.resetsAt &&
          officialSnapshot.snapshotAt >= officialWindow.resetsAt - windowMinutes * 60_000);
      const hasOfficialValue = Number.isFinite(officialWindow?.remainingPercent) && officialCycleValid &&
        (officialWindow.windowMinutes ?? expectedMinutes) === expectedMinutes;
      const better = !prior || (t >= prior.t && !(cycle && prior.cycle &&
        cycle.windowMinutes === prior.cycle.windowMinutes && cycle.resetTimeMs < prior.cycle.resetTimeMs));
      if (hasOfficialValue ? candidate === officialSnapshot : better) {
        windows[id] = { win, t, cycle };
        accepted = true;
      }
      if (!cycle || t < now - 14 * DAY) continue;
      const key = cycleKey(cycle);
      let record = records.get(key);
      if (!record) {
        record = { ...cycle, ...(scope ? { scope } : {}), lastAt: t, points: [] };
        records.set(key, record);
      }
      record.points.push({ t, pct: win.remainingPercent });
      record.lastAt = Math.max(record.lastAt, t);
    }
    if (accepted && !authoritative && (!snapshot || t >= snapshot.snapshotAt)) snapshot = candidate;
  }
  if (snapshot) {
    snapshot = { ...snapshot, activeWindows };
    displayedSnapshots.set(appRoot, { scope, snapshot, windows });
  }
  const retained = [...records.values(), ...otherRecords].sort((a, b) => b.lastAt - a.lastAt).slice(0, 32);
  for (const record of retained) {
    record.points = normalizeQuotaSeries(record.points, cycleStart(record), record.resetTimeMs);
  }
  if (saved.canPersist && JSON.stringify(retained) !== JSON.stringify(saved.records)) {
    writeProjectCache(appRoot, HISTORY_FILE, retained);
  }
  // Recover any missing active cycles (e.g., partial live/tail snapshot or empty scan) from persisted history
  for (const id of usableWindows) {
    if (windows[id]) continue;
    const best = retained.find(r => (r.scope ?? null) === scope && r.id === id &&
      r.resetTimeMs > now && r.points.length > 0);
    if (best) {
      const lastPt = best.points[best.points.length - 1];
      windows[id] = {
        win: {
          windowMinutes: best.windowMinutes,
          usedPercent: Number((100 - lastPt.pct).toFixed(1)),
          remainingPercent: lastPt.pct,
          resetsAt: best.resetTimeMs,
          isExpired: false,
        },
        t: best.lastAt,
        cycle: { id, windowMinutes: best.windowMinutes, resetTimeMs: best.resetTimeMs },
      };
    }
  }
  if (!snapshot) {
    if (!Object.keys(windows).length) return null;
    snapshot = {
      status: 'ok', error: null, source: 'session_log', liveError: null,
      planType: null, snapshotAt: Math.max(...Object.values(windows).map(w => w.t)),
      sourceFile: 'codex-history.json', credits: { hasCredits: false, unlimited: false, balance: '0' },
    };
  }
  const { accountKey: _accountKey, accountId: _accountId, account_id: _accountIdSnake, ...result } = snapshot;
  result.activeWindows = activeWindows;
  for (const id of WINDOW_IDS) {
    const selected = activeWindows.includes(id) && windows[id];
    if (!selected) {
      const reported = activeWindows.includes(id) && current?.[id];
      result[id] = reported && Number.isFinite(reported.windowMinutes) && !Number.isFinite(reported.remainingPercent)
        ? { ...reported, isExpired: Number.isFinite(reported.resetsAt) && now >= reported.resetsAt }
        : null;
      continue;
    }
    const { win, t, cycle } = selected;
    const isExpired = Number.isFinite(win.resetsAt) && now >= win.resetsAt;
    const series = cycle && records.get(cycleKey(cycle))?.points;
    result[id] = {
      ...win, isExpired,
      pacing: computeWindowPacing({
        ...win, isExpired, now, warnPct, measuredAt: t, series: series || [],
        windowMs: (win.windowMinutes || WINDOW_MINUTES[id]) * 60_000,
      }),
    };
  }
  return { result, snapshot };
}

function exitedContext(exited, entry) {
  return exited.some(context => context?.accountKey === entry.accountKey &&
    (!planKey(entry.planType) || planKey(context.planType) === planKey(entry.planType)));
}

function sessionContextChange(checkpoints, current, exited, now, pollWindow) {
  if (!current?.accountKey) return null;
  const newer = checkpoints.filter(entry => entry.accountKey &&
    entry.snapshotAt > current.snapshotAt && entry.snapshotAt <= now);
  const candidates = newer.filter(entry => !exitedContext(exited, entry));
  const newest = candidates.reduce((latest, entry) => !latest || entry.snapshotAt > latest.snapshotAt ? entry : latest, null);
  if (!newest) return null;
  // Compare against the newest observation, even after an offline restart.
  const recent = candidates.filter(entry => newest.snapshotAt - entry.snapshotAt <= pollWindow);
  if (recent.some(entry => entry.snapshotAt === newest.snapshotAt && entry.accountKey !== newest.accountKey)) return null;
  if (newest.accountKey === current.accountKey) {
    const plan = planKey(newest.planType);
    return plan && planKey(current.planType) && plan !== planKey(current.planType) ? newest : null;
  }
  const others = new Set(recent.filter(entry => entry.accountKey !== current.accountKey).map(entry => entry.accountKey));
  return others.size === 1 ? newest : null;
}

export async function getCodexStatus(config = {}, force = false, appRoot = APP_ROOT, env = process.env, queryFn,
  fetchRateLimits = fetchLiveCodexRateLimits) {
  const allowCli = isWindowsCliProbeAllowed(env);
  appRoot = path.resolve(appRoot);
  const empty = {
    status: 'no_data', error: null, source: null, liveError: null, planType: null, snapshotAt: null,
    sourceFile: null, primary: null, secondary: null, credits: null, resetCardExpiries: null,
    activeWindows: WINDOW_IDS, noticeContext: null,
  };
  try {
    const conHost = allowCli ? await checkWindowsConHostDelegation({ env, queryFn }) : null;
    const now = Date.now();
    const pollMs = Math.max(MIN_CODEX_POLL_SEC, Number(config?.codexPollSec) || DEFAULT_CODEX_POLL_SEC) * 1000;
    const cachedLive = readCachedLiveCodex(appRoot);

    let shouldSync = force || !cachedLive || !Object.hasOwn(cachedLive, 'resetCardExpiries') ||
      now - cachedLive.snapshotAt >= pollMs ||
      (cachedLive.primary?.resetsAt !== null && cachedLive.primary?.resetsAt !== undefined && now >= cachedLive.primary.resetsAt) ||
      (cachedLive.secondary?.resetsAt !== null && cachedLive.secondary?.resetsAt !== undefined && now >= cachedLive.secondary.resetsAt);

    const recentFailure = liveFailures.get(appRoot);
    if (!force && recentFailure && now - recentFailure.attemptedAt < FAILURE_BACKOFF_MS) {
      shouldSync = false;
    }

    const [checkpoints, regularLive] = await Promise.all([
      readSessionBackfill(codexHome(env)).catch(() => []),
      conHost?.ok && shouldSync ? syncLiveCodexQuota(appRoot, env, queryFn, fetchRateLimits) : null,
    ]);

    const currentLive = regularLive ?? readCachedLiveCodex(appRoot) ?? cachedLive;
    const displayed = displayedSnapshots.get(appRoot)?.snapshot;
    const state = readContext(appRoot, Date.now());
    const previous = [state?.current, displayed, cachedLive].filter(entry => entry?.accountKey)
      .sort((a, b) => b.snapshotAt - a.snapshotAt)[0];
    const current = previous?.snapshotAt > (currentLive?.snapshotAt ?? 0) ? previous : currentLive;
    const exited = state?.exited ?? [];
    const switchLog = !regularLive && sessionContextChange(checkpoints, current, exited, Date.now(), pollMs + LIVE_TIMEOUT_MS);
    const probeHint = switchLog || (!regularLive &&
      sessionContextChange(checkpoints, current, [], Date.now(), pollMs + LIVE_TIMEOUT_MS));
    const shouldCheckSwitch = probeHint && conHost?.ok && !shouldSync &&
      (!recentFailure || recentFailure.switchContext !== accountContext(probeHint) ||
        Date.now() - recentFailure.attemptedAt >= FAILURE_BACKOFF_MS);
    const switchLive = shouldCheckSwitch ? await syncLiveCodexQuota(appRoot, env, queryFn, fetchRateLimits) : null;
    if (shouldCheckSwitch && !switchLive) {
      const switchFailure = liveFailures.get(appRoot);
      if (switchFailure) switchFailure.switchContext = accountContext(probeHint);
    }
    const syncedLive = regularLive ?? switchLive;
    const live = syncedLive ?? readCachedLiveCodex(appRoot) ?? currentLive;
    const failure = allowCli ? liveFailures.get(appRoot) : null;
    const liveError = conHost?.error ??
      (failure && (!live || failure.attemptedAt > live.snapshotAt) ? failure.error : null);

    const checkedAt = Date.now();
    const fresh = !liveError && live && checkedAt - live.snapshotAt <= pollMs + LIVE_TIMEOUT_MS;
    const freshConcurrentLive = fresh && live.snapshotAt > (currentLive?.snapshotAt ?? 0) ? live : null;
    const preferred = syncedLive ?? freshConcurrentLive ?? (switchLog || null) ??
      (current?.accountKey ? current : fresh ? live : null);
    const official = syncedLive ?? (fresh && live.source === 'live' ? live : null);
    const chosen = mergeHistory(appRoot, [...checkpoints, cachedLive, live],
      checkedAt, config?.codexWarnRemainingPct ?? 20, preferred, official);
    const resetCardExpiries = fresh && chosen && accountContext(live) === accountContext(chosen.snapshot) &&
      Array.isArray(live.resetCardExpiries)
      ? live.resetCardExpiries.filter(t => Number.isSafeInteger(t) && t > checkedAt) : null;
    const context = chosen?.snapshot;
    rememberContext(appRoot, previous ?? current, context, state, checkedAt);
    return { ...(chosen?.result ?? empty), liveError, resetCardExpiries,
      noticeContext: context ? noticeContext('codex', context.accountKey,
        typeof context.planType === 'string' ? context.planType : null, windowLayout(context)) : null };
  } catch {
    return { ...empty, status: 'error', error: 'Unable to read Codex status.' };
  }
}
