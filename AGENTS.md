# AI Quota Monitor

- Treat `~/.codex/`, `~/.gemini/`, `D:\Antigravity-Usage\data\`, and `D:\antigravity-usage-dashboard\` as read-only. Use synthetic credentials, snapshots, and project roots for verification. Real provider CLIs can write to their own directories.
- Keep runtime config and caches inside the project. Resolve the app root from the entry point so a relocated installation still works.
- When changing the local API, check both consumers, `public/index.html` and `tray.ps1` / `wpf-ui.ps1`. See [API and data contract](docs/api-spec.md).
- Run `npm test`. For native UI and reset-card notice changes, also run `powershell.exe -NoProfile -STA -File tests/desktop-ui.ps1`.
