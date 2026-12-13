import assert from 'node:assert/strict';
import { test } from 'node:test';
import fs from 'node:fs/promises';
import path from 'node:path';
import os from 'node:os';
import net from 'node:net';
import { execFile, spawn } from 'node:child_process';
import { promisify } from 'node:util';
import { fileURLToPath } from 'node:url';

import {
  CHECK_CONHOST_SCRIPT,
  checkWindowsConHostDelegation,
  parseConHostCheckResult,
  isWindowsCliProbeAllowed,
  fetchLiveCodexRateLimits,
  getCodexStatus,
} from '../lib/codex.mjs';

import {
  checkWindowsConHostDelegation as checkWindowsConHostDelegationFromAntigravity,
  isWindowsCliProbeAllowed as isWindowsCliProbeAllowedFromAntigravity,
  syncOfficialAntigravityQuota,
  getAntigravityStatus,
} from '../lib/antigravity.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const projectRoot = path.resolve(__dirname, '..');
const isWin = process.platform === 'win32';
const OLD_SNAPSHOT = 1704067200000;
const FRESH_SNAPSHOT = Date.now() + 60_000;
const execFileAsync = promisify(execFile);
const ISOLATED_ENV = { AI_QUOTA_ISOLATED_DESKTOP: '1' };
const conHostReply = status => ({ stdout: JSON.stringify({ status }) });

function makeCodexCache(snapshotAt = OLD_SNAPSHOT) {
  return {
    status: 'ok',
    snapshotAt,
    primary: {
      windowMinutes: 300,
      usedPercent: 20,
      remainingPercent: 80,
      resetsAt: snapshotAt + 5 * 3600 * 1000,
    },
    secondary: {
      windowMinutes: 10080,
      usedPercent: 10,
      remainingPercent: 90,
      resetsAt: snapshotAt + 7 * 24 * 3600 * 1000,
    },
  };
}

function makeAgyCache(snapshotAt = OLD_SNAPSHOT) {
  return {
    status: 'ok',
    snapshotAt,
    planTier: 'pro',
    buckets: [
      {
        id: 'gemini-5h',
        label: 'Gemini 5h',
        remainingPercent: 80,
        resetsAt: snapshotAt + 5 * 3600 * 1000,
        isExpired: false,
      },
    ],
  };
}

function deepFind(obj, key) {
  const out = [];
  const seen = new Set();
  const walk = (v) => {
    if (v === null || typeof v !== 'object') return;
    if (seen.has(v)) return;
    seen.add(v);
    if (Array.isArray(v)) {
      for (const item of v) walk(item);
      return;
    }
    for (const [k, val] of Object.entries(v)) {
      if (k === key) out.push(val);
      walk(val);
    }
  };
  walk(obj);
  return out;
}

async function listProbeArtifacts(dir) {
  let entries;
  try {
    entries = await fs.readdir(dir);
  } catch {
    return [];
  }
  return entries.filter(
    (n) => /\.dll$/i.test(n) || /^tmp-capture-/.test(n),
  );
}

function getFreePort() {
  return new Promise((resolve, reject) => {
    const srv = net.createServer();
    srv.unref();
    srv.once('error', reject);
    srv.listen(0, '127.0.0.1', () => {
      const addr = srv.address();
      const port = typeof addr === 'object' && addr ? addr.port : null;
      srv.close(() => {
        if (port) resolve(port);
        else reject(new Error('failed to obtain free port'));
      });
    });
  });
}

async function waitForHealth(baseUrl, timeoutMs = 20000) {
  const deadline = Date.now() + timeoutMs;
  let lastErr = null;
  while (Date.now() < deadline) {
    try {
      const res = await fetch(`${baseUrl}/api/health`);
      if (res.status === 200) return;
      lastErr = new Error(`health status ${res.status}`);
    } catch (err) {
      lastErr = err;
    }
    await new Promise((r) => setTimeout(r, 150));
  }
  throw lastErr ?? new Error('health check timeout');
}

