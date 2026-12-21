import assert from 'node:assert/strict';
import fsSync from 'node:fs';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { getAntigravityStatus } from '../lib/antigravity.mjs';
import { getCodexStatus, resetCardExpiries } from '../lib/codex.mjs';
import {
  computeWindowPacing, observeAntigravityPools, poolKeyForBucket, poolKeyForModel,
} from '../lib/quota-pacing.mjs';

const HOUR = 3600_000;
const WEEK = 168 * HOUR;
const NOW = Date.UTC(2026, 10, 28, 6, 30);

test('reset cards distinguish unknown, empty and available, excluding expired and used cards', () => {
  const card = { status: 'available', resetType: 'codexRateLimits', expiresAt: NOW / 1000 };
  assert.equal(resetCardExpiries(null, NOW), null);
  assert.equal(resetCardExpiries({ availableCount: 1, credits: [] }, NOW), null);
  assert.deepEqual(resetCardExpiries({ availableCount: 0, credits: [] }, NOW), []);
  assert.deepEqual(resetCardExpiries({ availableCount: 3, credits: [
    { ...card, expiresAt: card.expiresAt + 2 }, card, { ...card, status: 'used', expiresAt: card.expiresAt + 3 },
    { ...card, expiresAt: card.expiresAt + 1 },
  ] }, NOW), [NOW + 1000, NOW + 2000]);
});
const RESET = NOW + 3 * HOUR;
const ID = 'gemini-5h';
const historyPath = root => path.join(root, 'data', 'quota-history.json');

async function withTemp(run) {
  const prefix = fileURLToPath(new URL('./tmp-quota-pacing-', import.meta.url));
  const root = await fs.mkdtemp(prefix);
  try {
    await run(root);
  } finally {
    await fs.rm(root, { recursive: true, force: true });
  }
}

function closeTo(actual, expected) {
  assert.ok(Math.abs(actual - expected) < 1e-8, `${actual} ≈ ${expected}`);
}

function sample(appRoot, remainingPercent, now, events, bucket = {}, snapshotAt = null) {
  return observeAntigravityPools({
    appRoot, buckets: [{ id: ID, resetsAt: RESET, remainingPercent, ...bucket }],
    now, snapshotAt, events, modelRatesFn: () => [1, 1, 1],
  }).get(ID);
}

function event(ts, steps, input, model = 'gemini') {
  return { ts, model, steps, input, cacheRead: 0, output: 0 };
}

test('classifies models and quota bucket IDs', () => {
  for (const model of ['Claude Sonnet 5.5', 'claude-opus-5-5', 'GPT-5']) {
    assert.equal(poolKeyForModel(model), '3p');
  }
  assert.equal(poolKeyForModel('gemini-flash'), 'gemini');
  assert.equal(poolKeyForModel(), 'gemini');
  assert.equal(poolKeyForBucket('3P-weekly'), '3p');
  assert.equal(poolKeyForBucket('gemini-5h'), 'gemini');
  assert.equal(poolKeyForBucket('other-3p'), 'gemini');
  assert.equal(poolKeyForBucket(), 'gemini');
});

test('pacing status and strict ETA boundary', () => {
  const pace = options => computeWindowPacing({
    now: NOW, resetsAt: RESET, windowMs: 5 * HOUR, remainingPercent: 99.5, ...options,
  });
  assert.deepEqual(pace({ remainingPercent: null }), {
    status: 'idle', burnRatePctPerHour: null, etaMs: null, willExhaustBeforeReset: false,
    cycleStartMs: NOW - 2 * HOUR, estimatedCapUsd: null, estimatedRemainingUsd: null,
    estimatedCapTokens: null, estimatedRemainingTokens: null, confidence: 'unknown',
    observedRequests: 0, observedCostUsd: 0, hasRemoteGap: false, series: [],
  });
  for (const options of [
    { isExpired: true }, { remainingPercent: NaN }, { resetsAt: Infinity }, { resetsAt: NOW },
  ]) assert.equal(pace(options).status, 'idle');

  assert.equal(pace().status, 'safe');
  assert.equal(pace().burnRatePctPerHour, null);
  const atReset = pace({ remainingPercent: 60 });
  assert.equal(atReset.burnRatePctPerHour, 20);
  assert.equal(atReset.etaMs, RESET);
  assert.equal(atReset.willExhaustBeforeReset, false);
  assert.equal(atReset.status, 'safe');
  const weeklyMidpoint = pace({ remainingPercent: 50, resetsAt: NOW + WEEK / 2, windowMs: WEEK });
  assert.equal(weeklyMidpoint.burnRatePctPerHour, 0.6);
  assert.equal(weeklyMidpoint.etaMs, NOW + WEEK / 2);
  assert.equal(weeklyMidpoint.willExhaustBeforeReset, false);
  assert.equal(pace({ remainingPercent: 60, warnPct: 60 }).status, 'warn');
  const before = pace({ remainingPercent: 59.9 });
  assert.equal(before.willExhaustBeforeReset, true);
  assert.equal(before.status, 'warn');
  assert.equal(pace({ remainingPercent: 40 }).status, 'danger');
  const half = { cycleStartMs: NOW - HOUR, resetsAt: NOW + 2 * HOUR };
  assert.equal(pace({ ...half, remainingPercent: 50 }).status, 'danger');
  assert.equal(pace({ ...half, remainingPercent: 50.1 }).status, 'warn');
  assert.equal(pace({ remainingPercent: 10, cycleStartMs: NOW - WEEK }).status, 'danger');
  const empty = pace({ remainingPercent: -1, cycleStartMs: NOW });
  assert.equal(empty.status, 'exhausted');
  assert.equal(empty.burnRatePctPerHour, 1200);
  assert.equal(empty.etaMs, NOW);
  assert.equal(empty.willExhaustBeforeReset, true);
});

