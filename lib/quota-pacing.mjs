import fs from 'node:fs';
import path from 'node:path';
import { randomBytes } from 'node:crypto';

const HOUR = 3600_000;
const WEEK = 7 * 86400_000;
const EPSILON = 1e-12;
const pendingHistory = new Map();
const emptyCapacity = {
  estimatedCapUsd: null, estimatedRemainingUsd: null,
  estimatedCapTokens: null, estimatedRemainingTokens: null,
  confidence: 'unknown', observedRequests: 0, observedCostUsd: 0, hasRemoteGap: false,
};

export function cachePath(appRoot, filename) {
  if (!/^[\w.-]+$/.test(filename) || filename.includes('..')) throw new TypeError('Invalid cache filename.');
  const root = fs.realpathSync(path.resolve(appRoot));
  const data = path.join(root, 'data');
  const file = path.join(data, filename);
  for (const entry of [data, file]) {
    if (!fs.lstatSync(entry, { throwIfNoEntry: false })) continue;
    const relative = path.relative(root, fs.realpathSync(entry));
    if (relative.startsWith('..') || path.isAbsolute(relative)) throw new Error('Cache path escapes project.');
  }
  return file;
}

export function readProjectCache(appRoot, filename, fallback = []) {
  let file;
  try {
    file = cachePath(appRoot, filename);
    return { records: JSON.parse(fs.readFileSync(file, 'utf8')), canPersist: true, file };
  } catch (error) {
    return { records: fallback, canPersist: Boolean(file) &&
      (error.code === 'ENOENT' || error instanceof SyntaxError), file };
  }
}

// Synchronous writes serialize callers in this process through the rename.
export function writeProjectCache(appRoot, filename, records) {
  let temporary;
  try {
    const file = cachePath(appRoot, filename);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    temporary = file + '.' + process.pid + '.' + randomBytes(8).toString('hex') + '.tmp';
    fs.writeFileSync(temporary, JSON.stringify(records) + '\n', { flag: 'wx' });
    fs.renameSync(temporary, file);
    return true;
  } catch {
    if (temporary) {
      try { fs.rmSync(temporary, { force: true }); } catch {}
    }
    return false;
  }
}

export function normalizeQuotaSeries(points, start, end) {
  const byTime = new Map();
  for (const point of points) {
    if (!Number.isFinite(point?.t) || !Number.isFinite(point.pct) ||
        point.t < start || point.t > end) continue;
    byTime.set(point.t, { t: point.t, pct: Number(Math.min(100, Math.max(0, point.pct)).toFixed(1)) });
  }
  return [...byTime.values()].sort((a, b) => a.t - b.t).slice(-24);
}

export function poolKeyForModel(model = '') {
  return /claude|gpt/i.test(model) ? '3p' : 'gemini';
}

export function poolKeyForBucket(bucketId = '') {
  return /^3p/i.test(bucketId) ? '3p' : 'gemini';
}

export function computeWindowPacing({
  remainingPercent, resetsAt, windowMs, isExpired = false, now = Date.now(),
  warnPct = 20, cycleStartMs = null, capacity = null, measuredAt = now, series = [],
}) {
  const resolvedCycleStartMs = Number.isFinite(cycleStartMs) ? cycleStartMs
    : resetsAt > windowMs ? resetsAt - windowMs : null;
  const result = {
    burnRatePctPerHour: null, etaMs: null, willExhaustBeforeReset: false, status: 'idle',
    cycleStartMs: resolvedCycleStartMs, ...emptyCapacity, series: [],
  };
  for (const key of Object.keys(emptyCapacity)) {
    result[key] = capacity?.[key] ?? emptyCapacity[key];
  }
  if (isExpired || !Number.isFinite(remainingPercent) ||
      !Number.isFinite(resetsAt) || resetsAt <= now) return result;

  const exhausted = remainingPercent <= 0;
  const usedPct = exhausted ? 100 : 100 - remainingPercent;
  const refAt = Number.isFinite(measuredAt) ? measuredAt : now;
  if (resolvedCycleStartMs !== null) {
    result.series = normalizeQuotaSeries(series, resolvedCycleStartMs, Math.min(resetsAt, refAt, now));
  }
  if (usedPct >= 1 && resolvedCycleStartMs !== null) {
    const elapsedMs = Math.max(5 * 60_000, refAt - resolvedCycleStartMs);
    const rawRate = usedPct / (elapsedMs / HOUR);
    if (!exhausted && rawRate > 0) {
      result.etaMs = Math.round(refAt + (remainingPercent / rawRate) * HOUR);
      result.willExhaustBeforeReset = result.etaMs < resetsAt;
    }
    result.burnRatePctPerHour = Number(rawRate.toFixed(2));
  }
  if (exhausted) {
    return { ...result, etaMs: refAt, willExhaustBeforeReset: true, status: 'exhausted' };
  }
  if (remainingPercent <= 10 || (result.willExhaustBeforeReset &&
      result.etaMs - now <= Math.min(2 * HOUR, (resetsAt - now) * 0.5))) {
    result.status = 'danger';
  } else {
    result.status = result.willExhaustBeforeReset || remainingPercent <= warnPct ? 'warn' : 'safe';
  }
  return result;
}

