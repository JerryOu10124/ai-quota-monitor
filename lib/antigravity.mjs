import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { fileURLToPath } from 'node:url';
import { promises as fs } from 'node:fs';
import path from 'node:path';
import os from 'node:os';

const HOUR = 3600 * 1000;
const DAY = 24 * HOUR;
const transcriptCache = new Map();
const APP_ROOT = fileURLToPath(new URL('..', import.meta.url));
const DEFAULT_POLL_SEC = 300;
const ACTIVE_POLL_MS = 120_000;
const officialRefreshes = new Map();
const officialFailures = new Map();
const execFileAsync = promisify(execFile);
const bucketLabels = {
  'gemini-5h': 'Gemini 5h',
  'gemini-weekly': 'Gemini 周',
  '3p-5h': '3P 5h',
  '3p-weekly': '3P 周',
};

function snapshotFile(appRoot) {
  return path.join(appRoot, 'data', 'antigravity-quota.json');
}

function noOfficialQuota(status, error = null) {
  return { status, error, snapshotAt: null, planTier: null, buckets: [] };
}

function normalizeOfficialQuota(payload) {
  const snapshotAt = Date.now();
  const buckets = [];
  for (const [id, label] of Object.entries(bucketLabels)) {
    const bucket = payload?.quota?.[id];
    const fraction = bucket?.remaining_fraction;
    if (!Number.isFinite(fraction) || fraction < 0 || fraction > 1) continue;
    const resetTime = Date.parse(bucket.reset_time);
    const resetsAt = resetTime > DAY ? resetTime : null;
    buckets.push({
      id, label, remainingPercent: Number((fraction * 100).toFixed(1)),
      resetsAt,
    });
  }
  if (!buckets.length) return null;
  return {
    status: 'ok', error: null, snapshotAt,
    planTier: typeof payload.plan_tier === 'string' ? payload.plan_tier : null,
    buckets: buckets.map(bucket => bucketAt(bucket, snapshotAt)),
  };
}

function bucketAt(bucket, now) {
  const { id, resetsAt, remainingPercent } = bucket;
  return {
    ...bucket,
    isExpired: resetsAt !== null ? now >= resetsAt : id === '3p-5h' && remainingPercent === 100,
  };
}

async function windowsProxy() {
  try {
    const { stdout } = await execFileAsync('reg.exe', [
      'query', 'HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Internet Settings',
    ], { windowsHide: true, timeout: 2000 });
    if (!/^\s*ProxyEnable\s+REG_DWORD[ \t]+0x1\s*$/im.test(stdout)) return {};
    const server = stdout.match(/^\s*ProxyServer\s+REG_SZ[ \t]+([^\r\n]+)/im)?.[1].trim();
    if (!server) return {};
    const proxyUrl = value => /^\w+:\/\//.test(value) ? value : 'http://' + value;
    const proxy = { NO_PROXY: 'localhost,127.0.0.1,::1,.localhost' };
    if (!server.includes('=')) {
      proxy.HTTP_PROXY = proxy.HTTPS_PROXY = proxyUrl(server);
      return proxy;
    }
    for (const entry of server.split(';')) {
      const [protocol, address] = entry.split('=').map(part => part.trim());
      if (address && /^(http|https)$/i.test(protocol)) {
        proxy[protocol.toUpperCase() + '_PROXY'] = proxyUrl(address);
      }
    }
    return proxy;
  } catch {
    return {};
  }
}

