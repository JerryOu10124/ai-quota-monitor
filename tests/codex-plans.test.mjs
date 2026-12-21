import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { getCodexStatus, liveRateLimitsSnapshot } from '../lib/codex.mjs';

const NOW = 1_800_000_000_000;
const HOUR = 3_600_000;
const short = (usedPercent = 12) => ({ windowDurationMins: 300, usedPercent, resetsAt: (NOW + HOUR) / 1000 });
const weekly = (usedPercent = 31) => ({ windowDurationMins: 10080, usedPercent, resetsAt: (NOW + 20 * HOUR) / 1000 });
const snapshot = (planType, accountId, primary, secondary, offset = 0) =>
  liveRateLimitsSnapshot({ accountId, rateLimits: { planType, primary, secondary } }, NOW + offset);

async function fixture(t) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-codex-plans-'));
  t.after(() => fs.rm(root, { recursive: true, force: true }));
  t.mock.method(os, 'homedir', () => root);
  t.mock.method(Date, 'now', () => NOW);
  const data = path.join(root, 'data');
  const sessions = path.join(root, '.codex', 'sessions');
  await fs.mkdir(data);
  await fs.mkdir(sessions, { recursive: true });
  let sequence = 0;
  return {
    home: path.join(root, '.codex'),
    login: accountId => fs.writeFile(path.join(root, '.codex', 'auth.json'), JSON.stringify({
      auth_mode: 'chatgpt', tokens: { account_id: accountId, access_token: 'synthetic-secret' },
    })),
    put: (name, value) => fs.writeFile(path.join(data, name), JSON.stringify(value)),
    read: async name => JSON.parse(await fs.readFile(path.join(data, name), 'utf8')),
    log: async (accountId, planType, primary, secondary, offset) => {
      const file = path.join(sessions, `rollout-${++sequence}.jsonl`);
      await fs.writeFile(file, JSON.stringify({
        type: 'event_msg', timestamp: new Date(NOW + offset).toISOString(),
        payload: { type: 'token_count', accountId, rate_limits: { planType, primary, secondary } },
      }));
      await fs.utimes(file, new Date(NOW), new Date(NOW));
    },
    status: (fetchRateLimits, readStatus = getCodexStatus, extraEnv = {}) => readStatus({}, false, root,
      { AI_QUOTA_ISOLATED_DESKTOP: fetchRateLimits ? '1' : '0', ...extraEnv },
      async () => ({ stdout: fetchRateLimits ? '{"status":"ok"}' : '{"status":"not_conhost"}' }),
      fetchRateLimits ?? (() => assert.fail('Unexpected live request'))),
  };
}

test('Codex recognizes periods even when provider slots differ and preserves unfamiliar durations', () => {
  const multi = liveRateLimitsSnapshot({
    rateLimitsByLimitId: { codex: { planType: 'prolite', primary: weekly() } },
    rateLimits: { planType: 'plus', primary: short() },
  }, NOW);
  assert.equal(multi.planType, 'prolite');
  assert.deepEqual(multi.activeWindows, ['secondary']);
  const noLength = snapshot('prolite', null, { ...weekly(), windowDurationMins: null }, null);
  assert.equal(noLength.secondary.windowMinutes, 10080);
  assert.deepEqual(noLength.activeWindows, ['secondary']);
  const only = snapshot('future_plan', null, weekly(), null);
  assert.deepEqual(only.activeWindows, ['secondary']);
  assert.equal(only.primary, null);
  assert.equal(only.secondary.windowMinutes, 10080);
  const reversed = snapshot('pro', null, weekly(), short());
  assert.deepEqual(reversed.activeWindows, ['primary', 'secondary']);
  assert.equal(reversed.primary.windowMinutes, 300);
  assert.equal(reversed.secondary.windowMinutes, 10080);
  const unusual = snapshot('future_plan', null, { ...short(), windowDurationMins: 1440 }, null);
  assert.deepEqual(unusual.activeWindows, ['primary']);
  assert.equal(unusual.primary.windowMinutes, 1440);
  assert.equal(liveRateLimitsSnapshot({ rateLimits: { planType: 'pro' } }, NOW), null);
  for (const planType of ['prolite', 'pro', 'promax', 'self_serve_business_prolite']) {
    assert.deepEqual(snapshot(planType, null, null, weekly()).activeWindows, ['secondary']);
  }
});

