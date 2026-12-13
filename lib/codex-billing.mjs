import { billingCalendar, summarizeBilling } from './billing.mjs';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createInterface } from 'node:readline';

// Standard API USD per million tokens: input, cache read, output.
// https://developers.openai.com/api/docs/pricing/
const rates = new Map([
  ['gpt-6.3-astra', [8, 0.4, 40]],
  ['gpt-6.2-astra', [8, 0.4, 40]],
  ['gpt-6.2-sol', [2, 0.1, 10]],
  ['gpt-6.1-terra', [1, 0.05, 5]],
  ['gpt-6-luna', [0.1, 0.01, 0.5]],
]);

async function readUsage(file) {
  const rows = [];
  let model = 'unknown', previous = null;
  const stream = fs.createReadStream(file, { encoding: 'utf8' });
  const lines = createInterface({ input: stream, crlfDelay: Infinity });
  for await (const line of lines) {
    if (!line.includes('"turn_context"') && !line.includes('"token_count"')) continue;
    let event;
    try { event = JSON.parse(line); } catch { continue; }
    const p = event.payload;
    if (event.type === 'turn_context') {
      model = typeof p?.model === 'string' && /^[\w.:-]{1,96}$/.test(p.model) ? p.model : 'unknown';
      continue;
    }
    if (event.type !== 'event_msg' || p?.type !== 'token_count') continue;
    const info = p.info;
    const usage = info?.last_token_usage;
    const time = Date.parse(event.timestamp);
    if (!usage || !Number.isFinite(time)) continue;
    const cumulative = info.total_token_usage?.total_tokens;
    // Quota-only notifications can replay the previous turn's usage.
    if (Number.isFinite(cumulative) && previous === cumulative) continue;
    previous = cumulative;
    const { input_tokens: input, output_tokens: output, cached_input_tokens: cached = 0,
      cache_write_input_tokens: writes = 0 } = usage;
    if (![input, output, cached, writes].every(n => Number.isSafeInteger(n) && n >= 0) || cached + writes > input) continue;
    if (!input && !output) continue;
    rows.push({ time, model, input, cached, output, writes, cumulative });
  }
  return rows;
}

// Cache numeric events only. Re-read changed files, including truncated sessions.
const cache = new Map();
async function scan(root, cutoff) {
  const rows = [], active = new Set();
  let partial = false;
  async function visit(dir, optional = false) {
    let entries;
    try { entries = await fs.promises.readdir(dir, { withFileTypes: true }); }
    catch (e) { if (!optional || e.code !== 'ENOENT') partial = true; return; }
    for (const entry of entries) {
      const file = path.join(dir, entry.name);
      if (entry.isDirectory()) { await visit(file); continue; }
      if (!entry.isFile() || !entry.name.endsWith('.jsonl')) continue;
      try {
        const { size, mtimeMs } = await fs.promises.stat(file);
        if (mtimeMs < cutoff) continue;
        active.add(file);
        let item = cache.get(file);
        if (item?.size !== size || item.mtimeMs !== mtimeMs) {
          item = { size, mtimeMs, events: await readUsage(file) };
          cache.set(file, item);
        }
        for (const event of item.events) if (event.time >= cutoff) rows.push(event);
      } catch { partial = true; }
    }
  }
  await visit(path.join(root, 'sessions'));
  await visit(path.join(root, 'archived_sessions'), true);
  for (const file of cache.keys()) if (!active.has(file)) cache.delete(file);
  return { rows, partial };
}

function* pricedCalls(rows) {
  const seen = new Set();
  for (const row of rows) {
    const { time, model, input, cached, output, writes, cumulative } = row;
    // Forked and archived rollouts may contain an identical historical prefix.
    const key = [time, model, cumulative, input, cached, output, writes].join('/');
    if (seen.has(key)) continue;
    seen.add(key);
    const rate = rates.get(model);
    if (!rate) { yield row; continue; }
    const long = input > 272000;
    const [base, read, out] = rate;
    // Use 30-minute writes (1.25x) when retention is not recorded.
    const costUsd = (((input - cached + writes * 0.25) * base + cached * read) * (long ? 2 : 1)
      + output * out * (long ? 1.5 : 1)) / 1e6;
    const savingsUsd = cached * (base - read) * (long ? 2 : 1) / 1e6;
    yield { ...row, costUsd, savingsUsd };
  }
}

export async function getCodexBilling(monthlyUsd, ag, now = Date.now(), root = path.join(os.homedir(), '.codex')) {
  const { month, week, days } = billingCalendar(now);
  const { rows, partial } = await scan(root, Math.min(month, week, days[0], ag?.periodStartMs ?? week));
  return summarizeBilling(pricedCalls(rows), monthlyUsd, now, partial, ag);
}
