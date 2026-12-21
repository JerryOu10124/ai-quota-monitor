import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { getCodexBilling } from './lib/codex-billing.mjs';
import { resolvePlan } from './lib/plans.mjs';
import { getCodexStatus } from './lib/codex.mjs';
import { getAntigravityStatus, syncOfficialAntigravityQuota } from './lib/antigravity.mjs';
import { resolveDeepseekKey, getDeepseekStatus, invalidateDeepseekCache } from './lib/deepseek.mjs';

const APP_ROOT = path.dirname(fileURLToPath(import.meta.url));
const CONFIG_FILE = path.join(APP_ROOT, 'config.json');
const PAGE_FILE = path.join(APP_ROOT, 'public', 'index.html');
const HOST = '127.0.0.1';
const DEFAULT_PORT = 18765;
const VALID_DOCK_EDGES = new Set(['none', 'top', 'left', 'right']);
const INSTANCE_TOKEN = process.env.AI_QUOTA_INSTANCE_TOKEN || crypto.randomBytes(16).toString('hex');

const hotkeyModifiers = new Map(['Ctrl', 'Alt', 'Shift', 'Win'].map(mod => [mod.toLowerCase(), mod]));
const newConfigFields = {
  hotkey: ['Ctrl+Alt+Q', value => {
    if (typeof value !== 'string' || value === '') return value === '' ? '' : undefined;
    const parts = value.split('+');
    const rawKey = parts.pop();
    if (!/^(?:[A-Za-z0-9]|[Ff](?:[1-9]|1[0-2]))$/.test(rawKey)) return;
    const key = rawKey.toUpperCase();
    const mods = parts.map(mod => (/^[A-Za-z]+$/.test(mod) ? hotkeyModifiers.get(mod.toLowerCase()) : undefined));
    if (mods.length < 1 || mods.length > 3 || mods.includes(undefined) ||
        new Set(mods).size !== mods.length) return;
    return [...mods, key].join('+');
  }],
  pillHoverOpenFlyout: [false, value => typeof value === 'boolean' ? value : undefined],
  codexAutoMonthly: [true, value => typeof value === 'boolean' ? value : undefined],
  antigravityAutoMonthly: [true, value => typeof value === 'boolean' ? value : undefined],
  codexSubscriptionUsd: [20, value => Number.isFinite(value) && value >= 0 && value <= 10000 ? value : undefined],
  subscriptionUsd: [20, value => Number.isFinite(value) && value >= 0 && value <= 10000 ? value : undefined],
};

function normalizeNewConfig(current) {
  for (const [field, [fallback, validate]] of Object.entries(newConfigFields)) {
    current[field] = validate(current[field]) ?? fallback;
  }
  return current;
}

function readJson(file) {
  return JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, ''));
}

function saveConfig(config) {
  const temporary = CONFIG_FILE + '.tmp';
  try {
    fs.writeFileSync(temporary, JSON.stringify(config, null, 2) + '\n');
    fs.renameSync(temporary, CONFIG_FILE);
  } catch (error) {
    try { fs.unlinkSync(temporary); } catch { /* The temp file may not exist. */ }
    throw error;
  }
}

function loadConfig() {
  const example = readJson(path.join(APP_ROOT, 'config.example.json'));
  let saved;
  try {
    saved = readJson(CONFIG_FILE);
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    const initial = { ...example, antigravity: { ...example.antigravity } };
    if (!initial.antigravity.dataDir) {
      try {
        const dashboard = readJson('D:\\antigravity-usage-dashboard\\config.json');
        if (typeof dashboard?.dataDir === 'string') initial.antigravity.dataDir = dashboard.dataDir;
      } catch { /* The other application is optional. */ }
    }
    saveConfig(normalizeNewConfig(initial));
    return initial;
  }
  const merged = { ...example, ...saved, antigravity: { ...example.antigravity, ...saved.antigravity } };
  // Previous releases always saved 20, even if the user never edited the field.
  for (const [mode, amount] of [['codexAutoMonthly', 'codexSubscriptionUsd'], ['antigravityAutoMonthly', 'subscriptionUsd']]) {
    if (!Object.hasOwn(saved, mode)) merged[mode] = !Number.isFinite(saved[amount]) || saved[amount] === 20 || saved[amount] < 0 || saved[amount] > 10000;
  }
  if (!Object.prototype.hasOwnProperty.call(saved, 'pillDockEdge') &&
      Number.isFinite(saved?.pillX) && Number.isFinite(saved?.pillY)) {
    merged.pillDockEdge = 'none';
  }
  delete merged.autoConfigureConHost;
  delete merged.machineAliases;
  merged.pillAutoHide = typeof merged.pillAutoHide === 'boolean' ? merged.pillAutoHide : true;
  merged.pillDockEdge = VALID_DOCK_EDGES.has(merged.pillDockEdge) ? merged.pillDockEdge : 'top';
  return normalizeNewConfig(merged);
}

