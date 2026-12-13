#!/usr/bin/env node
import { spawn, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import { get } from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const PKG_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const PKG_META = JSON.parse(fs.readFileSync(path.join(PKG_ROOT, 'package.json'), 'utf8'));
const PAYLOAD_ENTRIES = [
  'bin', 'lib', 'public', 'server.mjs', 'tray.ps1', 'wpf-ui.ps1',
  'start.vbs', 'start.bat', 'config.example.json', 'package.json', 'README.md', 'LICENSE',
];

function defaultInstallDir() {
  if (process.platform === 'win32') {
    const base = process.env.LOCALAPPDATA || path.join(os.homedir(), 'AppData', 'Local');
    return path.join(base, 'ai-quota-monitor');
  }
  return path.join(os.homedir(), '.local', 'share', 'ai-quota-monitor');
}

function printHelp() {
  console.log(`ai-quota-monitor v${PKG_META.version}

Usage:
  npx github:JerryOu10124/ai-quota-monitor [options]
  ai-quota-monitor [install | serve] [options]

Commands:
  install            Copy/update runtime files into install directory and launch (default for npx)
  serve, --web       Start the local HTTP API & Web dashboard only (cross-platform)

Options:
  --dir <path>       Target install directory (default: %LOCALAPPDATA%\\ai-quota-monitor)
  --no-launch        Install/update files without launching desktop app
  --no-shortcut      Skip creating Windows Start Menu shortcut
  -v, --version      Show version
  -h, --help         Show this help`);
}

function parseArgs(argv) {
  const opts = { command: null, dir: null, launch: true, shortcut: true, help: false, version: false };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === 'install' || arg === 'serve') opts.command = arg;
    else if (arg === '--web') opts.command = 'serve';
    else if (arg === '--no-launch') opts.launch = false;
    else if (arg === '--no-shortcut') opts.shortcut = false;
    else if (arg === '-h' || arg === '--help') opts.help = true;
    else if (arg === '-v' || arg === '--version') opts.version = true;
    else if (arg === '--dir' && i + 1 < argv.length) opts.dir = argv[++i];
    else if (arg.startsWith('--dir=')) opts.dir = arg.slice(6);
    else throw new Error(`Unknown argument: ${arg}`);
  }
  return opts;
}

function samePath(a, b) {
  const pa = path.resolve(a);
  const pb = path.resolve(b);
  return process.platform === 'win32' ? pa.toLowerCase() === pb.toLowerCase() : pa === pb;
}

function copyPayload(destDir) {
  fs.mkdirSync(destDir, { recursive: true });
  for (const entry of PAYLOAD_ENTRIES) {
    const src = path.join(PKG_ROOT, entry);
    if (!fs.existsSync(src)) continue;
    fs.cpSync(src, path.join(destDir, entry), { recursive: true, force: true });
  }
}

function createStartMenuShortcut(targetDir) {
  const appData = process.env.APPDATA || path.join(os.homedir(), 'AppData', 'Roaming');
  const shortcutPath = path.join(appData, 'Microsoft', 'Windows', 'Start Menu', 'Programs', 'AI Quota Monitor.lnk');
  const script = [
    '$s = (New-Object -ComObject WScript.Shell).CreateShortcut($env:AQM_SHORTCUT)',
    '$s.TargetPath = Join-Path $env:SystemRoot "System32\\wscript.exe"',
    '$s.Arguments = "`"$($env:AQM_TARGET)\\start.vbs`""',
    '$s.WorkingDirectory = $env:AQM_TARGET',
    '$s.Description = "AI Quota Monitor"',
    '$s.Save()',
  ].join('; ');
  const res = spawnSync('powershell.exe', ['-NoProfile', '-WindowStyle', 'Hidden', '-Command', script], {
    env: { ...process.env, AQM_SHORTCUT: shortcutPath, AQM_TARGET: targetDir },
    windowsHide: true,
    timeout: 8000,
    encoding: 'utf8',
  });
  return res.status === 0 ? shortcutPath : null;
}

function launchWindowsDesktop(targetDir) {
  const wscript = path.join(process.env.SystemRoot || 'C:\\Windows', 'System32', 'wscript.exe');
  const child = spawn(wscript, [path.join(targetDir, 'start.vbs')], {
    cwd: targetDir,
    detached: true,
    stdio: 'ignore',
    windowsHide: true,
  });
  child.unref();
}

function trayMutexAbsent() {
  const script = [
    "$ErrorActionPreference = 'Stop'",
    '$mutex = $null',
    "if ([System.Threading.Mutex]::TryOpenExisting('Local\\AIQuotaMonitorTray', [ref]$mutex)) { $mutex.Dispose(); 'ACTIVE' } else { 'ABSENT' }",
  ].join('; ');
  const result = spawnSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-Command', script], {
    windowsHide: true, timeout: 2000, encoding: 'utf8',
  });
  return result.status === 0 && result.stdout.trim() === 'ABSENT';
}

