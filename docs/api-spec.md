# AI Quota Monitor API and data contract

The local API defaults to `127.0.0.1:18765`. See [project contract tests](../tests/project-contract.test.mjs) for the loopback bind, Host and Origin checks, health identity and credential redaction.

| Method and path | Result |
|---|---|
| `GET /` | Web dashboard HTML |
| `GET /api/health` | `ok`, `app`, `appRoot`, `pid`, `port`, `instanceToken` for tray ownership verification |
| `GET /api/status` | Full status using normal polling and the latest available snapshots |
| `POST /api/refresh` | Full status after forcing each provider refresh |
| `POST /api/refresh/codex`, `POST /api/refresh/deepseek` | Full status, forcing only the named provider. Accepts an empty body or a JSON object |
| `POST /api/config` | Full status with updated settings. Invalid hotkey, hover or subscription input returns 400 |
| `POST /api/antigravity/sync-official` | Full status after the isolated official quota attempt |

The status envelope contains `updatedAt`, `pinned`, `hostname`, `codex`, `antigravity`, `deepseek`, and `config`. The server's [example config](../config.example.json) supplies defaults. Its [HTTP fixture](../tests/insights-and-history.test.mjs) checks validation and provider dispatch. Epoch timestamps are in milliseconds, with `null` for unavailable times.

## Quota windows

- `codex.resetCardExpiries` contains one ascending expiration time per available card. An empty array confirms no cards. Null or missing means unavailable or stale. The tray skips notice stages that passed before it saw the card. [Quota tests](../tests/quota-pacing.test.mjs) and [tray tests](../tests/desktop-ui.ps1) cover normalization and notice behavior.
- Antigravity official sync runs in the background on Windows as permitted by the isolation checks and polling policy. Expiration is reevaluated on every read. An epoch-zero sentinel means unknown reset. A 100% `3p-5h` bucket with unknown reset is on standby, while a `3p-weekly` bucket with unknown reset still shows its known percentage. Disabled official windows fall back to local calculation without suppressing valid percentages in other windows. `last1h` spans all models. See [official quota tests](../tests/antigravity-quota.test.mjs).
- `pacing` is additive on Codex primary/secondary and Antigravity Gemini/third-party five-hour and weekly windows. The displayed burn rate is rounded. ETA uses the unrounded rate and is null when unavailable. The history series represents the observed active cycle and is empty for unknown resets, expired cycles or local fallback. A 3P window without a usable cycle has null token and cost estimates.
- Cross-device hourly archives are quantized to each machine's local hour. Capacity calibration trims old cycles and anchors accumulated usage to the official snapshot time.

## Billing and insights

- Codex and Antigravity `billing` describe local today, week starting Monday, month, seven daily points, models by monthly estimated cost, and the shared comparison period. Comparison uses the Antigravity period when available and the current week otherwise. `partial` flags incomplete input. Cached tokens are included in input. Unpriced tokens remain visible, and missing priced events yield null amounts. Both subscriptions have independent baselines and use a 30-day prorating denominator. Zero disables the ROI multiple.
- Antigravity `insights` include both model pools over a single inclusive period. The period ends at the earlier of now or the Gemini weekly reset and falls back to the past seven days when a boundary is missing. Its minimum length is one hour. Device totals group hostnames case-insensitively. Incomplete or disabled archive merging sets `partialArchiveCoverage`.
- DeepSeek `insights` use CNY when available and track the active credential and currency. Burn and projection use the contiguous segment after the latest detected top-up. Missing balances yield null currency and projection, zero samples and an empty chart. Key sources are explicit configuration, process environment, Windows user environment, then `~/.deepseek/config.json` in that order.

[History and insights tests](../tests/insights-and-history.test.mjs) cover time boundaries, retention, fallbacks, and billing calculations. The history implementation writes under `data/`, including `quota-history.json`, `codex-history.json` and `deepseek-history.json`. The history path guard rejects operations resolving outside the project, and DeepSeek history contains fingerprints rather than credentials.