function killChild(child) {
  return new Promise((resolve) => {
    if (!child || child.exitCode !== null || child.signalCode !== null) {
      resolve();
      return;
    }
    child.once('exit', () => resolve());
    try {
      child.kill();
    } catch {
      // ignore
    }
    const t = setTimeout(() => {
      try {
        child.kill('SIGKILL');
      } catch {
        // ignore
      }
      resolve();
    }, 3000);
    if (typeof t.unref === 'function') t.unref();
  });
}

async function prepareTempServer() {
  const tmpApp = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-server-'));
  for (const file of ['server.mjs', 'config.example.json', 'package.json']) {
    await fs.copyFile(path.join(projectRoot, file), path.join(tmpApp, file));
  }
  for (const rel of ['lib', 'public']) {
    await fs.cp(path.join(projectRoot, rel), path.join(tmpApp, rel), {
      recursive: true,
    });
  }
  const dataDir = path.join(tmpApp, 'data');
  await fs.mkdir(dataDir, { recursive: true });
  return { tmpApp, dataDir };
}

async function startServer(tmpApp, extraEnv) {
  const port = await getFreePort();
  const emptyAgy = path.join(tmpApp, 'empty-agy');
  await fs.mkdir(emptyAgy, { recursive: true });

  const config = {
    port,
    antigravity: { dataDir: emptyAgy },
    antigravityOfficialPollSec: 0,
    deepseekApiKey: '',
  };
  await fs.writeFile(
    path.join(tmpApp, 'config.json'),
    JSON.stringify(config, null, 2),
    'utf8',
  );

  const child = spawn(process.execPath, ['server.mjs'], {
    cwd: tmpApp,
    env: {
      ...process.env,
      ...extraEnv,
      NODE_ENV: 'test',
    },
    stdio: ['ignore', 'pipe', 'pipe'],
  });

  let stdout = '';
  let stderr = '';
  child.stdout.on('data', (d) => {
    stdout += String(d);
  });
  child.stderr.on('data', (d) => {
    stderr += String(d);
  });

  const baseUrl = `http://127.0.0.1:${port}`;
  try {
    await waitForHealth(baseUrl);
  } catch (err) {
    await killChild(child);
    throw new Error(
      `server did not become healthy: ${err.message}\nstdout:\n${stdout}\nstderr:\n${stderr}`,
    );
  }

  return { child, baseUrl, port };
}

test('isWindowsCliProbeAllowed enforces isolated desktop gate', () => {
  const cases = [
    { label: "'1'", env: { AI_QUOTA_ISOLATED_DESKTOP: '1' }, winExpected: true },
    { label: 'undefined', env: {}, winExpected: false },
    { label: "''", env: { AI_QUOTA_ISOLATED_DESKTOP: '' }, winExpected: false },
    { label: "'0'", env: { AI_QUOTA_ISOLATED_DESKTOP: '0' }, winExpected: false },
    { label: "'true'", env: { AI_QUOTA_ISOLATED_DESKTOP: 'true' }, winExpected: false },
  ];

  for (const { label, env, winExpected } of cases) {
    const expected = isWin ? winExpected : true;
    assert.equal(
      isWindowsCliProbeAllowed(env),
      expected,
      `codex isWindowsCliProbeAllowed env ${label}`,
    );
    assert.equal(
      isWindowsCliProbeAllowedFromAntigravity(env),
      expected,
      `antigravity isWindowsCliProbeAllowed env ${label}`,
    );
  }
});

test(
  'fetchLiveCodexRateLimits fails closed and never invokes probe on non-isolated Windows',
  { skip: !isWin },
  async () => {
    const tmp = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-probe-'));
    try {
      const marker = path.join(tmp, 'probe-invoked.txt');
      const cmdPath = path.join(tmp, 'fake-probe.cmd');
      await fs.writeFile(cmdPath, `@echo off\r\necho invoked> "${marker}"\r\n`, 'utf8');

      const result = await fetchLiveCodexRateLimits({
        binary: { exe: cmdPath, isCmd: true },
        proxy: {},
        timeoutMs: 3000,
        env: { ...process.env, AI_QUOTA_ISOLATED_DESKTOP: '0' },
      });

      assert.equal(result.ok, false);
      assert.equal(
        result.error,
        'Codex CLI probes require isolated desktop mode on Windows.',
      );

      let markerExists = true;
      try {
        await fs.access(marker);
      } catch {
        markerExists = false;
      }
      assert.equal(markerExists, false, 'fake probe must not be invoked');
    } finally {
      await fs.rm(tmp, { recursive: true, force: true, maxRetries: 3 });
    }
  },
);

