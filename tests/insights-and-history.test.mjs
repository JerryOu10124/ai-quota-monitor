import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { once } from 'node:events';
import fs from 'node:fs/promises';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { setTimeout as delay } from 'node:timers/promises';
import { getAntigravityStatus } from '../lib/antigravity.mjs';
import { getCodexStatus } from '../lib/codex.mjs';
import { getCodexBilling } from '../lib/codex-billing.mjs';
import { summarizeBilling } from '../lib/billing.mjs';
import { getDeepseekStatus, invalidateDeepseekCache } from '../lib/deepseek.mjs';
import { computeWindowPacing, readProjectCache, writeProjectCache } from '../lib/quota-pacing.mjs';

const HOUR = 3600_000;
const DAY = 24 * HOUR;
const NOW = new Date(2026, 11, 9, 12).getTime();
const isolatedOff = { AI_QUOTA_ISOLATED_DESKTOP: '0' };
const denyProbe = () => ({ stdout: '{"status":"not_conhost"}' });

async function workspace(t) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-insights-'));
  t.after(() => fs.rm(root, { recursive: true, force: true, maxRetries: 3 }));
  return root;
}

const jsonFile = async (file, value) => fs.writeFile(file, JSON.stringify(value));
const readJson = async file => JSON.parse(await fs.readFile(file, 'utf8'));

test('monthly multiple uses the full fee while overview prorates the comparison period', () => {
  const now = new Date(2026, 11, 21, 15, 41).getTime();
  const start = new Date(2026, 11, 20, 6, 23).getTime();
  const row = { model: 'test', input: 1, cached: 0, output: 0, savingsUsd: 0 };
  const rows = [{ ...row, time: start - DAY, costUsd: 221.73 }, { ...row, time: now, costUsd: 65.60 }];
  const bill = summarizeBilling(rows, 100, now, false, {
    periodStartMs: start, periodEndMs: now, periodDays: (now - start) / DAY,
  });
  assert.equal(bill.month.costUsd, 287.33);
  assert.equal(bill.month.roiMultiple, 2.87);
  assert.equal(bill.comparison.roiMultiple, 14.18);
  assert.equal(summarizeBilling(rows, 100, now + DAY).month.roiMultiple, 2.87);
  assert.equal(summarizeBilling(rows, null, now).month.roiMultiple, null);
});

test('Codex bills individual calls once, includes cached input once and separates calendar periods', async t => {
  const root = await workspace(t);
  const file = path.join(root, 'sessions', 'example.jsonl');
  await fs.mkdir(path.dirname(file));
  await fs.mkdir(path.join(root, 'archived_sessions'));
  const context = model => JSON.stringify({ type: 'turn_context', payload: { model } });
  const usage = (time, total) => JSON.stringify({
    timestamp: new Date(time).toISOString(), type: 'event_msg', payload: { type: 'token_count', info: {
      total_token_usage: { total_tokens: total },
      last_token_usage: { input_tokens: 100000, cached_input_tokens: 80000, output_tokens: 10000, reasoning_output_tokens: 2000 },
    } },
  });
  const first = [context('gpt-6.2-sol'), usage(NOW - 4 * DAY, 110000)].join('\n');
  await fs.writeFile(path.join(root, 'archived_sessions', 'copy.jsonl'), first);
  await fs.writeFile(file, [first, usage(NOW - DAY, 220000), usage(NOW - HOUR, 220000),
    usage(NOW, 330000), '{bad'].join('\n'));
  const ag = { periodStartMs: NOW - HOUR, periodEndMs: NOW, periodDays: 1 / 24 };
  const bill = await getCodexBilling(20, ag, NOW, root);
  assert.equal(bill.today.tokens, 110000);
  assert.equal(bill.today.costUsd, 0.148);
  assert.equal(bill.today.savingsUsd, 0.152);
  assert.equal(bill.month.cacheHitRatePct, 80);
  assert.equal(bill.week.tokens, 220000);
  assert.equal(bill.month.tokens, 330000);
  assert.equal(bill.daily.length, 7);
  assert.equal(bill.comparison.roiMultiple, 5.33);
  await fs.appendFile(file, '\n' + context('unknown-price') + '\n' + usage(NOW, 440000));
  const updated = await getCodexBilling(0, ag, NOW, root);
  assert.equal(updated.month.unpricedTokens, 110000);
  assert.equal(updated.month.costUsd, bill.month.costUsd);
  assert.equal(updated.models[1].costUsd, null);
  assert.equal(updated.month.roiMultiple, null);
});

