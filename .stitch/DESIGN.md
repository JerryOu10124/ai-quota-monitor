# Design System: AI Quota Monitor — Monochrome Titanium Dark (Plan A)

## 1. Visual Theme & Atmosphere
Monochrome Titanium Dark (`Cockpit-Balanced`, density 7/10). Restrained hardware-instrument aesthetic inspired by Linear, Vercel, and Apple Pro desktop utilities. Calm 90% neutral titanium-graphite hierarchy where healthy telemetry stays quiet in platinum silver, and semantic color wakes up ONLY on real quota warnings or errors. Utilitarian compact radii (`12px` outer window, `10px` module cards, `6px` recessed metric wells and controls). Zero neon gradients, zero rainbow card top bars, zero outer glow shadows, zero theme toggles, and zero pure `#000000`.

## 2. Color Palette & Roles
- **Titanium Canvas** (`#111113`) — Primary application canvas background
- **Graphite Module** (`#18181B`) — Module containers and panels
- **Recessed Well** (`#121215`) — Inset gauge tiles, inputs, and secondary tracks (track fill `#222227`)
- **Structural Hairline** (`#27272A`) — Crisp 1px dividers and card borders (top micro-highlight `#323236`, inner well border `#242428`)
- **Primary Ink** (`#F4F4F5`) — Headings, provider titles, and hero metric values
- **Secondary Ink** (`#A1A1AA`) — Labels, timestamps, units, and healthy status captions
- **Muted Tick** (`#52525B`) — Decorative ruler quarter ticks and DeepSeek granted-balance bar segment
- **Ivory Primary CTA** (`#F4F4F5` fill / `#111113` ink) — Primary actions (`刷新全部`, `保存并刷新`)
- **Secondary Button** (`#1E1E22` fill / `#2E2E33` border / `#E4E4E7` ink) — Secondary actions (`设置`, `取消`)
- **Platinum Bar** (`#D4D4D8`) — Healthy 0–100% quota bars and DeepSeek topped-up balance segment
- **Semantic Status** (always paired with text or symbol):
  - Healthy Indicator Dot ONLY (`#34D399`) — tiny status dot on `● 健康` / `可用` / `状态更新` (no bright green text walls)
  - Warning Amber (`#F59E0B`, badge tint `#261E10`, border `#4D3A14`) — active risk (`<= warnPct` or pre-reset exhaustion)
  - Critical Coral (`#F43F5E`, badge tint `#2A1219`, border `#5C1D2D`) — critical `<= 10%`, exhausted, offline, or auth/query error

## 3. Typography Rules
- **UI Sans (Zero-CDN)**: `"Segoe UI Variable Text", "Segoe UI", "Microsoft YaHei UI", system-ui, sans-serif`
- **Telemetry Mono (`tabular-nums`)**: `"Cascadia Mono", "Consolas", ui-monospace, monospace` strictly for numbers, percentages, countdowns, `%/h` burn rates, timestamps, and currency
- **Banned**: `Inter`, serif fonts, external font CDNs, and emojis anywhere in the interface

## 4. Data Semantics & Shared Fallback States
- **Top Dispatch Bar**: Split into **最紧迫窗口** (sorted by exhausted -> earliest pre-reset exhaustion -> low remaining warning -> lowest active window) and **建议配额池 · 按剩余比例** (compares only healthy pools where service is `ok` and BOTH `5h` and `weekly` have valid non-expired official %; excludes危急/exhausted/pre-reset-exhausting pools; DeepSeek wallet excluded from pool ranking).
- **Three Independent Visual Scales**:
  1. Quota bars (`5h` / `weekly`): linear `0–100% remaining` with subtle quarter ticks (`25/50/75`).
  2. Token fallback & `last1h`: numeric telemetry only; no fake percentage fill bars; `last1h` is cross-model and visually separated from `3P`.
  3. DeepSeek wallet: hero total balance + proportional topped-up (`#D4D4D8`) / granted (`#52525B`) split bar (only when non-negative and sum > 0) + separate bottom hairline threshold (`低余额阈值 ¥10`).
- **Shared Fallback States (Web & WPF)**:
  - Service offline / request failed: show `服务离线`, withdraw recommendation (`暂无可靠建议` / `服务离线`) and live ETA, preserve snapshot timestamp when available.
  - Codex expired (`isExpired` or past reset): show `已重置 · 待同步` and exclude from ranking without fabricating `100%` measured.
  - Antigravity `officialStale`: evaluate `quotaSource` per window (`official` / `cap` 参考上限 / `tokens`); only label official reset when `officialResetsAt` is valid.
  - `pacing.status === 'idle'` or missing rate/ETA: show `暂无预测` while keeping valid remaining %; past `etaMs` without new snapshot shows `预测待确认`; only real `0%` / `exhausted` shows `本周期已耗尽`.
  - `3P` missing or epoch-zero: missing shows `暂无配额`; `3p-5h` at `100%` with `resetsAt === null` shows `满额待机` and exits ranking; `3p-weekly` epoch-zero shows known % + `重置未知`.
  - DeepSeek error states: show `未配置` / `鉴权失败` / `查询失败` / `暂无余额数据` and hide ratio bar & threshold; real zero shows `0.00`; `isAvailable === false` shows `不可用`.

## 5. Layout & Responsive Constraints
- **Web Dashboard**: Asymmetric 2+1 grid (`>= 760px`); collapses below `760px` to single column (`ChatGPT -> Antigravity -> DeepSeek -> 同步与设备摘要`), safe down to `416px` / `320px` with zero horizontal overflow; preserve `<title>AI Quota Monitor</title>`.
- **Desktop WPF Flyout**: `416 DIP` outer width (`364 DIP` inner), fixed top bar, scrollable body clamped to monitor work area height, `UseLayoutRounding` + `SnapsToDevicePixels`.
- **Mini Capsule**: Expanded 3-bay pill + slim edge-docked auto-hide bar preserving `PillEdgeHit` (`96x10 DIP` top, `10x56 DIP` sides).
