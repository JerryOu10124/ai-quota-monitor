import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import fs from 'node:fs/promises';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { setTimeout as delay } from 'node:timers/promises';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';

import {
  findAgyBinary, getAntigravityStatus, normalizeOfficialQuota, normalizeWindowsEnv, syncOfficialAntigravityQuota, windowsProxy,
} from '../lib/antigravity.mjs';
import { cleanupRetiredAgyHelpers, isInstallConfirmedStopped } from '../bin/cli.mjs';

const isWin = process.platform === 'win32';
const exec = promisify(execFile);
const lib = fileURLToPath(new URL('../lib/', import.meta.url));
const ready = () => '{"status":"ok"}';

// agy 1.5.25 /quota JSON contract with account data omitted and quota values sanitized.
const fixture = {
  status: 'SUCCESS',
  command: {
    name: 'usage',
    data: {
      groups: [
        { buckets: [
          { id: 'gemini-5h', window: '5h', remaining_fraction: 0.88, reset_time: '2099-01-15T10:10:00Z' },
          { id: 'gemini-weekly', window: 'weekly', remaining_fraction: 0.93, reset_time: '2099-01-20T10:10:00Z' },
        ] },
        { buckets: [
          { id: '3p-5h', window: '5h', remaining_fraction: 1, reset_time: '1970-01-01T00:00:00Z' },
          { id: '3p-weekly', window: 'weekly', remaining_fraction: 1, reset_time: '1970-01-01T00:00:00Z' },
        ] },
      ],
    },
  },
};

test('normalizes quota buckets, ignores unknown IDs and retains the epoch-zero distinction', () => {
  const input = structuredClone(fixture);
  input.command.data.groups[1].buckets.push({ id: 'constructor' }, { id: 'future-quota' });
  const result = normalizeOfficialQuota(input, 'Google AI Pro');
  assert.equal(result.planTier, 'Google AI Pro');
  assert.deepEqual(result.buckets.map(({ id, remainingPercent, resetsAt, isExpired }) =>
    [id, remainingPercent, resetsAt, isExpired]), [
    ['gemini-5h', 88, Date.parse('2099-01-15T10:10:00Z'), false],
    ['gemini-weekly', 93, Date.parse('2099-01-20T10:10:00Z'), false],
    ['3p-5h', 100, null, true],
    ['3p-weekly', 100, null, false],
  ]);
  assert.equal(normalizeOfficialQuota({ ...input, plan_tier: 'Ultra' }, 'Pro').planTier, 'Ultra');
  assert.equal(normalizeOfficialQuota({ ...input, plan_tier: ' ' }, ' ').planTier, null);
  assert.equal(normalizeOfficialQuota(input).planTier, null);
});

test('disabled and standby windows without reset_time preserve exhausted official weekly quota', async t => {
  const root = await temp(t);
  t.mock.method(os, 'homedir', () => root);
  const input = structuredClone(fixture);
  const [gemini, third] = input.command.data.groups;
  Object.assign(gemini.buckets[0], { disabled: true });
  delete gemini.buckets[0].remaining_fraction;
  delete gemini.buckets[0].reset_time;
  delete third.buckets[0].reset_time;
  gemini.buckets[1].remaining_fraction = 0;
  gemini.buckets[1].reset_time = new Date(Date.now() + 3600000).toISOString();
  const snapshot = normalizeOfficialQuota(input);
  assert.equal(snapshot.buckets[0].remainingPercent, null);
  assert.equal(snapshot.buckets[2].resetsAt, null);
  const status = await getAntigravityStatus({}, false, root, 0, snapshot, 20,
    { ...process.env, AI_QUOTA_ISOLATED_DESKTOP: '0' });
  assert.equal(status.officialStale, false);
  assert.equal(status.fiveHour.officialDisabled, true);
  assert.equal(status.fiveHour.quotaSource, 'tokens');
  assert.deepEqual(status.activeWindows, ['weekly']);
  assert.deepEqual(status.thirdParty.activeWindows, ['fiveHour', 'weekly']);
  assert.equal(status.weekly.quotaSource, 'official');
  assert.equal(status.weekly.remainingPercent, 0);

  third.buckets[0].disabled = true;
  const thirdPartyWeeklyOnly = await getAntigravityStatus({}, false, root, 0,
    normalizeOfficialQuota(input), 20, { AI_QUOTA_ISOLATED_DESKTOP: '0' });
  assert.deepEqual(thirdPartyWeeklyOnly.thirdParty.activeWindows, ['weekly']);
  assert.equal(thirdPartyWeeklyOnly.thirdParty.fiveHour, null);
  assert.equal(thirdPartyWeeklyOnly.thirdParty.weekly.remainingPercent, 100);
});

