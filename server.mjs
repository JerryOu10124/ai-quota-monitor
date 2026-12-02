import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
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
    saveConfig(initial);
    return initial;
  }
  const merged = { ...example, ...saved, antigravity: { ...example.antigravity, ...saved.antigravity } };
  if (!Object.prototype.hasOwnProperty.call(saved, 'pillDockEdge') &&
      Number.isFinite(saved?.pillX) && Number.isFinite(saved?.pillY)) {
    merged.pillDockEdge = 'none';
  }
  merged.autoConfigureConHost = typeof merged.autoConfigureConHost === 'boolean' ? merged.autoConfigureConHost : true;
  merged.pillAutoHide = typeof merged.pillAutoHide === 'boolean' ? merged.pillAutoHide : true;
  merged.pillDockEdge = VALID_DOCK_EDGES.has(merged.pillDockEdge) ? merged.pillDockEdge : 'top';
  return merged;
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
    autoConfigureConHost: current.autoConfigureConHost,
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

async function status(force = false, officialSnapshot) {
  const current = config;
  const [codex, antigravity, deepseek] = await Promise.all([
    getCodexStatus(current, force, APP_ROOT),
    getAntigravityStatus(
      current.antigravity, force, APP_ROOT, current.antigravityOfficialPollSec, officialSnapshot,
      current.codexWarnRemainingPct,
    ),
    getDeepseekStatus(current, force),
  ]);
  return {
    updatedAt: localIsoTimestamp(), pinned, hostname: os.hostname(),
    codex, antigravity, deepseek, config: await publicConfig(current),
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
  if (typeof body.autoConfigureConHost === 'boolean') next.autoConfigureConHost = body.autoConfigureConHost;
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
