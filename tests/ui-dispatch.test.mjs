import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const HTML = fs.readFileSync(path.join(ROOT, 'public', 'index.html'), 'utf8');

function createElementStub() {
  return {
    textContent: '',
    innerHTML: '',
    className: '',
    value: '',
    disabled: false,
    style: {},
    classList: { add() {}, remove() {} },
    onclick: null,
    onsubmit: null,
  };
}

function loadUiLogic() {
  const match = HTML.match(/<script>([\s\S]*?)<\/script>/);
  assert.ok(match, 'inline script must exist in public/index.html');
  const ids = [
    'statusPill', 'gDot', 'updText', 'refBtn', 'setBtn',
    'dpUrgentTag', 'dpUrgentVal', 'dpUrgentMeta', 'dpRecTag', 'dpRecVal', 'dpDsNote',
    'cxAge', 'cxSrc', 'cxPlan', 'cxRows', 'cxRefBtn',
    'agAge', 'agSrc', 'agPlan', 'agRows', 'agSub', 'agRefBtn',
    'poolTabs', 'burnSvg', 'burnEmpty', 'chartBadge', 'chartKpis',
    'dsSrc', 'dsTag', 'dsCur', 'dsBody', 'dsFoot', 'dsRefBtn', 'resetTimeline', 'billingBody', 'billPeriod',
    'copyBtn', 'modalBg', 'cfgForm', 'cancelBtn', 'saveCfgBtn', 'cfgErr', 'dsHint', 'dsKey', 'dsClearRow', 'dsClearChk', 'dsLow', 'cxWarn', 'subUsd', 'cxSubUsd', 'hotkeyIn', 'hoverOpenChk', 'ag5Cap', 'agWCap', 'agDir', 'agMergeChk',
  ];
  const elObj = {};
  for (const id of ids) elObj[id] = createElementStub();

  const paceStubs = [createElementStub(), createElementStub()];
  let lastMarkup = '';
  let dynamicPaceNodes = [];
  function syncDynamicPaceNodes() {
    const markup = elObj.cxRows.innerHTML + '\n' + elObj.agRows.innerHTML;
    if (markup === lastMarkup) return;
    lastMarkup = markup;
    dynamicPaceNodes = [];
    const re = /<span class="tile-pace[^"]*"([^>]*)>([\s\S]*?)<\/span>/g;
    let m;
    while ((m = re.exec(markup)) !== null) {
      const attrsStr = m[1] || '';
      const attrs = {};
      const attrRe = /(data-[a-z-]+)="([^"]*)"/g;
      let am;
      while ((am = attrRe.exec(attrsStr)) !== null) attrs[am[1]] = am[2];
      dynamicPaceNodes.push({
        textContent: m[2],
        style: {},
        getAttribute(k) { return Object.prototype.hasOwnProperty.call(attrs, k) ? attrs[k] : null; },
      });
    }
  }
  const fetchQueue = [];
  const windowObj = { __AI_QUOTA_NO_AUTO_LOAD__: true };
  let fetchCalls = 0;
  const context = {
    window: windowObj,
    navigator: { clipboard: { writeText: async text => { windowObj.copied = text; } } },
    document: {
      getElementById(id) {
        if (!elObj[id]) elObj[id] = createElementStub();
        return elObj[id];
      },
      querySelectorAll(sel) {
        if (sel === '.tile-pace') return paceStubs;
        if (sel === '[data-pace-reset],[data-eta]') {
          syncDynamicPaceNodes();
          return dynamicPaceNodes;
        }
        return [];
      },
    },
    fetch: (url, init) => {
      fetchCalls += 1;
      if (fetchQueue.length > 0) return fetchQueue.shift()(url, init);
      return Promise.resolve({ ok: false, status: 503 });
    },
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: () => 0,
    Date,
    Math,
    Number,
    String,
    Boolean,
    Array,
    Object,
    JSON,
  };
  vm.runInNewContext(match[1], context, { filename: 'public/index.html' });
  return {
    logic: windowObj.__AI_QUOTA_LOGIC__,
    getCopy: () => windowObj.copied,
    elements: elObj,
    paceStubs,
    fetchQueue,
    getDynamicPaceNodes: () => { syncDynamicPaceNodes(); return dynamicPaceNodes; },
    getFetchCalls: () => fetchCalls,
  };
}

