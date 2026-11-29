# AI Quota Monitor — API & Data Contract (v2.1)

All HTTP endpoints bind strictly to `127.0.0.1:<port>` (default `18765`).

## Endpoints

### `GET /`
- Serves `public/index.html` (`text/html; charset=utf-8`).

### `GET /api/health`
- Response `200 OK`:
  ```json
  {
    "ok": true,
    "app": "ai-quota-monitor",
    "appRoot": "D:\\ai-quota-monitor",
    "pid": 12345,
    "port": 18765,
    "instanceToken": "hex-token"
  }
  ```

### `GET /api/status` and `POST /api/refresh`
- `GET /api/status` returns current status from local read-only logs & cached official snapshots, may schedule non-blocking background official syncs when stale/expired (Windows only, rate-limited), and persists Antigravity pool checkpoints to `data/quota-history.json` when new snapshots arrive.
- `POST /api/refresh` forces a fresh scan of Codex, Antigravity (including live `agy` official quota sync), and DeepSeek.

### `POST /api/antigravity/sync-official`
- Triggers an immediate `agy` `statusLine` official quota sync via `lib/capture-agy.ps1` + source-hash-cached `lib/conpty-capture.cs` DLL (with `--log-file` isolated to ignored temp dir and Win32 Job Object cleanup) and returns full `/api/status` JSON.

### Status Payload Schema (Synthetic Example)
```json
{
  "updatedAt": "2026-01-15T10:30:00.123+08:00",
  "pinned": false,
  "hostname": "WORKSTATION-A",
  "codex": {
    "status": "ok",
    "error": null,
    "planType": "plus",
    "snapshotAt": 1768444200000,
    "sourceFile": "rollout-example.jsonl",
    "primary": {
      "windowMinutes": 300,
      "usedPercent": 15,
      "remainingPercent": 85,
      "resetsAt": 1768462200000,
      "isExpired": false
    },
    "secondary": {
      "windowMinutes": 10080,
      "usedPercent": 40,
      "remainingPercent": 60,
      "resetsAt": 1768963200000,
      "isExpired": false
    },
    "credits": { "hasCredits": false, "unlimited": false, "balance": "0" }
  },
  "antigravity": {
    "status": "ok",
    "error": null,
    "archiveError": null,
    "planTier": "Google AI Pro",
    "officialSnapshotAt": 1768444200000,
    "officialStatus": "ok",
    "officialError": null,
    "officialStale": false,
    "officialBuckets": [
      { "id": "gemini-5h", "label": "Gemini 5h", "remainingPercent": 88.0, "resetsAt": 1768462200000, "isExpired": false },
      { "id": "gemini-weekly", "label": "Gemini 周", "remainingPercent": 90.0, "resetsAt": 1768963200000, "isExpired": false },
      { "id": "3p-5h", "label": "3P 5h", "remainingPercent": 100, "resetsAt": null, "isExpired": true },
      { "id": "3p-weekly", "label": "3P 周", "remainingPercent": 50, "resetsAt": 1768800000000, "isExpired": false }
    ],
    "thirdParty": {
      "fiveHour": { "id": "3p-5h", "label": "3P 5h", "remainingPercent": 100, "resetsAt": null, "isExpired": true },
      "weekly": { "id": "3p-weekly", "label": "3P 周", "remainingPercent": 50, "resetsAt": 1768800000000, "isExpired": false }
    },
    "machines": ["WORKSTATION-A", "LAPTOP-B"],
    "mergeCrossDevice": true,
    "dataDir": "D:\\Antigravity-Usage\\data",
    "last1h": { "fullTokens": 0, "netTokens": 0, "estimatedCostUsd": 0, "steps": 0 },
    "fiveHour": {
      "quotaSource": "official",
      "isActive": true,
      "resetSource": "official",
      "windowStart": 1768444200000,
      "resetsAt": 1768462200000,
      "fullTokens": 120000,
      "netTokens": 12000,
      "inputTokens": 10000,
      "cacheReadTokens": 108000,
      "outputTokens": 2000,
      "estimatedCostUsd": 0.08,
      "steps": 6,
      "capUsd": 0,
      "usedPercent": 12.0,
      "remainingPercent": 88.0,
      "officialRemainingPercent": 88.0,
      "officialResetsAt": 1768462200000
    },
    "weekly": {
      "quotaSource": "official",
      "resetSource": "official",
      "windowStart": 1768358400000,
      "resetsAt": 1768963200000,
      "fullTokens": 900000,
      "netTokens": 90000,
      "inputTokens": 75000,
      "cacheReadTokens": 810000,
      "outputTokens": 15000,
      "estimatedCostUsd": 0.65,
      "steps": 40,
      "capUsd": 0,
      "usedPercent": 10.0,
      "remainingPercent": 90.0,
      "officialRemainingPercent": 90.0,
      "officialResetsAt": 1768963200000
    }
  },
  "deepseek": {
    "status": "ok",
    "error": null,
    "keySource": "user_env",
    "checkedAt": 1768444200000,
    "isAvailable": true,
    "balances": [
      { "currency": "CNY", "totalBalance": 100.00, "grantedBalance": 10.00, "toppedUpBalance": 90.00 }
    ]
  },
  "config": {
    "port": 18765,
    "hasDeepseekApiKey": true,
    "deepseekKeySource": "user_env",
    "deepseekApiKeyHint": "sk-****xxxx",
    "deepseekLowBalance": 10,
    "codexWarnRemainingPct": 20,
    "refreshIntervalSec": 60,
    "deepseekPollSec": 300,
    "antigravityOfficialPollSec": 600,
    "uiMode": "pill",
    "flyoutPinned": true,
    "pillX": null,
    "pillY": null,
    "pillAutoHide": true,
    "pillDockEdge": "top",
    "antigravity": {
      "dataDir": "",
      "mergeCrossDevice": true,
      "fiveHourCapUsd": 0,
      "weeklyCapUsd": 0,
      "fiveHourResetAnchor": "",
      "weeklyResetAnchor": ""
    }
  }
}
```