test('expired Gemini quotas stay pending with local caps and resume independently after an official reset', async t => {
  const root = await temp(t);
  t.mock.method(os, 'homedir', () => root);
  const now = Date.now();
  t.mock.method(Date, 'now', () => now);
  const config = { weeklyCapUsd: 50, fiveHourCapUsd: 10 };
  const status = weekly => getAntigravityStatus(config, false, root, 0, {
    status: 'ok', snapshotAt: now, planTier: 'Pro',
    buckets: [
      { id: 'gemini-5h', remainingPercent: 62, resetsAt: now + 3600000 },
      { id: 'gemini-weekly', ...weekly },
    ],
  }, 20, { AI_QUOTA_ISOLATED_DESKTOP: '0' });
  const expired = await status({ remainingPercent: 4, resetsAt: now - 1000 });
  assert.equal(expired.weekly.isExpired, true);
  assert.equal(expired.weekly.remainingPercent, 4);
  assert.equal(expired.weekly.pacing.status, 'idle');
  assert.equal(expired.fiveHour.remainingPercent, 62);
  assert.equal(expired.officialStale, true);
  const refreshed = await status({ remainingPercent: 96, resetsAt: now + 6 * 86400000 });
  assert.equal(refreshed.weekly.remainingPercent, 96);
  assert.ok(!refreshed.weekly.isExpired);
  assert.equal(refreshed.officialStale, false);
  assert.equal(refreshed.noticeContext, expired.noticeContext);
});

test('omitted Gemini periods retain local estimation and absent third-party buckets are hidden', async t => {
  const root = await temp(t);
  t.mock.method(os, 'homedir', () => root);
  const env = { AI_QUOTA_ISOLATED_DESKTOP: '0' };
  const partial = structuredClone(fixture);
  partial.command.data.groups = [{ buckets: [partial.command.data.groups[0].buckets[0]] }];
  const status = await getAntigravityStatus({ weeklyCapUsd: 50 }, false, root, 0,
    normalizeOfficialQuota(partial), 20, env);
  assert.deepEqual(status.activeWindows, ['fiveHour', 'weekly']);
  assert.deepEqual(status.thirdParty.activeWindows, []);
  assert.equal(status.weekly.quotaSource, 'cap');
  assert.equal(status.officialStale, true);
  assert.equal(status.planTier, null);
  const offline = await getAntigravityStatus({}, false, root, 0, undefined, 20, env);
  assert.equal(offline.thirdParty.activeWindows, undefined);
});

test('official pacing starts fresh after a plan change or account switch with the same reset time', async t => {
  const root = await temp(t);
  t.mock.method(os, 'homedir', () => root);
  const env = { AI_QUOTA_ISOLATED_DESKTOP: '0' };
  const now = Date.now();
  const reset = new Date(now + 3600_000).toISOString();
  const statusFor = (tier, account, fraction, offset) => {
    const input = structuredClone(fixture);
    const bucket = input.command.data.groups[0].buckets[0];
    input.command.data.groups = [{ buckets: [{ ...bucket, reset_time: reset, remaining_fraction: fraction }] }];
    input.plan_tier = tier;
    input.account_email = account;
    const snapshot = normalizeOfficialQuota(input);
    return getAntigravityStatus({}, false, root, 0, { ...snapshot, snapshotAt: now + offset }, 20, env);
  };
  const alpha = 'alpha@example.test';
  const beta = 'beta@example.test';
  const first = await statusFor('Pro', alpha, 0.8, -5000);
  assert.equal(first.planTier, 'Pro');
  assert.equal(first.planLabel, 'PRO');
  assert.equal(first.billing.monthlyUsd, 19.99);
  assert.equal(first.insights.monthlySubscriptionUsd, 19.99);
  assert.deepEqual(first.fiveHour.pacing.series.map(point => point.pct), [80]);
  const continuing = await statusFor('Pro', alpha.toUpperCase(), 0.7, -4000);
  assert.equal(continuing.noticeContext, first.noticeContext);
  assert.deepEqual(continuing.fiveHour.pacing.series.map(point => point.pct), [80, 70]);
  const upgraded = await statusFor('Ultra', alpha, 0.9, -3000);
  assert.notEqual(upgraded.noticeContext, continuing.noticeContext);
  assert.equal(upgraded.planTier, 'Ultra');
  assert.equal(upgraded.billing.monthlyUsd, null);
  assert.equal(upgraded.insights.roiMultiple, null);
  assert.deepEqual(upgraded.fiveHour.pacing.series.map(point => point.pct), [90]);
  const switched = await statusFor('Ultra', beta, 0.6, -2000);
  assert.notEqual(switched.noticeContext, upgraded.noticeContext);
  assert.deepEqual(switched.fiveHour.pacing.series.map(point => point.pct), [60]);
  const returned = await statusFor('Pro', alpha, 0.5, -1000);
  assert.deepEqual(returned.fiveHour.pacing.series.map(point => point.pct), [50]);
  assert.doesNotMatch(JSON.stringify(returned), /@example\.test|accountFingerprint/);
  assert.doesNotMatch(await fs.readFile(path.join(root, 'data', 'quota-history.json'), 'utf8'), /@example\.test/);
});

