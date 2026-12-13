function totals() {
  return { input: 0, cached: 0, output: 0, tokens: 0, unpricedTokens: 0, costUsd: 0, savingsUsd: 0 };
}

function add(bucket, row) {
  const { input, cached, output, costUsd, savingsUsd } = row;
  bucket.input += input;
  bucket.cached += cached;
  bucket.output += output;
  bucket.tokens += input + output;
  if (costUsd == null) { bucket.unpricedTokens += input + output; return; }
  bucket.costUsd += costUsd;
  bucket.savingsUsd += savingsUsd;
  if (row.isFallbackRate) bucket.isFallbackRate = true;
}

function finish(bucket, subscription) {
  const priced = bucket.tokens > bucket.unpricedTokens;
  const money = n => priced ? Number(n.toFixed(4)) : null;
  return { ...bucket, cacheHitRatePct: bucket.input ? 100 * bucket.cached / bucket.input : null, costUsd: money(bucket.costUsd), savingsUsd: money(bucket.savingsUsd),
    roiMultiple: priced && subscription > 0 ? Number((bucket.costUsd / subscription).toFixed(2)) : null };
}

// Both providers pass input inclusive of cache reads. Windows use local midnight.
export function billingCalendar(now) {
  const date = new Date(now);
  const midnight = day => new Date(date.getFullYear(), date.getMonth(), day).getTime();
  const day = date.getDate();
  return { month: midnight(1), week: midnight(day - (date.getDay() + 6) % 7),
    days: Array.from({ length: 7 }, (_, i) => midnight(day - 6 + i)) };
}

export function summarizeBilling(rows, monthlyUsd, now, partial, ag) {
  const { month, week, days } = billingCalendar(now);
  const start = ag?.periodStartMs ?? week, end = ag?.periodEndMs ?? now;
  const models = new Map();
  const daily = days.map(t => {
    const d = new Date(t);
    return { start: t, label: (d.getMonth() + 1) + '/' + d.getDate(), ...totals() };
  });
  const current = totals(), weekly = totals(), comparison = totals();
  for (const row of rows) {
    if (row.time > now || !(row.input + row.output)) continue;
    if (row.time >= start && row.time <= end) add(comparison, row);
    if (row.time >= week) add(weekly, row);
    const point = daily.findLast(d => d.start <= row.time);
    if (point) add(point, row);
    if (row.time < month) continue;
    add(current, row);
    if (!models.has(row.model)) models.set(row.model, totals());
    add(models.get(row.model), row);
  }
  const elapsedDays = Math.max(1 / 24, (now - month) / 86400000);
  return { partial, monthlyUsd, today: finish(daily.at(-1)), week: finish(weekly),
    month: finish(current, monthlyUsd * elapsedDays / 30),
    comparison: finish(comparison, monthlyUsd * (ag?.periodDays ?? (now - start) / 86400000) / 30),
    daily: daily.map(d => finish(d)),
    models: [...models].map(([model, usage]) => ({ model, ...finish(usage) }))
      .sort((a, b) => (b.costUsd ?? -1) - (a.costUsd ?? -1) || b.tokens - a.tokens) };
}