test('official pacing stays at the snapshot and polling does not rewrite its history', async t => {
  await withTemp(async root => {
    const first = event(NOW, 8, 80_000);
    const snapshot = sample(root, 50, NOW, [first], {}, NOW);
    const history = await fs.readFile(historyPath(root), 'utf8');
    const [record] = JSON.parse(history);
    assert.equal(record.lastAt, NOW);
    assert.equal(record.lastSnapshotAt, NOW);
    assert.equal(record.points[0].atMs, NOW);
    const rename = t.mock.method(fsSync, 'renameSync');
    const later = NOW + 60_000;
    const events = [first, event(later, 10, 100_000)];
    const polled = sample(root, 50, later, events, {}, NOW);
    assert.equal(polled.observedRequests, 8);
    assert.equal(polled.estimatedCapUsd, snapshot.estimatedCapUsd);
    assert.equal(polled.burnRatePctPerHour, 25);
    assert.equal(polled.etaMs, NOW + 2 * HOUR);
    assert.equal(rename.mock.callCount(), 0);
    assert.equal(await fs.readFile(historyPath(root), 'utf8'), history);

    const changed = sample(root, 50, later, [event(NOW, 3, 30_000)], {}, NOW);
    assert.equal(changed.observedRequests, 3);
    assert.equal(changed.estimatedCapUsd, snapshot.estimatedCapUsd);
    assert.deepEqual(JSON.parse(await fs.readFile(historyPath(root), 'utf8'))[0].points
      .map(point => point.observedSteps), [8, 3]);

    const future = sample(root, 40, later, events, {}, later + HOUR);
    assert.equal(future.observedRequests, 18);
    assert.equal(JSON.parse(await fs.readFile(historyPath(root), 'utf8'))[0].lastSnapshotAt, later);
  });
});

test('clean capacity estimates and confidence use the matching pool and current cycle', async () => {
  await withTemp(async root => {
    const events = [
      { ...event(NOW, 8, 50_000), cacheRead: 25_000, output: 25_000 },
      event(NOW, 3, 20_000, 'Claude Sonnet 5.5'),
      event(NOW + 1, 10, 900_000),
      event(NOW - 3 * HOUR, 10, 900_000),
    ];
    const map = observeAntigravityPools({
      appRoot: root, now: NOW, events, modelRatesFn: () => [1, 1, 1],
      buckets: [
        { id: ID, resetsAt: RESET, remainingPercent: 95, remainingFraction: 0.3 },
        { id: '3p-5h', resetsAt: RESET, remainingFraction: 0.99 },
      ],
    });
    const gemini = map.get(ID);
    const thirdParty = map.get('3p-5h');
    assert.equal(gemini.confidence, 'medium');
    assert.equal(gemini.observedRequests, 8);
    assert.equal(gemini.observedCostUsd, 0.1);
    assert.equal(gemini.hasRemoteGap, false);
    closeTo(gemini.estimatedCapUsd, 2);
    closeTo(gemini.estimatedRemainingUsd, 1.9);
    closeTo(gemini.estimatedCapTokens, 2_000_000);
    closeTo(gemini.estimatedRemainingTokens, 1_900_000);
    assert.equal(thirdParty.confidence, 'low');
    assert.equal(thirdParty.observedRequests, 3);
    closeTo(thirdParty.estimatedCapUsd, 2);
  });
});