test('rejects invalid quota payloads as a whole', () => {
  for (const input of [null, [], 'SUCCESS', new Date()]) assert.equal(normalizeOfficialQuota(input), null);
  const invalid = [
    ['status', input => { input.status = 'ERROR'; }],
    ['command', input => { input.command.name = 'quota'; }],
    ['groups missing', input => { delete input.command.data.groups; }],
    ['groups invalid', input => { input.command.data.groups = {}; }],
    ['group invalid', (_, groups) => { groups[0] = []; }],
    ['buckets missing', (_, groups) => { delete groups[0].buckets; }],
    ['buckets invalid', (_, groups) => { groups[0].buckets = {}; }],
    ['bucket invalid', (_, groups) => { groups[0].buckets.push(null); }],
    ['ID invalid', (_, groups) => { groups[0].buckets.push({ id: 1 }); }],
    ['duplicate', (_, groups, bucket) => { groups[1].buckets.push(bucket); }],
    ['window mismatch', (_, groups, bucket) => { bucket.window = 'weekly'; }],
    ['reset invalid', (_, groups, bucket) => { bucket.reset_time = 'invalid'; }],
    ['active reset missing', (_, groups, bucket) => { delete bucket.reset_time; }],
    ['reset type', (_, groups, bucket) => { bucket.reset_time = 0; }],
    ['zero recognized', (_, groups) => { groups.splice(0, groups.length, { buckets: [{ id: 'unknown' }] }); }],
    ...[-0.1, 1.1, NaN, Infinity, '0.5'].map(value => [
      'fraction ' + value, (_, groups, bucket) => { bucket.remaining_fraction = value; },
    ]),
  ];
  for (const [label, change] of invalid) {
    const input = structuredClone(fixture);
    const groups = input.command.data.groups;
    change(input, groups, groups[0].buckets[0]);
    assert.equal(normalizeOfficialQuota(input), null, label);
  }
});

async function temp(t) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-agy-'));
  t.after(() => fs.rm(root, { recursive: true, force: true, maxRetries: 5 }));
  return root;
}

test('finds only absolute Windows .exe candidates in priority order', { skip: !isWin }, async t => {
  const root = await temp(t);
  const first = path.join(root, 'first dir');
  const second = path.join(root, 'second');
  const local = path.join(root, 'local');
  const installed = path.join(local, 'agy', 'bin');
  for (const dir of [first, second, installed]) await fs.mkdir(dir, { recursive: true });
  await fs.writeFile(path.join(root, 'agy.exe'), '');
  await fs.writeFile(path.join(first, 'agy.cmd'), '');
  const driveRelative = path.parse(root).root.slice(0, 2) + '.';
  const rootRelative = root.slice(2);
  const env = normalizeWindowsEnv({ Path: ['"' + first + '"', second, '', '.', driveRelative, rootRelative].join(';'), LocalAppData: local });
  const cwd = process.cwd();
  process.chdir(root);
  try {
    assert.equal(findAgyBinary(env), null);
    const installedExe = path.join(installed, 'agy-real.exe');
    const real = path.join(second, 'agy-real.exe');
    const launcher = path.join(first, 'agy.exe');
    await fs.writeFile(real, '');
    assert.equal(findAgyBinary(env), real);
    await fs.writeFile(installedExe, '');
    assert.equal(findAgyBinary(env), installedExe);
    await fs.writeFile(path.join(second, 'agy.exe'), '');
    assert.equal(findAgyBinary(env), real);
    await fs.writeFile(launcher, '');
    assert.equal(findAgyBinary(env), launcher);
    await fs.mkdir(path.join(first, 'agy-real.exe'));
    assert.equal(findAgyBinary(env), launcher);
    await fs.rmdir(path.join(first, 'agy-real.exe'));
    await fs.writeFile(path.join(first, 'agy-real.exe'), '');
    assert.equal(findAgyBinary(env), path.join(first, 'agy-real.exe'));
  } finally {
    process.chdir(cwd);
  }
});