test('Codex card count changes at expiration and goes unknown offline', () => {
  const { logic, elements } = loadUiLogic();
  const now = Date.now(), data = baseStatus(now);
  data.codex.resetCardExpiries = [now + 1000, now + 2000];
  logic.render(data, now);
  assert.match(elements.cxResetCards.textContent, /2 张.*:.*、.*:/);
  logic.tickCountdowns(now + 1000);
  assert.match(elements.cxResetCards.textContent, /1 张/);
  logic.tickCountdowns(now + 2000);
  assert.equal(elements.cxResetCards.textContent, '暂无可用重置卡');
  logic.markOffline('offline');
  assert.match(elements.cxResetCards.textContent, /待同步/);
});

function baseStatus(now) {
  return {
    updatedAt: '2026-12-08T14:28:10+08:00',
    hostname: 'WORKSTATION-A',
    codex: {
      status: 'ok',
      source: 'live',
      planType: 'plus',
      snapshotAt: now - 60_000,
      primary: {
        remainingPercent: 82,
        resetsAt: now + 3 * 3600_000,
        isExpired: false,
        pacing: { status: 'safe', burnRatePctPerHour: 5.4, willExhaustBeforeReset: false, etaMs: null },
      },
      secondary: {
        remainingPercent: 68,
        resetsAt: now + 4 * 86400_000,
        isExpired: false,
        pacing: { status: 'safe', burnRatePctPerHour: 1.2, willExhaustBeforeReset: false, etaMs: null },
      },
    },
    antigravity: {
      status: 'ok',
      planTier: 'Google AI Pro',
      officialSnapshotAt: now - 120_000,
      officialStatus: 'ok',
      officialStale: false,
      machines: ['WORKSTATION-A', 'LAPTOP-B'],
      mergeCrossDevice: true,
      last1h: { netTokens: 18400, estimatedCostUsd: 0.14, steps: 12 },
      fiveHour: {
        quotaSource: 'official',
        remainingPercent: 18,
        resetsAt: now + 2 * 3600_000,
        officialResetsAt: now + 2 * 3600_000,
        netTokens: 12000,
        pacing: { status: 'warn', burnRatePctPerHour: 16.0, willExhaustBeforeReset: true, etaMs: now + 42 * 60_000, estimatedCapUsd: 48 },
      },
      weekly: {
        quotaSource: 'official',
        remainingPercent: 64,
        resetsAt: now + 3 * 86400_000,
        officialResetsAt: now + 3 * 86400_000,
        netTokens: 90000,
        pacing: { status: 'safe', burnRatePctPerHour: 1.8, willExhaustBeforeReset: false, etaMs: null, estimatedCapUsd: 220 },
      },
      thirdParty: {
        fiveHour: { id: '3p-5h', remainingPercent: 100, resetsAt: null, isExpired: true },
        weekly: { id: '3p-weekly', remainingPercent: 52, resetsAt: now + 2 * 86400_000, isExpired: false },
      },
    },
    deepseek: {
      status: 'ok',
      keySource: 'user_env',
      checkedAt: now - 180_000,
      isAvailable: true,
      balances: [{ currency: 'CNY', totalBalance: 128.5, toppedUpBalance: 118.5, grantedBalance: 10.0 }],
    },
    config: { port: 18765, deepseekLowBalance: 10, codexWarnRemainingPct: 20, refreshIntervalSec: 60 },
  };
}