test('project cache refuses external data and target junctions', async t => {
  const root = await workspace(t);
  const external = await workspace(t);
  const data = path.join(root, 'data');
  await jsonFile(path.join(external, 'history.json'), [1]);
  await fs.symlink(external, data, 'junction');
  assert.equal(writeProjectCache(root, 'history.json', [2]), false);
  assert.deepEqual(readProjectCache(root, 'history.json').records, []);
  assert.deepEqual(await readJson(path.join(external, 'history.json')), [1]);
  await fs.unlink(data);
  await fs.mkdir(data);
  await fs.symlink(external, path.join(data, 'history.json'), 'junction');
  assert.equal(writeProjectCache(root, 'history.json', [2]), false);
  assert.equal(writeProjectCache(root, '../history.json', [2]), false);
  assert.deepEqual(await fs.readdir(data), ['history.json']);
});

test('quota series keeps only the latest 24 valid active-cycle observations', () => {
  const start = NOW - HOUR;
  const measuredAt = start + 28;
  const times = Array.from({ length: 30 }, (_, i) => start + 29 - i);
  const pace = options => computeWindowPacing({
    remainingPercent: 50, now: NOW, cycleStartMs: start, resetsAt: NOW + HOUR,
    measuredAt, ...options,
  });
  const points = times.map(t => ({ t, pct: 32.456 }));
  points.push({ t: start - 1, pct: 100 }, { t: start + 6, pct: 103 }, { t: start + 7, pct: -6 },
    { t: NaN, pct: 50 }, { t: Infinity, pct: 50 }, { t: NOW + 2 * HOUR, pct: 50 });
  const { series } = pace({ series: points });
  assert.deepEqual(series.map(point => point.t), times.slice(1, 25).reverse());
  assert.deepEqual(series.slice(0, 3).map(point => point.pct), [32.5, 100, 0]);
  assert.deepEqual(pace({}).series, []);
  assert.deepEqual(pace({ series: points, resetsAt: null }).series, []);
  assert.deepEqual(pace({ series: points, isExpired: true }).series, []);
});

function checkpoint(t, primaryReset, used, secondaryReset, padding) {
  const window = (reset, minutes) => ({ resets_at: reset / 1000, used_percent: used, window_minutes: minutes });
  return JSON.stringify({
    type: 'event_msg', timestamp: new Date(t).toISOString(), padding,
    payload: { type: 'token_count', rate_limits: {
      primary: window(primaryReset, 300),
      ...(secondaryReset ? { secondary: window(secondaryReset, 10080) } : {}),
    } },
  });
}

async function codexFixture(t) {
  const root = await workspace(t);
  const sessions = path.join(root, '.codex', 'sessions');
  const archived = path.join(root, '.codex', 'archived_sessions');
  await fs.mkdir(sessions, { recursive: true });
  await fs.mkdir(archived);
  await fs.mkdir(path.join(root, 'data'));
  t.mock.method(os, 'homedir', () => root);
  t.mock.method(Date, 'now', () => NOW);
  const status = () => getCodexStatus({}, false, root, isolatedOff, denyProbe);
  return { root, sessions, archived, status };
}

