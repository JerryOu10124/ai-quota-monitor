import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import path from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import {
  buildAppServerSpawn,
  fetchLiveCodexRateLimits,
  isDisablePluginsUnsupportedError,
} from '../lib/codex.mjs';

async function withTemp(run) {
  const prefix = fileURLToPath(new URL('./tmp-codex-args-', import.meta.url));
  const root = await fs.mkdtemp(prefix);
  try {
    await run(root);
  } finally {
    await fs.rm(root, { recursive: true, force: true });
  }
}

async function createCodexShim(root, name, initialMode) {
  const modeFile = path.join(root, `${name}.mode.txt`);
  const callsFile = path.join(root, `${name}.calls.jsonl`);
  const workerFile = path.join(root, `${name}.worker.cjs`);
  const cmdFile = path.join(root, `${name}.cmd`);

  await fs.writeFile(modeFile, initialMode, 'utf8');
  await fs.writeFile(workerFile, `
const fs = require('node:fs');
const readline = require('node:readline');
const [modeFile, callsFile, ...args] = process.argv.slice(2);
const mode = fs.readFileSync(modeFile, 'utf8').trim();
fs.appendFileSync(callsFile, JSON.stringify(args) + '\\n');
const hasDisable = args.includes('--disable');

if (mode === 'early_exit') {
  process.exit(0);
}
if (mode === 'generic_fail') {
  process.stderr.write('authentication required\\n');
  process.exit(1);
}
if (mode === 'legacy_reject' && hasDisable) {
  process.stderr.write("error: unexpected argument '--disable' found\\n");
  process.exit(2);
}

const rl = readline.createInterface({ input: process.stdin, crlfDelay: Infinity });
rl.on('line', line => {
  if (!line.trim()) return;
  let msg;
  try { msg = JSON.parse(line); } catch { return; }
  if (msg.id === 1) {
    process.stdout.write(JSON.stringify({ jsonrpc: '2.0', id: 1, result: {} }) + '\\n');
  } else if (msg.id === 2) {
    process.stdout.write(JSON.stringify({
      jsonrpc: '2.0',
      id: 2,
      result: {
        rateLimits: {
          planType: 'plus',
          primary: { windowDurationMins: 300, usedPercent: 12, resetsAt: 2000000000 },
          secondary: { windowDurationMins: 10080, usedPercent: 40, resetsAt: 2000100000 },
        },
      },
    }) + '\\n');
  }
});
`, 'utf8');

  await fs.writeFile(
    cmdFile,
    `@echo off\r\n"${process.execPath}" "${workerFile}" "${modeFile}" "${callsFile}" %*\r\n`,
    'utf8',
  );

  return {
    binary: { exe: cmdFile, isCmd: true },
    setMode: mode => fs.writeFile(modeFile, mode, 'utf8'),
    readCalls: async () => {
      const text = await fs.readFile(callsFile, 'utf8').catch(() => '');
      return text.trim().split('\n').filter(Boolean).map(line => JSON.parse(line));
    },
  };
}

test('isDisablePluginsUnsupportedError matches explicit CLI rejections only', () => {
  assert.equal(isDisablePluginsUnsupportedError('Unknown feature flag: plugins'), true);
  assert.equal(isDisablePluginsUnsupportedError("error: unexpected argument '--disable' found"), true);
  assert.equal(
    isDisablePluginsUnsupportedError("error: Found argument '--disable' which wasn't expected, or isn't valid"),
    true,
  );
  assert.equal(isDisablePluginsUnsupportedError(''), false);
  assert.equal(isDisablePluginsUnsupportedError('authentication required'), false);
  assert.equal(isDisablePluginsUnsupportedError('network timeout connecting to plugins registry'), false);
});