test('public/index.html preserves Win32 window title and zero external CDN links', () => {
  assert.match(HTML, /<title>AI Quota Monitor<\/title>/);
  assert.doesNotMatch(HTML, /<link\b[^>]+href\s*=\s*["'](?:https?:)?\/\//i);
  assert.doesNotMatch(HTML, /<script\b[^>]+src\s*=\s*["'](?:https?:)?\/\//i);
  assert.doesNotMatch(HTML, /@import\s+url\(/i);
});

test('active periods govern cards, charts, alerts, recommendation and clipboard across plan switches', async () => {
  const now = Date.now(), data = baseStatus(now);
  const { logic, elements, getCopy } = loadUiLogic();
  Object.assign(data.codex, { planLabel: 'PRO 100', activeWindows: ['secondary'], primary: null });
  Object.assign(data.antigravity, { planLabel: 'ULTRA', activeWindows: ['weekly'], thirdParty: { activeWindows: [] } });
  data.antigravity.fiveHour.remainingPercent = 0;
  data.antigravity.fiveHour.officialDisabled = true;
  data.antigravity.fiveHour.quotaSource = 'cap';
  data.antigravity.weekly.remainingPercent = 47;
  logic.render(data, now);
  assert.equal(elements.cxPlan.textContent, 'PRO 100');
  assert.equal(elements.agPlan.textContent, 'ULTRA');
  for (const id of ['cxRows', 'agRows', 'poolTabs', 'resetTimeline']) {
    assert.doesNotMatch(elements[id].innerHTML, /5 小时|5h|v-div/);
    assert.match(elements[id].innerHTML, /周/);
  }
  assert.doesNotMatch(elements.agSub.innerHTML, /3P/);
  assert.match(elements.dpRecVal.textContent, /Codex.*周 68%/);
  assert.doesNotMatch(elements.dpUrgentVal.textContent, /5h|5 小时/);
  await elements.copyBtn.onclick();
  assert.match(getCopy(), /Codex: 周 68%/);
  assert.doesNotMatch(getCopy(), /5h|3P/);
  const dual = baseStatus(now);
  logic.render(dual, now);
  assert.match(elements.cxRows.innerHTML, /5 小时.*v-div.*每周/);
  assert.match(elements.agRows.innerHTML, /5 小时.*v-div.*每周/);
  assert.match(elements.poolTabs.innerHTML, /codex-5h/);
  dual.codex.activeWindows = ['primary'];
  dual.codex.primary.windowMinutes = 1440;
  dual.codex.planType = null;
  dual.antigravity.planTier = null;
  logic.render(dual, now);
  assert.match(elements.cxRows.innerHTML, /24 小时/);
  assert.match(elements.poolTabs.innerHTML, /Codex 24h/);
  assert.equal(elements.cxPlan.textContent, '未知套餐');
  assert.equal(elements.agPlan.textContent, '未知套餐');
});

test('monthly cost field can override and re-enable automatic pricing independently', async () => {
  const { logic, elements, fetchQueue } = loadUiLogic();
  const data = baseStatus(Date.now());
  Object.assign(data.config, { codexAutoMonthly: true, antigravityAutoMonthly: false, subscriptionUsd: 75 });
  data.codex.suggestedMonthlyUsd = 100;
  logic.render(data);
  elements.setBtn.onclick();
  assert.equal(elements.cxSubUsd.value, '');
  assert.match(elements.cxSubUsd.placeholder, /100/);
  assert.equal(elements.subUsd.value, 75);
  elements.cxSubUsd.value = '20';
  elements.subUsd.value = '';
  let saved;
  fetchQueue.push(async (_, init) => {
    saved = JSON.parse(init.body);
    return { ok: true, json: async () => data };
  });
  await elements.cfgForm.onsubmit();
  assert.equal(saved.codexAutoMonthly, false);
  assert.equal(saved.codexSubscriptionUsd, 20);
  assert.equal(saved.antigravityAutoMonthly, true);
});

test('computeDispatch ranks pre-reset bottleneck and recommends healthiest official pool excluding DeepSeek', () => {
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  const { logic } = loadUiLogic();
  const data = baseStatus(now);
  data.deepseek.balances[0].totalBalance = 99999;

  const d = logic.computeDispatch(data, now);
  assert.equal(d.urgent.level, 'warn');
  assert.match(d.urgent.val, /Antigravity Gemini 5h/);
  assert.equal(d.recommended.ok, true);
  assert.match(d.recommended.val, /ChatGPT \(Codex\)/);
  assert.match(d.dsNote, /DeepSeek 余额正常/);
});

test('provider icons and healthy gauges retain their colors alongside warnings', () => {
  const { logic, elements } = loadUiLogic();
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  logic.render(baseStatus(now), now);
  for (const [id, color] of [['cx', '#6554C0'], ['ag', '#22C7A9'], ['ds', '#4D6BFE']]) {
    assert.ok(HTML.includes('--' + id + ': ' + color));
    assert.ok(HTML.includes('fill="url(#' + id + 'Logo)"'));
  }
  assert.ok(elements.cxRows.innerHTML.includes('var(--cx-mark)'));
  assert.ok(elements.agRows.innerHTML.includes('var(--ag-mark)'));
  assert.ok(elements.agRows.innerHTML.includes('#FFD18D'));
});

test('offline mode withdraws pool recommendation and retains last snapshot timestamp', () => {
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  const { logic, elements } = loadUiLogic();
  logic.render(baseStatus(now), now);
  logic.markOffline('HTTP 503');

  assert.match(elements.updText.textContent, /服务离线/);
  assert.match(elements.updText.textContent, /14:28:10/);
  assert.equal(elements.dpRecVal.textContent, '暂无可靠建议');
  assert.match(elements.dpRecTag.innerHTML, /已撤下/);
  assert.match(elements.dpUrgentVal.textContent, /服务离线/);
});

test('expired Codex window shows 已重置 · 待同步, keeps snapshot label, and exits dispatch ranking', () => {
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  const { logic, elements } = loadUiLogic();
  const data = baseStatus(now);
  data.codex.primary.isExpired = true;
  data.codex.primary.remainingPercent = 12;

  const d = logic.computeDispatch(data, now);
  assert.equal(d.recommended.ok, false);
  assert.equal(d.recommended.val, '暂无可靠建议');

  logic.render(data, now);
  assert.match(elements.cxRows.innerHTML, /已重置 · 待同步/);
  assert.match(elements.cxRows.innerHTML, /12%<small>快照<\/small>/);
  assert.doesNotMatch(elements.cxRows.innerHTML, /100%<small>剩余<\/small>/);
});

test('Antigravity mixed windows evaluate per-window quotaSource without fake token bars', () => {
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  const { logic, elements } = loadUiLogic();
  const data = baseStatus(now);
  data.antigravity.officialStale = true;
  data.antigravity.weekly = {
    quotaSource: 'tokens',
    remainingPercent: null,
    resetsAt: now + 2 * 86400_000,
    netTokens: 90000,
    pacing: { status: 'idle' },
  };

  const d = logic.computeDispatch(data, now);
  assert.match(d.recommended.val, /ChatGPT \(Codex\)/);

  logic.render(data, now);
  assert.equal(elements.agSrc.textContent, '混合回退');
  const [fiveHourSlice, weeklySlice] = elements.agRows.innerHTML.split('<div class="v-div"></div>');
  assert.ok(fiveHourSlice && weeklySlice);
  assert.match(fiveHourSlice, /Gemini 5 小时/);
  assert.match(fiveHourSlice, /arc-box/);
  assert.match(weeklySlice, /Gemini 每周/);
  assert.match(weeklySlice, /净Token/);
  assert.doesNotMatch(weeklySlice, /arc-box/);
});

test('pacing and 3P edge cases render deterministic fallback labels', () => {
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  const { logic, elements } = loadUiLogic();
  const data = baseStatus(now);
  data.codex.primary.pacing = { status: 'idle' };
  data.codex.secondary.pacing = { status: 'warn', burnRatePctPerHour: 1.5, willExhaustBeforeReset: true, etaMs: now - 60_000 };
  data.antigravity.fiveHour.remainingPercent = 0;
  data.antigravity.fiveHour.pacing = { status: 'exhausted', burnRatePctPerHour: 20 };
  data.antigravity.thirdParty.weekly = { id: '3p-weekly', remainingPercent: 44, resetsAt: null, isExpired: false };

  logic.render(data, now);
  assert.match(elements.cxRows.innerHTML, /暂无预测/);
  assert.match(elements.cxRows.innerHTML, /预测待确认/);
  assert.match(elements.agRows.innerHTML, /本周期已耗尽/);
  assert.match(elements.agSub.innerHTML, /满额待机 \(100%\)/);
  assert.match(elements.agSub.innerHTML, /44% · 重置未知/);

  data.antigravity.thirdParty = { fiveHour: null, weekly: null };
  logic.render(data, now);
  assert.match(elements.agSub.innerHTML, /暂无配额/);
});

test('DeepSeek error, empty, real zero, and unavailable states behave cleanly', () => {
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  const { logic, elements } = loadUiLogic();

  const cases = [
    { status: 'unconfigured', balances: [], expectedTag: '未配置' },
    { status: 'auth_error', balances: [], error: 'bad key', expectedTag: '鉴权失败' },
    { status: 'error', balances: [], error: 'timeout', expectedTag: '查询失败' },
    { status: 'ok', isAvailable: true, balances: [], expectedTag: '暂无余额数据' },
  ];
  for (const c of cases) {
    const data = baseStatus(now);
    data.deepseek = { ...c, keySource: 'config' };
    logic.render(data, now);
    assert.equal(elements.dsTag.textContent, c.expectedTag);
    assert.equal(elements.dsFoot.style.display, 'none');
    assert.doesNotMatch(elements.dsBody.innerHTML, /ds-ratio-track/);
  }

  const zeroData = baseStatus(now);
  zeroData.deepseek = {
    status: 'ok',
    keySource: 'config',
    checkedAt: now,
    isAvailable: false,
    balances: [{ currency: 'CNY', totalBalance: 0, toppedUpBalance: 0, grantedBalance: 0 }],
  };
  logic.render(zeroData, now);
  assert.equal(elements.dsTag.textContent, '不可用');
  assert.match(elements.dsBody.innerHTML, /¥0\.00/);
  assert.equal(elements.dsFoot.style.display, 'flex');
});

test('P1-1: markOffline clears card .tile-pace ETAs and tickCountdowns stays inactive while offline', () => {
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  const { logic, elements, paceStubs } = loadUiLogic();
  const data = baseStatus(now);
  logic.render(data, now);
  paceStubs[0].textContent = '预计 42m 耗尽';
  paceStubs[0].style.display = 'inline';

  logic.markOffline('HTTP 503');
  assert.equal(paceStubs[0].textContent, '');
  assert.equal(paceStubs[0].style.display, 'none');

  logic.tickCountdowns(data.codex.primary.resetsAt + 1000);
  assert.match(elements.updText.textContent, /服务离线/);
  assert.equal(elements.dpRecVal.textContent, '暂无可靠建议');
});

test('P1-2: tickCountdowns re-evaluates cards and dispatch across resetsAt and etaMs without network fetch', () => {
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  const { logic, elements, getDynamicPaceNodes, getFetchCalls } = loadUiLogic();
  const data = baseStatus(now);
  data.codex.primary.resetsAt = now + 10_000;
  data.antigravity.fiveHour.resetsAt = now + 7200_000;
  data.antigravity.fiveHour.pacing.etaMs = now + 20_000;

  logic.render(data, now);
  assert.match(elements.dpRecVal.textContent, /ChatGPT \(Codex\)/);
  assert.match(elements.dpUrgentMeta.textContent, /预计 .* 耗尽/);

  logic.tickCountdowns(now + 11_000);
  assert.equal(getFetchCalls(), 0);
  assert.match(elements.cxRows.innerHTML, /已重置 · 待同步/);
  assert.equal(elements.dpRecVal.textContent, '暂无可靠建议');

  // P1-1 (审2): crossing etaMs shows 预测待确认 and does not revert on subsequent ticks
  logic.tickCountdowns(now + 21_000);
  assert.equal(getFetchCalls(), 0);
  assert.match(elements.agRows.innerHTML, /预测待确认/);
  assert.doesNotMatch(elements.agRows.innerHTML, /data-eta=/);
  assert.doesNotMatch(elements.dpUrgentMeta.textContent, /耗尽/);

  logic.tickCountdowns(now + 22_000);
  const nodesAfter = getDynamicPaceNodes();
  assert.ok(nodesAfter.some(n => /预测待确认/.test(n.textContent)));
  assert.ok(!nodesAfter.some(n => /预计 .* 耗尽/.test(n.textContent)));
});

test('审2 P1-2 & P1-3: Antigravity Gemini/3P local expiry and unified pool recommendation ignoring raw danger', () => {
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  const { logic, elements } = loadUiLogic();
  const data = baseStatus(now);
  data.antigravity.fiveHour.resetsAt = now + 5_000;
  data.antigravity.thirdParty.weekly.resetsAt = now + 5_000;
  logic.render(data, now);

  logic.tickCountdowns(now + 6_000);
  const gemini5hSlice = elements.agRows.innerHTML.split('Gemini 每周')[0];
  assert.match(gemini5hSlice, /已重置 · 待同步/);
  assert.match(gemini5hSlice, /18%<small>快照<\/small>/);
  assert.match(elements.agSub.innerHTML, /满额待机 \(100%\)/);
  assert.match(elements.agSub.innerHTML, /3P 周[\s\S]*已重置 · 待同步/);

  // P1-3: raw status danger vs warn with passed etaMs must yield identical pool recommendation
  const dDanger = baseStatus(now);
  dDanger.codex.primary.remainingPercent = 40;
  dDanger.codex.secondary.remainingPercent = 80;
  dDanger.codex.primary.pacing = { status: 'danger', burnRatePctPerHour: 10, willExhaustBeforeReset: false, etaMs: now - 5_000 };
  dDanger.antigravity.fiveHour.remainingPercent = 15;
  dDanger.antigravity.fiveHour.pacing.etaMs = now + 300_000;

  const dWarn = JSON.parse(JSON.stringify(dDanger));
  dWarn.codex.primary.pacing.status = 'warn';

  assert.equal(
    logic.computeDispatch(dDanger, now).recommended.val,
    logic.computeDispatch(dWarn, now).recommended.val
  );
  assert.match(logic.computeDispatch(dDanger, now).recommended.val, /ChatGPT \(Codex\)/);
});

test('P1-3 & P2-1: unified pacing fallback order and 5h cap standby label', () => {
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  const { logic, elements } = loadUiLogic();
  const data = baseStatus(now);
  data.codex.primary.pacing = { status: 'warn', burnRatePctPerHour: null, willExhaustBeforeReset: true, etaMs: now + 600_000 };
  data.codex.secondary.pacing = { status: 'safe', burnRatePctPerHour: 2.0, willExhaustBeforeReset: false, etaMs: now - 60_000 };
  data.antigravity.fiveHour = {
    quotaSource: 'cap',
    isActive: false,
    remainingPercent: 100,
    resetsAt: null,
    netTokens: 0,
    pacing: { status: 'idle' },
  };
  data.antigravity.thirdParty = { fiveHour: null, weekly: null };

  const d = logic.computeDispatch(data, now);
  assert.doesNotMatch(d.urgent.meta, /耗尽/);

  logic.render(data, now);
  assert.match(elements.cxRows.innerHTML, /暂无预测/);
  assert.match(elements.cxRows.innerHTML, /预测待确认/);
  assert.doesNotMatch(elements.cxRows.innerHTML, /可撑到重置/);
  assert.match(elements.agRows.innerHTML, /参考上限 · 待机/);
  assert.doesNotMatch(elements.agRows.innerHTML, /Gemini 5 小时[\s\S]*自然周/);
});

test('billing switches providers and keeps unpriced Codex use separate', () => {
  const { logic, elements } = loadUiLogic();
  const now = Date.now(), data = baseStatus(now);
  const period = { tokens: 120, input: 100, cached: 50, output: 20, costUsd: null, unpricedTokens: 120 };
  data.codex.billing = { today: period, week: period, month: period, comparison: period,
    models: [{ ...period, model: '<custom>' }], daily: [{ ...period, label: '12/12' }] };
  logic.render(data, now);
  elements.tabCodex.onclick();
  assert.equal(elements.billCodex.hidden, false);
  assert.match(elements.billCodex.innerHTML, /&lt;custom&gt;/);
  assert.match(elements.billCodex.innerHTML, /未计价/);
  elements.tabAg.onclick();
  assert.equal(elements.billingBody.hidden, false);
  assert.equal(elements.billCodex.hidden, true);
});

test('burn chart, unified monthly provider bills and stale epoch rejection work cleanly', async () => {
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  const { logic, elements, fetchQueue } = loadUiLogic();
  const data = baseStatus(now);
  data.antigravity.weekly.pacing.series = [
    { t: now - 7200_000, pct: 80 },
    { t: now, pct: 64 },
  ];
  data.antigravity.insights = {
    periodDays: 3.5,
    totalCostUsd: 42.5,
    cacheSavingsUsd: 120.25,
    cacheHitRatePct: 81.4,
    cacheReadTokens: 50_000_000,
    totalSteps: 320,
    roiMultiple: 18.2,
    partialArchiveCoverage: false,
    machineBreakdown: [{ machine: 'WORKSTATION-A', costUsd: 42.5, steps: 320, sharePct: 100 }],
    modelBreakdown: [{ model: 'custom-model', costUsd: 42.5, sharePct: 100, isFallbackRate: true }],
  };

  data.codex.autoMonthly = false;
  data.antigravity.autoMonthly = true;
  const month = { costUsd: 42.5, savingsUsd: 120.25, roiMultiple: 2.13, cacheHitRatePct: 81.4,
    input: 1000, cached: 814, output: 200, tokens: 1200 };
  data.antigravity.billing = data.codex.billing = {
    month, today: month, week: month, monthlyUsd: 20,
    models: [...data.antigravity.insights.modelBreakdown,
      ...Array.from({ length: 5 }, (_, i) => ({ model: 'model-' + i, costUsd: 0, tokens: 1 }))],
  };
  logic.render(data, now);
  assert.match(elements.burnSvg.innerHTML, /<polyline/);
  assert.equal(elements.burnEmpty.style.display, 'none');
  assert.match(elements.billCodex.innerHTML, /2\.13× 月费 · 实付月费 \$20\.00/);
  assert.doesNotMatch(elements.billingBody.innerHTML, /WORKSTATION-A|设备分布|近 7 日|model-4/);
  assert.match(elements.billingBody.innerHTML, /2\.13× 月费 · 参考月费 \$20\.00/);
  assert.match(elements.billSummary.innerHTML, /18\.20× 同期订阅费/);
  assert.match(elements.billingBody.innerHTML, /81\.4%/);
  assert.match(elements.billingBody.innerHTML, /今日 Token.*本周 Token.*本月 Token/);
  assert.match(elements.billingBody.innerHTML, /custom-model \(估算价\)/);

  // Overlapping slow poll + newer targeted fetch: older failure must not clobber newer success
  let rejectSlow;
  fetchQueue.push(() => new Promise((_, rej) => { rejectSlow = rej; }));
  const fastStatus = baseStatus(now + 1000);
  fastStatus.codex.primary.remainingPercent = 91;
  fetchQueue.push(() => Promise.resolve({ ok: true, json: async () => fastStatus }));

  const slowPromise = logic.load('poll');
  await logic.load('codex');
  assert.match(elements.cxRows.innerHTML, /91%/);

  rejectSlow(new Error('delayed network drop'));
  await slowPromise;
  assert.doesNotMatch(elements.updText.textContent, /服务离线/);
  assert.match(elements.cxRows.innerHTML, /91%/);
});

test('Round 1 fixes: post-json decode stale epoch, refBtn unlock, cfgForm 400 stays online, and roiMultiple=0 distinguishes from null', async () => {
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  const { logic, elements, fetchQueue } = loadUiLogic();
  const data = baseStatus(now);
  data.antigravity.insights = {
    periodDays: 2,
    totalCostUsd: 0,
    cacheSavingsUsd: 0,
    cacheHitRatePct: 0,
    roiMultiple: 0,
    machineBreakdown: [],
    modelBreakdown: [],
  };
  logic.render(data, now);
  assert.match(elements.billSummary.innerHTML, /0\.00× 同期订阅费/);

  // Slow JSON decode for "all" finishes AFTER newer targeted "codex" refresh:
  let resolveSlowJson;
  fetchQueue.push(() => Promise.resolve({
    ok: true,
    json: () => new Promise(r => { resolveSlowJson = r; }),
  }));
  const freshCodex = baseStatus(now + 2000);
  freshCodex.codex.primary.remainingPercent = 88;
  fetchQueue.push(() => Promise.resolve({ ok: true, json: async () => freshCodex }));

  const slowAll = logic.load('all');
  assert.equal(elements.refBtn.disabled, true);
  await logic.load('codex');
  assert.match(elements.cxRows.innerHTML, /88%/);

  const staleAllPayload = baseStatus(now - 5000);
  staleAllPayload.codex.primary.remainingPercent = 12;
  resolveSlowJson(staleAllPayload);
  await slowAll;
  // Stale payload must NOT overwrite 88%, and refBtn MUST be re-enabled!
  assert.match(elements.cxRows.innerHTML, /88%/);
  assert.doesNotMatch(elements.cxRows.innerHTML, /12%/);
  assert.equal(elements.refBtn.disabled, false);

  // Submitting invalid config (HTTP 400) shows error inside modal and never calls markOffline
  fetchQueue.push(() => Promise.resolve({ ok: false, status: 400, json: async () => ({ error: 'Invalid hotkey.' }) }));
  await elements.cfgForm.onsubmit();
  assert.match(elements.cfgErr.textContent, /Invalid hotkey/);
  assert.doesNotMatch(elements.updText.textContent, /服务离线/);
});

test('Round 2 fixes: auto-poll cannot preempt in-flight save or manual refresh', async () => {
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  const { logic, elements, fetchQueue } = loadUiLogic();

  // Seed initial state
  const initData = baseStatus(now);
  initData.codex.primary.remainingPercent = 50;
  fetchQueue.push(() => Promise.resolve({ ok: true, json: async () => initData }));
  await logic.load('poll');
  assert.match(elements.cxRows.innerHTML, /50%/);

  // Case A: slow poll starts BEFORE config save; save finishes AFTER poll resolves -> save wins, poll must NOT overwrite or drop save
  let resolvePoll;
  fetchQueue.push(() => new Promise(r => { resolvePoll = r; }));
  const savedData = baseStatus(now + 3000);
  savedData.codex.primary.remainingPercent = 96;
  fetchQueue.push(() => Promise.resolve({ ok: true, json: async () => savedData }));

  const slowPoll = logic.load('poll');
  const savePromise = elements.cfgForm.onsubmit();
  const stalePollData = baseStatus(now - 2000);
  stalePollData.codex.primary.remainingPercent = 11;
  resolvePoll({ ok: true, json: async () => stalePollData });
  await Promise.all([slowPoll, savePromise]);
  assert.match(elements.cxRows.innerHTML, /96%/);
  assert.doesNotMatch(elements.cxRows.innerHTML, /11%/);

  // Case B: manual refresh in flight; auto-poll fires while manual refresh pending -> poll must NOT steal epoch or clobber manual refresh
  let resolveManual;
  fetchQueue.push(() => new Promise(r => { resolveManual = r; }));
  const manualPromise = logic.load('codex');
  await logic.load('poll'); // skips without consuming fetchQueue or overriding manual epoch
  const freshManual = baseStatus(now + 4000);
  freshManual.codex.primary.remainingPercent = 83;
  resolveManual({ ok: true, json: async () => freshManual });
  await manualPromise;
  assert.match(elements.cxRows.innerHTML, /83%/);
});

test('Settings numeric fallback, clearDeepseekApiKey, mergeCrossDevice and copyBtn expired handling', async () => {
  const now = Date.UTC(2026, 11, 8, 6, 28, 10);
  const { logic, elements, fetchQueue } = loadUiLogic();
  const data = baseStatus(now);
  data.config.deepseekKeySource = 'config';
  data.config.codexWarnRemainingPct = 25;
  data.config.subscriptionUsd = 30;
  data.config.codexSubscriptionUsd = 20;
  data.config.antigravity = { fiveHourCapUsd: 0, weeklyCapUsd: 0, mergeCrossDevice: true, dataDir: 'D:\\data' };
  logic.render(data, now);

  elements.setBtn.onclick();
  assert.equal(elements.dsClearRow.style.display, 'flex');
  assert.equal(elements.agMergeChk.checked, true);
  // Clearing numeric fields must fall back to saved config instead of zeroing or sending NaN
  elements.cxWarn.value = '';
  elements.subUsd.value = 'abc';
  elements.cxSubUsd.value = '0';
  elements.agMergeChk.checked = false;
  elements.dsClearChk.checked = true;

  let capturedBody = null;
  fetchQueue.push((_url, init) => {
    capturedBody = JSON.parse(init.body);
    return Promise.resolve({ ok: true, json: async () => data });
  });
  await elements.cfgForm.onsubmit();
  assert.equal(capturedBody.codexWarnRemainingPct, 25);
  assert.equal(capturedBody.subscriptionUsd, 30);
  assert.equal(capturedBody.codexSubscriptionUsd, 0);
  assert.equal(capturedBody.clearDeepseekApiKey, true);
  assert.equal(capturedBody.antigravity.mergeCrossDevice, false);
  assert.equal(Object.hasOwn(capturedBody, 'machineAliases'), false);
});