test(
  'getCodexStatus preserves cache on non-isolated Windows for force=false and force=true',
  { skip: !isWin },
  async () => {
    const tmp = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-codex-'));
    try {
      const dataDir = path.join(tmp, 'data');
      await fs.mkdir(dataDir, { recursive: true });

      const codexFile = path.join(dataDir, 'codex-quota.json');
      const originalText = JSON.stringify(makeCodexCache(FRESH_SNAPSHOT), null, 2);
      await fs.writeFile(codexFile, originalText, 'utf8');

      const env = { ...process.env, AI_QUOTA_ISOLATED_DESKTOP: '0' };
      const r1 = await getCodexStatus({}, false, tmp, env);
      const r2 = await getCodexStatus({}, true, tmp, env);

      assert.equal(await fs.readFile(codexFile, 'utf8'), originalText, 'codex cache must not be rewritten');
      assert.equal(r1.snapshotAt, FRESH_SNAPSHOT);
      assert.equal(r2.snapshotAt, FRESH_SNAPSHOT);
      assert.equal(r2.liveError, null);
      assert.deepEqual(await listProbeArtifacts(dataDir), []);
    } finally {
      await fs.rm(tmp, { recursive: true, force: true, maxRetries: 3 });
    }
  },
);

test(
  'syncOfficialAntigravityQuota preserves existing cache on non-isolated Windows',
  { skip: !isWin },
  async () => {
    const tmp = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-agy-'));
    try {
      const dataDir = path.join(tmp, 'data');
      await fs.mkdir(dataDir, { recursive: true });

      const agyFile = path.join(dataDir, 'antigravity-quota.json');
      const originalText = JSON.stringify(makeAgyCache(OLD_SNAPSHOT), null, 2);
      await fs.writeFile(agyFile, originalText, 'utf8');

      const env = { ...process.env, AI_QUOTA_ISOLATED_DESKTOP: '0' };
      const result = await syncOfficialAntigravityQuota(tmp, env);

      assert.equal(result.status, 'ok');
      assert.equal(result.snapshotAt, OLD_SNAPSHOT);
      assert.ok(Array.isArray(result.buckets) && result.buckets.length > 0);
      assert.equal(await fs.readFile(agyFile, 'utf8'), originalText, 'antigravity cache must not be rewritten');
      assert.deepEqual(await listProbeArtifacts(dataDir), []);
    } finally {
      await fs.rm(tmp, { recursive: true, force: true, maxRetries: 3 });
    }
  },
);

test(
  'getAntigravityStatus preserves cache on non-isolated Windows with force=true',
  { skip: !isWin },
  async () => {
    const tmp = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-agy-status-'));
    try {
      const dataDir = path.join(tmp, 'data');
      await fs.mkdir(dataDir, { recursive: true });

      const agyFile = path.join(dataDir, 'antigravity-quota.json');
      const originalText = JSON.stringify(makeAgyCache(OLD_SNAPSHOT), null, 2);
      await fs.writeFile(agyFile, originalText, 'utf8');

      const env = { ...process.env, AI_QUOTA_ISOLATED_DESKTOP: '0' };
      const status = await getAntigravityStatus({}, true, tmp, 300, undefined, 20, env);

      assert.equal(await fs.readFile(agyFile, 'utf8'), originalText, 'antigravity cache must not be rewritten');
      assert.equal(status.officialSnapshotAt, OLD_SNAPSHOT);
      assert.deepEqual(await listProbeArtifacts(dataDir), []);
    } finally {
      await fs.rm(tmp, { recursive: true, force: true, maxRetries: 3 });
    }
  },
);