let config;
try {
  config = loadConfig();
} catch {
  console.error('Unable to load AI Quota Monitor configuration.');
  process.exit(1);
}
const port = Number.isInteger(config.port) && config.port > 0 && config.port <= 65535
  ? config.port
  : DEFAULT_PORT;

let pinned = false;
let pendingPin = Promise.resolve();

async function publicConfig(current) {
  const { key, keySource } = await resolveDeepseekKey(current);
  const hint = key.length > 7 ? 'sk-****' + key.slice(-4) : key ? '****' : '';
  const {
    dataDir, mergeCrossDevice, fiveHourCapUsd, weeklyCapUsd, fiveHourResetAnchor, weeklyResetAnchor,
  } = current.antigravity;
  return {
    port,
    hasDeepseekApiKey: Boolean(key),
    deepseekKeySource: keySource,
    deepseekApiKeyHint: key && hint.includes(key) ? '' : hint,
    deepseekLowBalance: current.deepseekLowBalance,
    codexWarnRemainingPct: current.codexWarnRemainingPct,
    refreshIntervalSec: current.refreshIntervalSec,
    codexPollSec: current.codexPollSec,
    deepseekPollSec: current.deepseekPollSec,
    antigravityOfficialPollSec: current.antigravityOfficialPollSec,
    uiMode: current.uiMode,
    flyoutPinned: current.flyoutPinned,
    pillX: current.pillX,
    pillY: current.pillY,
    pillAutoHide: current.pillAutoHide,
    pillDockEdge: current.pillDockEdge,
    hotkey: current.hotkey,
    pillHoverOpenFlyout: current.pillHoverOpenFlyout,
    codexSubscriptionUsd: current.codexSubscriptionUsd,
    codexAutoMonthly: current.codexAutoMonthly,
    antigravityAutoMonthly: current.antigravityAutoMonthly,
    subscriptionUsd: current.subscriptionUsd,
    antigravity: {
      dataDir, mergeCrossDevice, fiveHourCapUsd, weeklyCapUsd, fiveHourResetAnchor, weeklyResetAnchor,
    },
  };
}

function localIsoTimestamp() {
  const now = new Date();
  const offsetMinutes = -now.getTimezoneOffset();
  const offsetHours = String(Math.floor(Math.abs(offsetMinutes) / 60)).padStart(2, '0');
  const minutes = String(Math.abs(offsetMinutes) % 60).padStart(2, '0');
  const local = new Date(now.getTime() + offsetMinutes * 60_000);
  return local.toISOString().slice(0, -1) + (offsetMinutes < 0 ? '-' : '+') + offsetHours + ':' + minutes;
}

async function status(targets = false, officialSnapshot) {
  const current = config;
  const force = provider => typeof targets === 'boolean' ? targets : targets[provider] === true;
  const [codex, antigravity, deepseek] = await Promise.all([
    getCodexStatus(current, force('codex'), APP_ROOT),
    getAntigravityStatus(
      { ...current.antigravity, subscriptionUsd: current.subscriptionUsd, antigravityAutoMonthly: current.antigravityAutoMonthly },
      force('antigravity'), APP_ROOT, current.antigravityOfficialPollSec, officialSnapshot,
      current.codexWarnRemainingPct,
    ),
    getDeepseekStatus(current, force('deepseek'), APP_ROOT),
  ]);
  const plan = resolvePlan('codex', codex.planType, current);
  return {
    updatedAt: localIsoTimestamp(), pinned, hostname: os.hostname(),
    codex: { ...codex, planLabel: plan.label, suggestedMonthlyUsd: plan.suggestedMonthlyUsd,
      autoMonthly: plan.autoMonthly, billing: await getCodexBilling(plan.monthlyUsd, antigravity.insights) },
    antigravity, deepseek, config: await publicConfig(current),
  };
}

function json(response, code, payload) {
  response.writeHead(code, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
  });
  response.end(JSON.stringify(payload));
}

async function readBody(request) {
  const chunks = [];
  let length = 0;
  for await (const chunk of request) {
    length += chunk.length;
    if (length <= 32 * 1024) chunks.push(chunk);
  }
  if (length > 32 * 1024) throw new TypeError('Body too large.');
  const text = Buffer.concat(chunks).toString('utf8').trim();
  const body = text ? JSON.parse(text) : {};
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    throw new TypeError('Expected a JSON object.');
  }
  return body;
}