test('remote gap uses only clean increments and survives a history reload', async () => {
  await withTemp(async root => {
    const minute = 60_000;
    const first = event(NOW, 4, 40_000);
    const next = event(NOW + 2 * minute, 8, 80_000);
    sample(root, 98, NOW, [first]);
    const gap = sample(root, 96, NOW + minute, [first]);
    assert.equal(gap.hasRemoteGap, true);
    assert.equal(gap.confidence, 'unknown');
    const clean = sample(root, 91, NOW + 2 * minute, [first, next]);
    assert.equal(clean.hasRemoteGap, true);
    assert.equal(clean.confidence, 'medium');
    assert.equal(clean.observedRequests, 12);
    closeTo(clean.observedCostUsd, 0.12);
    closeTo(clean.estimatedCapUsd, 1.6);
    closeTo(clean.estimatedCapTokens, 1_600_000);

    const records = JSON.parse(await fs.readFile(historyPath(root), 'utf8'));
    assert.deepEqual(records[0].points.map(p => p.observedSteps), [4, 4, 12]);
    const { observeAntigravityPools: reload } = await import('../lib/quota-pacing.mjs?reload');
    const reopened = reload({
      appRoot: root, now: NOW + 2 * minute, events: [first, next], modelRatesFn: () => [1, 1, 1],
      buckets: [{ id: ID, resetsAt: RESET, remainingPercent: 91 }],
    }).get(ID);
    assert.deepEqual(reopened, clean);
  });
});

test('first-point remote gap and local rollback both trigger segmented calibration', async () => {
  await withTemp(async root => {
    const firstGap = sample(root, 95, NOW, []);
    assert.equal(firstGap.hasRemoteGap, true);
    assert.equal(firstGap.confidence, 'unknown');
    const first = event(NOW, 10, 100_000, 'Claude');
    const observed = (remainingPercent, now, events) => observeAntigravityPools({
      appRoot: root, now, events, modelRatesFn: () => [1, 1, 1],
      buckets: [{ id: '3p-5h', resetsAt: RESET, remainingPercent }],
    }).get('3p-5h');
    observed(90, NOW, [first]);
    const later = NOW + 60_000;
    const rollback = observed(90, later, [event(later, 3, 30_000, 'Claude')]);
    assert.equal(rollback.hasRemoteGap, false);
    assert.equal(rollback.confidence, 'medium');
    closeTo(rollback.estimatedCapUsd, 1);
  });
});

test('consecutive small drops without local steps add up to a remote gap', async () => {
  await withTemp(async root => {
    const events = [event(NOW, 4, 40_000)];
    for (const [index, remaining] of [98, 97, 96, 95].entries()) {
      const pacing = sample(root, remaining, NOW + index * 30_000, events);
      assert.equal(pacing.hasRemoteGap, index >= 2);
    }
  });
});

test('a shorter new cycle excludes prior usage and history removes expired records', async () => {
  await withTemp(async root => {
    sample(root, 96, NOW - 8 * 86400_000, [], { resetsAt: NOW - 8 * 86400_000 + HOUR });
    const previous = sample(root, 96, NOW, [], { resetsAt: NOW + HOUR });
    assert.equal(previous.cycleStartMs, NOW - 4 * HOUR);
    const current = sample(root, 96, NOW + 2 * HOUR, [
      event(NOW - HOUR, 10, 100_000),
      event(NOW + HOUR, 4, 40_000),
    ]);
    assert.equal(current.cycleStartMs, NOW);
    assert.equal(current.observedRequests, 4);
    assert.equal(current.confidence, 'low');
    closeTo(current.estimatedCapUsd, 1);
    const history = JSON.parse(await fs.readFile(historyPath(root), 'utf8'));
    assert.equal(history.length, 2);
  });
});