test(
  'antigravity reports unavailable without cache on non-isolated Windows',
  { skip: !isWin },
  async () => {
    const tmp = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-agy-empty-'));
    try {
      const dataDir = path.join(tmp, 'data');
      await fs.mkdir(dataDir, { recursive: true });

      const env = { ...process.env, AI_QUOTA_ISOLATED_DESKTOP: '0' };
      const synced = await syncOfficialAntigravityQuota(tmp, env);
      assert.equal(synced.status, 'unavailable');
      assert.equal(synced.error, 'Antigravity CLI probes require isolated desktop mode on Windows.');
      assert.equal(synced.snapshotAt, null);
      assert.equal(synced.planTier, null);
      assert.deepEqual(synced.buckets, []);

      const status = await getAntigravityStatus({}, true, tmp, 300, undefined, 20, env);
      const officials = deepFind(status, 'officialStatus');
      assert.ok(officials.includes('unavailable'), `expected unavailable, got ${JSON.stringify(officials)}`);
      assert.deepEqual(await listProbeArtifacts(dataDir), []);
    } finally {
      await fs.rm(tmp, { recursive: true, force: true, maxRetries: 3 });
    }
  },
);

test('parseConHostCheckResult only admits the JSON ok status', () => {
  assert.deepEqual(parseConHostCheckResult('{"status":"ok"}\r\n'), { ok: true });
  const denied = parseConHostCheckResult('{"status":"not_conhost"}');
  assert.equal(denied.ok, false);
  assert.match(denied.error, /Windows Settings.*Windows Console Host/);
  const conflict = parseConHostCheckResult('{"status":"policy_conflict"}');
  assert.equal(conflict.ok, false);
  assert.match(conflict.error, /Windows Console policy/);
  for (const output of [
    '{"status":"read_failed"}', '{"status":"OK"}', '{"status":', '', null, '{}', 'ok',
    '{"status":"ok"}\nextra output', ['{"status":"ok"}'],
  ]) {
    assert.deepEqual(parseConHostCheckResult(output), denied);
  }
});