export async function isInstallConfirmedStopped(targetDir, { mutexAbsent = trayMutexAbsent } = {}) {
  try {
    if (process.platform === 'win32' && mutexAbsent() !== true) return false;
    let port = 18765;
    try {
      const config = JSON.parse(fs.readFileSync(path.join(targetDir, 'config.json'), 'utf8').replace(/^\uFEFF/, ''));
      if (Number.isInteger(config.port) && config.port > 0 && config.port <= 65535) port = config.port;
    } catch (error) {
      if (error.code !== 'ENOENT') return false;
    }
    let response;
    try {
      response = await new Promise((resolve, reject) => {
        get('http://127.0.0.1:' + port + '/api/health', {
          agent: false, signal: AbortSignal.timeout(800),
        }, resolve).once('error', reject);
      });
    } catch (error) {
      return error.code === 'ECONNREFUSED';
    }
    if (response.statusCode !== 200) {
      response.destroy();
      return false;
    }
    const chunks = [];
    let size = 0;
    for await (const chunk of response) {
      size += chunk.length;
      if (size > 8192) return false;
      chunks.push(chunk);
    }
    const health = JSON.parse(Buffer.concat(chunks, size).toString('utf8'));
    return health?.app === 'ai-quota-monitor' && typeof health.appRoot === 'string' &&
      path.isAbsolute(health.appRoot) && !samePath(health.appRoot, targetDir);
  } catch {
    return false;
  }
}

export async function cleanupRetiredAgyHelpers(targetDir, options = {}) {
  const log = options.log ?? console.log;
  const retired = [];
  for (const [dir, matches] of [
    ['lib', name => name === 'capture-agy.ps1' || name === 'conpty-capture.cs'],
    ['data', name => /^agy-conpty-.*\.dll$/i.test(name)],
  ]) {
    const folder = path.join(targetDir, dir);
    if (!fs.lstatSync(folder, { throwIfNoEntry: false })?.isDirectory()) continue;
    for (const entry of fs.readdirSync(folder, { withFileTypes: true })) {
      if (entry.isFile() && matches(entry.name)) retired.push(path.join(dir, entry.name));
    }
  }
  if (!retired.length) return;
  if (!await isInstallConfirmedStopped(targetDir, options)) {
    log('[ai-quota-monitor] Retired Antigravity helpers are still in place. Exit the tray, rerun the upgrade, then restart the tray to finish cleanup.');
    return;
  }
  const removed = [];
  for (const file of retired) {
    try {
      fs.unlinkSync(path.join(targetDir, file));
      removed.push(file);
    } catch (error) {
      if (error.code !== 'ENOENT') log('[ai-quota-monitor] Could not remove ' + file + '. Rerun the upgrade with the tray stopped.');
    }
  }
  if (removed.length) log('[ai-quota-monitor] Removed ' + removed.length + ' retired Antigravity helpers: ' + removed.join(', '));
}

async function run() {
  let opts;
  try {
    opts = parseArgs(process.argv.slice(2));
  } catch (error) {
    console.error(error.message);
    printHelp();
    process.exit(1);
  }
  if (opts.help) return printHelp();
  if (opts.version) return console.log(PKG_META.version);

  if (opts.command === 'serve') {
    console.log('[ai-quota-monitor] Starting web server...');
    const server = spawn(process.execPath, [path.join(PKG_ROOT, 'server.mjs')], {
      cwd: PKG_ROOT,
      stdio: 'inherit',
    });
    server.on('exit', code => process.exit(code ?? 0));
    return;
  }

  const fromNpxOrDeps = /[\\/](?:_npx|node_modules)[\\/]/i.test(PKG_ROOT);
  const shouldCopy = opts.command === 'install' || Boolean(opts.dir) || fromNpxOrDeps;
  const targetDir = opts.dir ? path.resolve(opts.dir) : (shouldCopy ? defaultInstallDir() : PKG_ROOT);

  if (shouldCopy && !samePath(targetDir, PKG_ROOT)) {
    const upgrading = fs.existsSync(path.join(targetDir, 'config.json'));
    copyPayload(targetDir);
    console.log(`[ai-quota-monitor] ${upgrading ? 'Updated' : 'Installed'} v${PKG_META.version} -> ${targetDir}`);
    if (upgrading) console.log('[ai-quota-monitor] Preserved existing config.json and data/.');
    await cleanupRetiredAgyHelpers(targetDir);
  } else {
    console.log(`[ai-quota-monitor] Using workspace directory -> ${targetDir}`);
  }

  if (process.platform !== 'win32') {
    console.log('[ai-quota-monitor] Native Tray + WPF desktop UI requires Windows.');
    console.log('[ai-quota-monitor] Run with "--web" on macOS/Linux to use the local Web dashboard.');
    return;
  }

  if (opts.shortcut) {
    const lnk = createStartMenuShortcut(targetDir);
    if (lnk) console.log(`[ai-quota-monitor] Start Menu shortcut -> ${lnk}`);
  }
  if (opts.launch) {
    launchWindowsDesktop(targetDir);
    console.log('[ai-quota-monitor] Launched tray & WPF desktop monitor.');
  }
}

if (process.argv[1] && fs.existsSync(process.argv[1]) && samePath(fs.realpathSync(process.argv[1]), fileURLToPath(import.meta.url))) {
  await run();
}
