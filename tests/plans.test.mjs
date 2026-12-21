import assert from 'node:assert/strict';
import test from 'node:test';
import { noticeContext, resolvePlan } from '../lib/plans.mjs';

test('notification contexts isolate provider, account, plan and available periods', () => {
  const current = noticeContext('codex', 'fixture-user', 'Plus', [300, 10080]);
  assert.equal(noticeContext('codex', 'fixture-user', 'PLUS', [300, 10080]), current);
  assert.doesNotMatch(current, /fixture-user/);
  assert.notEqual(noticeContext('codex', 'fixture-other', 'Plus', [300, 10080]), current);
  assert.notEqual(noticeContext('codex', 'fixture-user', 'Pro', [300, 10080]), current);
  assert.notEqual(noticeContext('codex', 'fixture-user', 'Plus', [10080]), current);
  assert.notEqual(noticeContext('antigravity', 'fixture-user', 'Plus', [300, 10080]), current);
});

test('plan labels and US reference amounts are provider-specific', () => {
  for (const [provider, raw, label, price] of [
    ['codex', 'free', 'FREE', 0],
    ['codex', 'go', 'GO', 8],
    ['codex', 'plus', 'PLUS', 20],
    ['codex', 'prolite', 'PRO 100', 100],
    ['codex', 'pro', 'PRO 200', 200],
    ['codex', 'Pro_Max', 'PRO 500', 500],
    ['codex', 'self_serve_business_prolite', 'BUSINESS PREMIUM', null],
    ['codex', 'team', 'BUSINESS STANDARD', null],
    ['codex', 'enterprise', 'ENTERPRISE', null],
    ['codex', 'edu', 'EDU', null],
    ['codex', 'future_plan', 'FUTURE PLAN', null],
    ['codex', undefined, '未知套餐', null],
    ['antigravity', 'Google AI Pro', 'PRO', 19.99],
    ['antigravity', 'Google AI Plus', 'PLUS', 7.99],
    ['antigravity', 'Google AI Ultra', 'ULTRA', null],
    ['antigravity', 'Google AI Ultra (5x)', 'ULTRA 5×', 99.99],
    ['antigravity', 'ultra_20x', 'ULTRA 20×', 199.99],
    ['antigravity', 'Google AI Free', 'FREE', 0],
    ['antigravity', ' ', '未知套餐', null],
  ]) {
    assert.deepEqual(resolvePlan(provider, raw), {
      label, suggestedMonthlyUsd: price, monthlyUsd: price, autoMonthly: true,
    }, String(raw));
  }
});

test('manual monthly amounts, including zero, are independent of the plan', () => {
  const config = { codexSubscriptionUsd: 20, subscriptionUsd: 0 };
  assert.equal(resolvePlan('codex', 'prolite', config).monthlyUsd, 100);
  assert.equal(resolvePlan('antigravity', 'pro', config).monthlyUsd, 0);
  config.codexAutoMonthly = false;
  config.antigravityAutoMonthly = true;
  assert.equal(resolvePlan('codex', 'prolite', config).monthlyUsd, 20);
  assert.equal(resolvePlan('antigravity', 'pro', config).monthlyUsd, 19.99);
  assert.equal(resolvePlan('antigravity', 'ultra', { subscriptionUsd: 175 }).monthlyUsd, 175);
});
