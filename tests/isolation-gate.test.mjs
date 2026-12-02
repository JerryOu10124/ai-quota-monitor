import assert from 'node:assert/strict';
import { test } from 'node:test';
import fs from 'node:fs/promises';
import path from 'node:path';
import os from 'node:os';
import net from 'node:net';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

import {
  CONHOST_DELEGATION_GUID,
  CONSOLE_POLICY_KEYS,
  checkWindowsConHostDelegation,
  hasConHostPolicyConflict,
  parseConHostRegQuery,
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
const CONHOST_BLOCKED_ENV = {
  AI_QUOTA_ISOLATED_DESKTOP: '1',
  AI_QUOTA_CONHOST_VERIFIED: '0',
  AI_QUOTA_CONHOST_TEST_OVERRIDE: '',
};
const CONHOST_OUTPUT =
  'HKEY_CURRENT_USER\\Console\\%%Startup\r\n' +
  '    delegationconsole\treg_sz\t' + CONHOST_DELEGATION_GUID.toLowerCase() + '\r\n' +
  '    DelegationTerminal    REG_SZ    ' + CONHOST_DELEGATION_GUID + '  \r\n';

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

test('parseConHostRegQuery requires both exact REG_SZ delegation values', () => {
  assert.equal(parseConHostRegQuery(CONHOST_OUTPUT), true);
  for (const output of [
    null,
    '',
    CONHOST_OUTPUT.replace(/^.*DelegationTerminal.*$/im, ''),
    CONHOST_OUTPUT.replace(CONHOST_DELEGATION_GUID, '{E12CFF52-A866-4C77-9A90-F570A7AA2C6B}'),
    CONHOST_OUTPUT.replace('REG_SZ', 'REG_EXPAND_SZ'),
    CONHOST_OUTPUT + '    DelegationTerminal    REG_SZ    invalid\r\n',
  ]) {
    assert.equal(parseConHostRegQuery(output), false);
  }
});

test('hasConHostPolicyConflict flags non-ConHost policy values and non-REG_SZ kinds', () => {
  assert.equal(hasConHostPolicyConflict(''), false);
  assert.equal(hasConHostPolicyConflict('    OtherSetting    REG_SZ    1\r\n'), false);
  assert.equal(hasConHostPolicyConflict(CONHOST_OUTPUT), false);
  assert.equal(
    hasConHostPolicyConflict('    DelegationConsole    REG_SZ    ' + CONHOST_DELEGATION_GUID + '\r\n'),
    false,
  );
  assert.equal(
    hasConHostPolicyConflict('    DelegationTerminal    REG_SZ    {E12CFF52-A866-4C77-9A90-F570A7AA2C6B}\r\n'),
    true,
  );
  assert.equal(
    hasConHostPolicyConflict('    DelegationConsole    REG_EXPAND_SZ    ' + CONHOST_DELEGATION_GUID + '\r\n'),
    true,
  );
});

test('Windows ConHost recheck fails closed on registry drift, policy conflict, or query failure', { skip: !isWin }, async () => {
  assert.equal(checkWindowsConHostDelegationFromAntigravity, checkWindowsConHostDelegation);
  let startupStdout = CONHOST_OUTPUT;
  const policyReplies = new Map();
  const makeMissingErr = () => Object.assign(new Error('missing'), { code: 1 });
  const queryFn = async (exe, args, options) => {
    assert.equal(exe, 'reg.exe');
    assert.deepEqual(options, { windowsHide: true, timeout: 2000 });
    const key = args[1];
    if (key === 'HKCU\\Console\\%%Startup') return { stdout: startupStdout };
    if (CONSOLE_POLICY_KEYS.includes(key)) {
      const reply = policyReplies.get(key);
      if (reply instanceof Error) throw reply;
      if (typeof reply === 'string') return { stdout: reply };
      throw makeMissingErr();
    }
    throw new Error(`unexpected key: ${key}`);
  };
  const env = { AI_QUOTA_ISOLATED_DESKTOP: '1', AI_QUOTA_CONHOST_VERIFIED: '1' };
  assert.deepEqual(await checkWindowsConHostDelegation({ env, queryFn }), { ok: true });

  policyReplies.set(CONSOLE_POLICY_KEYS[0], '    DelegationTerminal    REG_SZ    {E12CFF52-A866-4C77-9A90-F570A7AA2C6B}\r\n');
  const policyConflict = await checkWindowsConHostDelegation({ env, queryFn, force: true });
  assert.equal(policyConflict.ok, false);
  assert.match(policyConflict.error, /Windows Console policy/);

  policyReplies.set(CONSOLE_POLICY_KEYS[0], '    DelegationConsole    REG_SZ    ' + CONHOST_DELEGATION_GUID + '\r\n');
  assert.deepEqual(await checkWindowsConHostDelegation({ env, queryFn, force: true }), { ok: true });

  policyReplies.set(CONSOLE_POLICY_KEYS[1], Object.assign(new Error('Access is denied.'), { code: 1, stderr: 'ERROR: Access is denied.' }));
  const deniedPolicy = await checkWindowsConHostDelegation({ env, queryFn, force: true });
  assert.equal(deniedPolicy.ok, false);

  policyReplies.clear();
  startupStdout = '';
  const drift = await checkWindowsConHostDelegation({ env, queryFn, force: true });
  assert.equal(drift.ok, false);
  assert.match(drift.error, /Windows Console Host/);
  const failure = await checkWindowsConHostDelegation({
    env, queryFn: () => { throw new Error('query failed'); },
  });
  assert.deepEqual(failure, drift);
});

test('ConHost denial blocks isolated Windows probes and preserves caches', { skip: !isWin }, async () => {
  const tmp = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-conhost-'));
  try {
    const dataDir = path.join(tmp, 'data');
    const marker = path.join(tmp, 'probe-invoked.txt');
    const binary = { exe: path.join(tmp, 'fake-probe.cmd'), isCmd: true };
    await fs.writeFile(binary.exe, '@echo off\r\necho invoked> "' + marker + '"\r\n');
    const env = CONHOST_BLOCKED_ENV;
    const live = await fetchLiveCodexRateLimits({ binary, proxy: {}, timeoutMs: 3000, env });
    assert.equal(live.ok, false);
    assert.match(live.error, /Windows Console Host/);
    await assert.rejects(fs.access(marker), { code: 'ENOENT' });

    const unavailable = await syncOfficialAntigravityQuota(tmp, env);
    assert.equal(unavailable.status, 'unavailable');
    assert.match(unavailable.error, /Windows Console Host/);
    for (const force of [false, true]) {
      const noCache = await getAntigravityStatus({}, force, tmp, 300, undefined, 20, env);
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
    assert.deepEqual(await syncOfficialAntigravityQuota(tmp, env), agySnapshot);

    for (const force of [false, true]) {
      const codex = await getCodexStatus({}, force, tmp, env);
      assert.equal(codex.snapshotAt, FRESH_SNAPSHOT);
      assert.match(codex.liveError, /Windows Console Host/);
      const agy = await getAntigravityStatus({}, force, tmp, 300, undefined, 20, env);
      assert.equal(agy.officialStatus, 'ok');
      assert.equal(agy.officialSnapshotAt, OLD_SNAPSHOT);
      assert.equal(agy.officialError, null);
    }
    assert.equal(await fs.readFile(codexFile, 'utf8'), codexText);
    assert.equal(await fs.readFile(agyFile, 'utf8'), agyText);
    assert.deepEqual(await listProbeArtifacts(dataDir), []);
  } finally {
    await fs.rm(tmp, { recursive: true, force: true, maxRetries: 3 });
  }
});

for (const [label, env] of [
  ['non-isolated', { AI_QUOTA_ISOLATED_DESKTOP: '0' }],
  ['without ConHost', CONHOST_BLOCKED_ENV],
]) {
  test('Windows HTTP routes keep caches and create no probe artifacts ' + label, { skip: !isWin }, async () => {
    const { tmpApp, dataDir } = await prepareTempServer();
    let child;
    try {
      const codexFile = path.join(dataDir, 'codex-quota.json');
      const agyFile = path.join(dataDir, 'antigravity-quota.json');
      const codexText = JSON.stringify(makeCodexCache(FRESH_SNAPSHOT), null, 2);
      const agyText = JSON.stringify(makeAgyCache(OLD_SNAPSHOT), null, 2);
      await fs.writeFile(codexFile, codexText, 'utf8');
      await fs.writeFile(agyFile, agyText, 'utf8');

      const started = await startServer(tmpApp, env);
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
        assert.equal(status.config.autoConfigureConHost, true);
        if (env === CONHOST_BLOCKED_ENV) assert.match(status.codex.liveError, /Windows Console Host/);
        assert.equal(await fs.readFile(codexFile, 'utf8'), codexText);
        assert.equal(await fs.readFile(agyFile, 'utf8'), agyText);
      }

      if (env === CONHOST_BLOCKED_ENV) {
        for (const [value, expected] of [['false', true], [false, false]]) {
          const response = await fetch(baseUrl + '/api/config', {
            method: 'POST',
            headers: { 'content-type': 'application/json' },
            body: JSON.stringify({ autoConfigureConHost: value }),
          });
          assert.equal(response.status, 200);
          assert.equal((await response.json()).config.autoConfigureConHost, expected);
          const stored = JSON.parse(await fs.readFile(path.join(tmpApp, 'config.json'), 'utf8'));
          assert.equal(stored.autoConfigureConHost ?? true, expected);
        }
      }
      assert.deepEqual(await listProbeArtifacts(dataDir), []);
    } finally {
      if (child) await killChild(child);
      await fs.rm(tmpApp, { recursive: true, force: true, maxRetries: 3 });
    }
  });
}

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

      const started = await startServer(tmpApp, {
        AI_QUOTA_ISOLATED_DESKTOP: '1', AI_QUOTA_CONHOST_TEST_OVERRIDE: 'allow',
      });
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