test('first weekly-only snapshot does not recover a legacy 5h window or borrow legacy weekly samples', async t => {
  const fx = await fixture(t);
  await fx.put('codex-history.json', [
    { id: 'primary', windowMinutes: 300, resetTimeMs: NOW + HOUR, lastAt: NOW - 2000, points: [{ t: NOW - 2000, pct: 74 }] },
    { id: 'secondary', windowMinutes: 10080, resetTimeMs: NOW + 20 * HOUR, lastAt: NOW - 2000, points: [{ t: NOW - 2000, pct: 52 }] },
  ]);
  await fx.put('codex-quota.json', snapshot('prolite', null, weekly(), null));
  const status = await fx.status();
  assert.deepEqual(status.activeWindows, ['secondary']);
  assert.equal(status.primary, null);
  assert.deepEqual(status.secondary.pacing.series, [{ t: NOW, pct: 69 }]);
  assert.equal(status.planType, 'prolite');
});

test('one recognized window determines an unfamiliar plan layout unless the same context has both cycles', async t => {
  const fx = await fixture(t);
  await fx.put('codex-quota.json', snapshot('future_plan', 'synthetic-A', null, weekly(), -4000));
  assert.deepEqual((await fx.status()).activeWindows, ['secondary']);
  await fx.put('codex-quota.json', snapshot('future_plan', 'synthetic-B', short(), null, -3000));
  assert.deepEqual((await fx.status()).activeWindows, ['primary']);
  await fx.put('codex-quota.json', snapshot('future_plan', 'synthetic-B', short(), weekly(), -2000));
  assert.deepEqual((await fx.status()).activeWindows, ['primary', 'secondary']);
  await fx.put('codex-quota.json', snapshot('future_plan', 'synthetic-B', null, weekly(33), -1000));
  const partial = await fx.status();
  assert.deepEqual(partial.activeWindows, ['primary', 'secondary']);
  assert.equal(partial.primary.remainingPercent, 88);
});

test('plan and account switches isolate windows and pacing while same-context partial data recovers', async t => {
  const fx = await fixture(t);
  await fx.put('codex-quota.json', snapshot('plus', 'synthetic-A', short(), weekly(), -4000));
  const start = await fx.status();
  assert.equal(start.primary.remainingPercent, 88);

  await fx.put('codex-quota.json', snapshot('plus', 'synthetic-A', short(13), null, -3000));
  const partial = await fx.status();
  assert.deepEqual(partial.activeWindows, ['primary', 'secondary']);
  assert.equal(partial.secondary.remainingPercent, 69);
  assert.equal(partial.primary.pacing.series.length, 2);

  await fx.put('codex-quota.json', snapshot(null, 'synthetic-A', short(14), null, -2500));
  const missingPlan = await fx.status();
  assert.equal(missingPlan.planType, 'plus');
  assert.equal(missingPlan.secondary.remainingPercent, 69);

  await fx.put('codex-quota.json', snapshot('pro', 'synthetic-A', weekly(40), null, -2000));
  const upgrade = await fx.status();
  assert.deepEqual(upgrade.activeWindows, ['secondary']);
  assert.equal(upgrade.primary, null);
  assert.deepEqual(upgrade.secondary.pacing.series, [{ t: NOW - 2000, pct: 60 }]);

  await fx.put('codex-quota.json', snapshot('plus', 'synthetic-B', short(41), null, -1000));
  const switched = await fx.status();
  assert.deepEqual(switched.activeWindows, ['primary', 'secondary']);
  assert.equal(switched.secondary, null);
  assert.deepEqual(switched.primary.pacing.series, [{ t: NOW - 1000, pct: 59 }]);
  assert.equal(Object.hasOwn(switched, 'accountKey'), false);
  const stored = JSON.stringify(await fx.read('codex-history.json'));
  assert.doesNotMatch(stored, /synthetic-[AB]/);
});

const cachedAccountA = () => ({
  ...snapshot('plus', 'synthetic-A', short(98), weekly(80), -15_000),
  resetCardExpiries: [NOW + HOUR],
});

