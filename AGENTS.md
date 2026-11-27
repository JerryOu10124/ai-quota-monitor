# AI Quota Monitor — Shared Engineering Guidelines

## Project Overview
A portable, zero-npm-dependency Windows desktop AI quota & balance monitor combining:
- **Codex**: 5-hour & weekly rate limits + exact reset timestamps (from local `~/.codex/sessions/**/*.jsonl`)
- **Antigravity**: 5-hour, weekly, and last-1h usage + reset times (live local scan + optional cross-device archive merge)
- **DeepSeek**: official account balance via `GET https://api.deepseek.com/user/balance`

## Tech Stack & Constraints
- **Runtime**: Node.js 20+ ESM (`.mjs`), zero external npm packages (`package.json` not required).
- **Desktop Shell**: Windows PowerShell (`tray.ps1`) + WinForms `NotifyIcon` + Microsoft Edge `--app` window (`msedge.exe`), launched silently via `start.vbs` / `start.bat`.
- **Frontend**: Single self-contained `public/index.html` (HTML + CSS + vanilla JS, zero external CDN dependencies). `<title>AI Quota Monitor</title>` must be preserved for Win32 window matching.

## Strict Read-Only Boundaries
- **NEVER** modify, delete, or write to:
  - `~/.codex/`
  - `~/.gemini/`
  - `D:\Antigravity-Usage\data\`
  - `D:\antigravity-usage-dashboard\`
- Only write runtime config/cache inside this project root (`config.json`, `.edge-profile/`).
- Never log, echo, or return raw `deepseekApiKey` in HTTP responses or logs.

## Portability Rules (Laptop + Desktop PC)
- Zero hardcoded installation directory paths (always resolve via `import.meta.url` / `$PSScriptRoot` / `WScript.ScriptFullName`).
- Zero hardcoded machine hostnames (`os.hostname()` dynamically).
- Auto-detect Node.js (`where node`, `D:\nodejs\node.exe`, `C:\Program Files\nodejs\node.exe`, `%LOCALAPPDATA%\antigravity-node\node.exe`) and `msedge.exe` (`Program Files (x86)`, `Program Files`, `LocalAppData`).
- If `config.json` does not exist on first run, copy from `config.example.json` (and if `antigravity.dataDir` is empty, probe `D:\antigravity-usage-dashboard\config.json` if present).

## Shared Contracts & Handoff
- `docs/api-spec.md`: Frozen HTTP API and JSON schema contract between `server.mjs` and `public/index.html`.
- `docs/progress.md`: Division of labor and handoff notes between Antigravity and Codex.