test('Codex backfills both cycles, retains missing secondary, and resists stale snapshots', async t => {
  const { root, sessions, archived, status } = await codexFixture(t);
  const reset = NOW + 3 * HOUR;
  const prior = reset - 5 * HOUR;
  const weekly = NOW + DAY;
  const file = path.join(sessions, 'rollout.jsonl');
  const previous = checkpoint(prior - HOUR, prior, 95, weekly);
  const first = checkpoint(prior + 1000, reset, 20);
  const latest = checkpoint(NOW - 1000, reset, 40);
  await fs.writeFile(file, [
    previous, first, latest, checkpoint(NOW + 60_001, reset, 99),
    checkpoint(prior - 1000, reset, 99), checkpoint(NOW, reset, 99, null, 'x'.repeat(256 * 1024)),
  ].join('\n'));
  await fs.utimes(file, new Date(NOW), new Date(NOW));
  const cached = path.join(root, 'data', 'codex-quota.json');
  const live = { status: 'ok', snapshotAt: NOW - HOUR, primary: {
    windowMinutes: 300, remainingPercent: 72, resetsAt: reset,
  } };
  await jsonFile(cached, live);
  const [a, b] = await Promise.all([status(), status()]);
  assert.deepEqual(a, b);
  assert.equal(a.snapshotAt, NOW - 1000);
  assert.equal(a.secondary.remainingPercent, 5);
  assert.deepEqual(a.primary.pacing.series, [
    { t: prior + 1000, pct: 80 }, { t: NOW - HOUR, pct: 72 }, { t: NOW - 1000, pct: 60 },
  ]);
  const history = await readJson(path.join(root, 'data', 'codex-history.json'));
  assert.equal(history.length, 3);
  assert.deepEqual(history.find(row => row.id === 'primary' && row.resetTimeMs === prior).points,
    [{ t: prior - HOUR, pct: 5 }]);
  await fs.rename(file, path.join(archived, 'superseded.txt'));
  await jsonFile(cached, { ...live, snapshotAt: NOW + 61_000 });
  const later = await status();
  assert.equal(later.snapshotAt, NOW - 1000);
  assert.deepEqual(later.primary.pacing.series, a.primary.pacing.series);
});

test('Codex backfill reads the newest 40 files and spends at most 8 MiB', async t => {
  const { sessions, archived, status } = await codexFixture(t);
  const reset = NOW + HOUR;
  const old = path.join(archived, 'too-old.jsonl');
  const excluded = path.join(archived, 'excluded.jsonl');
  const newest = path.join(sessions, 'newest.jsonl');
  await fs.writeFile(old, checkpoint(NOW, reset, 99));
  await fs.utimes(old, new Date(NOW), new Date(NOW - 8 * DAY));
  await fs.writeFile(excluded, checkpoint(NOW, reset, 98));
  await fs.utimes(excluded, new Date(NOW), new Date(NOW - HOUR));
  for (let i = 0; i < 40; i++) {
    const filler = path.join(sessions, i + '.jsonl');
    await fs.writeFile(filler, '');
    await fs.utimes(filler, new Date(NOW), new Date(NOW - 5000));
  }
  assert.equal((await status()).status, 'no_data');
  await fs.writeFile(newest, checkpoint(NOW - 1, reset, 97) + '\n' +
    'x'.repeat(8 * 1024 * 1024) + '\n' + checkpoint(NOW - 2, reset, 20));
  await fs.utimes(newest, new Date(NOW), new Date(NOW - 1000));
  const open = fs.open;
  const opened = [];
  let bytes = 0;
  t.mock.method(fs, 'open', async (file, mode) => {
    const handle = await open(file, mode);
    opened.push(file);
    return {
      close: () => handle.close(),
      read: async (...args) => {
        const result = await handle.read(...args);
        bytes += result.bytesRead;
        return result;
      },
    };
  });
  assert.equal((await status()).primary.remainingPercent, 80);
  assert.equal(bytes, 8 * 1024 * 1024);
  assert.deepEqual(opened, [newest]);
  await status();
  assert.deepEqual(opened, [newest]);
});

