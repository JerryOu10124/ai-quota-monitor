import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { readFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { readProjectCache, writeProjectCache } from './quota-pacing.mjs';

const execFileAsync = promisify(execFile);
const APP_ROOT = fileURLToPath(new URL('..', import.meta.url));
const HISTORY_FILE = 'deepseek-history.json';
const HOUR = 3600_000;
const DAY = 24 * HOUR;
const balanceRequests = new Map();
let cache;
let credentialGeneration = 0;
let requestOrder = 0;
let latestResolvedOrder = 0;
let latestRequestedFingerprint;
let userKeyCache;
let userKeyRequest;

function empty(status, checkedAt = null, error = null) {
  return { status, error, checkedAt, isAvailable: null, balances: [] };
}

function trimmed(value) {
  return typeof value === 'string' ? value.trim() : '';
}

async function queryWindowsUserKey() {
  const options = { encoding: 'utf8', windowsHide: true, timeout: 2000 };
  try {
    const { stdout } = await execFileAsync('reg.exe', ['query', 'HKCU\\Environment', '/v', 'DEEPSEEK_API_KEY'], options);
    const key = trimmed(stdout.match(/^\s*DEEPSEEK_API_KEY\s+REG_(?:EXPAND_)?SZ[ \t]+([^\r\n]*)/im)?.[1]);
    if (key) return key;
  } catch {
    // PowerShell also handles environments where reg.exe is unavailable.
  }
  try {
    const { stdout } = await execFileAsync('powershell.exe', [
      '-NoProfile', '-WindowStyle', 'Hidden', '-Command',
      "[Environment]::GetEnvironmentVariable('DEEPSEEK_API_KEY','User')",
    ], options);
    return trimmed(stdout);
  } catch {
    return '';
  }
}

async function readWindowsUserKey(force) {
  if (process.platform !== 'win32') return '';
  if (userKeyRequest) return userKeyRequest;
  if (!force && userKeyCache && Date.now() - userKeyCache.checkedAt < 60_000) {
    return userKeyCache.key;
  }
  userKeyRequest = queryWindowsUserKey().then(key => {
    userKeyCache = { key, checkedAt: Date.now() };
    return key;
  }).finally(() => { userKeyRequest = undefined; });
  return userKeyRequest;
}

export async function resolveDeepseekKey(config, force = false) {
  let key = trimmed(config.deepseekApiKey);
  if (key) return { key, keySource: 'config' };
  key = trimmed(process.env.DEEPSEEK_API_KEY);
  if (key) return { key, keySource: 'env' };
  key = await readWindowsUserKey(force);
  if (key) return { key, keySource: 'user_env' };
  try {
    const file = path.join(os.homedir(), '.deepseek', 'config.json');
    const settings = JSON.parse(readFileSync(file, 'utf8').replace(/^\uFEFF/, ''));
    key = trimmed(settings?.api_key) || trimmed(settings?.apiKey);
    if (key) return { key, keySource: 'deepseek_config' };
  } catch {
    // The separate DeepSeek config is optional.
  }
  return { key: '', keySource: 'none' };
}

export async function getDeepseekKey(config) {
  return (await resolveDeepseekKey(config)).key;
}

async function checkBalance(key) {
  try {
    const response = await fetch('https://api.deepseek.com/user/balance', {
      method: 'GET',
      headers: { Authorization: 'Bearer ' + key, Accept: 'application/json' },
      signal: AbortSignal.timeout(8000),
      redirect: 'error',
    });
    if (!response.ok) {
      await response.body?.cancel();
      if (response.status === 401 || response.status === 403) {
        return empty('auth_error', Date.now(), 'DeepSeek rejected the API key.');
      }
      return empty('error', Date.now(), 'DeepSeek returned HTTP ' + response.status + '.');
    }
    const data = await response.json();
    if (typeof data?.is_available !== 'boolean' || !Array.isArray(data.balance_infos)) {
      return empty('error', Date.now(), 'DeepSeek returned an invalid balance response.');
    }
    const balances = data.balance_infos.map(item => ({
      currency: item.currency,
      totalBalance: Number(item.total_balance),
      grantedBalance: Number(item.granted_balance),
      toppedUpBalance: Number(item.topped_up_balance),
    }));
    if (balances.some(item => typeof item.currency !== 'string' || item.currency.includes(key) ||
      ![item.totalBalance, item.grantedBalance, item.toppedUpBalance].every(Number.isFinite))) {
      return empty('error', Date.now(), 'DeepSeek returned an invalid balance response.');
    }
    return { status: 'ok', error: null, checkedAt: Date.now(), isAvailable: data.is_available, balances };
  } catch {
    return empty('error', Date.now(), 'Unable to check the DeepSeek balance.');
  }
}

export function invalidateDeepseekCache() {
  cache = undefined;
  latestRequestedFingerprint = undefined;
  credentialGeneration++;
}

function balanceInsights(result, appRoot, fingerprint, persist) {
  const active = result.isAvailable && (result.balances.find(item => item.currency === 'CNY') ?? result.balances[0]);
  if (!active) return { currency: null, dailyBurn: null, estimatedDaysLeft: null, sampleCount: 0, series: [] };
  const now = Date.now();
  const saved = readProjectCache(appRoot, HISTORY_FILE, {});
  const history = Object.create(null);
  for (const [namespace, samples] of Object.entries(saved.records ?? {})) {
    if (!/^[a-f0-9]{12}:/.test(namespace) || !Array.isArray(samples)) continue;
    const points = samples.filter(point => Number.isFinite(point?.t) && point.t >= now - 14 * DAY &&
      point.t <= now && Number.isFinite(point.balance)).sort((a, b) => a.t - b.t).slice(-48);
    if (points.length) history[namespace] = points.map(({ t, balance }) => ({ t, balance }));
  }
  const prefix = fingerprint.slice(0, 12) + ':';
  for (const { currency, totalBalance } of result.balances) {
    const points = history[prefix + currency] ?? [];
    const last = points.at(-1);
    const t = result.checkedAt;
    if (persist && t >= (last?.t ?? 0) &&
        (!last || Math.abs(totalBalance - last.balance) >= 0.005 || t - last.t >= HOUR)) {
      if (last?.t === t) points.pop();
      points.push({ t, balance: totalBalance });
      history[prefix + currency] = points.slice(-48);
    }
  }
  if (persist && saved.canPersist && JSON.stringify(history) !== JSON.stringify(saved.records)) {
    writeProjectCache(appRoot, HISTORY_FILE, history);
  }
  const series = history[prefix + active.currency] ?? [];
  let start = 0;
  for (let i = 1; i < series.length; i++) {
    if (series[i].balance > series[i - 1].balance + 0.005) start = i;
  }
  const sampleCount = series.length - start;
  const first = series[start];
  const latest = series.at(-1);
  let dailyBurn = null;
  let estimatedDaysLeft = null;
  if (sampleCount >= 2 && latest.t - first.t >= HOUR &&
      now - latest.t <= 7 * DAY && first.balance - latest.balance > 0.005) {
    const rawBurn = (first.balance - latest.balance) / ((latest.t - first.t) / DAY);
    dailyBurn = Number(rawBurn.toFixed(2));
    estimatedDaysLeft = Math.round(active.totalBalance / rawBurn);
  }
  return { currency: active.currency, dailyBurn, estimatedDaysLeft, sampleCount, series: series.slice(-24) };
}

export async function getDeepseekStatus(config, force = false, appRoot = APP_ROOT) {
  const generation = credentialGeneration;
  const order = ++requestOrder;
  const { key, keySource } = await resolveDeepseekKey(config, force);
  const fingerprint = key ? createHash('sha256').update(key).digest('hex') : null;
  if (generation === credentialGeneration && order >= latestResolvedOrder) {
    latestResolvedOrder = order;
    latestRequestedFingerprint = fingerprint;
    if (cache?.fingerprint !== fingerprint) cache = undefined;
  }
  let result;
  let persist = false;
  if (!key) {
    result = empty('unconfigured');
  } else if (!force && !balanceRequests.has(fingerprint) && cache?.fingerprint === fingerprint &&
      Date.now() - cache.result.checkedAt < config.deepseekPollSec * 1000) {
    result = cache.result;
  } else {
    let request = balanceRequests.get(fingerprint);
    if (!request) {
      request = checkBalance(key).finally(() => balanceRequests.delete(fingerprint));
      balanceRequests.set(fingerprint, request);
    }
    result = await request;
    persist = generation === credentialGeneration && latestRequestedFingerprint === fingerprint;
    if (persist) cache = { fingerprint, result };
  }
  return { ...result, keySource, insights: balanceInsights(result, appRoot, fingerprint, persist) };
}
