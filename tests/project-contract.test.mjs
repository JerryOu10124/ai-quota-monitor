import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import fs from 'node:fs/promises';
import { request as httpRequest } from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { createInterface } from 'node:readline';
import test from 'node:test';

const project = new URL('../', import.meta.url);

test('runtime package declares no external npm dependencies', async () => {
  const pkg = JSON.parse(await fs.readFile(new URL('package.json', project), 'utf8'));
  for (const key of ['dependencies', 'optionalDependencies', 'peerDependencies']) {
    assert.deepEqual(Object.keys(pkg[key] ?? {}), [], key);
  }
  assert.equal(pkg.bundleDependencies ?? pkg.bundledDependencies ?? false, false);
});

test('first-run server uses project-local state, loopback transport and redacted status', { timeout: 10000 }, async t => {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'ai-quota-contract-'));
  t.after(() => fs.rm(root, { recursive: true, force: true }));
  await fs.mkdir(path.join(root, 'lib'));
  await fs.mkdir(path.join(root, 'public'));
  const write = (file, contents) => fs.writeFile(path.join(root, file), contents);
  const json = async file => JSON.parse(await fs.readFile(path.join(root, file), 'utf8'));
  const example = JSON.parse(await fs.readFile(new URL('config.example.json', project), 'utf8'));
  assert.equal(example.port, 18765);
  const secret = 'sk-synthetic-project-contract-fixture';
  const envSecret = 'sk-synthetic-environment-fixture';
  const page = '<title>AI Quota Monitor</title>';
  const quota = { status: 'ok', marker: 'synthetic official quota' };
  await Promise.all([
    ...['server.mjs', 'lib/plans.mjs', 'lib/deepseek.mjs', 'lib/quota-pacing.mjs'].map(file =>
      fs.copyFile(new URL(file, project), path.join(root, file))),
    write('config.example.json', JSON.stringify({ ...example,
      deepseekApiKey: secret, antigravity: { ...example.antigravity, dataDir: 'fixture' },
    })),
    write('public/index.html', page),
    write('lib/codex.mjs', 'export const getCodexStatus = (_, force) => ({ force });'),
    write('lib/codex-billing.mjs', 'export const getCodexBilling = monthlyUsd => ({ monthlyUsd });'),
    write('lib/antigravity.mjs', `
      export const getAntigravityStatus = async (_, force, root, poll, snapshot) => ({ force, snapshot: await snapshot });
      export const syncOfficialAntigravityQuota = () => Promise.resolve(${JSON.stringify(quota)});
    `),
    write('fixture.cjs', `
      const { Server } = require('node:net');
      const listen = Server.prototype.listen;
      Server.prototype.listen = function (port, host) {
        if (port !== 18765 || host !== '127.0.0.1') throw new Error('Expected default loopback bind');
        this.once('listening', () => console.log('fixture-listen=' + this.address().port));
        return listen.call(this, 0, host);
      };
      global.fetch = async (url, options) => {
        const configured = options.headers.Authorization === 'Bearer ' + process.env.FIXTURE_KEY;
        const inherited = options.headers.Authorization === 'Bearer ' + process.env.DEEPSEEK_API_KEY;
        if (url !== 'https://api.deepseek.com/user/balance' || options.method !== 'GET' || (!configured && !inherited)) {
          throw new Error('Unexpected fixture request');
        }
        return new Response(JSON.stringify({ is_available: true, balance_infos: [{
          currency: 'CNY', total_balance: configured ? 18 : 19, granted_balance: 0, topped_up_balance: configured ? 18 : 19
        }] }), { status: 200 });
      };
    `),
  ]);

  const instanceToken = 'synthetic-instance-token';
  const child = spawn(process.execPath, ['--require', path.join(root, 'fixture.cjs'), path.join(root, 'server.mjs')], {
    cwd: os.tmpdir(), windowsHide: true, stdio: ['ignore', 'pipe', 'pipe'],
    env: { ...process.env, NODE_OPTIONS: '', HOME: root, USERPROFILE: root, FIXTURE_KEY: secret,
      DEEPSEEK_API_KEY: envSecret, AI_QUOTA_INSTANCE_TOKEN: instanceToken },
  });
  const exited = once(child, 'close');
  let logs = '';
  child.stdout.on('data', chunk => { logs += chunk; });
  child.stderr.on('data', chunk => { logs += chunk; });
  const lines = createInterface({ input: child.stdout });
  const listener = once(lines, 'line', { signal: t.signal });
  try {
    const [line] = await Promise.race([listener, exited.then(() => { throw new Error(logs); })]);
    assert.match(line, /^fixture-listen=\d+$/);
    const port = Number(line.split('=')[1]);
    const request = (route, { method = 'GET', host = '127.0.0.1:18765', origin, body } = {}) =>
      new Promise((resolve, reject) => {
        const headers = origin === undefined ? { host } : { host, origin };
        const req = httpRequest({ host: '127.0.0.1', port, path: route, method, headers, signal: t.signal }, response => {
          let text = '';
          response.setEncoding('utf8');
          response.on('data', chunk => { text += chunk; });
          response.on('end', () => {
            try {
              assert.ok(!text.includes(secret) && !text.includes(envSecret), 'raw synthetic credential in HTTP response');
              resolve({ code: response.statusCode, type: response.headers['content-type'], text });
            } catch (error) { reject(error); }
          });
          response.on('error', reject);
        });
        req.on('error', reject);
        req.end(body === undefined ? undefined : JSON.stringify(body));
      });

    assert.deepEqual(await request('/'), { code: 200, type: 'text/html; charset=utf-8', text: page });
    const health = await request('/api/health');
    assert.equal(health.code, 200);
    assert.deepEqual(JSON.parse(health.text), {
      ok: true, app: 'ai-quota-monitor', appRoot: root, pid: child.pid, port: 18765, instanceToken,
    });
    const initial = await json('config.json');
    assert.equal(initial.antigravity.dataDir, 'fixture');
    assert.equal(initial.deepseekApiKey, secret);
    assert.equal((await request('/api/status', { host: 'wrong.invalid:18765' })).code, 403);
    assert.equal((await request('/api/refresh/deepseek', { method: 'POST', origin: 'https://wrong.invalid' })).code, 403);

    const status = await request('/api/status');
    assert.equal(status.code, 200);
    const configured = JSON.parse(status.text);
    assert.equal(configured.hostname, os.hostname());
    assert.equal(configured.config.deepseekKeySource, 'config');
    assert.equal(configured.config.deepseekApiKeyHint, 'sk-****ture');
    assert.equal(configured.deepseek.balances[0].totalBalance, 18);
    assert.equal(configured.codex.force, false);
    assert.equal(configured.antigravity.force, false);

    const sync = await request('/api/antigravity/sync-official', { method: 'POST' });
    assert.equal(sync.code, 200);
    const synced = JSON.parse(sync.text);
    assert.deepEqual(synced.antigravity.snapshot, quota);
    assert.deepEqual(Object.keys(synced), Object.keys(configured));
    const emptyRefresh = await request('/api/refresh/codex', { method: 'POST', origin: 'http://127.0.0.1:18765' });
    assert.equal(emptyRefresh.code, 200);
    assert.equal(JSON.parse(emptyRefresh.text).codex.force, true);

    const cleared = await request('/api/config', { method: 'POST', body: { clearDeepseekApiKey: true } });
    assert.equal(cleared.code, 200);
    assert.equal((await json('config.json')).deepseekApiKey, '');
    const inherited = JSON.parse(cleared.text);
    assert.equal(inherited.config.deepseekKeySource, 'env');
    assert.equal(inherited.deepseek.balances[0].totalBalance, 19);
    const history = await fs.readFile(path.join(root, 'data', 'deepseek-history.json'), 'utf8');
    assert.ok(!history.includes(secret) && !history.includes(envSecret) && !history.includes('sk-****'));
    const records = Object.entries(JSON.parse(history));
    assert.equal(records.length, 2);
    for (const [fingerprintAndCurrency, samples] of records) {
      assert.match(fingerprintAndCurrency, /^[a-f0-9]{12}:CNY$/);
      assert.equal(samples.length, 1);
      assert.deepEqual(Object.keys(samples[0]).sort(), ['balance', 't']);
      assert.ok(Number.isSafeInteger(samples[0].t));
    }
  } finally {
    lines.close();
    if (child.exitCode === null && child.signalCode === null) child.kill();
    await exited;
  }
  assert.ok(!logs.includes(secret) && !logs.includes(envSecret), 'raw synthetic credential in server logs');
});