test('Windows ConHost checks re-read results and fail closed on any process error', { skip: !isWin }, async () => {
  assert.equal(checkWindowsConHostDelegationFromAntigravity, checkWindowsConHostDelegation);
  const calls = [];
  const replies = ['ok', 'not_conhost', 'policy_conflict', 'read_failed'];
  const queryFn = async (...args) => {
    calls.push(args);
    return conHostReply(replies.shift());
  };
  for (const status of [...replies]) {
    assert.deepEqual(
      await checkWindowsConHostDelegation({ queryFn }),
      parseConHostCheckResult(conHostReply(status).stdout),
    );
  }
  assert.equal(calls.length, 4);
  const [exe, args, options] = calls[0];
  assert.equal(exe, 'powershell.exe');
  assert.deepEqual(args, ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', CHECK_CONHOST_SCRIPT]);
  assert.deepEqual(options, { windowsHide: true, timeout: 4000 });
  const denied = parseConHostCheckResult('');
  for (const stdout of ['broken JSON', '']) {
    assert.deepEqual(await checkWindowsConHostDelegation({ queryFn: () => ({ stdout }) }), denied);
  }
  const timeout = Object.assign(new Error('timed out'), { killed: true });
  const nonzero = Object.assign(new Error('読み取り失敗'), { code: 1, ...conHostReply('ok') });
  for (const queryFn of [
    () => Promise.reject(timeout),
    () => Promise.reject(nonzero),
    () => { throw new Error('unavailable'); },
  ]) {
    assert.deepEqual(await checkWindowsConHostDelegation({ queryFn }), denied);
  }
});

test('Windows ConHost check can read the host registry without changing it', { skip: !isWin }, async () => {
  const result = await checkWindowsConHostDelegation();
  assert.equal(typeof result.ok, 'boolean');
  if (result.ok) assert.deepEqual(result, { ok: true });
  else assert.equal(typeof result.error, 'string');
});

test('Resolve-ConHostStatus handles Windows 10 delegation support boundaries safely', { skip: !isWin }, async () => {
  const cases = [
    { build: 19043, ubr: null, startup: 'missing', policy: 'none', expected: 'ok' },
    { build: 19044, ubr: 1865, startup: 'missing', policy: 'none', expected: 'ok' },
    { build: 19045, ubr: 2251, startup: 'missing', policy: 'none', expected: 'ok' },
    { build: 19044, ubr: 2311, startup: 'missing', policy: 'none', expected: 'not_conhost' },
    { build: 19045, ubr: 3031, startup: 'missing', policy: 'none', expected: 'not_conhost' },
    { build: 22631, ubr: 4169, startup: 'missing', policy: 'none', expected: 'not_conhost' },
    { build: null, ubr: 2000, startup: 'missing', policy: 'none', expected: 'read_failed' },
    { build: 19045, ubr: null, startup: 'missing', policy: 'none', expected: 'read_failed' },
    { build: 19043, ubr: 1000, startup: 'other', policy: 'none', expected: 'not_conhost' },
    { build: 19043, ubr: 1000, startup: 'missing', policy: 'conflict', expected: 'policy_conflict' },
    { build: 26100, ubr: 1, startup: 'conhost', policy: 'conflict', expected: 'policy_conflict' },
    { build: 26100, ubr: 1, startup: 'conhost', policy: 'none', expected: 'ok' },
  ];
  const psCases = cases.map(c =>
    `(Resolve-ConHostStatus -BuildNumber ${c.build === null ? '$null' : c.build} -Ubr ${c.ubr === null ? '$null' : c.ubr} -StartupState '${c.startup}' -PolicyState '${c.policy}')`,
  ).join(', ');
  const script = `. '${CHECK_CONHOST_SCRIPT.replace(/'/g, "''")}'; @(${psCases}) | ConvertTo-Json -Compress`;
  const { stdout } = await execFileAsync('powershell.exe', [
    '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', script,
  ], { windowsHide: true, timeout: 4000 });
  assert.deepEqual(JSON.parse(stdout), cases.map(c => c.expected));
});

test('Codex does not retry a legacy CLI after ConHost delegation drifts', { skip: !isWin }, async () => {
  const tmp = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-codex-retry-'));
  try {
    const marker = path.join(tmp, 'invocations.txt');
    const binary = { exe: path.join(tmp, 'legacy-codex.cmd'), isCmd: true };
    await fs.writeFile(binary.exe, [
      '@echo off',
      'echo %*>> "' + marker + '"',
      "echo error: unexpected argument '--disable' found 1>&2",
      'exit /b 2',
      '',
    ].join('\r\n'));
    let queries = 0;
    const queryFn = () => conHostReply(++queries === 1 ? 'ok' : 'not_conhost');
    const result = await fetchLiveCodexRateLimits({ binary, proxy: {}, env: ISOLATED_ENV, queryFn });
    assert.equal(result.ok, false);
    assert.match(result.error, /Windows Console Host/);
    assert.equal(queries, 2);
    assert.equal((await fs.readFile(marker, 'utf8')).trim(), 'app-server --disable plugins');
  } finally {
    await fs.rm(tmp, { recursive: true, force: true, maxRetries: 3 });
  }
});

test('Antigravity discards prepared capture files when ConHost recheck fails', { skip: !isWin }, async () => {
  const tmp = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-agy-recheck-'));
  const dataDir = path.join(tmp, 'data');
  const marker = path.join(tmp, 'launched.txt');
  const binaryPath = path.join(tmp, 'fake.exe');
  try {
    await fs.writeFile(path.join(tmp, 'fake.cs'), 'public class Fake { public static void Main() { System.IO.File.WriteAllText(System.Environment.GetEnvironmentVariable("AQM_M"), "launched"); } }');
    await execFileAsync('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command',
      'Add-Type -TypeDefinition (Get-Content -Raw fake.cs) -OutputAssembly fake.exe -OutputType ConsoleApplication'],
    { cwd: tmp, windowsHide: true });
    await fs.mkdir(dataDir);
    const file = path.join(dataDir, 'antigravity-quota.json');
    const cache = JSON.stringify(makeAgyCache());
    await fs.writeFile(file, cache);
    let queries = 0;
    let captureDir;
    const queryFn = async () => {
      if (++queries === 1) return conHostReply('ok');
      [captureDir] = (await fs.readdir(dataDir)).filter(name => name.startsWith('tmp-capture-'));
      return conHostReply('read_failed');
    };
    const result = await syncOfficialAntigravityQuota(tmp, { ...process.env, ...ISOLATED_ENV, AQM_M: marker }, queryFn, { binaryPath });
    assert.match(result.error, /Windows Console Host/);
    assert.equal(queries, 2);
    assert.ok(captureDir);
    await assert.rejects(fs.stat(marker), { code: 'ENOENT' });
    assert.equal(await fs.readFile(file, 'utf8'), cache);
    assert.deepEqual(await fs.readdir(dataDir), ['antigravity-quota.json']);
  } finally {
    await fs.rm(tmp, { recursive: true, force: true, maxRetries: 3 });
  }
});