test('Codex shares a backfill and reports status when directory I/O exceeds the deadline', { timeout: 5000 }, async t => {
  const { status } = await codexFixture(t);
  let rejectDirectory;
  const pending = new Promise((_, reject) => { rejectDirectory = reject; });
  const openDir = t.mock.method(fs, 'opendir', () => pending);
  try {
    const [a, b] = await Promise.all([status(), status()]);
    assert.equal(a.status, 'no_data');
    assert.deepEqual(a, b);
    assert.equal(openDir.mock.callCount(), 1);
  } finally {
    rejectDirectory(Object.assign(new Error('missing directory'), { code: 'ENOENT' }));
  }
});

const fingerprint = key => createHash('sha256').update(key).digest('hex').slice(0, 12);
const balanceReply = (...balances) => ({
  ok: true, json: async () => ({ is_available: true, balance_infos: balances.map(([currency, total_balance]) => ({
    currency, total_balance, granted_balance: 0, topped_up_balance: total_balance,
  })) }),
});

test('DeepSeek joins forced requests and invalidates stale credential commits', async t => {
  const root = await workspace(t);
  invalidateDeepseekCache();
  const waiting = new Map();
  const requests = [];
  t.mock.method(globalThis, 'fetch', (_url, { headers }) => new Promise(resolve => {
    requests.push(headers.Authorization);
    waiting.set(headers.Authorization, resolve);
  }));
  const status = (key, force = true) => getDeepseekStatus({ deepseekApiKey: key, deepseekPollSec: 300 }, force, root);
  const old = status('old-fixture-key');
  const joined = status('old-fixture-key');
  await Promise.resolve();
  assert.deepEqual(requests, ['Bearer old-fixture-key']);
  invalidateDeepseekCache();
  const current = status('new-fixture-key');
  await Promise.resolve();
  waiting.get('Bearer new-fixture-key')(balanceReply(['CNY', 30], ['USD', 7]));
  await current;
  waiting.get('Bearer old-fixture-key')(balanceReply(['CNY', 99]));
  assert.deepEqual((await old).insights.series, []);
  await joined;
  const file = path.join(root, 'data', 'deepseek-history.json');
  const saved = await fs.readFile(file, 'utf8');
  assert.deepEqual(Object.keys(JSON.parse(saved)).sort(), ['CNY', 'USD'].map(c => fingerprint('new-fixture-key') + ':' + c));
  assert.doesNotMatch(saved, /fixture-key|\*\*\*\*/);
  assert.equal((await status('new-fixture-key', false)).insights.series[0].balance, 30);
  assert.equal(requests.length, 2);
});

test('DeepSeek estimates burn only within a mature, fresh post-top-up currency segment', async t => {
  const root = await workspace(t);
  let now = NOW;
  let balances;
  t.mock.method(Date, 'now', () => now);
  t.mock.method(globalThis, 'fetch', async () => balanceReply(...balances));
  const check = async (offset, ...rows) => {
    now = NOW + offset;
    balances = rows;
    return (await getDeepseekStatus({ deepseekApiKey: 'burn-fixture-key' }, true, root)).insights;
  };
  await check(0, ['USD', 1000], ['CNY', 28]);
  const burn = await check(DAY, ['USD', 900], ['CNY', 24]);
  assert.equal(burn.dailyBurn, 4);
  assert.equal(burn.estimatedDaysLeft, 6);
  assert.equal(burn.sampleCount, 2);
  now = NOW + 9 * DAY;
  const stale = await getDeepseekStatus({
    deepseekApiKey: 'burn-fixture-key', deepseekPollSec: 30 * DAY / 1000,
  }, false, root);
  assert.equal(stale.insights.dailyBurn, null);
  assert.equal(stale.insights.sampleCount, 2);
  assert.equal((await check(2 * DAY, ['CNY', 40])).sampleCount, 1);
  const short = await check(2 * DAY + HOUR / 2, ['CNY', 39]);
  assert.equal(short.dailyBurn, null);
  assert.equal(short.estimatedDaysLeft, null);
  assert.equal(short.series.length, 4);
  const after = await check(2 * DAY + HOUR, ['CNY', 38]);
  assert.equal(after.dailyBurn, 48);
  assert.equal(after.estimatedDaysLeft, 1);
  const usd = await check(3 * DAY, ['USD', 700]);
  assert.deepEqual(usd.series.map(point => point.balance), [1000, 900, 700]);
  assert.equal(usd.dailyBurn, 100);
  assert.deepEqual(await check(4 * DAY), {
    currency: null, dailyBurn: null, estimatedDaysLeft: null, sampleCount: 0, series: [],
  });
});