async function captureOfficialQuota(appRoot) {
  if (process.platform !== 'win32') return noOfficialQuota('unavailable');
  const dataDir = path.join(appRoot, 'data');
  await fs.mkdir(dataDir, { recursive: true });
  const staleBefore = Date.now() - 5 * 60_000;
  for (const entry of await directoryEntries(dataDir)) {
    if (!entry.isDirectory() || !entry.name.startsWith('tmp-capture-')) continue;
    const dir = path.join(dataDir, entry.name);
    try {
      if ((await fs.lstat(dir)).mtimeMs < staleBefore) {
        await fs.rm(dir, { recursive: true, force: true, maxRetries: 5 });
      }
    } catch (error) {
      if (error.code !== 'ENOENT') throw error;
    }
  }
  const captureDir = await fs.mkdtemp(path.join(dataDir, 'tmp-capture-'));
  try {
    const captureScript = path.join(captureDir, 'capture.cjs');
    const captureCmd = path.join(captureDir, 'capture.cmd');
    const captureFile = path.join(captureDir, 'quota.json');
    const settingsFile = path.join(captureDir, 'settings.json');
    await fs.writeFile(captureScript, [
      "const fs = require('node:fs');",
      "let input = '';",
      "process.stdin.setEncoding('utf8');",
      "process.stdin.on('data', chunk => { input += chunk; });",
      "process.stdin.on('end', () => {",
      "  try {",
      "    const data = JSON.parse(input);",
      "    if (data?.quota && Object.keys(data.quota).length) {",
      "      const file = process.argv[2];",
      "      const temporary = file + '.' + process.pid + '.tmp';",
      "      fs.writeFileSync(temporary, JSON.stringify({ plan_tier: data.plan_tier ?? null, quota: data.quota }));",
      "      fs.renameSync(temporary, file);",
      "    }",
      "  } catch {}",
      "});",
    ].join('\n'));
    await fs.writeFile(captureCmd, `@echo off\r\n"${process.execPath}" "${captureScript}" "${captureFile}"\r\n`);
    await fs.writeFile(settingsFile, JSON.stringify({ statusLine: { type: 'command', command: captureCmd } }));
    const proxy = await windowsProxy();
    const psScript = String.raw`
$ErrorActionPreference = 'Stop'
$exe = (Get-Command agy.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (-not $exe) {
  foreach ($name in 'agy.exe', 'agy-real.exe') {
    $candidate = Join-Path $env:LOCALAPPDATA ('agy\bin\' + $name)
    if (Test-Path -LiteralPath $candidate -PathType Leaf) { $exe = $candidate; break }
  }
}
if (-not $exe) { Write-Output 'NO_EXE'; exit 0 }
$real = Join-Path (Split-Path $exe) 'agy-real.exe'
if (Test-Path -LiteralPath $real -PathType Leaf) { $exe = $real }

Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using Microsoft.Win32.SafeHandles;

public static class AgyConPty {
    [StructLayout(LayoutKind.Sequential)] struct COORD { public short X; public short Y; }
    [StructLayout(LayoutKind.Sequential)] struct SECURITY_ATTRIBUTES { public int nLength; public IntPtr lpSecurityDescriptor; public bool bInheritHandle; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct STARTUPINFO {
        public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
        public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
        public short wShowWindow, cbReserved2; public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
    }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct STARTUPINFOEX {
        public STARTUPINFO StartupInfo; public IntPtr lpAttributeList;
    }
    [StructLayout(LayoutKind.Sequential)] struct PROCESS_INFORMATION {
        public IntPtr hProcess; public IntPtr hThread; public int dwProcessId; public int dwThreadId;
    }

    [StructLayout(LayoutKind.Sequential)] struct JOBOBJECT_BASIC_LIMIT_INFORMATION {
        public long PerProcessUserTimeLimit, PerJobUserTimeLimit;
        public uint LimitFlags;
        public UIntPtr MinimumWorkingSetSize, MaximumWorkingSetSize;
        public uint ActiveProcessLimit;
        public UIntPtr Affinity;
        public uint PriorityClass, SchedulingClass;
    }
    [StructLayout(LayoutKind.Sequential)] struct IO_COUNTERS {
        public ulong ReadOperationCount, WriteOperationCount, OtherOperationCount;
        public ulong ReadTransferCount, WriteTransferCount, OtherTransferCount;
    }
    [StructLayout(LayoutKind.Sequential)] struct JOBOBJECT_EXTENDED_LIMIT_INFORMATION {
        public JOBOBJECT_BASIC_LIMIT_INFORMATION BasicLimitInformation;
        public IO_COUNTERS IoInfo;
        public UIntPtr ProcessMemoryLimit, JobMemoryLimit, PeakProcessMemoryUsed, PeakJobMemoryUsed;
    }

    [DllImport("kernel32.dll", SetLastError = true)] static extern bool CreatePipe(out SafeFileHandle hRead, out SafeFileHandle hWrite, ref SECURITY_ATTRIBUTES sa, int size);
    [DllImport("kernel32.dll", SetLastError = true)] static extern int CreatePseudoConsole(COORD size, SafeFileHandle hInput, SafeFileHandle hOutput, uint flags, out IntPtr phPC);
    [DllImport("kernel32.dll", SetLastError = true)] static extern void ClosePseudoConsole(IntPtr hPC);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool InitializeProcThreadAttributeList(IntPtr lpAttributeList, int dwAttributeCount, int dwFlags, ref IntPtr lpSize);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool UpdateProcThreadAttribute(IntPtr lpAttributeList, uint dwFlags, IntPtr Attribute, IntPtr lpValue, IntPtr cbSize, IntPtr lpPreviousValue, IntPtr lpReturnSize);
    [DllImport("kernel32.dll", SetLastError = true)] static extern void DeleteProcThreadAttributeList(IntPtr lpAttributeList);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern IntPtr CreateJobObjectW(IntPtr jobAttributes, string name);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool SetInformationJobObject(IntPtr job, int infoClass, ref JOBOBJECT_EXTENDED_LIMIT_INFORMATION info, int length);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern bool CreateProcessW(string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags, IntPtr env, string dir, ref STARTUPINFOEX si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll", SetLastError = true)] static extern uint ResumeThread(IntPtr thread);
    [DllImport("kernel32.dll", SetLastError = true)] static extern uint WaitForSingleObject(IntPtr handle, uint milliseconds);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool TerminateProcess(IntPtr hProcess, uint exitCode);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool CloseHandle(IntPtr hObject);

    public static string RunCapture(string exe, string settingsFile, string workDir, string captureFile, int timeoutMs) {
        const uint CREATE_SUSPENDED = 0x00000004;
        const uint EXTENDED_STARTUPINFO_PRESENT = 0x00080000;
        const uint CREATE_NO_WINDOW = 0x08000000;
        const uint JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE = 0x2000;
        const uint WAIT_TIMEOUT = 258;
        var sa = new SECURITY_ATTRIBUTES { nLength = Marshal.SizeOf(typeof(SECURITY_ATTRIBUTES)), bInheritHandle = false };
        SafeFileHandle inRead = null, inWrite = null, outRead = null, outWrite = null;
        IntPtr hPC = IntPtr.Zero, attrList = IntPtr.Zero, hJob = IntPtr.Zero;
        bool attrInitialized = false;
        Thread drain = null;
        var pi = new PROCESS_INFORMATION();
        try {
            if (!CreatePipe(out inRead, out inWrite, ref sa, 0) ||
                !CreatePipe(out outRead, out outWrite, ref sa, 0)) {
                return "PIPE_ERR:" + Marshal.GetLastWin32Error();
            }
            int hr = CreatePseudoConsole(new COORD { X = 120, Y = 30 }, inRead, outWrite, 0, out hPC);
            if (hr != 0 || hPC == IntPtr.Zero) return "CONPTY_ERR:" + hr;
            inRead.Dispose();
            outWrite.Dispose();

            // Keep draining through ClosePseudoConsole, including on setup failures.
            drain = new Thread(() => {
                try {
                    using (var fs = new FileStream(outRead, FileAccess.Read)) {
                        var buf = new byte[4096];
                        while (fs.Read(buf, 0, buf.Length) > 0) {}
                    }
                } catch {}
            });
            drain.IsBackground = true;
            drain.Start();

            IntPtr lpSize = IntPtr.Zero;
            InitializeProcThreadAttributeList(IntPtr.Zero, 1, 0, ref lpSize);
            if (lpSize == IntPtr.Zero) return "ATTR_ERR:" + Marshal.GetLastWin32Error();
            attrList = Marshal.AllocHGlobal(lpSize);
            if (!InitializeProcThreadAttributeList(attrList, 1, 0, ref lpSize)) {
                return "ATTR_ERR:" + Marshal.GetLastWin32Error();
            }
            attrInitialized = true;
            if (!UpdateProcThreadAttribute(attrList, 0, new IntPtr(0x00020016), hPC, new IntPtr(IntPtr.Size), IntPtr.Zero, IntPtr.Zero)) {
                return "ATTR_ERR:" + Marshal.GetLastWin32Error();
            }

            hJob = CreateJobObjectW(IntPtr.Zero, null);
            if (hJob == IntPtr.Zero) return "JOB_ERR:" + Marshal.GetLastWin32Error();
            var limits = new JOBOBJECT_EXTENDED_LIMIT_INFORMATION();
            limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
            if (!SetInformationJobObject(hJob, 9, ref limits, Marshal.SizeOf(typeof(JOBOBJECT_EXTENDED_LIMIT_INFORMATION)))) {
                return "JOB_ERR:" + Marshal.GetLastWin32Error();
            }

            var si = new STARTUPINFOEX();
            si.StartupInfo.cb = Marshal.SizeOf(typeof(STARTUPINFOEX));
            si.lpAttributeList = attrList;
            string logFile = Path.Combine(workDir, "agy.log");
            var cmd = new StringBuilder("\"" + exe + "\" --log-file \"" + logFile + "\" --settings \"" + settingsFile + "\"");
            if (!CreateProcessW(exe, cmd, IntPtr.Zero, IntPtr.Zero, false,
                    CREATE_SUSPENDED | EXTENDED_STARTUPINFO_PRESENT | CREATE_NO_WINDOW,
                    IntPtr.Zero, workDir, ref si, out pi)) {
                return "PROC_ERR:" + Marshal.GetLastWin32Error();
            }
            if (!AssignProcessToJobObject(hJob, pi.hProcess)) return "JOB_ERR:" + Marshal.GetLastWin32Error();
            if (ResumeThread(pi.hThread) == uint.MaxValue) return "PROC_ERR:" + Marshal.GetLastWin32Error();

            int elapsed = 0;
            while (elapsed < timeoutMs) {
                if (File.Exists(captureFile)) return "OK";
                uint wait = WaitForSingleObject(pi.hProcess, 150);
                if (wait == 0 && !File.Exists(captureFile)) return "PROC_ERR:CLI exited before quota capture";
                if (wait == uint.MaxValue) return "PROC_ERR:" + Marshal.GetLastWin32Error();
                elapsed += 150;
            }
            return File.Exists(captureFile) ? "OK" : "TIMEOUT";
        } finally {
            if (pi.hProcess != IntPtr.Zero && WaitForSingleObject(pi.hProcess, 0) == WAIT_TIMEOUT) {
                TerminateProcess(pi.hProcess, 0);
            }
            if (hJob != IntPtr.Zero) CloseHandle(hJob);
            if (pi.hProcess != IntPtr.Zero) CloseHandle(pi.hProcess);
            if (pi.hThread != IntPtr.Zero) CloseHandle(pi.hThread);
            if (attrInitialized) DeleteProcThreadAttributeList(attrList);
            if (attrList != IntPtr.Zero) Marshal.FreeHGlobal(attrList);
            if (hPC != IntPtr.Zero) ClosePseudoConsole(hPC);
            if (drain != null) drain.Join(300);
            if (inRead != null) inRead.Dispose();
            if (inWrite != null) inWrite.Dispose();
            if (outRead != null) outRead.Dispose();
            if (outWrite != null) outWrite.Dispose();
        }
    }
}
"@
Write-Output ([AgyConPty]::RunCapture($exe, $env:AI_QUOTA_AGY_SETTINGS, $env:AI_QUOTA_AGY_DIR, $env:AI_QUOTA_AGY_CAP, 12000))
`;
    const encoded = Buffer.from(psScript, 'utf16le').toString('base64');
    const { stdout } = await execFileAsync('powershell.exe', [
      '-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-EncodedCommand', encoded,
    ], {
      windowsHide: true,
      timeout: 15_000,
      env: {
        ...process.env, ...proxy,
        AI_QUOTA_AGY_DIR: captureDir,
        AI_QUOTA_AGY_SETTINGS: settingsFile,
        AI_QUOTA_AGY_CAP: captureFile,
      },
    });
    const resultTag = stdout.trim();
    if (resultTag === 'NO_EXE') {
      return noOfficialQuota('unavailable', 'NO_EXE: Antigravity CLI was not found.');
    }
    if (resultTag === 'OK') {
      const snapshot = normalizeOfficialQuota(JSON.parse(await fs.readFile(captureFile, 'utf8')));
      return snapshot ?? noOfficialQuota('error', 'Antigravity CLI returned no recognized quota buckets.');
    }
    if (resultTag === 'TIMEOUT') {
      return noOfficialQuota('error', 'TIMEOUT: Timed out waiting for Antigravity official quota.');
    }
    if (/^(?:PIPE_ERR|CONPTY_ERR|ATTR_ERR|JOB_ERR|PROC_ERR)(?::|$)/.test(resultTag)) {
      return noOfficialQuota('error', resultTag);
    }
    return noOfficialQuota('error', 'PROC_ERR: Unexpected Antigravity capture result.');
  } catch (error) {
    if (error.killed) {
      return noOfficialQuota('error', 'TIMEOUT: Timed out waiting for the Antigravity capture helper.');
    }
    if (error.cmd) return noOfficialQuota('error', 'PROC_ERR: Unable to run the Antigravity capture helper.');
    throw error;
  } finally {
    await fs.rm(captureDir, { recursive: true, force: true, maxRetries: 5 }).catch(() => {});
  }
}