test('Codex prefers a fresh verification on an identified session account change', async t => {
  const fx = await fixture(t);
  await fx.put('codex-quota.json', cachedAccountA());
  await fx.log('synthetic-B', 'prolite', weekly(12), null, -3000);
  let calls = 0;
  const officialWeekly = { ...weekly(15), resetsAt: weekly().resetsAt - 1800 };
  const status = await fx.status(async () => {
    calls++;
    return { ok: true, snapshot: snapshot('prolite', 'synthetic-B', officialWeekly, null) };
  });
  assert.equal(calls, 1);
  assert.equal(status.source, 'live');
  assert.equal(status.secondary.remainingPercent, 85);
  assert.equal(status.secondary.resetsAt, officialWeekly.resetsAt * 1000);
  assert.equal(status.primary, null);
  assert.equal(status.resetCardExpiries, null);
  assert.ok(status.noticeContext);
  assert.doesNotMatch(JSON.stringify(status), new RegExp(cachedAccountA().accountKey));
  assert.deepEqual((await fx.status()).secondary, status.secondary);
});

test('Codex falls back to the identified newer account after probe failure and rejects late old-account records', async t => {
  const fx = await fixture(t);
  await fx.put('codex-quota.json', cachedAccountA());
  const before = await fx.status();
  assert.equal(before.primary.remainingPercent, 2);
  assert.deepEqual(before.resetCardExpiries, [NOW + HOUR]);
  await fx.log('synthetic-B', 'prolite', weekly(12), null, -3000);
  let calls = 0;
  const offline = async () => {
    calls++;
    return { ok: false, error: 'Synthetic provider error' };
  };
  const fallback = await fx.status(offline);
  assert.equal(calls, 1);
  assert.equal(fallback.source, 'session_log');
  assert.equal(fallback.secondary.remainingPercent, 88);
  assert.deepEqual(fallback.activeWindows, ['secondary']);
  assert.equal(fallback.resetCardExpiries, null);
  assert.notEqual(fallback.noticeContext, before.noticeContext);
  await fx.log('synthetic-A', 'plus', short(97), weekly(78), -2000);
  const unchanged = await fx.status();
  assert.equal(unchanged.secondary.remainingPercent, 88);
  assert.equal(unchanged.noticeContext, fallback.noticeContext);
  assert.equal(unchanged.resetCardExpiries, null);
  const restarted = await import('../lib/codex.mjs?account-restart');
  const afterRestart = await fx.status(undefined, restarted.getCodexStatus);
  assert.equal(afterRestart.secondary.remainingPercent, 88);
  assert.equal(afterRestart.primary, null);
  assert.equal(afterRestart.resetCardExpiries, null);
  assert.equal(afterRestart.source, 'session_log');
  const state = await fx.read('codex-context.json');
  assert.deepEqual(Object.keys(state.current).sort(), ['accountKey', 'planType', 'snapshotAt', 'windows']);
  assert.deepEqual(state.current.windows, { secondary: 10080 });
  assert.doesNotMatch(JSON.stringify(state), /synthetic-|remainingPercent|resetCardExpiries/);

  await fx.log('synthetic-C', 'promax', weekly(26), null, -1500);
  const third = await fx.status(undefined, restarted.getCodexStatus);
  assert.equal(third.planType, 'promax');
  assert.equal(third.secondary.remainingPercent, 74);
  await fx.log('synthetic-A', 'plus', short(96), weekly(77), -1000);
  const offlineReturn = await fx.status(undefined, restarted.getCodexStatus);
  assert.equal(offlineReturn.planType, 'promax');

  let officialCalls = 0;
  const officialReturn = await fx.status(async () => {
    officialCalls++;
    return { ok: true, snapshot: snapshot('plus', 'synthetic-A', short(20), weekly(25)) };
  }, restarted.getCodexStatus);
  assert.equal(officialCalls, 1);
  assert.equal(officialReturn.source, 'live');
  assert.equal(officialReturn.primary.remainingPercent, 80);
  assert.equal(officialReturn.secondary.remainingPercent, 75);
});

test('a partial official Codex response keeps its own window and fills only the missing cycle', async t => {
  const fx = await fixture(t);
  await fx.put('codex-quota.json', cachedAccountA());
  await fx.log('synthetic-B', 'plus', short(19), weekly(12), -3000);
  const officialShort = { ...short(20), resetsAt: short().resetsAt - 1800 };
  const status = await fx.status(async () => ({
    ok: true, snapshot: snapshot('plus', 'synthetic-B', officialShort, null),
  }));
  assert.equal(status.source, 'live');
  assert.equal(status.primary.remainingPercent, 80);
  assert.equal(status.primary.resetsAt, officialShort.resetsAt * 1000);
  assert.equal(status.secondary.remainingPercent, 88);
  const again = await fx.status();
  assert.deepEqual(again.primary, status.primary);
  assert.deepEqual(again.secondary, status.secondary);
});