test('Antigravity bills both pools over the Gemini interval and groups case-insensitive hosts', async t => {
  const root = await workspace(t);
  t.mock.method(os, 'homedir', () => root);
  t.mock.method(os, 'hostname', () => 'Desk');
  t.mock.method(Date, 'now', () => NOW);
  const transcript = path.join(root, '.gemini', 'antigravity', 'brain', 'fixture', '.system_generated', 'logs');
  const archives = path.join(root, 'archives');
  await fs.mkdir(transcript, { recursive: true });
  await fs.mkdir(archives);
  const log = path.join(transcript, 'transcript.jsonl');
  await jsonFile(log, {
    created_at: new Date(NOW - HOUR).toISOString(), model: 'gemini-neon',
    input_tokens: 1e6, cache_read_tokens: 2e6, output_tokens: 0,
  });
  await fs.utimes(log, new Date(NOW), new Date(NOW));
  const bucket = (t, model, input = 1e6, cache_read = 1e6) => {
    const d = new Date(t);
    const date = [d.getFullYear(), d.getMonth() + 1, d.getDate()].map(n => String(n).padStart(2, '0')).join('-');
    return { date, hour: d.getHours(), model, input, cache_read, steps: 2 };
  };
  const save = (name, machine, hourly_buckets) => jsonFile(path.join(archives, name + '.json'), {
    machine, conversations: { fixture: { hourly_buckets } },
  });
  await save('a', 'Laptop', [bucket(NOW - 3 * DAY, 'claude-opus-5-5'), bucket(NOW - 5 * DAY, 'claude', 1e8)]);
  await save('b', 'LAPTOP', [bucket(NOW - HOUR, 'unrecognized'),
    ...['flash', 'carbon', 'argon', 'another-unknown'].map(model => bucket(NOW - HOUR, model, 0, 0))]);
  await save('c', 'DESK', [bucket(NOW - HOUR, 'gemini-neon', 1e8)]);
  const weekly = (id, start) => ({ id, remainingPercent: 70, resetsAt: start + 7 * DAY });
  const official = { status: 'ok', snapshotAt: NOW, buckets: [
    weekly('gemini-weekly', NOW - 4 * DAY), weekly('3p-weekly', NOW - DAY),
  ] };
  const config = { dataDir: archives, mergeCrossDevice: true, subscriptionUsd: 30 };
  const result = await getAntigravityStatus(config, false, root, 0, official, 20, isolatedOff);
  const { insights } = result;
  assert.equal(result.billing.today.tokens, 5e6);
  assert.equal(result.billing.week.tokens, 5e6);
  assert.equal(result.billing.month.tokens, 108e6);
  assert.equal(result.billing.month.input, 108e6);
  assert.equal(result.billing.month.cached, 5e6);
  assert.equal(result.billing.month.costUsd, 412.15);
  assert.equal(result.billing.month.roiMultiple, 13.74);
  assert.equal(result.billing.models[0].model, 'claude');
  assert.equal(result.billing.comparison.costUsd, insights.totalCostUsd);
  assert.equal(insights.periodStartMs, NOW - 4 * DAY);
  assert.equal(insights.periodEndMs, NOW);
  assert.equal(insights.totalCostUsd, 11.95);
  assert.equal(insights.cacheSavingsUsd, 13.05);
  assert.equal(insights.cacheHitRatePct, 57.1);
  assert.equal(insights.periodSubscriptionUsd, 4);
  assert.equal(insights.roiMultiple, 2.99);
  assert.deepEqual(insights.machineBreakdown.map(({ machine, fullTokens, steps }) =>
    [machine.toLowerCase(), fullTokens, steps]), [['laptop', 4e6, 12], ['desk', 3e6, 1]]);
  assert.equal(insights.modelBreakdown.find(row => row.model === 'unrecognized').isFallbackRate, true);
  assert.equal(insights.modelBreakdown.find(row => row.model === 'gemini-neon').isFallbackRate, false);
  assert.deepEqual(insights.modelBreakdown.at(-1), {
    model: '其他', costUsd: 0, netTokens: 0, steps: 4, sharePct: 0, isFallbackRate: true,
  });
  assert.equal(insights.partialArchiveCoverage, false);
  const local = await getAntigravityStatus({ ...config, mergeCrossDevice: false, subscriptionUsd: 0 },
    false, root, 0, official, 20, isolatedOff);
  assert.equal(local.insights.partialArchiveCoverage, true);
  assert.equal(local.insights.roiMultiple, null);

  // Case-insensitive host deduplication sanity + empty dataDir + tiny subscription ROI division
  const emptyDirStatus = await getAntigravityStatus({ dataDir: '', mergeCrossDevice: true, subscriptionUsd: 0.1 },
    false, root, 0, { status: 'ok', snapshotAt: NOW, buckets: [weekly('gemini-weekly', NOW - 3600_000)] }, 20, isolatedOff);
  assert.equal(emptyDirStatus.insights.partialArchiveCoverage, true);
  assert.equal(typeof emptyDirStatus.insights.roiMultiple, 'number');

  // Corrupt archive triggers partialArchiveCoverage
  await fs.writeFile(path.join(archives, 'broken.json'), '{bad json');
  const brokenStatus = await getAntigravityStatus(config, false, root, 0, official, 20, isolatedOff);
  assert.equal(brokenStatus.insights.partialArchiveCoverage, true);
});