for (const status of ['not_conhost', 'read_failed']) {
  test('ConHost ' + status + ' blocks isolated Windows probes and preserves caches', { skip: !isWin }, async () => {
    const tmp = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-conhost-'));
    try {
      const dataDir = path.join(tmp, 'data');
      const marker = path.join(tmp, 'probe-invoked.txt');
      const binary = { exe: path.join(tmp, 'fake-probe.cmd'), isCmd: true };
      await fs.writeFile(binary.exe, '@echo off\r\necho invoked> "' + marker + '"\r\n');
      const env = ISOLATED_ENV;
      const queryFn = () => conHostReply(status);
      const live = await fetchLiveCodexRateLimits({ binary, proxy: {}, timeoutMs: 3000, env, queryFn });
      assert.equal(live.ok, false);
      assert.match(live.error, /Windows Console Host/);
      await assert.rejects(fs.access(marker), { code: 'ENOENT' });

      const unavailable = await syncOfficialAntigravityQuota(tmp, env, queryFn);
      assert.equal(unavailable.status, 'unavailable');
      assert.match(unavailable.error, /Windows Console Host/);
      for (const force of [false, true]) {
        const noCache = await getAntigravityStatus({}, force, tmp, 300, undefined, 20, env, queryFn);
        assert.equal(noCache.officialStatus, 'unavailable');
        assert.match(noCache.officialError, /Windows Console Host/);
      }
      await assert.rejects(fs.access(dataDir), { code: 'ENOENT' });

      await fs.mkdir(dataDir);
      const codexFile = path.join(dataDir, 'codex-quota.json');
      const agyFile = path.join(dataDir, 'antigravity-quota.json');
      const codexText = JSON.stringify(makeCodexCache(FRESH_SNAPSHOT));
      const agySnapshot = { ...makeAgyCache(), error: null };
      const agyText = JSON.stringify(agySnapshot);
      await fs.writeFile(codexFile, codexText);
      await fs.writeFile(agyFile, agyText);
      const syncedBlocked = await syncOfficialAntigravityQuota(tmp, env, queryFn);
      assert.equal(syncedBlocked.status, 'ok');
      assert.equal(syncedBlocked.snapshotAt, OLD_SNAPSHOT);
      assert.deepEqual(syncedBlocked.buckets, agySnapshot.buckets);
      assert.match(syncedBlocked.error, /Windows Console Host/);

      for (const force of [false, true]) {
        const codex = await getCodexStatus({}, force, tmp, env, queryFn);
        assert.equal(codex.snapshotAt, FRESH_SNAPSHOT);
        assert.match(codex.liveError, /Windows Console Host/);
        const agy = await getAntigravityStatus({}, force, tmp, 300, undefined, 20, env, queryFn);
        assert.equal(agy.officialStatus, 'ok');
        assert.equal(agy.officialSnapshotAt, OLD_SNAPSHOT);
        assert.match(agy.officialError, /Windows Console Host/);
      }
      const manualSyncStatus = await getAntigravityStatus({}, false, tmp, 300, syncedBlocked, 20, env, queryFn);
      assert.equal(manualSyncStatus.officialStatus, 'ok');
      assert.equal(manualSyncStatus.officialSnapshotAt, OLD_SNAPSHOT);
      assert.match(manualSyncStatus.officialError, /Windows Console Host/);
      assert.equal(await fs.readFile(codexFile, 'utf8'), codexText);
      assert.equal(await fs.readFile(agyFile, 'utf8'), agyText);
      assert.deepEqual(await listProbeArtifacts(dataDir), []);
    } finally {
      await fs.rm(tmp, { recursive: true, force: true, maxRetries: 3 });
    }
  });
}