for (const slot of ['primary', 'secondary']) {
  for (const withId of [true, false]) {
    test(`Plus fills 5h when weekly arrives in ${slot} with ${withId ? 'official' : 'local'} identity`, async t => {
      const fx = await fixture(t);
      if (!withId) await fx.login('synthetic-B');
      await fx.log('synthetic-B', 'plus', short(24), weekly(12), -3000);
      const officialWeek = { ...weekly(15), resetsAt: weekly().resetsAt - 1800 };
      const slots = { [slot]: officialWeek };
      const response = snapshot('plus', withId ? 'synthetic-B' : null, slots.primary, slots.secondary);
      const first = await fx.status(async () => ({ ok: true, snapshot: response }));
      const restart = await import(`../lib/codex.mjs?restart-${slot}-${withId}`);
      for (const result of [first, await fx.status(), await fx.status(undefined, restart.getCodexStatus)]) {
        assert.deepEqual(result.activeWindows, ['primary', 'secondary']);
        assert.equal(result.primary?.remainingPercent, 76);
        assert.equal(result.secondary.remainingPercent, 85);
        assert.equal(result.secondary.resetsAt, officialWeek.resetsAt * 1000);
        assert.equal(result.source, 'live');
        assert.doesNotMatch(JSON.stringify(result), /accountKey|synthetic-/);
      }
      for (const file of ['codex-quota.json', 'codex-history.json']) {
        assert.doesNotMatch(JSON.stringify(await fx.read(file)), /synthetic-|access_token/);
      }
    });
  }
}

test('a stable local login cannot override an explicit account or import another plan', async t => {
  const fx = await fixture(t);
  await fx.login('synthetic-B');
  await fx.log('synthetic-B', 'plus', short(24), weekly(12), -3000);
  await fx.log('synthetic-C', 'team', short(39), weekly(11), -2000);
  const result = await fx.status(async () => ({
    ok: true, snapshot: snapshot('plus', 'synthetic-C', weekly(15), null),
  }));
  assert.equal(result.primary, null);
  assert.equal(result.secondary.remainingPercent, 85);
});

for (const reason of ['absent', 'different', 'switched']) {
  test(`Codex never infers an account from a lone log when local identity is ${reason}`, async t => {
    const fx = await fixture(t);
    if (reason !== 'absent') await fx.login(reason === 'different' ? 'synthetic-C' : 'synthetic-B');
    await fx.log('synthetic-B', 'plus', short(24), weekly(12), -3000);
    const result = await fx.status(async () => {
      if (reason === 'switched') await fx.login('synthetic-C');
      return { ok: true, snapshot: snapshot('plus', null, null, weekly(15)) };
    });
    assert.equal(result.primary, null);
    assert.equal(result.secondary.remainingPercent, 85);
    assert.doesNotMatch(JSON.stringify(result), /accountKey|synthetic-/);
  });
}

test('Codex cannot fill a live window using two anonymous snapshots', async t => {
  const fx = await fixture(t);
  await fx.log(null, 'plus', short(24), weekly(12), -3000);
  const status = await fx.status(async () => ({
    ok: true, snapshot: snapshot('plus', null, null, weekly(15)),
  }));
  assert.equal(status.primary, null);
  assert.equal(status.secondary.remainingPercent, 85);
  assert.equal((await fx.status()).primary, null);
});

test('Codex ignores unreadable or non-ChatGPT login metadata', async t => {
  const fx = await fixture(t);
  await fx.log('synthetic-B', 'plus', short(24), weekly(12), -3000);
  for (const content of ['{', JSON.stringify({auth_mode: 'apikey', tokens: {account_id: 'synthetic-B'}})]) {
    await fs.writeFile(path.join(fx.home, 'auth.json'), content);
    const status = await fx.status(async () => ({
      ok: true, snapshot: snapshot('plus', null, weekly(15), null),
    }), (config, _, ...args) => getCodexStatus(config, true, ...args));
    assert.equal(status.source, 'live');
    assert.equal(status.primary, null);
    assert.equal(status.secondary.remainingPercent, 85);
  }
});

test('Codex uses the same custom home for the login and matching sessions', async t => {
  const fx = await fixture(t);
  await fx.login('synthetic-B');
  await fx.log('synthetic-B', 'plus', short(24), weekly(12), -3000);
  const custom = path.join(fx.home, '..', 'alternate-codex');
  await fs.rename(fx.home, custom);
  const status = await fx.status(async () => ({
    ok: true, snapshot: snapshot('plus', null, weekly(15), null),
  }), getCodexStatus, { CODEX_HOME: custom });
  assert.equal(status.primary?.remainingPercent, 76);
  assert.equal(status.secondary.remainingPercent, 85);
});

