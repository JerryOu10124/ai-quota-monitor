import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { readFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const execFileAsync = promisify(execFile);
let cache;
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
}

export async function getDeepseekStatus(config, force = false) {
  const { key, keySource } = await resolveDeepseekKey(config, force);
  if (!key) {
    invalidateDeepseekCache();
    return { ...empty('unconfigured'), keySource };
  }
  const digest = await globalThis.crypto.subtle.digest('SHA-256', new TextEncoder().encode(key));
  const fingerprint = Buffer.from(digest).toString('hex');
  if (!force && cache?.fingerprint === fingerprint &&
      (!cache.result || Date.now() - cache.result.checkedAt < config.deepseekPollSec * 1000)) {
    return { ...await cache.request, keySource };
  }
  const entry = { fingerprint, request: checkBalance(key), result: null };
  cache = entry;
  entry.result = await entry.request;
  return { ...entry.result, keySource };
}