export function syncOfficialAntigravityQuota(appRoot = APP_ROOT) {
  appRoot = path.resolve(appRoot);
  if (officialRefreshes.has(appRoot)) return officialRefreshes.get(appRoot);
  const refresh = (async () => {
    let snapshot;
    try {
      snapshot = await captureOfficialQuota(appRoot);
      if (snapshot.status === 'ok') {
        const file = snapshotFile(appRoot);
        const temporary = file + '.tmp';
        await fs.mkdir(path.dirname(file), { recursive: true });
        try {
          await fs.writeFile(temporary, JSON.stringify(snapshot) + '\n');
          await fs.rename(temporary, file);
        } finally {
          await fs.rm(temporary, { force: true });
        }
        officialFailures.delete(appRoot);
        return snapshot;
      }
    } catch {
      snapshot = noOfficialQuota('error', 'Unable to refresh Antigravity official quota.');
    }
    officialFailures.set(appRoot, { snapshot, attemptedAt: Date.now() });
    return snapshot;
  })().finally(() => officialRefreshes.delete(appRoot));
  officialRefreshes.set(appRoot, refresh);
  return refresh;
}

async function readOfficialQuota(appRoot, refreshed) {
  let snapshot = refreshed?.status === 'ok' ? refreshed : null;
  if (!snapshot) {
    try {
      const cached = JSON.parse(await fs.readFile(snapshotFile(appRoot), 'utf8'));
      if (cached?.status === 'ok' && Number.isFinite(cached.snapshotAt) &&
          Array.isArray(cached.buckets) && cached.buckets.length) {
        snapshot = cached;
      }
    } catch {
      // Missing or invalid snapshots await an explicit manual refresh.
    }
  }
  const failure = officialFailures.get(appRoot);
  if (!snapshot) return failure?.snapshot ?? refreshed ?? noOfficialQuota('unavailable');
  if (failure && failure.attemptedAt > snapshot.snapshotAt) {
    return { ...snapshot, status: failure.snapshot.status, error: failure.snapshot.error };
  }
  return snapshot;
}