async function updateConfig(body) {
  const next = { ...config, antigravity: { ...config.antigravity } };
  if ('codexSubscriptionUsd' in body && !('codexAutoMonthly' in body)) next.codexAutoMonthly = false;
  if ('subscriptionUsd' in body && !('antigravityAutoMonthly' in body)) next.antigravityAutoMonthly = false;
  for (const [field, [, validate]] of Object.entries(newConfigFields)) {
    if (!Object.hasOwn(body, field)) continue;
    const value = validate(body[field]);
    if (value === undefined) throw new TypeError('Invalid ' + field + '.');
    next[field] = value;
  }
  if (body.clearDeepseekApiKey === true) {
    next.deepseekApiKey = '';
  } else if (typeof body.deepseekApiKey === 'string' && body.deepseekApiKey.trim()) {
    next.deepseekApiKey = body.deepseekApiKey.trim();
  }
  for (const field of [
    'deepseekLowBalance', 'codexWarnRemainingPct', 'refreshIntervalSec', 'codexPollSec', 'deepseekPollSec',
    'antigravityOfficialPollSec',
  ]) {
    if (Number.isFinite(body[field]) && body[field] >= 0) next[field] = body[field];
  }

  if (body.uiMode === 'flyout' || body.uiMode === 'pill') next.uiMode = body.uiMode;
  if (typeof body.flyoutPinned === 'boolean') next.flyoutPinned = body.flyoutPinned;
  if (typeof body.pillAutoHide === 'boolean') next.pillAutoHide = body.pillAutoHide;
  if (typeof body.pillDockEdge === 'string' && VALID_DOCK_EDGES.has(body.pillDockEdge)) {
    next.pillDockEdge = body.pillDockEdge;
  }
  for (const field of ['pillX', 'pillY']) {
    if (body[field] === null || Number.isFinite(body[field])) next[field] = body[field];
  }

  const usage = body.antigravity;
  if (usage) {
    for (const field of ['dataDir', 'fiveHourResetAnchor', 'weeklyResetAnchor']) {
      if (typeof usage[field] === 'string') next.antigravity[field] = usage[field];
    }
    if (typeof usage.mergeCrossDevice === 'boolean') next.antigravity.mergeCrossDevice = usage.mergeCrossDevice;
    for (const field of ['fiveHourCapUsd', 'weeklyCapUsd']) {
      if (Number.isFinite(usage[field])) next.antigravity[field] = usage[field];
    }
  }

  saveConfig(next);
  if (next.deepseekApiKey !== config.deepseekApiKey) invalidateDeepseekCache();
  config = next;
  return status();
}

async function route(request, response) {
  const { method, url } = request;
  const host = request.headers.host;
  if (host !== HOST + ':' + port && host !== 'localhost:' + port) {
    return json(response, 403, { error: 'Invalid host.' });
  }
  if (method === 'POST' && request.headers.origin && request.headers.origin !== 'http://' + host) {
    return json(response, 403, { error: 'Invalid origin.' });
  }

  switch (method + ' ' + url?.split('?')[0]) {
    case 'GET /': {
      const page = await fs.promises.readFile(PAGE_FILE);
      response.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
      return response.end(page);
    }
    case 'GET /api/health':
      return json(response, 200, {
        ok: true, app: 'ai-quota-monitor', appRoot: APP_ROOT, pid: process.pid, port,
        instanceToken: INSTANCE_TOKEN,
      });
    case 'GET /api/status':
      return json(response, 200, await status());
    case 'POST /api/refresh':
      return json(response, 200, await status(true));
    case 'POST /api/refresh/codex':
      await readBody(request);
      return json(response, 200, await status({ codex: true }));
    case 'POST /api/refresh/deepseek':
      await readBody(request);
      return json(response, 200, await status({ deepseek: true }));
    case 'POST /api/antigravity/sync-official':
      return json(response, 200, await status(false, syncOfficialAntigravityQuota(APP_ROOT)));
    case 'POST /api/config':
      return json(response, 200, await updateConfig(await readBody(request)));
    case 'POST /api/window/pin': {
      const body = await readBody(request);
      if (process.platform === 'win32' && process.env.AI_QUOTA_ISOLATED_DESKTOP === '1') {
        return json(response, 200, { ok: true, pinned: false, foundWindow: false });
      }
      const pinRequest = pendingPin.then(async () => {
        const { setWindowTopmost } = await import('./lib/window.mjs');
        const next = typeof body.pinned === 'boolean' ? body.pinned : !pinned;
        const result = await setWindowTopmost('AI Quota Monitor', next);
        pinned = next;
        return { ok: result.ok, pinned, foundWindow: result.foundWindow };
      });
      pendingPin = pinRequest.catch(() => {});
      return json(response, 200, await pinRequest);
    }
    default:
      return json(response, 404, { error: 'Not found.' });
  }
}

const server = http.createServer((request, response) => {
  route(request, response).catch(error => {
    if (error instanceof SyntaxError || error instanceof TypeError) {
      json(response, 400, { error: 'Invalid request body.' });
    } else {
      json(response, 500, { error: 'Unable to complete the request.' });
    }
  });
});
server.on('error', () => {
  console.error('Unable to start AI Quota Monitor on ' + HOST + ':' + port + '.');
  process.exitCode = 1;
});
server.listen(port, HOST);