export function usage(events, start, end, now, modelRatesFn) {
  let inputTokens = 0;
  let cacheReadTokens = 0;
  let outputTokens = 0;
  let costPerMillion = 0;
  let steps = 0;
  for (const event of events) {
    if (!Number.isFinite(event?.ts) || event.ts < start || event.ts >= end || event.ts > now) continue;
    const [inputRate, cacheRate, outputRate] = modelRatesFn(event);
    const { input = 0, cacheRead = 0, output = 0 } = event;
    inputTokens += input;
    cacheReadTokens += cacheRead;
    outputTokens += output;
    costPerMillion += input * inputRate + cacheRead * cacheRate + output * outputRate;
    steps += event.steps ?? 1;
  }
  const netTokens = inputTokens + outputTokens;
  return {
    fullTokens: netTokens + cacheReadTokens, netTokens, inputTokens, cacheReadTokens,
    outputTokens, estimatedCostUsd: costPerMillion / 1_000_000, steps,
  };
}

function estimateCapacity(fraction, totals, record) {
  const points = record?.points ?? [];
  const first = points[0];
  const delta = 1 - fraction;
  let hasRemoteGap = record?.hasRemoteGap === true ||
    Boolean(first && !record.truncated && first.fraction <= 0.95 && first.observedSteps === 0);
  let hasRegression = record?.hasRegression === true;
  let segDelta = 0;
  let segCost = 0;
  let segTokens = 0;
  let segSteps = 0;
  let zeroStepDelta = 0;
  let zeroStepStartAt = null;
  for (let index = 1; index < points.length; index++) {
    const prev = points[index - 1];
    const point = points[index];
    const dFrac = prev.fraction - point.fraction;
    const dSteps = point.observedSteps - prev.observedSteps;
    const dCost = point.observedCost - prev.observedCost;
    const dTok = point.observedTokens - prev.observedTokens;
    if (dSteps === 0 && dFrac >= 0) {
      zeroStepStartAt ??= prev.atMs;
      zeroStepDelta += dFrac;
      if (zeroStepDelta + EPSILON >= 0.02 && point.atMs - zeroStepStartAt >= 60_000) {
        hasRemoteGap = true;
      }
    } else {
      zeroStepDelta = 0;
      zeroStepStartAt = null;
    }
    if (dSteps < 0 || dTok < 0 || dCost < -EPSILON) hasRegression = true;
    if (dFrac > 0 && dSteps > 0 && dCost > 0 && dTok >= 0) {
      segDelta += dFrac;
      segCost += dCost;
      segTokens += dTok;
      segSteps += dSteps;
    }
  }
  if (record) {
    record.hasRemoteGap = hasRemoteGap;
    record.hasRegression = hasRegression;
  }
  if (hasRegression && !record.truncated && first?.observedSteps > 0) {
    segDelta += 1 - first.fraction;
    segCost += first.observedCost;
    segTokens += first.observedTokens;
    segSteps += first.observedSteps;
  }
  const segmented = hasRemoteGap || hasRegression;
  const effectiveDelta = segmented ? segDelta : delta;
  const effectiveCost = segmented ? segCost : totals.estimatedCostUsd;
  const effectiveTokens = segmented ? segTokens : totals.fullTokens;
  const effectiveSteps = segmented ? segSteps : totals.steps;
  const capacity = {
    observedRequests: totals.steps, observedCostUsd: totals.estimatedCostUsd, hasRemoteGap,
  };
  if (effectiveDelta + EPSILON >= 0.01 && effectiveSteps >= 3 && effectiveCost > 0) {
    capacity.estimatedCapUsd = effectiveCost / effectiveDelta;
    capacity.estimatedRemainingUsd = capacity.estimatedCapUsd * fraction;
    capacity.estimatedCapTokens = effectiveTokens / effectiveDelta;
    capacity.estimatedRemainingTokens = capacity.estimatedCapTokens * fraction;
    capacity.confidence = effectiveDelta + EPSILON >= 0.05 && effectiveSteps >= 8 ? 'medium' : 'low';
  }
  return capacity;
}