async function directoryEntries(dir) {
  try {
    return await fs.readdir(dir, { withFileTypes: true });
  } catch (error) {
    if (error.code === 'ENOENT' || error.code === 'ENOTDIR') return [];
    throw error;
  }
}

function localDateYmd(ts) {
  const date = new Date(ts);
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');
  return date.getFullYear() + '-' + month + '-' + day;
}

function tokenCount(value) {
  return Number.isFinite(value) && value >= 0 ? value : 0;
}

async function readTranscript(file, stat, force) {
  const key = stat.mtimeMs + ':' + stat.size;
  const cached = transcriptCache.get(file);
  if (!force && cached?.key === key) return cached.events;
  const events = [];
  const contents = await fs.readFile(file, 'utf8');
  for (const line of contents.split('\n')) {
    let row;
    try {
      row = JSON.parse(line);
    } catch {
      continue;
    }
    const ts = Date.parse(row?.created_at);
    if (!Number.isFinite(ts) ||
        ![row.input_tokens, row.cache_read_tokens, row.output_tokens].some(Number.isFinite)) {
      continue;
    }
    events.push({
      ts,
      dateYmd: localDateYmd(ts),
      model: String(row.model ?? ''),
      input: tokenCount(row.input_tokens),
      cacheRead: tokenCount(row.cache_read_tokens),
      output: tokenCount(row.output_tokens),
    });
  }
  transcriptCache.set(file, { key, events });
  return events;
}

