import { execFile, spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import { computeWindowPacing } from './quota-pacing.mjs';

const APP_ROOT = fileURLToPath(new URL('..', import.meta.url));
const DEFAULT_CODEX_POLL_SEC = 180;
const MIN_CODEX_POLL_SEC = 30;
const LIVE_TIMEOUT_MS = 10_000;
const FAILURE_BACKOFF_MS = 60_000;
const BINARY_CACHE_MS = 5 * 60_000;
const MAX_STDERR_BYTES = 4096;

const execFileAsync = promisify(execFile);
const snapshotCache = new Map();
const liveRefreshes = new Map();
const liveFailures = new Map();
const liveCache = new Map();
const disablePluginsSupport = new Map();
let cachedBinary = null;
let conHostInFlight = null;

export function isWindowsCliProbeAllowed(env = process.env) {
  return process.platform !== 'win32' || env.AI_QUOTA_ISOLATED_DESKTOP === '1';
}

const PS_CONHOST_CHECK_SCRIPT = String.raw`
$ErrorActionPreference = 'Stop'
$guid = '{B23D10C0-E52E-411E-9D5B-C09FDF709C7D}'
$startup = 'Console\%%Startup'
$policy = 'SOFTWARE\Policies\Microsoft\Windows\Console'
try {
    $status = & {
        foreach ($hive in @([Microsoft.Win32.RegistryHive]::CurrentUser, [Microsoft.Win32.RegistryHive]::LocalMachine)) {
            $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey($hive, [Microsoft.Win32.RegistryView]::Registry64)
            try {
                $paths = @($policy, ($policy + '\%%Startup'))
                if ($hive -eq [Microsoft.Win32.RegistryHive]::CurrentUser) {
                    $paths = @($startup) + $paths
                }
                foreach ($path in $paths) {
                    $required = $path -eq $startup
                    $key = $base.OpenSubKey($path, $false)
                    if ($null -eq $key) {
                        if ($required) { return 'not_conhost' }
                        continue
                    }
                    try {
                        $names = $key.GetValueNames()
                        foreach ($name in @('DelegationConsole', 'DelegationTerminal')) {
                            if ($names -notcontains $name) {
                                if ($required) { return 'not_conhost' }
                                continue
                            }
                            if ($key.GetValueKind($name) -ne [Microsoft.Win32.RegistryValueKind]::String -or
                                $key.GetValue($name) -ine $guid) {
                                if ($required) { return 'not_conhost' }
                                return 'policy_conflict'
                            }
                        }
                    } finally {
                        $key.Dispose()
                    }
                }
            } finally {
                $base.Dispose()
            }
        }
        return 'ok'
    }
} catch {
    $status = 'read_failed'
}
@{ status = $status } | ConvertTo-Json -Compress
`;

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

export async function checkWindowsConHostDelegation({ env = process.env, queryFn } = {}) {
  if (process.platform !== 'win32') return { ok: true };

  const check = async () => {
    try {
      const result = await (queryFn ?? execFileAsync)('powershell.exe', [
        '-NoProfile', '-NonInteractive', '-Command', PS_CONHOST_CHECK_SCRIPT,
      ], { windowsHide: true, timeout: 4000 });
      return parseConHostCheckResult(typeof result === 'string' ? result : result.stdout);
    } catch {
      return { ok: false, error: CONHOST_REQUIRED };
    }
  };

  if (queryFn) return check();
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

async function windowsProxy() {
  if (process.platform !== 'win32') return {};
  if (process.env.HTTP_PROXY || process.env.HTTPS_PROXY ||
      process.env.http_proxy || process.env.https_proxy) {
    return {};
  }
  try {
    const { stdout } = await execFileAsync('reg.exe', [
      'query', 'HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Internet Settings',
    ], { windowsHide: true, timeout: 2000 });
    if (!/^\s*ProxyEnable\s+REG_DWORD[ \t]+0x1\s*$/im.test(stdout)) return {};
    const server = stdout.match(/^\s*ProxyServer\s+REG_SZ[ \t]+([^\r\n]+)/im)?.[1].trim();
    if (!server) return {};
    const proxyUrl = value => /^\w+:\/\//.test(value) ? value : 'http://' + value;
    const proxy = { NO_PROXY: 'localhost,127.0.0.1,::1,.localhost' };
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
          const limits = msg.result?.rateLimits ?? msg.result?.rateLimitsByLimitId?.codex;
          if (!limits || (!limits.primary && !limits.secondary)) {
            finish({ ok: false, error: 'Codex app-server returned no rate limit windows.' });
            return;
          }
          const now = Date.now();
          finish({
            ok: true,
            snapshot: {
              status: 'ok',
              error: null,
              source: 'live',
              liveError: null,
              planType: limits.planType ?? limits.plan_type ?? null,
              snapshotAt: now,
              sourceFile: 'app-server',
              primary: rateWindow(limits.primary, now),
              secondary: rateWindow(limits.secondary, now),
              credits: normalizeCredits(limits.credits),
            },
          });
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

function syncLiveCodexQuota(appRoot, env, queryFn) {
  appRoot = path.resolve(appRoot);
  if (liveRefreshes.has(appRoot)) return liveRefreshes.get(appRoot);
  const refresh = (async () => {
    try {
      const result = await fetchLiveCodexRateLimits({ env, queryFn });
      if (result.ok) {
        const file = snapshotFile(appRoot);
        const temporary = file + '.tmp';
        await fs.promises.mkdir(path.dirname(file), { recursive: true });
        try {
          await fs.promises.writeFile(temporary, JSON.stringify(result.snapshot) + '\n');
          await fs.promises.rename(temporary, file);
        } finally {
          await fs.promises.rm(temporary, { force: true }).catch(() => {});
        }
        liveCache.set(appRoot, result.snapshot);
        liveFailures.delete(appRoot);
        return result.snapshot;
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

async function readCachedLiveCodex(appRoot) {
  const mem = liveCache.get(appRoot);
  if (mem?.status === 'ok' && Number.isFinite(mem.snapshotAt)) return mem;
  try {
    const cached = JSON.parse(await fs.promises.readFile(snapshotFile(appRoot), 'utf8'));
    if (cached?.status === 'ok' && Number.isFinite(cached.snapshotAt)) {
      liveCache.set(appRoot, cached);
      return cached;
    }
  } catch {
    // Missing or invalid cache will trigger a live query.
  }
  return null;
}

function refreshWindowExpiry(snapshot, now, warnPct) {
  if (!snapshot) return null;
  const updateWin = (win, defaultMinutes) => {
    if (!win) return null;
    const isExpired = win.resetsAt !== null && now >= win.resetsAt;
    return {
      ...win,
      isExpired,
      pacing: computeWindowPacing({
        ...win, isExpired, now, warnPct, windowMs: (win.windowMinutes || defaultMinutes) * 60_000,
      }),
    };
  };
  return {
    ...snapshot,
    primary: updateWin(snapshot.primary, 300),
    secondary: updateWin(snapshot.secondary, 10080),
  };
}

async function sessionFiles(dir, files) {
  let entries;
  try {
    entries = await fs.promises.readdir(dir, { withFileTypes: true });
  } catch (error) {
    if (error.code === 'ENOENT') return;
    throw error;
  }
  for (const entry of entries) {
    const file = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      await sessionFiles(file, files);
    } else if (entry.isFile() && entry.name.endsWith('.jsonl')) {
      try {
        const { mtimeMs, size } = await fs.promises.stat(file);
        files.push({ file, mtimeMs, size });
      } catch (error) {
        if (error.code !== 'ENOENT') throw error;
      }
    }
  }
}

async function latestSnapshot(file) {
  const input = fs.createReadStream(file, { encoding: 'utf8' });
  const lines = createInterface({ input, crlfDelay: Infinity });
  let snapshot = null;
  let snapshotTs = -Infinity;
  try {
    for await (const line of lines) {
      let event;
      try {
        event = JSON.parse(line);
      } catch {
        continue;
      }
      if (event?.type === 'event_msg' && event.payload?.type === 'token_count' &&
          event.payload.rate_limits) {
        const timestamp = Date.parse(event.timestamp);
        const candidateTs = Number.isFinite(timestamp) ? timestamp : -Infinity;
        if (candidateTs >= snapshotTs) {
          snapshot = event;
          snapshotTs = candidateTs;
        }
      }
    }
    return { snapshot, snapshotTs };
  } catch (error) {
    if (error.code === 'ENOENT') return { snapshot: null, snapshotTs: -Infinity };
    throw error;
  } finally {
    lines.close();
    input.destroy();
  }
}

async function readSessionLogSnapshot() {
  const files = [];
  for (const folder of ['sessions', 'archived_sessions']) {
    await sessionFiles(path.join(os.homedir(), '.codex', folder), files);
  }
  const liveFiles = new Set(files.map(({ file }) => file));
  for (const file of snapshotCache.keys()) {
    if (!liveFiles.has(file)) snapshotCache.delete(file);
  }
  files.sort((a, b) => b.mtimeMs - a.mtimeMs);

  let best;
  for (const { file, mtimeMs, size } of files) {
    if (best && mtimeMs < best.snapshotTs - 60_000) break;
    const key = mtimeMs + ':' + size;
    let cached = snapshotCache.get(file);
    if (cached?.key !== key) {
      cached = { key, ...await latestSnapshot(file) };
      snapshotCache.set(file, cached);
    }
    if (cached.snapshot && (!best || cached.snapshotTs > best.snapshotTs)) {
      best = { ...cached, file };
    }
  }
  if (!best) return null;

  const limits = best.snapshot.payload.rate_limits;
  const now = Date.now();
  return {
    status: 'ok',
    error: null,
    source: 'session_log',
    liveError: null,
    planType: limits.plan_type ?? null,
    snapshotAt: Number.isFinite(best.snapshotTs) ? best.snapshotTs : null,
    sourceFile: path.basename(best.file),
    primary: rateWindow(limits.primary, now),
    secondary: rateWindow(limits.secondary, now),
    credits: normalizeCredits(limits.credits),
  };
}

export async function getCodexStatus(config = {}, force = false, appRoot = APP_ROOT, env = process.env, queryFn) {
  const allowCli = isWindowsCliProbeAllowed(env);
  appRoot = path.resolve(appRoot);
  const empty = {
    status: 'no_data', error: null, source: null, liveError: null, planType: null, snapshotAt: null,
    sourceFile: null, primary: null, secondary: null, credits: null,
  };
  try {
    const conHost = allowCli ? await checkWindowsConHostDelegation({ env, queryFn }) : null;
    const now = Date.now();
    const pollMs = Math.max(MIN_CODEX_POLL_SEC, Number(config?.codexPollSec) || DEFAULT_CODEX_POLL_SEC) * 1000;
    const cachedLive = await readCachedLiveCodex(appRoot);

    let shouldSync = force || !cachedLive ||
      now - cachedLive.snapshotAt >= pollMs ||
      (cachedLive.primary?.resetsAt !== null && cachedLive.primary?.resetsAt !== undefined && now >= cachedLive.primary.resetsAt) ||
      (cachedLive.secondary?.resetsAt !== null && cachedLive.secondary?.resetsAt !== undefined && now >= cachedLive.secondary.resetsAt);

    const recentFailure = liveFailures.get(appRoot);
    if (!force && recentFailure && now - recentFailure.attemptedAt < FAILURE_BACKOFF_MS) {
      shouldSync = false;
    }

    const [sessionLog, syncedLive] = await Promise.all([
      readSessionLogSnapshot().catch(() => null),
      conHost?.ok && shouldSync ? syncLiveCodexQuota(appRoot, env, queryFn) : null,
    ]);

    const live = syncedLive ?? cachedLive;
    const failure = allowCli ? liveFailures.get(appRoot) : null;
    const liveError = conHost?.error ??
      (failure && (!live || failure.attemptedAt > live.snapshotAt) ? failure.error : null);

    let chosen = null;
    if (live && (!sessionLog || !Number.isFinite(sessionLog.snapshotAt) || live.snapshotAt >= sessionLog.snapshotAt)) {
      chosen = { ...live, source: 'live' };
    } else if (sessionLog) {
      chosen = { ...sessionLog, source: 'session_log' };
    }

    if (!chosen) return { ...empty, liveError };
    return {
      ...refreshWindowExpiry(chosen, Date.now(), config?.codexWarnRemainingPct ?? 20),
      liveError,
    };
  } catch {
    return { ...empty, status: 'error', error: 'Unable to read Codex status.' };
  }
}