test('HTTP refresh routes force only their provider and config validates before saving', async t => {
  const root = await workspace(t);
  await fs.mkdir(path.join(root, 'lib'));
  const copy = name => fs.copyFile(new URL('../' + name, import.meta.url), path.join(root, name));
  await Promise.all([copy('server.mjs'), copy('lib/plans.mjs'), copy('config.example.json')]);
  await fs.writeFile(path.join(root, 'lib', 'codex-billing.mjs'), 'export const getCodexBilling = monthlyUsd => ({ monthlyUsd });');
  await fs.writeFile(path.join(root, 'lib', 'codex.mjs'), 'export const getCodexStatus = (_, force) => ({ force, planType: "prolite" });');
  await fs.writeFile(path.join(root, 'lib', 'antigravity.mjs'), [
    'export const getAntigravityStatus = ({ subscriptionUsd }, force) => ({ force, subscriptionUsd });',
    'export const syncOfficialAntigravityQuota = () => ({});',
  ].join('\n'));
  await fs.writeFile(path.join(root, 'lib', 'deepseek.mjs'), [
    'export const getDeepseekStatus = (_, force, appRoot) => ({ force, appRoot });',
    'export const invalidateDeepseekCache = () => {};',
    'export const resolveDeepseekKey = () => ({ key: "", keySource: "none" });',
  ].join('\n'));
  const socket = net.createServer().listen(0, '127.0.0.1');
  await once(socket, 'listening');
  const { port } = socket.address();
  await new Promise(resolve => socket.close(resolve));
  const fixtureConfig = path.join(root, 'config.json');
  await jsonFile(fixtureConfig, { port, hotkey: 'Broken', pillHoverOpenFlyout: 1, machineAliases: [], subscriptionUsd: -1 });
  const child = spawn(process.execPath, [path.join(root, 'server.mjs')], { windowsHide: true, stdio: 'ignore' });
  try {
    const base = 'http://127.0.0.1:' + port;
    for (let i = 0; ; i++) {
      try { if ((await fetch(base + '/api/health')).ok) break; } catch {}
      assert.ok(i < 100 && child.exitCode === null, 'test server starts');
      await delay(25);
    }
    const route = (url, body = {}, headers = {}) => fetch(base + url, {
      method: 'POST', headers, body: JSON.stringify(body),
    });
    for (const [endpoint, expected] of [
      ['/api/refresh/codex', [true, false, false]], ['/api/refresh/deepseek', [false, false, true]],
      ['/api/refresh', [true, true, true]],
    ]) {
      const response = await route(endpoint);
      assert.equal(response.status, 200);
      const body = await response.json();
      assert.deepEqual([body.codex.force, body.antigravity.force, body.deepseek.force], expected);
      assert.equal(body.deepseek.appRoot, root);
      assert.equal(body.config.hotkey, 'Ctrl+Alt+Q');
      assert.equal(body.config.pillHoverOpenFlyout, false);
      assert.equal(Object.hasOwn(body.config, 'machineAliases'), false);
      assert.equal(body.config.subscriptionUsd, 20);
      assert.equal(body.codex.planLabel, 'PRO 100');
      assert.equal(body.codex.billing.monthlyUsd, 100);
      assert.equal(body.config.codexAutoMonthly, true);
    }
    assert.equal((await route('/api/refresh/codex', [], {})).status, 400);
    assert.equal((await route('/api/refresh/deepseek', {}, { Origin: 'https://example.invalid' })).status, 403);
    const original = await fs.readFile(fixtureConfig, 'utf8');
    for (const invalid of [
      { hotkey: 'A' }, { hotkey: 'Ctrl+ctrl+Q' }, { hotkey: 'Ctrl+F13' },
      { hotkey: 'Ctrl+ı' }, { hotkey: 'Ctrl+ſhift+Q' },
      { hotkey: 'Ctrl+Alt+Win+Shift+A' }, { pillHoverOpenFlyout: 1 }, { subscriptionUsd: '20' },
      { subscriptionUsd: 10000.01 }, { subscriptionUsd: -1 }, { codexSubscriptionUsd: -1 },
      { codexAutoMonthly: 1 }, { antigravityAutoMonthly: 'false' },
    ]) assert.equal((await route('/api/config', invalid)).status, 400);
    assert.equal(await fs.readFile(fixtureConfig, 'utf8'), original);
    const response = await route('/api/config', {
      hotkey: 'cTrL+aLT+f12', pillHoverOpenFlyout: true, subscriptionUsd: 0,
    });
    assert.equal(response.status, 200);
    const body = await response.json();
    assert.equal(body.config.hotkey, 'Ctrl+Alt+F12');
    assert.equal(body.config.pillHoverOpenFlyout, true);
    assert.equal(body.config.subscriptionUsd, 0);
    assert.equal(body.antigravity.subscriptionUsd, 0);
    assert.equal(body.config.antigravityAutoMonthly, false);
    const manual = await (await route('/api/config', { codexSubscriptionUsd: 20 })).json();
    assert.equal(manual.config.codexAutoMonthly, false);
    assert.equal(manual.codex.billing.monthlyUsd, 20);
    const automatic = await (await route('/api/config', { codexAutoMonthly: true })).json();
    assert.equal(automatic.codex.billing.monthlyUsd, 100);
    assert.equal(automatic.config.antigravityAutoMonthly, false);
    assert.equal((await (await route('/api/config', { hotkey: '' })).json()).config.hotkey, '');
  } finally {
    if (child.exitCode === null) {
      const exited = once(child, 'exit');
      child.kill();
      await exited;
    }
  }
});