function archiveEvent(bucket) {
  if (typeof bucket?.date !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(bucket.date) ||
      !Number.isInteger(bucket.hour) || bucket.hour < 0 || bucket.hour > 23) return null;
  const [year, month, day] = bucket.date.split('-').map(Number);
  const ts = new Date(year, month - 1, day, bucket.hour, 0, 0, 0).getTime();
  if (localDateYmd(ts) !== bucket.date) return null;
  return {
    ts,
    dateYmd: bucket.date,
    model: String(bucket.model ?? ''),
    input: tokenCount(bucket.input),
    cacheRead: tokenCount(bucket.cache_read),
    output: tokenCount(bucket.output),
    steps: Number.isFinite(bucket.steps) ? tokenCount(bucket.steps) : 1,
  };
}

async function readEvents(config, now, force) {
  const events = [];
  const machines = new Map();
  const hostname = os.hostname();
  const localMachine = hostname.toLowerCase();
  const liveFiles = new Set();

  for (const source of ['antigravity', 'antigravity-cli']) {
    const brain = path.join(os.homedir(), '.gemini', source, 'brain');
    for (const entry of await directoryEntries(brain)) {
      if (!entry.isDirectory()) continue;
      const file = path.join(brain, entry.name, '.system_generated', 'logs', 'transcript.jsonl');
      try {
        const stat = await fs.stat(file);
        if (!stat.isFile() || stat.mtimeMs < now - 8 * DAY) continue;
        for (const event of await readTranscript(file, stat, force)) events.push(event);
        liveFiles.add(file);
      } catch (error) {
        if (error.code !== 'ENOENT') throw error;
      }
    }
  }
  for (const file of transcriptCache.keys()) {
    if (!liveFiles.has(file)) transcriptCache.delete(file);
  }
  if (liveFiles.size) machines.set(localMachine, hostname);

  let archiveError = null;
  if (config.mergeCrossDevice && config.dataDir) {
    try {
      for (const entry of await fs.readdir(config.dataDir, { withFileTypes: true })) {
        if (!entry.isFile() || !entry.name.toLowerCase().endsWith('.json')) continue;
        let archive;
        try {
          const contents = await fs.readFile(path.join(config.dataDir, entry.name), 'utf8');
          archive = JSON.parse(contents.replace(/^\uFEFF/, ''));
        } catch (error) {
          if (error instanceof SyntaxError || error.code === 'ENOENT') continue;
          throw error;
        }
        if (typeof archive?.machine !== 'string' || !archive.machine) continue;
        const machine = archive.machine.toLowerCase();
        if (machine === localMachine && liveFiles.size > 0) continue;
        machines.set(machine, archive.machine);
        for (const conversation of Object.values(archive.conversations ?? {})) {
          for (const bucket of Object.values(conversation?.hourly_buckets ?? {})) {
            const event = archiveEvent(bucket);
            if (event) events.push(event);
          }
        }
      }
    } catch {
      archiveError = 'Unable to read Antigravity cross-device archives.';
    }
  }
  return { events, machines: [...machines.values()].sort(), archiveError };
}