export function observeAntigravityPools({
  appRoot, buckets = [], events = [], modelRatesFn, now = Date.now(), warnPct = 20, snapshotAt = null,
  scopeKey = null,
}) {
  const pacing = new Map();
  const filename = 'quota-history.json';
  const cached = readProjectCache(appRoot, filename);
  const { file, canPersist } = cached;
  const records = (canPersist && pendingHistory.get(file)) ||
    (Array.isArray(cached.records) ? cached.records : []);
  const disabledIds = new Set(buckets.filter(bucket => bucket?.disabled).map(bucket => bucket.id));
  const effectiveObsAt = Number.isFinite(snapshotAt) && snapshotAt > 0 ? Math.min(snapshotAt, now) : now;
  const previousHistory = JSON.stringify(records);
  const history = records.filter(record =>
    typeof record?.id === 'string' && Number.isFinite(record.resetTimeMs) &&
    (record.scopeKey ?? null) === scopeKey && !disabledIds.has(record.id) &&
    record.resetTimeMs >= now - WEEK && Number.isFinite(record.lastAt) &&
    Array.isArray(record.points) && record.points.every(point =>
      Number.isFinite(point?.atMs) && Number.isFinite(point.fraction) &&
      point.fraction >= 0 && point.fraction <= 1 && Number.isFinite(point.observedCost) &&
      Number.isFinite(point.observedTokens) && Number.isFinite(point.observedSteps)));
  for (const bucket of buckets) {
    if (bucket?.disabled) continue;
    const { id, resetsAt, isExpired } = bucket ?? {};
    const fraction = Number.isFinite(bucket?.remainingPercent)
      ? bucket.remainingPercent / 100 : bucket?.remainingFraction;
    if (typeof id !== 'string' || !Number.isFinite(fraction) || fraction < 0 || fraction > 1) continue;
    const windowMs = /weekly/i.test(id) ? WEEK : 5 * HOUR;
    let cycleStartMs = null;
    let capacity = null;
    let series = [];
    if (Number.isFinite(resetsAt)) {
      cycleStartMs = resetsAt - windowMs;
      const previous = history.reduce((latest, record) => record.id === id &&
        record.resetTimeMs > (latest?.resetTimeMs ?? cycleStartMs) &&
        record.resetTimeMs < resetsAt ? record : latest, null);
      if (previous) {
        cycleStartMs = Math.max(cycleStartMs,
          Math.min(previous.resetTimeMs, previous.lastAt || previous.resetTimeMs));
      }
      const poolKey = poolKeyForBucket(id);
      const totals = usage(events.filter(event => event && poolKeyForModel(event.model) === poolKey),
        cycleStartMs, resetsAt, effectiveObsAt, modelRatesFn);
      let record = history.find(entry => entry.id === id && entry.resetTimeMs === resetsAt);
      if (!record && resetsAt >= now - WEEK) {
        record = { id, resetTimeMs: resetsAt, lastAt: effectiveObsAt, points: [],
          ...(scopeKey !== null ? { scopeKey } : {}) };
        history.push(record);
      }
      if (record && effectiveObsAt >= record.lastAt) {
        const last = record.points.at(-1);
        const regression = last && (totals.steps < last.observedSteps || totals.fullTokens < last.observedTokens ||
          totals.estimatedCostUsd + EPSILON < last.observedCost);
        if (regression || (fraction < 1 && (!last || Math.abs(last.fraction - fraction) + EPSILON >= 0.005 ||
            (fraction < last.fraction && totals.steps > last.observedSteps)))) {
          record.points.push({
            atMs: effectiveObsAt, fraction, observedCost: totals.estimatedCostUsd,
            observedTokens: totals.fullTokens, observedSteps: totals.steps,
          });
        }
        if (!Number.isFinite(snapshotAt) || record.lastSnapshotAt !== effectiveObsAt) {
          record.lastAt = effectiveObsAt;
          record.lastSnapshotAt = Number.isFinite(snapshotAt) ? effectiveObsAt : null;
        }
      }
      if (record?.points.length > 16) {
        record.points = record.points.slice(-16);
        record.truncated = true;
      }
      capacity = estimateCapacity(fraction, totals, record);
      series = record?.points.map(point => ({ t: point.atMs, pct: point.fraction * 100 })) ?? [];
    }
    pacing.set(id, computeWindowPacing({
      remainingPercent: Number.isFinite(bucket.remainingPercent) ? bucket.remainingPercent : fraction * 100,
      resetsAt, isExpired, windowMs, now, warnPct, cycleStartMs, capacity, measuredAt: effectiveObsAt, series,
    }));
  }
  const retained = history.sort((a, b) => b.lastAt - a.lastAt).slice(0, 64);
  if (canPersist && (pendingHistory.has(file) || JSON.stringify(retained) !== previousHistory)) {
    if (writeProjectCache(appRoot, filename, retained)) pendingHistory.delete(file);
    else pendingHistory.set(file, retained);
  }
  return pacing;
}