#### Field Rules
- **Timestamps**: all `snapshotAt`, `resetsAt`, `windowStart`, `checkedAt`, `officialSnapshotAt`, `officialResetsAt` are Unix epoch **milliseconds** (`number | null`).
- **Official Antigravity `agy` statusLine normalization**:
  - If `reset_time` parses to `<= 86400000` (epoch 0), treat `resetsAt = null` and `isExpired = true`.
  - Dynamically re-evaluate `isExpired = resetsAt !== null && now >= resetsAt` on every read.
  - Non-expired official buckets take priority for `fiveHour` and `weekly` (`quotaSource = "official"`, `resetSource = "official"`, filtered to the Gemini pool while `last1h` spans all models); expired or missing buckets mark `officialStale = true` and fall back cleanly to `calibrated` / `natural_week` / `estimated` + `cap` / `tokens`.
- **Hourly Archive Precision Note**: Cross-device `hourly_buckets` timestamps represent local-machine wall-clock hours quantized to hour starts; pool capacity calibration trims cycles around previous reset boundaries and anchors token/cost summation to `officialSnapshotAt`.
- **Additive `pacing` object** on `codex.primary`, `codex.secondary`, `antigravity.fiveHour`, `antigravity.weekly`, `antigravity.thirdParty.fiveHour`, and `antigravity.thirdParty.weekly`:
  - `status`: `'idle' | 'safe' | 'warn' | 'danger' | 'exhausted'`
  - `burnRatePctPerHour`: `number | null` (rounded display rate; ETA uses unrounded rate)
  - `etaMs`: Unix epoch **milliseconds** (`number | null`; `null` when idle or `burnRatePctPerHour` is unavailable)
  - `willExhaustBeforeReset`: `boolean`, `cycleStartMs`: `number | null`
  - Pool capacity fields (`estimatedCapUsd`, `estimatedRemainingUsd`, `estimatedCapTokens`, `estimatedRemainingTokens`, `confidence`, `observedRequests`, `observedCostUsd`, `hasRemoteGap`).
- **`thirdParty.fiveHour` / `thirdParty.weekly` usage fields**: when `resetsAt === null` or no cycle boundary exists, `netTokens` and `estimatedCostUsd` are `null`.
- **DeepSeek Key Lookup Priority**:
  1. `config.deepseekApiKey` (`keySource: "config"`)
  2. `process.env.DEEPSEEK_API_KEY` (`keySource: "env"`)
  3. Windows User-level env var `DEEPSEEK_API_KEY` (`keySource: "user_env"`, async query)
  4. `~/.deepseek/config.json` (`keySource: "deepseek_config"`)
  5. Otherwise `keySource: "none"`.
  NEVER log or return the raw key in any HTTP payload.
