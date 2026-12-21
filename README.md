# AI Quota Monitor

[简体中文](#简体中文) | [English](#english)

> Zero-dependency Windows native desktop AI quota & balance monitor for **ChatGPT (Codex CLI)**, **Antigravity (`agy` CLI)**, and **DeepSeek**.  
> 零第三方 npm 依赖的 Windows 原生桌面 AI 额度与余额监控器，在一处实时掌握 **ChatGPT (Codex)**、**Antigravity** 与 **DeepSeek** 剩余余量。

---

## 简体中文

### 核心特性

- **自动适配套餐**。Codex 按实际周期显示剩余额度。Pro 100 等只返回周额度的账号会显示一条全宽进度条，双周期账号保留两栏。Antigravity 按官方启用的周期显示 Gemini 和第三方配额，临时缺数时保留可用的本地估算。未获取到套餐名称时显示“未知套餐”。

- **账单**：总览按 Antigravity 本期时间段对比两款订阅，倍数按同期订阅费（月费 × 同期天数 ÷ 30）计算，DeepSeek 单列账户余额。Codex 与 Antigravity 详情页按本地时间汇总今日、本周（周一起算）和本月用量，展示本月等效成本、完整月费倍数（本月等效成本 ÷ 月费）、缓存命中率和费用前五的模型。输入包含缓存读取。Codex 按 [OpenAI 标准 API 定价](https://developers.openai.com/api/docs/pricing/) 估算，缓存写入按 30 分钟计算，未匹配价格的模型只统计用量。Antigravity 按模型费率估算，未匹配时标注估算价。两款订阅均可在设置中留空使用美国公开月费参考价，输入实付金额覆盖或填 0 关闭倍数。无法确定档位时不自动计算倍数。旧版保存的默认 20 美元按自动处理，其他有效金额沿用手动设置。估算不代表实际扣款。

- **原生黑曜石 Bento 浮窗（WPF Flyout）**：无浏览器标题栏、深色毛玻璃自适应卡片，点击托盘图标即可从右下角丝滑弹出，支持拖动、置顶与设置保存。
- **桌面迷你悬浮胶囊（Mini Capsule）**：超薄单行胶囊常驻屏幕角落，随时抬眼查看 `GPT / AGY / DS` 核心余量，单击展开完整面板。
- **Tri-Arc AI 棱镜托盘图标**：三色弧形进度徽标（正常态三色棱镜 / 预警琥珀金 / 告急珊瑚红），鼠标悬停直显摘要，低额度自动气泡提醒。
- **内置网页兜底面板**：访问本地 `http://127.0.0.1:18765` 即可使用与桌面端一致的深色仪表盘（支持 `macOS` / `Linux` 以 `--web` 模式运行）。
- **零 npm 依赖**：监控程序只读 `~/.codex` 和 `~/.gemini`，临时采集文件和调用日志仅写入项目目录。`agy-real.exe` 自身可能更新 `~/.gemini/antigravity-cli/` 下的缓存。

---

### 数据来源与零配置能力

| 平台 | 展示内容 | 数据来源 | 零配置条件 |
| :--- | :--- | :--- | :--- |
| **ChatGPT (Codex)** | **可用周期的官方剩余比例和重置倒计时** | 优先通过 `codex app-server` (`account/rateLimits/read`) 实时获取官方配额，离线/不可用时自动回退只读 `~/.codex/sessions` 与 `archived_sessions` 最新快照 | 本机已登录 Codex 桌面端或使用过 Codex CLI 即自动识别 |
| **Antigravity (AGY)** | **已启用的 Gemini 和 3P 周期余量、重置时间、净 Token** | 每 5 分钟后台静默运行 `agy -p "/quota" --output-format json`，通过 Win32 Job Object 隔离，无需 ConPTY，不调用模型、不消耗模型 Token，支持合并跨设备归档 | 本机已安装并登录 `agy` CLI 即自动同步 |
| **DeepSeek (DS)** | **官方账户总余额 / 充值余额 / 赠送余额** | 调用官方 `GET https://api.deepseek.com/user/balance` | 自动继承 Windows 环境变量 `DEEPSEEK_API_KEY` 或 `~/.deepseek/config.json`，也可在设置弹窗填写 |

---

### 安装方法（三种任选其一）

#### 前置环境
- **Windows 10 / 11**（含系统自带 PowerShell 5.1；浏览器网页模式支持 Windows / macOS / Linux）
- **Node.js 18+**（推荐 20+，如未安装可执行 `winget install OpenJS.NodeJS.LTS`）

#### 方式一：通过 `npx` 一键安装（推荐）

直接从 GitHub 拉取并安装到 `%LOCALAPPDATA%\ai-quota-monitor`，自动创建“开始菜单”快捷方式并启动托盘程序（再次运行同一命令即可**无损升级**，自动保留原有 `config.json` 与 `data/`）： 如果安装时托盘仍在运行，请退出托盘后重新执行安装命令，再启动托盘，以便清理旧的 Antigravity 辅助文件。

```powershell
# 前提：本机已安装 Git（如未安装可用 winget install Git.Git，或改用下方“无 Git”命令）
npx github:JerryOu10124/ai-quota-monitor
```

- **指定自定义安装目录**（例如装在 D 盘）：
  ```powershell
  npx github:JerryOu10124/ai-quota-monitor --dir D:\ai-quota-monitor
  ```
- **台式机 / 电脑没有安装 Git 时（直接拉取压缩包）**：
  ```powershell
  npx https://github.com/JerryOu10124/ai-quota-monitor/archive/refs/heads/main.tar.gz
  ```
- **仅启动网页版仪表盘**（Windows / macOS / Linux 通用）：
  ```bash
  npx github:JerryOu10124/ai-quota-monitor --web
  ```
- **常用 CLI 参数**：
  - `--dir <路径>`：指定安装目录（默认 `%LOCALAPPDATA%\ai-quota-monitor`）
  - `--no-launch`：仅安装/更新文件，暂不自动启动
  - `--no-shortcut`：不创建开始菜单快捷方式

#### 方式二：`git clone` 部署（适合需要改代码或随时 `git pull`）

```powershell
git clone https://github.com/JerryOu10124/ai-quota-monitor.git D:\ai-quota-monitor
```

克隆完成后直接双击 **`D:\ai-quota-monitor\start.vbs`** 即可静默启动（或双击 `start.bat`）。

#### 方式三：下载 ZIP 压缩包

在 GitHub 仓库页点击 **Code → Download ZIP**，解压到任意目录（例如 `D:\ai-quota-monitor`），双击 **`start.vbs`** 即可运行。

---

### 配置说明

首次运行后会自动在程序目录生成 `config.json`（已被 `.gitignore` 忽略）。绝大多数设置都可以直接点击面板右上角 **齿轮图标（设置）** 在界面里完成并保存：

| 配置项 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `port` | `18765` | 本地服务端监听端口（仅绑定 `127.0.0.1`） |
| `deepseekApiKey` | `""` | DeepSeek API Key；留空时自动依次读取 `DEEPSEEK_API_KEY`（进程/Windows 用户环境变量）与 `~/.deepseek/config.json` |
| `deepseekLowBalance` | `10` | DeepSeek 低余额预警阈值（元） |
| `codexWarnRemainingPct` | `20` | ChatGPT / Antigravity 低剩余额度预警百分比（%） |
| `refreshIntervalSec` | `60` | 界面自动轮询间隔（秒，最低 `15` 秒） |
| `codexPollSec` | `180` | ChatGPT (Codex) 官方实时配额查询缓存时间（秒，默认 3 分钟；点击手动刷新立即穿透） |
| `deepseekPollSec` | `300` | DeepSeek 余额接口缓存时间（秒，默认 5 分钟；点击手动刷新立即穿透） |
| `antigravityOfficialPollSec` | `300` | Antigravity 官方百分比后台静默同步间隔（秒，默认 5 分钟；设为 `0` 关闭自动同步仅保留手动刷新） |
| `uiMode` | `"pill"` | 默认视图模式：`pill`（显示桌面迷你胶囊）或 `flyout`（仅托盘 + 详情弹窗） |
| `flyoutPinned` | `true` | 详情弹窗是否置顶显示 |
| `pillAutoHide` | `true` | 胶囊吸附在屏幕边缘时是否自动缩进为微光条（默认开启） |
| `pillDockEdge` | `"top"` | 胶囊吸附边缘：`top`（顶边）/ `left` / `right` / `none`（自由悬浮） |
| `antigravity.dataDir` | `""` | 可选：跨设备 Antigravity 用量归档目录（开启 `mergeCrossDevice` 后合并展示） |
| `antigravity.fiveHourCapUsd` / `weeklyCapUsd` | `0` | 可选：当官方额度未同步或已过期时的本地参考上限（美元） |

---

### 刷新机制与交互

- **每秒本地倒计时**：5 小时与每周重置倒计时每秒本地刷新，零请求开销。
- **60 秒自动轮询**：按 3 分钟缓存实时同步 ChatGPT 官方配额（无 CLI 时回退本地会话快照）、按 5 分钟缓存更新 DeepSeek 与 Antigravity 官方百分比（Antigravity 在后台非阻塞静默同步，有新对话活动时按 2 分钟加速同步；若官方重置时间已过，自动提示「官方待刷新」并回退本地推算）。
- **手动点击「刷新」**：强制穿透所有缓存，实时查询 DeepSeek 余额并在后台静默触发 `agy` 隔离采集最新官方百分比。
- **托盘与胶囊操作**：
  - **贴边自动缩进**：拖到屏幕**顶边 / 左边 / 右边**自动吸边，鼠标离开后缩成 4.5px 状态微光条（颜色随最紧迫额度联动），划过微光条即展开，拖离边缘即解除；右键提供「贴边自动隐藏」开关与「吸附到屏幕顶边」快捷归位；
  - 左键托盘图标 / 单击胶囊：展开或收起主面板；
  - 右键托盘 / 右键胶囊：支持 **切换迷你胶囊**、**贴边自动隐藏**、**吸附到屏幕顶边**、**窗口置顶**、**立即刷新全部**、**开机自启动**、**浏览器打开网页版**、**退出**。

---

### 升级与隐私安全

- **无损升级**：`npx` 方式重新执行安装命令（或 `git clone` 方式执行 `git pull` 后重启）即可升级程序代码，原有 `config.json` 与 `data/` 不会被覆盖。如果安装时托盘仍在运行，请退出托盘后重新执行安装命令，再启动托盘，以便清理旧的 Antigravity 辅助文件。
- **Codex 账号匹配**。实时额度缺少账号标识时，程序会比对查询前后本机 `CODEX_HOME/auth.json`（默认 `~/.codex/auth.json`）中的 ChatGPT 账号标识。只有账号和套餐匹配时才用会话记录补齐缺失周期。身份无法确认时，该栏显示“待同步”。项目缓存仅保存账号摘要，不保存原始账号标识或登录凭据。
- **隐私与边界**：仅监听 `127.0.0.1`，Key 永不在接口响应或日志中回显；跨设备归档异常与本地状态完全隔离，不破坏任何外部 CLI 配置或日志目录。

---

## English

### Highlights

- **Plan detection**. The dashboard and capsule follow the reported Codex periods and enabled Antigravity windows. Leave each monthly amount blank for US reference prices, enter a custom amount to override it, or enter zero to disable subscription comparisons. Unpriced tiers have no automatic multiple. Older configurations with the previous $20 default switch to automatic pricing. Other valid amounts remain manual.

- **Native Obsidian Bento Flyout (Windows WPF)**: Frameless dark smoked-glass panel with adaptive quota tiles, smooth positioning, drag-and-drop, pin-on-top, and built-in Settings dialog.
- **Draggable Mini Capsule**: Compact single-row floating pill displaying live `GPT / AGY / DS` remaining percentages and balance at a glance.
- **Tri-Arc AI Prism Tray Icon**: Supersampled transparent tray badge (Emerald/Cyan/Violet in normal state, Amber on warning, Crimson on critical/offline) with hover summary and low-quota balloon alerts.
- **Zero-Dependency & Local Web Fallback**: Pure Node.js ESM (`>=18`) + Windows PowerShell/WPF + vanilla HTML/CSS/JS. No third-party npm packages required. Cross-platform web mode available via `--web`.

---

### Data Sources & Zero-Config Setup

| Provider | Displayed Metrics | Source | Zero-Config Support |
| :--- | :--- | :--- | :--- |
| **ChatGPT (Codex)** | **Remaining percentage and reset time for each active period** | Live `codex app-server` (`account/rateLimits/read`) query with automatic read-only fallback to `~/.codex/sessions` and `archived_sessions` | Works automatically once Codex Desktop or CLI is signed in locally |
| **Antigravity (AGY)** | **Active Gemini and 3P quota windows + net tokens** | Background `agy -p "/quota" --output-format json` sync every 5 min with Win32 Job Object isolation and no ConPTY (zero model calls or tokens) + optional cross-device archive merge | Auto-syncs once `agy` CLI is signed in |
| **DeepSeek (DS)** | **Total / Topped-up / Granted balance** | Official `GET https://api.deepseek.com/user/balance` | Auto-inherits `DEEPSEEK_API_KEY` env var (including Windows User env) or `~/.deepseek/config.json`, or configure in Settings |

---

### Installation

#### Prerequisites
- **Windows 10 / 11** for native WPF Flyout, Mini Capsule, and System Tray (macOS/Linux supported in `--web` dashboard mode)
- **Node.js 18+** (20+ recommended; on Windows: `winget install OpenJS.NodeJS.LTS`)

#### Option 1: One-Command `npx` Install from GitHub (Recommended)

Installs runtime files into `%LOCALAPPDATA%\ai-quota-monitor`, adds a Start Menu shortcut, and starts the tray monitor immediately. Re-running upgrades in place while preserving your settings and quota caches. If the tray was running during the upgrade, exit it, rerun the installer, and restart the tray to finish removing retired Antigravity helpers.

```powershell
# Requires Git installed (or use the tarball URL below if Git is not installed)
npx github:JerryOu10124/ai-quota-monitor
```

- **Custom install directory**:
  ```powershell
  npx github:JerryOu10124/ai-quota-monitor --dir D:\ai-quota-monitor
  ```
- **Without Git (direct GitHub tarball)**:
  ```powershell
  npx https://github.com/JerryOu10124/ai-quota-monitor/archive/refs/heads/main.tar.gz
  ```
- **Web-only / cross-platform mode (macOS / Linux / Windows)**:
  ```bash
  npx github:JerryOu10124/ai-quota-monitor --web
  ```
- **CLI Flags**: `--dir <path>`, `--no-launch`, `--no-shortcut`, `--web`, `-v / --version`, `-h / --help`.

#### Option 2: `git clone`

```powershell
git clone https://github.com/JerryOu10124/ai-quota-monitor.git D:\ai-quota-monitor
```

Double-click **`D:\ai-quota-monitor\start.vbs`** (or `start.bat`) to launch silently.

#### Option 3: Download ZIP

Download the repository ZIP from GitHub, extract it to a folder (e.g. `D:\ai-quota-monitor`), and double-click **`start.vbs`**.

---

### Configuration

`config.json` is automatically initialized from `config.example.json` on first run and excluded from Git. Most options can be edited directly via the Settings gear button in the UI:

- `port` (`18765`): Localhost-only (`127.0.0.1`) API & web server port.
- `deepseekApiKey` (`""`): Optional override; leave blank to auto-inherit `DEEPSEEK_API_KEY` or `~/.deepseek/config.json`.
- `deepseekLowBalance` (`10`): Low balance warning threshold.
- `codexWarnRemainingPct` (`20`): Low remaining quota warning threshold (%) for ChatGPT & Antigravity.
- `refreshIntervalSec` (`60`): UI background poll interval in seconds (minimum `15`).
- `codexPollSec` (`180`): ChatGPT (Codex) live official quota poll TTL in seconds (bypassed on manual Refresh).
- `deepseekPollSec` (`300`): DeepSeek API cache TTL in seconds (bypassed on manual Refresh).
- `antigravityOfficialPollSec` (`300`): Background auto-sync interval for Antigravity official quota in seconds (set to `0` for manual-only).
- `uiMode` (`"pill"` | `"flyout"`): Show floating Mini Capsule or tray + flyout only.
- `pillAutoHide` (`true`): Auto-collapse the Mini Capsule into a slim edge glow bar when docked (`top` / `left` / `right`); expand smoothly on hover.
- `pillDockEdge` (`"top"` | `"left"` | `"right"` | `"none"`): Current docked screen edge (`none` = free-floating).
- `antigravity.dataDir` & `mergeCrossDevice`: Optional path for merging cross-device Antigravity usage logs.

---

### Refresh Model & Safety Guarantees

- **1s local countdowns** with zero network or disk overhead.
- **60s auto-poll** queries live ChatGPT official quota every 3 min (falling back to local session snapshots when unavailable), refreshes DeepSeek every 5 min, and schedules non-blocking background Antigravity official sync every 5 min (or every 2 min during active usage; never blocking UI response, and expired buckets fall back to local usage until refreshed).
- **Manual Refresh** fetches live DeepSeek balance and runs `agy -p "/quota" --output-format json` in a Win32 Job Object with `KILL_ON_JOB_CLOSE`. The monitor writes temporary capture files and the invocation log only inside the project directory. `agy-real.exe` may update its own caches under `~/.gemini/antigravity-cli/`. API responses and logs keep raw API keys private.

---

## License

[MIT](LICENSE)