function modelRates({ model, dateYmd }) {
  const name = model.toLowerCase();
  if (name.includes('neon')) return [3, 0.15, 15];
  if (name.includes('hydrogen')) return [1.5, 0.075, 7.5];
  if (name.includes('carbon') || name.includes('orchestrator') || name.includes('argon')) {
    return dateYmd <= '2026-11-30' ? [2, 0.10, 10] : [4, 0.20, 20];
  }
  if (name.includes('flash')) {
    return dateYmd <= '2026-12-31' ? [0.75, 0.0375, 3.75] : [1.5, 0.075, 7.5];
  }
  if (name.includes('claude')) return [4, 0.20, 20];
  return [3, 0.15, 15];
}

function usage(events, start, end, now) {
  let inputTokens = 0;
  let cacheReadTokens = 0;
  let outputTokens = 0;
  let costPerMillion = 0;
  let steps = 0;
  for (const event of events) {
    if (event.ts < start || event.ts >= end || event.ts > now) continue;
    const [inputRate, cacheRate, outputRate] = modelRates(event);
    inputTokens += event.input;
    cacheReadTokens += event.cacheRead;
    outputTokens += event.output;
    costPerMillion += event.input * inputRate + event.cacheRead * cacheRate +
      event.output * outputRate;
    steps += event.steps ?? 1;
  }
  const netTokens = inputTokens + outputTokens;
  return {
    fullTokens: netTokens + cacheReadTokens, netTokens, inputTokens, cacheReadTokens,
    outputTokens, estimatedCostUsd: costPerMillion / 1_000_000, steps,
  };
}