test('buildAppServerSpawn preserves exe and cmd invocation shapes', () => {
  assert.deepEqual(
    buildAppServerSpawn({ exe: 'C:\\tools\\codex.exe', isCmd: false }, true),
    { cmd: 'C:\\tools\\codex.exe', args: ['app-server', '--disable', 'plugins'] },
  );
  assert.deepEqual(
    buildAppServerSpawn({ exe: 'C:\\tools\\codex.exe', isCmd: false }, false),
    { cmd: 'C:\\tools\\codex.exe', args: ['app-server'] },
  );

  const cmdWithFlag = buildAppServerSpawn({ exe: 'C:\\npm\\codex.cmd', isCmd: true }, true);
  assert.deepEqual(cmdWithFlag.args, ['/d', '/c', 'C:\\npm\\codex.cmd', 'app-server', '--disable', 'plugins']);

  const cmdPlain = buildAppServerSpawn({ exe: 'C:\\npm\\codex.cmd', isCmd: true }, false);
  assert.deepEqual(cmdPlain.args, ['/d', '/c', 'C:\\npm\\codex.cmd', 'app-server']);
});

const allowConHostQuery = async () => ({ stdout: '{"status":"ok"}' });

test('fetchLiveCodexRateLimits prefers --disable plugins on modern binaries', async () => {
  await withTemp(async root => {
    const shim = await createCodexShim(root, 'modern', 'modern');
    const env = { ...process.env, AI_QUOTA_ISOLATED_DESKTOP: '1' };
    const res = await fetchLiveCodexRateLimits({
      binary: shim.binary, proxy: {}, timeoutMs: 5000, env, queryFn: allowConHostQuery,
    });
    assert.equal(res.ok, true);
    assert.equal(res.snapshot.primary.remainingPercent, 88);
    assert.deepEqual(await shim.readCalls(), [['app-server', '--disable', 'plugins']]);
  });
});

test('fetchLiveCodexRateLimits falls back once on unsupported flag, caches by mtime, and re-probes after upgrade', async () => {
  await withTemp(async root => {
    const shim = await createCodexShim(root, 'legacy', 'legacy_reject');
    const env = { ...process.env, AI_QUOTA_ISOLATED_DESKTOP: '1' };

    const first = await fetchLiveCodexRateLimits({
      binary: shim.binary, proxy: {}, timeoutMs: 5000, env, queryFn: allowConHostQuery,
    });
    assert.equal(first.ok, true);
    assert.deepEqual(await shim.readCalls(), [
      ['app-server', '--disable', 'plugins'],
      ['app-server'],
    ]);

    const second = await fetchLiveCodexRateLimits({
      binary: shim.binary, proxy: {}, timeoutMs: 5000, env, queryFn: allowConHostQuery,
    });
    assert.equal(second.ok, true);
    assert.deepEqual(await shim.readCalls(), [
      ['app-server', '--disable', 'plugins'],
      ['app-server'],
      ['app-server'],
    ]);

    // Simulate binary upgrade by bumping mtime and switching shim behavior
    await shim.setMode('modern');
    const stat = await fs.stat(shim.binary.exe);
    const bumped = new Date(stat.mtimeMs + 5000);
    await fs.utimes(shim.binary.exe, bumped, bumped);

    const third = await fetchLiveCodexRateLimits({
      binary: shim.binary, proxy: {}, timeoutMs: 5000, env, queryFn: allowConHostQuery,
    });
    assert.equal(third.ok, true);
    assert.deepEqual(await shim.readCalls(), [
      ['app-server', '--disable', 'plugins'],
      ['app-server'],
      ['app-server'],
      ['app-server', '--disable', 'plugins'],
    ]);
  });
});

test('fetchLiveCodexRateLimits does not retry generic errors and handles early exit without EPIPE', async () => {
  await withTemp(async root => {
    const env = { ...process.env, AI_QUOTA_ISOLATED_DESKTOP: '1' };
    const generic = await createCodexShim(root, 'generic', 'generic_fail');
    const genericRes = await fetchLiveCodexRateLimits({
      binary: generic.binary, proxy: {}, timeoutMs: 5000, env, queryFn: allowConHostQuery,
    });
    assert.equal(genericRes.ok, false);
    assert.deepEqual(await generic.readCalls(), [['app-server', '--disable', 'plugins']]);

    const early = await createCodexShim(root, 'early', 'early_exit');
    const earlyRes = await fetchLiveCodexRateLimits({
      binary: early.binary, proxy: {}, timeoutMs: 5000, env, queryFn: allowConHostQuery,
    });
    assert.equal(earlyRes.ok, false);
  });
});