test('a genuine weekly-only tier never imports a short window from a log', async t => {
  const fx = await fixture(t);
  await fx.login('synthetic-B');
  await fx.log('synthetic-B', 'prolite', short(24), weekly(12), -3000);
  const status = await fx.status(async () => ({
    ok: true, snapshot: snapshot('prolite', null, weekly(15), null),
  }));
  assert.deepEqual(status.activeWindows, ['secondary']);
  assert.equal(status.primary, null);
  assert.equal(status.secondary.remainingPercent, 85);
});

test('Codex never fills a missing cycle from an expired session window', async t => {
  const fx = await fixture(t);
  await fx.login('synthetic-B');
  await fx.log('synthetic-B', 'plus', { ...short(24), resetsAt: NOW / 1000 - 1 }, weekly(12), -3000);
  const status = await fx.status(async () => ({
    ok: true, snapshot: snapshot('plus', null, weekly(15), null),
  }));
  assert.ok(status.primary == null || status.primary.isExpired);
  assert.equal(status.secondary.remainingPercent, 85);
});

test('Codex does not request immediate refresh for unidentified, old, same-account, or ambiguous session data', async t => {
  const fx = await fixture(t);
  await fx.put('codex-quota.json', cachedAccountA());
  await fx.log('synthetic-B', 'prolite', weekly(12), null, -20_000);
  await fx.log('synthetic-A', 'plus', short(98), weekly(80), -5000);
  await fx.log(null, 'prolite', weekly(14), null, -4000);
  let calls = 0;
  const unexpected = async () => {
    calls++;
    return { ok: false, error: 'Unexpected verification' };
  };
  const same = await fx.status(unexpected);
  assert.equal(same.planType, 'plus');
  await fx.log('synthetic-B', 'prolite', weekly(12), null, -3000);
  await fx.log('synthetic-C', 'pro', weekly(16), null, -2000);
  const ambiguous = await fx.status(unexpected);
  assert.equal(calls, 0);
  assert.equal(ambiguous.noticeContext, same.noticeContext);
  assert.deepEqual(ambiguous.resetCardExpiries, [NOW + HOUR]);
});

test('Codex offline startup uses a clearly newer account even when both snapshots predate a poll', async t => {
  const fx = await fixture(t);
  await fx.put('codex-quota.json', { ...cachedAccountA(), snapshotAt: NOW - 1_800_000 });
  await fx.log('synthetic-B', 'prolite', weekly(12), null, -600_000);
  const changed = await fx.status();
  assert.equal(changed.planType, 'prolite');
  assert.equal(changed.secondary.remainingPercent, 88);
  assert.equal(changed.resetCardExpiries, null);
});

test('Codex can verify a new tier without waiting for the old tier cache to expire', async t => {
  const fx = await fixture(t);
  await fx.put('codex-quota.json', cachedAccountA());
  await fx.log('synthetic-A', 'prolite', weekly(12), null, -3000);
  let calls = 0;
  const changed = await fx.status(async () => {
    calls++;
    return { ok: false, error: 'Synthetic provider error' };
  });
  assert.equal(calls, 1);
  assert.equal(changed.planType, 'prolite');
  assert.equal(changed.secondary.remainingPercent, 88);
  assert.equal(changed.resetCardExpiries, null);
});

test('Codex accepts a recent same-account plan change while live data is stale and removes old reset cards', async t => {
  const fx = await fixture(t);
  await fx.put('codex-quota.json', { ...cachedAccountA(), snapshotAt: NOW - 200_000 });
  const stale = await fx.status();
  assert.equal(stale.planType, 'plus');
  await fx.log('synthetic-A', 'prolite', weekly(12), null, -3000);
  const changed = await fx.status();
  assert.equal(changed.planType, 'prolite');
  assert.deepEqual(changed.activeWindows, ['secondary']);
  assert.equal(changed.primary, null);
  assert.equal(changed.secondary.remainingPercent, 88);
  assert.equal(changed.resetCardExpiries, null);
  assert.notEqual(changed.noticeContext, stale.noticeContext);
  await fx.log('synthetic-A', 'plus', short(97), weekly(78), -2000);
  const late = await fx.status();
  assert.equal(late.planType, 'prolite');
  assert.equal(late.secondary.remainingPercent, 88);
});