function windowUsage(events, start, end, now, capUsd) {
  const totals = usage(events, start, end, now);
  const percent = (totals.estimatedCostUsd / capUsd) * 100;
  return {
    ...totals,
    capUsd,
    usedPercent: capUsd > 0 ? Math.min(999, Number(percent.toFixed(1))) : null,
    remainingPercent: capUsd > 0 ? Math.max(0, Number((100 - percent).toFixed(1))) : null,
  };
}

function calibratedReset(anchor, now, step) {
  const anchorMs = Date.parse(anchor);
  if (!Number.isFinite(anchorMs)) return null;
  return anchorMs + (Math.floor((now - anchorMs) / step) + 1) * step;
}

function officialWindow(events, now, step, bucket, localWindow) {
  const { resetsAt, remainingPercent } = bucket;
  const windowStart = resetsAt === null ? localWindow.windowStart : resetsAt - step;
  return {
    ...localWindow,
    ...windowUsage(events, windowStart, resetsAt ?? localWindow.resetsAt ?? now + 1, now, localWindow.capUsd),
    quotaSource: 'official',
    resetSource: 'official',
    isActive: resetsAt === null ? remainingPercent < 100 : resetsAt > now,
    windowStart,
    resetsAt: resetsAt ?? (step === 7 * DAY ? localWindow.resetsAt : null),
    usedPercent: Number((100 - remainingPercent).toFixed(1)),
    remainingPercent,
  };
}

function fiveHourWindow(events, config, now) {
  const step = 5 * HOUR;
  let resetsAt = calibratedReset(config.fiveHourResetAnchor, now, step);
  let resetSource = 'calibrated';
  if (resetsAt === null) {
    resetSource = 'estimated';
    const recent = events.filter(event => event.ts >= now - 8 * DAY && event.ts <= now)
      .sort((a, b) => a.ts - b.ts);
    let end = -Infinity;
    for (const event of recent) {
      if (event.ts >= end) end = event.ts + step;
    }
    if (end > now) resetsAt = end;
  }
  const isActive = resetsAt !== null;
  const windowStart = (resetsAt ?? now) - step;
  return {
    isActive, resetSource, windowStart, resetsAt,
    ...windowUsage(isActive ? events : [], windowStart, resetsAt, now, config.fiveHourCapUsd ?? 0),
  };
}

function weeklyWindow(events, config, now) {
  const step = 7 * DAY;
  let resetsAt = calibratedReset(config.weeklyResetAnchor, now, step);
  let windowStart;
  let resetSource;
  if (resetsAt !== null) {
    windowStart = resetsAt - step;
    resetSource = 'calibrated';
  } else {
    const monday = new Date(now);
    monday.setHours(0, 0, 0, 0);
    monday.setDate(monday.getDate() - (monday.getDay() + 6) % 7);
    windowStart = monday.getTime();
    monday.setDate(monday.getDate() + 7);
    resetsAt = monday.getTime();
    resetSource = 'natural_week';
  }
  return {
    resetSource, windowStart, resetsAt,
    ...windowUsage(events, windowStart, resetsAt, now, config.weeklyCapUsd ?? 0),
  };
}

function quotaWindow(events, now, step, bucket, localWindow, usable) {
  const totals = usable
    ? officialWindow(events, now, step, bucket, localWindow)
    : { ...localWindow, quotaSource: localWindow.capUsd > 0 ? 'cap' : 'tokens' };
  return {
    ...totals,
    officialRemainingPercent: bucket?.remainingPercent ?? null,
    officialResetsAt: bucket?.resetsAt ?? null,
  };
}