test('history caps checkpoint and cycle counts and keeps pending writes', async t => {
  await withTemp(async root => {
    for (let i = 0; i < 18; i++) sample(root, 99 - i, NOW + i * 60_000, []);
    let history = JSON.parse(await fs.readFile(historyPath(root), 'utf8'));
    assert.equal(history[0].points.length, 16);
    observeAntigravityPools({
      appRoot: root, now: NOW, events: [], modelRatesFn: () => [1, 1, 1],
      buckets: Array.from({ length: 64 }, (_, i) => ({
        id: `gemini-${i}`, resetsAt: RESET, remainingPercent: 100,
      })),
    });
    history = JSON.parse(await fs.readFile(historyPath(root), 'utf8'));
    assert.equal(history.length, 64);

    const blockedRoot = path.join(root, 'blocked');
    await fs.mkdir(blockedRoot);
    const rename = t.mock.method(fsSync, 'renameSync', () => { throw new Error('temporary write failure'); });
    sample(blockedRoot, 94, NOW, []);
    const retained = sample(blockedRoot, 89, NOW + 60_000, [event(NOW, 8, 80_000)]);
    assert.equal(retained.hasRemoteGap, true);
    assert.equal(retained.confidence, 'medium');
    closeTo(retained.estimatedCapUsd, 1.6);
    rename.mock.restore();
    sample(blockedRoot, 89, NOW + 60_000, [event(NOW, 8, 80_000)]);
    assert.equal(JSON.parse(await fs.readFile(historyPath(blockedRoot), 'utf8'))[0].points.length, 2);
    assert.equal(sample(null, 100, NOW, []).status, 'safe');
  });
});

test('transient history read failures leave the original history on disk', async t => {
  await withTemp(async root => {
    sample(root, 95, NOW, []);
    const history = await fs.readFile(historyPath(root), 'utf8');
    for (const code of ['EBUSY', 'EPERM', 'EACCES']) {
      const read = t.mock.method(fsSync, 'readFileSync', () => {
        throw Object.assign(new Error('temporary read failure'), { code });
      });
      try {
        sample(root, 90, NOW + 60_000, []);
      } finally {
        read.mock.restore();
      }
      assert.equal(await fs.readFile(historyPath(root), 'utf8'), history);
    }
    sample(root, 90, NOW + 60_000, []);
    assert.equal(JSON.parse(await fs.readFile(historyPath(root), 'utf8'))[0].points.length, 2);
  });
});