test('Round 2 fixes: Codex partial missing window recovery, 40x512KiB non-starvation backfill, and archive/cache boundary guards', async t => {
  // 1. Codex recovers missing active secondary window from codex-history.json even when snapshot already has primary
  const fx1 = await codexFixture(t);
  const reset5 = NOW + 3 * HOUR;
  const resetW = NOW + 5 * DAY;
  await jsonFile(path.join(fx1.root, 'data', 'codex-quota.json'), {
    status: 'ok',
    snapshotAt: NOW - 1000,
    primary: { windowMinutes: 300, remainingPercent: 88, resetsAt: reset5 },
  });
  await jsonFile(path.join(fx1.root, 'data', 'codex-history.json'), [
    { id: 'secondary', windowMinutes: 10080, resetTimeMs: resetW, lastAt: NOW - 2000, points: [{ t: NOW - 2000, pct: 54 }] },
  ]);
  const partialRes = await fx1.status();
  assert.equal(partialRes.status, 'ok');
  assert.equal(partialRes.primary.remainingPercent, 88);
  assert.equal(partialRes.secondary.remainingPercent, 54);

  // 2. Codex backfill reserves fair tail slices across all 40 non-empty 512 KiB uncached files (no tail starvation)
  const fx2 = await codexFixture(t);
  const pad = 'x'.repeat(512 * 1024);
  for (let i = 0; i < 40; i++) {
    const p = path.join(fx2.sessions, `s-${String(i).padStart(2, '0')}.jsonl`);
    // Only the oldest (40th) file contains the checkpoint at its tail
    const body = i === 39 ? (pad + '\n' + checkpoint(NOW - 500, NOW + HOUR, 35)) : (pad + '\n{}');
    await fs.writeFile(p, body);
    await fs.utimes(p, new Date(NOW), new Date(NOW - i * 1000));
  }
  const tailFound = await fx2.status();
  assert.equal(tailFound.status, 'ok');
  assert.equal(tailFound.primary.remainingPercent, 65);

  // 3. Antigravity ignores external symlink official cache and flags whitespace machine / invalid hourly bucket
  const root3 = await workspace(t);
  t.mock.method(os, 'homedir', () => root3);
  t.mock.method(os, 'hostname', () => 'BOX');
  t.mock.method(Date, 'now', () => NOW);
  const outsideDir = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-outside-'));
  t.after(() => fs.rm(outsideDir, { recursive: true, force: true }).catch(() => {}));
  const outsideCache = path.join(outsideDir, 'antigravity-quota.json');
  await jsonFile(outsideCache, {
    status: 'ok', snapshotAt: NOW, planTier: 'Ultra',
    buckets: [{ id: 'gemini-5h', window: '5h', label: 'Gemini 5h', remainingFraction: 0.75, resetsAt: NOW + HOUR }],
  });
  await fs.symlink(outsideDir, path.join(root3, 'data'), 'junction');
  const archives = path.join(root3, 'archives');
  await fs.mkdir(archives, { recursive: true });
  await jsonFile(path.join(archives, 'blank.json'), { machine: '   ', conversations: {} });
  await jsonFile(path.join(archives, 'bad-bucket.json'), {
    machine: 'REMOTE-1',
    conversations: { c1: { hourly_buckets: { bad: { date: '2026-99-99', hour: 0, input: 10 }, good: { date: '2026-12-09', hour: 11, model: 'gemini-3-flash', input: 1000, output: 100 } } } },
  });
  const agRes = await getAntigravityStatus({
    subscriptionUsd: 20,
    mergeCrossDevice: true,
    dataDir: archives,
  }, false, root3, 0, undefined, 20, isolatedOff);
  assert.notEqual(agRes.fiveHour?.quotaSource, 'official');
  assert.equal(agRes.insights.partialArchiveCoverage, true);
  assert.deepEqual(agRes.insights.machineBreakdown.map(m => m.machine), ['REMOTE-1']);
});