test('normalizes Windows environment keys and preserves explicit proxy and exclusions', async () => {
  const env = normalizeWindowsEnv({ PATH: 'old', Path: 'new', No_Proxy: 'internal', https_proxy: 'explicit' });
  assert.deepEqual(env, { PATH: 'new', NO_PROXY: 'internal', HTTPS_PROXY: 'explicit' });
  let calls = 0;
  const registry = (exe, args, options) => {
    ++calls;
    assert.equal(exe, 'reg.exe');
    assert.equal(options.env.NO_PROXY, 'internal');
    return { stdout: 'ProxyEnable REG_DWORD 0x1\r\nProxyServer REG_SZ http=proxy:80;https=secure:443\r\n' };
  };
  assert.deepEqual(await windowsProxy(env, 2000, registry), {});
  assert.equal(calls, 0);
  delete env.HTTPS_PROXY;
  const proxy = await windowsProxy(env, 2000, registry);
  assert.equal(calls, 1);
  assert.deepEqual({ ...env, ...proxy }, {
    PATH: 'new', NO_PROXY: 'internal', HTTP_PROXY: 'http://proxy:80', HTTPS_PROXY: 'http://secure:443',
  });
});

test('a missing Windows CLI leaves the capture directory uncreated', { skip: !isWin }, async t => {
  const root = await temp(t);
  const result = await syncOfficialAntigravityQuota(root, { AI_QUOTA_ISOLATED_DESKTOP: '1' }, ready, {
    binaryPath: path.join(root, 'missing.exe'),
  });
  assert.equal(result.status, 'unavailable');
  assert.match(result.error, /^NO_EXE/);
  assert.deepEqual(await fs.readdir(root), []);
});

const fakeSource = String.raw`
using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

public static class FakeAgy {
    [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int kind);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);

    public static int Main(string[] args) {
        string marker = Environment.GetEnvironmentVariable("AQM_TEST_MARKER");
        if (args.Length == 1 && args[0] == "descendant") {
            foreach (int kind in new[] { -10, -11, -12 }) CloseHandle(GetStdHandle(kind));
            File.WriteAllText(marker + ".tmp", Process.GetCurrentProcess().Id.ToString());
            File.Move(marker + ".tmp", marker + ".child");
            Thread.Sleep(20000);
            return 0;
        }
        File.WriteAllText(marker, Process.GetCurrentProcess().Id.ToString());
        if (args.Length != 6 || args[0] != "--log-file" || args[2] != "-p" ||
            args[3] != "/quota" || args[4] != "--output-format" || args[5] != "json" ||
            args[1] != Path.Combine(Environment.CurrentDirectory, "agy.log") || Console.Read() != -1) return 2;
        var child = Process.Start(new ProcessStartInfo {
            FileName = Process.GetCurrentProcess().MainModule.FileName,
            Arguments = "descendant", UseShellExecute = false, CreateNoWindow = true
        });
        for (int i = 0; !File.Exists(marker + ".child") && i < 200; i++) Thread.Sleep(10);
        if (child.HasExited || !File.Exists(marker + ".child")) return 3;
        Console.Error.Write(new string('e', 131072));
        string mode = Environment.GetEnvironmentVariable("AQM_TEST_MODE");
        if (mode == "invalid") Console.Write("private raw CLI output");
        else if (mode == "overflow") Console.Write(new string('x', 300000));
        else if (mode != "hung") Console.Write(Environment.GetEnvironmentVariable("AQM_TEST_JSON"));
        if (mode == "hung" || mode == "overflow") Thread.Sleep(20000);
        return 0;
    }
}
`;