test('Windows HTTP routes keep caches and create no probe artifacts in non-isolated mode', { skip: !isWin }, async () => {
  const { tmpApp, dataDir } = await prepareTempServer();
  let child;
  try {
    const codexFile = path.join(dataDir, 'codex-quota.json');
    const agyFile = path.join(dataDir, 'antigravity-quota.json');
    const codexText = JSON.stringify(makeCodexCache(FRESH_SNAPSHOT), null, 2);
    const agyText = JSON.stringify(makeAgyCache(OLD_SNAPSHOT), null, 2);
    await fs.writeFile(codexFile, codexText, 'utf8');
    await fs.writeFile(agyFile, agyText, 'utf8');

    const started = await startServer(tmpApp, { AI_QUOTA_ISOLATED_DESKTOP: '0' });
    child = started.child;
    const { baseUrl } = started;

    const healthRes = await fetch(`${baseUrl}/api/health`);
    assert.equal(healthRes.status, 200);
    const healthBody = await healthRes.json();
    assert.equal(healthBody.ok, true);
    assert.equal(healthBody.app, 'ai-quota-monitor');

    for (const [method, route] of [
      ['GET', '/api/status'], ['POST', '/api/refresh'], ['POST', '/api/antigravity/sync-official'],
    ]) {
      const response = await fetch(baseUrl + route, { method });
      assert.equal(response.status, 200);
      const status = await response.json();
      assert.equal(status.antigravity.officialStatus, 'ok');
      assert.equal(status.antigravity.officialSnapshotAt, OLD_SNAPSHOT);
      assert.equal(status.codex.snapshotAt, FRESH_SNAPSHOT);
      assert.equal(await fs.readFile(codexFile, 'utf8'), codexText);
      assert.equal(await fs.readFile(agyFile, 'utf8'), agyText);
    }

    assert.deepEqual(await listProbeArtifacts(dataDir), []);
  } finally {
    if (child) await killChild(child);
    await fs.rm(tmpApp, { recursive: true, force: true, maxRetries: 3 });
  }
});

test(
  'server isolated Windows /api/window/pin returns pinned=false',
  { skip: !isWin },
  async () => {
    const { tmpApp, dataDir } = await prepareTempServer();
    let child;
    try {
      // Seed cache so isolated test /api/status read stays deterministic
      await fs.writeFile(
        path.join(dataDir, 'codex-quota.json'),
        JSON.stringify(makeCodexCache(FRESH_SNAPSHOT), null, 2),
        'utf8',
      );
      await fs.writeFile(
        path.join(dataDir, 'antigravity-quota.json'),
        JSON.stringify(makeAgyCache(Date.now() + 60_000), null, 2),
        'utf8',
      );

      const started = await startServer(tmpApp, ISOLATED_ENV);
      child = started.child;
      const { baseUrl } = started;

      const pinRes = await fetch(`${baseUrl}/api/window/pin`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ pinned: true }),
      });
      assert.equal(pinRes.status, 200);
      const pinBody = await pinRes.json();
      assert.deepEqual(pinBody, { ok: true, pinned: false, foundWindow: false });

      const statusRes = await fetch(`${baseUrl}/api/status`);
      assert.equal(statusRes.status, 200);
      const statusJson = await statusRes.json();
      assert.equal(statusJson.pinned, false);
      assert.deepEqual(await listProbeArtifacts(dataDir), []);
    } finally {
      if (child) await killChild(child);
      await fs.rm(tmpApp, { recursive: true, force: true, maxRetries: 3 });
    }
  },
);