test('Antigravity status isolates Gemini and Claude, with all models in last1h', async t => {
  await withTemp(async root => {
    t.mock.method(os, 'homedir', () => root);
    t.mock.method(Date, 'now', () => NOW);
    const hour = new Date(NOW - HOUR / 2);
    const date = [hour.getFullYear(), hour.getMonth() + 1, hour.getDate()]
      .map(part => String(part).padStart(2, '0')).join('-');
    const archiveDir = path.join(root, 'archive');
    await fs.mkdir(archiveDir);
    const hourly_buckets = ['gemini-neon', 'Claude Sonnet 5.5', 'Claude Opus 5.5'].map(model => ({
      date, hour: hour.getHours(), model, input: 1_000, cache_read: 1_000, output: 1_000, steps: 4,
    }));
    const archiveFile = path.join(archiveDir, 'fixture.json');
    const writeArchive = buckets => fs.writeFile(archiveFile, JSON.stringify({
      machine: 'test-archive', conversations: [{ hourly_buckets: buckets }],
    }));
    const snapshot = {
      status: 'ok', snapshotAt: NOW, buckets: ['gemini-5h', '3p-5h', 'gemini-weekly', '3p-weekly']
        .map(id => ({ id, remainingPercent: 90, resetsAt: id.endsWith('weekly') ? NOW + WEEK / 2 : RESET })),
    };
    const getStatus = (warnPct, official = snapshot, config = {}) => getAntigravityStatus({
      dataDir: archiveDir, mergeCrossDevice: true, ...config,
    }, false, root, 300, official, warnPct);
    await writeArchive(hourly_buckets.slice(0, 2));
    const sonnet = await getStatus();
    closeTo(sonnet.thirdParty.fiveHour.estimatedCostUsd, 0.0183);

    await writeArchive([hourly_buckets[0], hourly_buckets[2]]);
    const opus = await getStatus();
    closeTo(opus.thirdParty.fiveHour.estimatedCostUsd, 0.0305);

    await writeArchive([{ ...hourly_buckets[1], model: 'claude-3-7-sonnet' }]);
    const legacy = await getStatus();
    closeTo(legacy.thirdParty.fiveHour.estimatedCostUsd, 0.0242);

    await writeArchive(hourly_buckets);
    const status = await getStatus(90);
    assert.equal(status.status, 'ok');
    assert.equal(status.fiveHour.pacing.status, 'warn');
    for (const window of [status.fiveHour, status.weekly]) {
      assert.equal(window.netTokens, 2_000);
      assert.equal(window.fullTokens, 3_000);
      closeTo(window.estimatedCostUsd, 0.01815);
      assert.equal(window.pacing.observedRequests, 4);
    }
    for (const window of [status.thirdParty.fiveHour, status.thirdParty.weekly]) {
      assert.equal(window.netTokens, 4_000);
      closeTo(window.estimatedCostUsd, 0.0488);
      assert.equal(window.pacing.observedRequests, 8);
    }
    assert.equal(status.last1h.netTokens, 6_000);
    assert.equal(status.last1h.fullTokens, 9_000);
    closeTo(status.last1h.estimatedCostUsd, 0.06695);

    const hourStart = new Date(hour).setMinutes(0, 0, 0);
    const oldSnapshot = await getStatus(20, { ...snapshot, snapshotAt: hourStart - 1 });
    assert.equal(oldSnapshot.fiveHour.pacing.observedRequests, 0);
    assert.equal(oldSnapshot.thirdParty.fiveHour.pacing.observedRequests, 0);

    const noThirdPartyReset = await getStatus(20, {
      ...snapshot, buckets: snapshot.buckets.map(bucket => bucket.id === '3p-5h'
        ? { ...bucket, resetsAt: null } : bucket),
    });
    assert.equal(noThirdPartyReset.thirdParty.fiveHour.resetsAt, null);
    assert.equal(noThirdPartyReset.thirdParty.fiveHour.netTokens, null);
    assert.equal(noThirdPartyReset.thirdParty.fiveHour.estimatedCostUsd, null);

    const localConfig = { fiveHourCapUsd: 0.04, weeklyCapUsd: 0.04 };
    const local = await getStatus(20, { ...snapshot, status: 'error' }, localConfig);
    for (const [window, windowMs] of [[local.fiveHour, 5 * HOUR], [local.weekly, WEEK]]) {
      assert.equal(window.quotaSource, 'cap');
      assert.equal(window.remainingPercent, 54.6);
      assert.notEqual(window.pacing.status, 'idle');
      assert.deepEqual(window.pacing, computeWindowPacing({
        ...window, now: NOW, windowMs, cycleStartMs: window.windowStart,
      }));
    }

    // A known official reset must not turn into a fresh local budget.
    const elapsed = await getStatus(20, {
      ...snapshot, buckets: snapshot.buckets.map(bucket => ({ ...bucket, resetsAt: NOW })),
    }, localConfig);
    for (const window of [elapsed.fiveHour, elapsed.weekly]) {
      assert.equal(window.quotaSource, 'official');
      assert.equal(window.isExpired, true);
      assert.equal(window.resetsAt, NOW);
      assert.equal(window.remainingPercent, 90);
      assert.equal(window.pacing.status, 'idle');
    }
    assert.equal(elapsed.insights.periodStartMs, local.insights.periodStartMs);

    const earlierHour = new Date(hourStart - HOUR);
    const earlierDate = [earlierHour.getFullYear(), earlierHour.getMonth() + 1, earlierHour.getDate()]
      .map(part => String(part).padStart(2, '0')).join('-');
    await writeArchive([...hourly_buckets, {
      ...hourly_buckets[0], date: earlierDate, hour: earlierHour.getHours(), steps: 10,
    }]);
    await fs.writeFile(historyPath(root), JSON.stringify(['gemini-5h', 'gemini-weekly'].map(id => ({
      id, resetTimeMs: NOW + HOUR, lastAt: hourStart, points: [],
    }))));
    const calibrated = await getStatus();
    for (const window of [calibrated.fiveHour, calibrated.weekly]) {
      assert.equal(window.windowStart, hourStart);
      assert.equal(window.windowStart, window.pacing.cycleStartMs);
      assert.equal(window.netTokens, 2_000);
      closeTo(window.estimatedCostUsd, 0.01815);
      assert.equal(window.pacing.observedRequests, 4);
    }
  });
});

test('Codex adds pacing to cached windows and honors the configured threshold', async t => {
  await withTemp(async root => {
    t.mock.method(os, 'homedir', () => root);
    t.mock.method(Date, 'now', () => NOW);
    const primary = { remainingPercent: 60, resetsAt: RESET, windowMinutes: null };
    const secondary = { remainingPercent: 95, resetsAt: NOW + WEEK / 2, windowMinutes: null };
    await fs.mkdir(path.join(root, 'data'));
    await fs.writeFile(path.join(root, 'data', 'codex-quota.json'), JSON.stringify({
      status: 'ok', snapshotAt: NOW, primary, secondary,
    }));
    const status = await getCodexStatus({ codexWarnRemainingPct: 60 }, false, root);
    assert.equal(status.primary.remainingPercent, 60);
    assert.equal(status.primary.pacing.status, 'warn');
    assert.equal(status.primary.pacing.cycleStartMs, NOW - 2 * HOUR);
    assert.equal(status.secondary.pacing.status, 'safe');
    assert.equal(status.secondary.pacing.cycleStartMs, NOW - WEEK / 2);
  });
});