test('Windows helper checks delegation, bounds capture and reaps the whole Job', { skip: !isWin }, async t => {
  const root = await temp(t);
  const binaryPath = path.join(root, 'fake agy.exe');
  const checkConHostScript = path.join(root, 'check.ps1');
  const marker = path.join(root, 'launch');
  const data = path.join(root, 'data');
  const cache = path.join(data, 'antigravity-quota.json');
  const env = { ...process.env, AI_QUOTA_ISOLATED_DESKTOP: '1', HTTPS_PROXY: 'http://localhost:9',
    AQM_TEST_MARKER: marker, AQM_TEST_JSON: JSON.stringify(fixture) };
  await fs.mkdir(data);
  await fs.writeFile(path.join(root, 'fake.cs'), fakeSource);
  await exec('powershell.exe', ['-NoProfile', '-NonInteractive', '-Command',
    "Add-Type -TypeDefinition (Get-Content -Raw fake.cs) -OutputAssembly 'fake agy.exe' -OutputType ConsoleApplication"],
  { cwd: root, windowsHide: true, timeout: 10_000 });
  const check = async status => fs.writeFile(checkConHostScript, "'{\"status\":\"" + status + "\"}'\n");
  const sync = (mode, options = {}, query = ready) => syncOfficialAntigravityQuota(root,
    { ...env, AQM_TEST_MODE: mode }, query, { binaryPath, checkConHostScript, ...options });
  const noLaunch = async () => assert.rejects(fs.stat(marker), { code: 'ENOENT' });
  const noCaptureDirs = async () => {
    assert.deepEqual((await fs.readdir(data)).filter(name => name.startsWith('tmp-capture-')), []);
  };
  async function deadTree() {
    for (const file of [marker, marker + '.child']) {
      const pid = Number(await fs.readFile(file, 'utf8'));
      assert.ok(pid > 0);
      assert.throws(() => process.kill(pid, 0), { code: 'ESRCH' });
      await fs.unlink(file);
    }
  }
  const old = JSON.stringify(normalizeOfficialQuota(fixture, 'Initial tier'));
  await fs.writeFile(cache, old);
  for (const [status, error] of [['not_conhost', /Windows Console Host/], ['policy_conflict', /policy/]]) {
    await t.test('helper denies ' + status, async () => {
      await check(status);
      assert.match((await sync('normal')).error, error);
      await noLaunch();
      assert.equal(await fs.readFile(cache, 'utf8'), old);
      await noCaptureDirs();
    });
  }
  await check('ok');

  await t.test('normal exit reaps the stdio-closed descendant before returning stdout', async () => {
    const dir = await fs.mkdtemp(path.join(data, 'tmp-capture-'));
    const stdoutFile = path.join(dir, 'stdout');
    const result = await exec('powershell.exe', [
      '-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass',
      '-File', path.join(lib, 'run-agy.ps1'), '-ExePath', binaryPath, '-LogFile', path.join(dir, 'agy.log'),
      '-WorkDir', dir, '-StdoutFile', stdoutFile, '-DllPath', path.join(data, 'agy-job-test.dll'),
      '-SourceFile', path.join(lib, 'job-exec.cs'), '-DeadlineUtcMs', String(Date.now() + 12_000),
      '-CheckConHostScript', checkConHostScript,
    ], { env, windowsHide: true, timeout: 13_000 });
    assert.equal(result.stdout.trim(), 'OK');
    await deadTree();
    assert.deepEqual(JSON.parse(await fs.readFile(stdoutFile, 'utf8')), fixture);
    await fs.rm(dir, { recursive: true });
  });

  await t.test('budget includes slow preflight and avoids a helper spawn below 3500 ms', async () => {
    const start = Date.now();
    const noSpawn = path.join(root, 'helper-launched');
    await fs.writeFile(checkConHostScript, "Set-Content -LiteralPath '" + noSpawn + "' -Value launched\n'{\"status\":\"ok\"}'");
    let checks = 0;
    const result = await sync('hung', { budgetMs: 4300 }, async () => {
      if (++checks === 1) await delay(1500);
      return ready();
    });
    assert.match(result.error, /^TIMEOUT/);
    assert.equal(checks, 2);
    assert.ok(Date.now() - start < 4300);
    await assert.rejects(fs.stat(noSpawn), { code: 'ENOENT' });
    await noLaunch();
    await noCaptureDirs();
    await check('ok');
  });

  for (const [mode, expected, budgetMs] of [
    ['hung', /^TIMEOUT/, 7500], ['overflow', /^OVERFLOW$/, 15_000], ['invalid', /invalid official quota JSON/, 12_000],
  ]) {
    await t.test(mode + ' reaps both processes, protects cache and keeps CLI text private', async () => {
      const start = Date.now();
      const result = await sync(mode, { budgetMs }, mode === 'hung' ? async () => {
        await delay(750);
        return ready();
      } : ready);
      assert.equal(result.status, 'error');
      assert.match(result.error, expected);
      assert.doesNotMatch(result.error, /private raw|eeee/);
      assert.ok(Date.now() - start < (mode === 'overflow' ? 9500 : budgetMs + 1000));
      await deadTree();
      assert.equal(await fs.readFile(cache, 'utf8'), old);
      await noCaptureDirs();
    });
  }

  await t.test('keeps only the current official tier at commit and cleans failed writes', async () => {
    const readyScript = "'{\"status\":\"ok\"}'";
    await fs.writeFile(checkConHostScript, '[IO.File]::WriteAllText($env:AQM_TEST_CACHE, $env:AQM_TEST_UPDATED_CACHE)\n' + readyScript);
    const result = await syncOfficialAntigravityQuota(root, {
      ...env, AQM_TEST_MODE: 'normal', AQM_TEST_CACHE: cache,
      AQM_TEST_UPDATED_CACHE: JSON.stringify(normalizeOfficialQuota(fixture, 'Latest tier')),
    }, ready, { binaryPath, checkConHostScript });
    await check('ok');
    assert.equal(result.planTier, null);
    assert.equal(JSON.parse(await fs.readFile(cache, 'utf8')).planTier, null);
    await deadTree();

    await fs.writeFile(cache, JSON.stringify({ ...result, planTier: ' ' }));
    assert.equal((await sync('normal')).planTier, null);
    await deadTree();
    await fs.unlink(cache);
    await fs.mkdir(cache);
    assert.equal((await sync('normal')).status, 'error');
    await deadTree();
    assert.ok((await fs.stat(cache)).isDirectory());
    assert.ok((await fs.readdir(data)).every(name => !name.endsWith('.tmp')));
    await noCaptureDirs();
  });
});

