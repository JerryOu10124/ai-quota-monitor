import { createHmac, randomBytes } from 'node:crypto';

// Local consumers can compare contexts for this server session only.
const noticeKey = randomBytes(32);
export function noticeContext(provider, accountKey, planType, windows) {
  return createHmac('sha256', noticeKey)
    .update(JSON.stringify([provider, accountKey ?? null, planType?.trim().toLowerCase() || null, windows]))
    .digest('hex').slice(0, 24);
}

// Public US reference prices, never the user's actual invoice.
// https://help.openai.com/en/articles/9793128-about-chatgpt-pro-tiers
// https://antigravity.google/pricing/
const codexPlans = new Map([
  ['free', ['FREE', 0]], ['go', ['GO', 8]], ['plus', ['PLUS', 20]],
  ['prolite', ['PRO 100', 100]], ['pro', ['PRO 200', 200]], ['promax', ['PRO 500', 500]],
  ['pro100', ['PRO 100', 100]], ['pro200', ['PRO 200', 200]], ['pro500', ['PRO 500', 500]],
  ['team', ['BUSINESS STANDARD']], ['business', ['BUSINESS']],
  ['businessstandard', ['BUSINESS STANDARD']], ['businesspremium', ['BUSINESS PREMIUM']],
  ['selfservebusinessprolite', ['BUSINESS PREMIUM']],
  ['selfservebusinessusagebased', ['BUSINESS']], ['education', ['EDU']],
]);

const googlePlans = new Map([
  ['free', ['FREE', 0]], ['plus', ['PLUS', 7.99]], ['pro', ['PRO', 19.99]],
  ['ultra', ['ULTRA']], // The generic tier doesn't identify the Ultra price.
  ['ultra5x', ['ULTRA 5×', 99.99]], ['ultra20x', ['ULTRA 20×', 199.99]],
  ['ultra100', ['ULTRA 100', 99.99]], ['ultra200', ['ULTRA 200', 199.99]],
]);

export function resolvePlan(provider, raw, config = {}) {
  const codex = provider === 'codex';
  const name = (typeof raw === 'string' ? raw : '').trim()
    .replace(codex ? /^chatgpt[ _-]+/i : /^google[ _-]+(?:ai[ _-]+)?/i, '')
    .replace(/[_\s-]+/g, ' ').trim();
  const key = name.toLowerCase().replace(/[ ()]/g, '').replace('×', 'x');
  const known = (codex ? codexPlans : googlePlans).get(key);
  const label = known?.[0] ?? (!key || key === 'unknown' ? '未知套餐' : name.toUpperCase());
  const suggestedMonthlyUsd = known?.[1] ?? null;
  const manual = codex ? config.codexSubscriptionUsd : config.subscriptionUsd;
  const autoMonthly = (codex ? config.codexAutoMonthly : config.antigravityAutoMonthly)
    ?? (manual == null || manual === 20);
  const monthlyUsd = autoMonthly ? suggestedMonthlyUsd : manual ?? 0;
  return { label, suggestedMonthlyUsd, autoMonthly, monthlyUsd };
}