function maybeScheduleOfficialSync(appRoot, official, officialBuckets, pollSec, now, latestEventTs = 0) {
  if (process.platform !== 'win32') return;
  const sec = Number.isFinite(pollSec) ? pollSec : DEFAULT_POLL_SEC;
  if (sec <= 0 || officialRefreshes.has(appRoot)) return;
  const intervalMs = Math.max(60, sec) * 1000;
  const snapshotAt = Number.isFinite(official.snapshotAt) ? official.snapshotAt : 0;
  const failureAt = officialFailures.get(appRoot)?.attemptedAt ?? 0;
  const lastAttempt = Math.max(snapshotAt, failureAt);
  const hasExpired = officialBuckets.some(entry => entry.resetsAt !== null && entry.isExpired);
  const hasNewActivity = snapshotAt > 0 && latestEventTs > snapshotAt;
  const activeIntervalMs = Math.min(intervalMs, ACTIVE_POLL_MS);
  if (now - lastAttempt >= intervalMs ||
      (hasExpired && now - lastAttempt >= 60_000) ||
      (hasNewActivity && now - lastAttempt >= activeIntervalMs && now - failureAt >= ACTIVE_POLL_MS)) {
    void syncOfficialAntigravityQuota(appRoot);
  }
}

export async function getAntigravityStatus(
  config, force = false, appRoot = APP_ROOT, pollSec = DEFAULT_POLL_SEC, officialSnapshot,
) {
  appRoot = path.resolve(appRoot);
  const refresh = officialSnapshot ?? (force ? syncOfficialAntigravityQuota(appRoot) : null);
  let events = [];
  let machines = [];
  let error = null;
  let archiveError = null;
  try {
    ({ events, machines, archiveError } = await readEvents(config, Date.now(), force));
  } catch {
    error = 'Unable to read Antigravity usage data.';
  }
  const official = await readOfficialQuota(appRoot, await refresh);
  const { status: officialStatus, error: officialError, snapshotAt: officialSnapshotAt,
    planTier, buckets } = official;
  const now = Date.now();
  const officialBuckets = buckets.map(entry => bucketAt(entry, now));
  const bucket = id => officialBuckets.find(entry => entry.id === id);
  const fiveHourBucket = bucket('gemini-5h');
  const weeklyBucket = bucket('gemini-weekly');
  const freshSnapshot = now - officialSnapshotAt < Math.max(pollSec || DEFAULT_POLL_SEC, DEFAULT_POLL_SEC) * 2000;
  const usable = entry => Boolean(officialStatus === 'ok' && entry && !entry.isExpired &&
    (entry.resetsAt !== null || (entry.remainingPercent === 100 && freshSnapshot)));
  const fiveHourUsable = usable(fiveHourBucket);
  const weeklyUsable = usable(weeklyBucket);
  const officialStale = !fiveHourUsable || !weeklyUsable ||
    officialBuckets.some(entry => entry.resetsAt !== null && entry.isExpired);
  if (!force && !officialSnapshot) {
    let latestEventTs = 0;
    for (const event of events) {
      if (event.ts <= now && event.ts > latestEventTs) latestEventTs = event.ts;
    }
    maybeScheduleOfficialSync(appRoot, official, officialBuckets, pollSec, now, latestEventTs);
  }
  const { fullTokens, netTokens, estimatedCostUsd, steps } = usage(events, now - HOUR, now + 1, now);
  return {
    status: error ? 'error' : (events.length || officialStatus === 'ok') ? 'ok' : 'no_data',
    error, archiveError,
    planTier, officialSnapshotAt, officialStatus, officialError, officialStale, officialBuckets,
    thirdParty: { fiveHour: bucket('3p-5h') ?? null, weekly: bucket('3p-weekly') ?? null },
    machines,
    mergeCrossDevice: config.mergeCrossDevice,
    dataDir: config.dataDir,
    last1h: { fullTokens, netTokens, estimatedCostUsd, steps },
    fiveHour: quotaWindow(events, now, 5 * HOUR, fiveHourBucket, fiveHourWindow(events, config, now), fiveHourUsable),
    weekly: quotaWindow(events, now, 7 * DAY, weeklyBucket, weeklyWindow(events, config, now), weeklyUsable),
  };
}