test('installer cleans only retired helpers when the install is confirmed stopped', async t => {
  const root = await temp(t);
  let health;
  const server = http.createServer((req, res) => {
    if (req.url === '/api/health') res.end(JSON.stringify(health));
    else res.writeHead(404).end();
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(() => { server.close(); server.closeAllConnections(); });
  const port = server.address().port;
  const config = JSON.stringify({ port });
  const retired = ['lib/capture-agy.ps1', 'lib/conpty-capture.cs', 'data/agy-conpty-deadbeef.dll'];
  const kept = ['data/antigravity-quota.json', 'data/codex-quota.json', 'data/quota-history.json',
    'data/unrelated.dll', 'data/agy-job-keep.dll'];
  for (const dir of ['lib', 'data']) await fs.mkdir(path.join(root, dir));
  for (const file of [...retired, ...kept]) await fs.writeFile(path.join(root, file), file);
  await fs.writeFile(path.join(root, 'config.json'), config);
  const messages = [];
  const options = { mutexAbsent: () => true, log: message => messages.push(message) };

  health = { app: 'ai-quota-monitor', appRoot: root };
  assert.equal(await isInstallConfirmedStopped(root, options), false);
  await cleanupRetiredAgyHelpers(root, options);
  assert.match(messages.pop(), /restart the tray/i);
  health = { app: 'other', appRoot: path.dirname(root) };
  assert.equal(await isInstallConfirmedStopped(root, options), false);
  if (isWin) {
    health = { app: 'ai-quota-monitor', appRoot: path.dirname(root) };
    await cleanupRetiredAgyHelpers(root, { ...options, mutexAbsent: () => false });
    assert.match(messages.pop(), /restart the tray/i);
  }
  for (const file of retired) assert.equal(await fs.readFile(path.join(root, file), 'utf8'), file);
  health = { app: 'ai-quota-monitor', appRoot: path.dirname(root) };
  assert.equal(await isInstallConfirmedStopped(root, options), true);
  await new Promise(resolve => server.close(resolve));
  assert.equal(await isInstallConfirmedStopped(root, options), true);
  await cleanupRetiredAgyHelpers(root, options);
  assert.match(messages.pop(), /Removed 3 retired/);
  for (const file of retired) await assert.rejects(fs.stat(path.join(root, file)), { code: 'ENOENT' });
  for (const file of kept) assert.equal(await fs.readFile(path.join(root, file), 'utf8'), file);
  assert.equal(await fs.readFile(path.join(root, 'config.json'), 'utf8'), config);
});
