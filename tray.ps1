param([switch]$OpenWindow)

$ErrorActionPreference = 'Stop'

$script:LogPath = Join-Path $PSScriptRoot 'tray.log'
function Write-TrayLog([string]$Msg) {
    try {
        $line = "[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Msg
        Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8
    } catch { }
}

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Net.Http
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public static class QuotaTrayWin32 {
    [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr icon);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll", SetLastError = true)] public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);
    [DllImport("user32.dll", SetLastError = true)] public static extern bool UnregisterHotKey(IntPtr hWnd, int id);
}

public static class QuotaServerLauncher {
    const uint DESKTOP_ALL = 0x000F01FF;
    const uint JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE = 0x2000;
    const uint CREATE_SUSPENDED = 0x00000004;
    const uint EXTENDED_STARTUPINFO_PRESENT = 0x00080000;
    const uint CREATE_NO_WINDOW = 0x08000000;
    const uint CREATE_UNICODE_ENVIRONMENT = 0x00000400;
    const int STARTF_USESHOWWINDOW = 0x00000001;
    const short SW_HIDE = 0;
    const uint WAIT_TIMEOUT = 258;

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct STARTUPINFO {
        public int cb;
        public string lpReserved, lpDesktop, lpTitle;
        public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
        public short wShowWindow, cbReserved2;
        public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
    }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct STARTUPINFOEX {
        public STARTUPINFO StartupInfo;
        public IntPtr lpAttributeList;
    }
    [StructLayout(LayoutKind.Sequential)] struct PROCESS_INFORMATION {
        public IntPtr hProcess, hThread;
        public int dwProcessId, dwThreadId;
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

    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern IntPtr CreateDesktopW(string name, IntPtr device, IntPtr mode, uint flags, uint access, IntPtr attributes);
    [DllImport("user32.dll", SetLastError = true)] static extern bool CloseDesktop(IntPtr desktop);
    [DllImport("kernel32.dll", SetLastError = true, ExactSpelling = true)] static extern IntPtr GetEnvironmentStringsW();
    [DllImport("kernel32.dll", SetLastError = true, ExactSpelling = true)] static extern bool FreeEnvironmentStringsW(IntPtr environment);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern IntPtr CreateJobObjectW(IntPtr attributes, string name);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool SetInformationJobObject(IntPtr job, int infoClass, ref JOBOBJECT_EXTENDED_LIMIT_INFORMATION info, int size);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool TerminateJobObject(IntPtr job, uint exitCode);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern bool CreateProcessW(string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags, IntPtr env, string dir, ref STARTUPINFOEX si, out PROCESS_INFORMATION pi);
    [DllImport("kernel32.dll", SetLastError = true)] static extern uint ResumeThread(IntPtr thread);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool TerminateProcess(IntPtr process, uint exitCode);
    [DllImport("kernel32.dll", SetLastError = true)] static extern uint WaitForSingleObject(IntPtr handle, uint milliseconds);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool CloseHandle(IntPtr handle);

    public sealed class LaunchResult {
        public bool Success;
        public string Error, DesktopName;
        public int ProcessId;
        public IntPtr ProcessHandle, JobHandle, DesktopHandle;
    }
    public sealed class CleanupResult {
        public bool Success;
        public string Error;
        public int DesktopError;
    }

    static Win32Exception LastError(string operation) {
        int code = Marshal.GetLastWin32Error();
        return new Win32Exception(code, operation + ": " + code);
    }

    static IntPtr BuildEnvironment(string token) {
        var entries = new SortedDictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        IntPtr environment = GetEnvironmentStringsW();
        if (environment == IntPtr.Zero) throw LastError("GetEnvironmentStringsW");
        try {
            for (IntPtr current = environment; ; ) {
                string entry = Marshal.PtrToStringUni(current);
                if (entry.Length == 0) break;
                int separator = entry.IndexOf('=', 1);
                if (separator >= 0) entries[entry.Substring(0, separator)] = entry.Substring(separator + 1);
                current = IntPtr.Add(current, (entry.Length + 1) * sizeof(char));
            }
        } finally {
            FreeEnvironmentStringsW(environment);
        }
        entries["AI_QUOTA_INSTANCE_TOKEN"] = token;
        entries["AI_QUOTA_ISOLATED_DESKTOP"] = "1";
        var block = new StringBuilder();
        foreach (var entry in entries) block.Append(entry.Key).Append('=').Append(entry.Value).Append('\0');
        return Marshal.StringToHGlobalUni(block.ToString());
    }

    public static LaunchResult Start(string nodePath, string workDir, string token) {
        var info = new LaunchResult { DesktopName = "ai-quota-hidden-" + Guid.NewGuid().ToString("N") };
        var worker = new Thread(() => {
            IntPtr environment = IntPtr.Zero;
            var pi = new PROCESS_INFORMATION();
            try {
                info.DesktopHandle = CreateDesktopW(info.DesktopName, IntPtr.Zero, IntPtr.Zero, 0, DESKTOP_ALL, IntPtr.Zero);
                if (info.DesktopHandle == IntPtr.Zero) throw LastError("CreateDesktopW");

                info.JobHandle = CreateJobObjectW(IntPtr.Zero, null);
                if (info.JobHandle == IntPtr.Zero) throw LastError("CreateJobObjectW");
                var limits = new JOBOBJECT_EXTENDED_LIMIT_INFORMATION();
                limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
                if (!SetInformationJobObject(info.JobHandle, 9, ref limits, Marshal.SizeOf(typeof(JOBOBJECT_EXTENDED_LIMIT_INFORMATION)))) {
                    throw LastError("SetInformationJobObject");
                }

                environment = BuildEnvironment(token);
                var si = new STARTUPINFOEX();
                si.StartupInfo.cb = Marshal.SizeOf(typeof(STARTUPINFOEX));
                si.StartupInfo.lpDesktop = info.DesktopName;
                si.StartupInfo.dwFlags = STARTF_USESHOWWINDOW;
                si.StartupInfo.wShowWindow = SW_HIDE;
                var cmd = new StringBuilder("\"" + nodePath + "\" server.mjs");
                if (!CreateProcessW(nodePath, cmd, IntPtr.Zero, IntPtr.Zero, false,
                        CREATE_SUSPENDED | EXTENDED_STARTUPINFO_PRESENT | CREATE_NO_WINDOW | CREATE_UNICODE_ENVIRONMENT,
                        environment, workDir, ref si, out pi)) {
                    throw LastError("CreateProcessW");
                }
                info.ProcessHandle = pi.hProcess;
                info.ProcessId = pi.dwProcessId;
                if (!AssignProcessToJobObject(info.JobHandle, pi.hProcess)) {
                    var error = LastError("AssignProcessToJobObject");
                    info.Error = error.Message;
                    if (!TerminateProcess(pi.hProcess, 0)) info.Error += "; " + LastError("TerminateProcess").Message;
                    return;
                }
                if (ResumeThread(pi.hThread) == uint.MaxValue) throw LastError("ResumeThread");
                info.Success = true;
            } catch (Exception error) {
                info.Error = error.Message;
            } finally {
                if (pi.hThread != IntPtr.Zero) CloseHandle(pi.hThread);
                if (environment != IntPtr.Zero) Marshal.FreeHGlobal(environment);
            }
        });
        worker.Start();
        worker.Join();
        if (!info.Success) {
            var cleanup = Cleanup(info, 3000);
            if (!cleanup.Success) info.Error += "; " + cleanup.Error;
        }
        return info;
    }

    public static bool IsRunning(LaunchResult info) {
        return info != null && info.Success && info.JobHandle != IntPtr.Zero &&
            info.DesktopHandle != IntPtr.Zero && info.ProcessHandle != IntPtr.Zero &&
            WaitForSingleObject(info.ProcessHandle, 0) == WAIT_TIMEOUT;
    }

    public static CleanupResult Cleanup(LaunchResult info, uint timeoutMs) {
        var errors = new List<string>();
        if (info.JobHandle != IntPtr.Zero && !TerminateJobObject(info.JobHandle, 0)) {
            errors.Add(LastError("TerminateJobObject").Message);
        }
        if (info.ProcessHandle != IntPtr.Zero) {
            uint wait = WaitForSingleObject(info.ProcessHandle, timeoutMs);
            if (wait == uint.MaxValue) errors.Add(LastError("WaitForSingleObject").Message);
            else if (wait != 0) errors.Add("WaitForSingleObject: " + wait);
            if (!CloseHandle(info.ProcessHandle)) errors.Add(LastError("CloseHandle(process)").Message);
            info.ProcessHandle = IntPtr.Zero;
        }
        if (info.JobHandle != IntPtr.Zero) {
            if (!CloseHandle(info.JobHandle)) errors.Add(LastError("CloseHandle(job)").Message);
            info.JobHandle = IntPtr.Zero;
        }
        int desktopError = 0;
        if (info.DesktopHandle != IntPtr.Zero) {
            if (CloseDesktop(info.DesktopHandle)) {
                info.DesktopHandle = IntPtr.Zero;
            } else {
                desktopError = Marshal.GetLastWin32Error();
                errors.Add("CloseDesktop: " + desktopError);
            }
        }
        return new CleanupResult { Success = errors.Count == 0, Error = string.Join("; ", errors), DesktopError = desktopError };
    }
}
'@

. (Join-Path $PSScriptRoot 'wpf-ui.ps1')

$port = 18765
foreach ($name in 'config.json', 'config.example.json') {
    $file = Join-Path $PSScriptRoot $name
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { continue }
    try {
        $value = (Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json).port
        if (($value -is [int] -or $value -is [long] -or $value -is [double]) -and
            $value -ge 1 -and $value -le 65535 -and $value -eq [Math]::Truncate($value)) {
            $port = [int]$value
        }
    } catch { }
    break
}
$baseUrl = "http://127.0.0.1:$port"
$startupShortcut = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup\AI Quota Monitor.lnk'
$script:InstanceToken = [Guid]::NewGuid().ToString('N')
$script:IsolatedServer = $null
$script:ServerVerified = $false

function Find-Node {
    $command = Get-Command node -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    foreach ($candidate in @($command.Source, 'D:\nodejs\node.exe',
        "$env:ProgramFiles\nodejs\node.exe", "$env:LOCALAPPDATA\antigravity-node\node.exe")) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) { return $candidate }
    }
    throw '未找到 Node.js。'
}

function Get-HealthProbe {
    try {
        return Invoke-RestMethod -Uri "$baseUrl/api/health" -TimeoutSec 1 -MaximumRedirection 0
    } catch {
        return $null
    }
}

function Test-ServerPortInUse {
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        return $client.ConnectAsync('127.0.0.1', $port).Wait(1000)
    } catch {
        return $false
    } finally {
        $client.Dispose()
    }
}

function Test-OwnedServer {
    if (-not [QuotaServerLauncher]::IsRunning($script:IsolatedServer)) { return $false }
    $health = Get-HealthProbe
    return ($health.ok -is [bool] -and $health.ok -and
        $health.app -is [string] -and $health.app -ceq 'ai-quota-monitor' -and
        ($health.port -is [int] -or $health.port -is [long]) -and $health.port -eq $port -and
        ($health.pid -is [int] -or $health.pid -is [long]) -and $health.pid -eq $script:IsolatedServer.ProcessId -and
        $health.instanceToken -is [string] -and [string]::Equals($health.instanceToken, $script:InstanceToken, [StringComparison]::Ordinal) -and
        $health.appRoot -is [string] -and [string]::Equals($health.appRoot, $PSScriptRoot, [StringComparison]::OrdinalIgnoreCase) -and
        [QuotaServerLauncher]::IsRunning($script:IsolatedServer))
}

function Stop-IsolatedServer {
    if (-not $script:IsolatedServer) { return }
    try {
        $cleanup = [QuotaServerLauncher]::Cleanup($script:IsolatedServer, 3000)
        if (-not $cleanup.Success) { Write-TrayLog ("Isolated server cleanup failed: " + $cleanup.Error) }
        if ($script:IsolatedServer.DesktopHandle -eq [IntPtr]::Zero) { $script:IsolatedServer = $null }
    } catch {
        Write-TrayLog ("Isolated server cleanup failed: " + $_.Exception.Message)
    }
}

function Set-StartupShortcut([bool]$Enable) {
    if ($Enable) {
        $shell = New-Object -ComObject WScript.Shell
        $shortcut = $shell.CreateShortcut($startupShortcut)
        $shortcut.TargetPath = Join-Path $env:SystemRoot 'System32\wscript.exe'
        $launcher = Join-Path $PSScriptRoot 'start.vbs'
        $shortcut.Arguments = """$launcher"" --tray-only"
        $shortcut.WorkingDirectory = $PSScriptRoot
        $shortcut.Save()
    } elseif (Test-Path -LiteralPath $startupShortcut -PathType Leaf) {
        Remove-Item -LiteralPath $startupShortcut -Force
    }
    if ($script:StartupMenuItem) {
        $script:StartupMenuItem.Checked = Test-Path -LiteralPath $startupShortcut -PathType Leaf
    }
}

function New-GaugeIcon([string]$State) {
    $palettes = @{
        green = @{
            Arcs = @(
                @{ Start = -134; Sweep = 88; C1 = $script:ProviderColors.Cx.Text; C2 = $script:ProviderColors.Cx.Brand; Angle = 0 },
                @{ Start = -14;  Sweep = 88; C1 = $script:ProviderColors.Ag.Text; C2 = $script:ProviderColors.Ag.Brand; Angle = 120 },
                @{ Start = 106;  Sweep = 88; C1 = $script:ProviderColors.Ds.Text; C2 = $script:ProviderColors.Ds.Brand; Angle = 240 }
            )
            Star1 = '#FFFFFF'; Star2 = $script:ProviderColors.Ds.Text; Halo = $script:ProviderColors.Ds.Brand; HaloAlpha = 36
        }
        amber = @{
            Arcs = @(
                @{ Start = -134; Sweep = 88; C1 = '#FDE68A'; C2 = '#F59E0B'; Angle = 0 },
                @{ Start = -14;  Sweep = 88; C1 = '#FBBF24'; C2 = '#EA580C'; Angle = 120 },
                @{ Start = 106;  Sweep = 88; C1 = '#FCD34D'; C2 = '#D97706'; Angle = 240 }
            )
            Star1 = '#FFFBEB'; Star2 = '#FCD34D'; Halo = '#F59E0B'; HaloAlpha = 42
        }
        red = @{
            Arcs = @(
                @{ Start = -134; Sweep = 88; C1 = '#FDA4AF'; C2 = '#EF4444'; Angle = 0 },
                @{ Start = -14;  Sweep = 88; C1 = '#FB7185'; C2 = '#DC2626'; Angle = 120 },
                @{ Start = 106;  Sweep = 88; C1 = '#FCA5A5'; C2 = '#E11D48'; Angle = 240 }
            )
            Star1 = '#FFF1F2'; Star2 = '#FDA4AF'; Halo = '#EF4444'; HaloAlpha = 46
        }
    }
    $pal = if ($palettes.ContainsKey($State)) { $palettes[$State] } else { $palettes['green'] }

    $hi = New-Object System.Drawing.Bitmap 128, 128, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $lo = New-Object System.Drawing.Bitmap 64, 64, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($hi)
    $gLo = [System.Drawing.Graphics]::FromImage($lo)
    $starPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $disposables = New-Object System.Collections.Generic.List[IDisposable]
    $handle = [IntPtr]::Zero
    try {
        $g.Clear([System.Drawing.Color]::Transparent)
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality

        $haloBase = [System.Drawing.ColorTranslator]::FromHtml($pal.Halo)
        $haloBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb([int]$pal.HaloAlpha, $haloBase.R, $haloBase.G, $haloBase.B))
        $disposables.Add($haloBrush)
        $g.FillEllipse($haloBrush, 30, 30, 68, 68)

        $arcRect = New-Object System.Drawing.RectangleF 14, 14, 100, 100
        foreach ($arc in $pal.Arcs) {
            $c1 = [System.Drawing.ColorTranslator]::FromHtml($arc.C1)
            $c2 = [System.Drawing.ColorTranslator]::FromHtml($arc.C2)
            $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush $arcRect, $c1, $c2, ([float]$arc.Angle)
            $pen = New-Object System.Drawing.Pen $brush, 15.0
            $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
            $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
            $disposables.Add($brush)
            $disposables.Add($pen)
            $g.DrawArc($pen, $arcRect, [float]$arc.Start, [float]$arc.Sweep)
        }

        $starPath.AddBezier(64, 34, 64, 55, 73, 64, 94, 64)
        $starPath.AddBezier(94, 64, 73, 64, 64, 73, 64, 94)
        $starPath.AddBezier(64, 94, 64, 73, 55, 64, 34, 64)
        $starPath.AddBezier(34, 64, 55, 64, 64, 55, 64, 34)
        $starPath.CloseFigure()

        $starRect = New-Object System.Drawing.RectangleF 34, 34, 60, 60
        $s1 = [System.Drawing.ColorTranslator]::FromHtml($pal.Star1)
        $s2 = [System.Drawing.ColorTranslator]::FromHtml($pal.Star2)
        $starBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush $starRect, $s1, $s2, 45.0
        $disposables.Add($starBrush)
        $g.FillPath($starBrush, $starPath)

        $gLo.Clear([System.Drawing.Color]::Transparent)
        $gLo.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $gLo.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $gLo.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $gLo.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
        $gLo.DrawImage($hi, 0, 0, 64, 64)

        $handle = $lo.GetHicon()
        $icon = [System.Drawing.Icon]::FromHandle($handle)
        return $icon.Clone()
    } finally {
        if ($handle -ne [IntPtr]::Zero) { [void][QuotaTrayWin32]::DestroyIcon($handle) }
        foreach ($d in $disposables) { $d.Dispose() }
        $starPath.Dispose()
        $gLo.Dispose()
        $g.Dispose()
        $lo.Dispose()
        $hi.Dispose()
    }
}

function Set-TrayState([string]$Color, [string]$Tip) {
    if (-not $script:NotifyIcon) { return }
    $script:NotifyIcon.Icon = $script:Icons[$Color]
    if ($Tip.Length -gt 63) { $Tip = $Tip.Substring(0, 63) }
    $script:NotifyIcon.Text = $Tip
}

$script:NoticeState = @{}
$script:NoticeContexts = @{}
function Show-TrayNotice([string]$Source, [string]$Message, [int]$Severity = 1) {
    $now = [DateTime]::UtcNow
    if ($script:LastNotice.ContainsKey($Source)) {
        $prev = $script:LastNotice[$Source]
        $prevAt = if ($prev -is [hashtable]) { $prev.At } else { $prev }
        $prevSev = if ($prev -is [hashtable]) { [int]$prev.Severity } else { 1 }
        if (($now - $prevAt).TotalMinutes -lt 30 -and $Severity -le $prevSev) { return }
    }
    $icon = if ($Severity -eq 0) { [System.Windows.Forms.ToolTipIcon]::Info } else { [System.Windows.Forms.ToolTipIcon]::Warning }
    $script:NotifyIcon.ShowBalloonTip(4500, 'AI Quota Monitor', $Message, $icon)
    $script:LastNotice[$Source] = @{ At = $now; Severity = $Severity }
}

function Update-WindowRecoveryAlert([string]$Key, [string]$Label, $win, [double]$warnPct, [long]$nowMs, [string]$plan) {
    if (-not $win) { return }
    $expired = Test-WindowExpired $win $nowMs
    $rem = if (Test-FiniteNumber $win.remainingPercent) { [double]$win.remainingPercent } else { $null }
    if ($expired -or $null -eq $rem) { return }
    $curReset = if (Test-ValidTimestamp $win.resetsAt) { [long][double]$win.resetsAt } else { 0 }
    $curSrc = if ($win.quotaSource) { [string]$win.quotaSource } else { '' }
    $curState = if ($rem -le 10.0) { 'danger' } elseif ($rem -le $warnPct) { 'warn' } else { 'ok' }
    if ($script:NoticeState.ContainsKey($Key)) {
        $prev = $script:NoticeState[$Key]
        $allowRecovery = ($prev.Plan -eq $plan) -and ($prev.QuotaSource -eq $curSrc) -and ((-not $Key.StartsWith('Ag')) -or $curSrc -eq 'official')
        if ($allowRecovery -and ($prev.State -in @('warn', 'danger')) -and $curState -eq 'ok' -and $prev.ResetAt -gt 0 -and $curReset -gt 0 -and $curReset -ne $prev.ResetAt -and $rem -ge 80.0) {
            Show-TrayNotice ($Key + '_recovery') ("$Label 配额已满血恢复 (${rem}%)") 0
        }
    }
    $script:NoticeState[$Key] = @{ State = $curState; ResetAt = $curReset; QuotaSource = $curSrc; Plan = $plan }
}

function Send-ResetCardNotices($Expiries, [long]$NowMs, [string]$StatePath) {
    if ($null -eq $Expiries) { return }
    $sent = @()
    if (Test-Path -LiteralPath $StatePath) {
        $sent = @(Get-Content -LiteralPath $StatePath)
    }
    $pending = @()
    $counts = @{}
    foreach ($expiry in $Expiries) {
        $left = [long]$expiry - $NowMs
        if ($left -le 0 -or $left -gt 604800000) { continue }
        $stage = if ($left -le 3600000) { '1 小时' } elseif ($left -le 86400000) { '1 天' } else { '1 周' }
        $counts["$expiry"]++
        $key = "$expiry/$($counts["$expiry"])/$stage"
        if ($sent -contains $key) { continue }
        $date = [DateTimeOffset]::FromUnixTimeMilliseconds($expiry).LocalDateTime.ToString('MM-dd HH:mm')
        $pending += "$date 到期（剩余 $stage 以内）"
        $sent += $key
    }
    if ($pending.Count) {
        Show-TrayNotice "cards/$key" ("Codex 重置卡：" + ($pending -join '、'))
        $sent | Where-Object { [long]($_.Split('/')[0]) -gt $NowMs } |
            Set-Content -LiteralPath $StatePath -Encoding UTF8
    }
}

function Update-TraySummary($Status) {
    if (-not $Status) {
        Set-TrayState 'red' 'AI Quota Monitor · 服务离线'
        return
    }
    $color = 'green'
    $warn = if ($null -ne $Status.config.codexWarnRemainingPct) { [double]$Status.config.codexWarnRemainingPct } else { 20.0 }
    $lowDs = if ($null -ne $Status.config.deepseekLowBalance) { [double]$Status.config.deepseekLowBalance } else { 10.0 }
    $nowMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $lines = @()
    $notices = @{}

    $setNotice = {
        param([string]$key, [int]$sev, [double]$etaMs, [string]$msg)
        if ($notices.ContainsKey($key)) {
            $cur = $notices[$key]
            if ($sev -lt $cur.Severity) { return }
            if ($sev -eq $cur.Severity -and $etaMs -ge $cur.EtaMs) { return }
        }
        $notices[$key] = @{ Severity = $sev; EtaMs = $etaMs; Message = $msg }
    }

    $evalPacing = {
        param([string]$noticeKey, [string]$label, $win, [double]$hoursThreshold)
        if (-not $win -or -not $win.pacing) { return }
        $p = $win.pacing
        if (-not $p.willExhaustBeforeReset -or -not (Test-ValidTimestamp $p.etaMs)) { return }
        $etaMs = [double]$p.etaMs
        $etaMins = ($etaMs - $nowMs) / 60000.0
        if ($etaMins -le 15.0) {
            $color = 'red'
            $etaStr = if ($etaMins -lt 1) { '不足1分钟' } else { ("{0:0}分钟" -f [math]::Round($etaMins)) }
            . $setNotice $noticeKey 2 $etaMs ("$label 按当前消耗速度预计 $etaStr 后耗尽")
        } elseif ($etaMins -le ($hoursThreshold * 60.0)) {
            if ($color -eq 'green') { $color = 'amber' }
            $etaStr = if ($etaMins -lt 60) { ("{0:0}分钟" -f [math]::Round($etaMins)) } else { ("{0:0.0}小时" -f ($etaMins / 60.0)) }
            . $setNotice $noticeKey 1 $etaMs ("$label 按当前消耗速度预计 $etaStr 后耗尽")
        }
    }

    # Line 1: Codex (handle primary & secondary independently)
    $cx = $Status.codex
    if ($cx -and $cx.status -eq 'ok') {
        $cxParts = @()
        foreach ($item in (Get-QuotaPeriods $cx 'Cx')) {
            $w = $item.Win
            if ($null -eq $w -or $null -eq $w.remainingPercent) { continue }
            $hasReset = Test-ValidTimestamp $w.resetsAt
            $expired = [bool]$w.isExpired -or ($hasReset -and ($nowMs -ge [double]$w.resetsAt))
            if ($expired) {
                $cxParts += ("{0}:待同步" -f $item.Compact)
                continue
            }
            $rem = [math]::Round([double]$w.remainingPercent)
            $cxParts += ("{0}:{1}%" -f $item.Compact, $rem)
            if ($rem -le 10) {
                $color = 'red'
                . $setNotice 'codex' 2 0 "ChatGPT $($item.Compact) 剩余额度较低 (${rem}%)"
            } elseif ($rem -le $warn) {
                if ($color -eq 'green') { $color = 'amber' }
                . $setNotice 'codex' 1 9e18 "ChatGPT $($item.Compact) 剩余额度较低 (${rem}%)"
            }
            . $evalPacing 'codex' ("ChatGPT $($item.Compact)") $w $item.Threshold
        }
        if ($cxParts.Count -gt 0) {
            $lines += ('GPT ' + ($cxParts -join ' '))
        } else {
            $lines += 'GPT 无数据'
        }
    } else {
        $lines += 'GPT 无记录'
    }

    # Line 2: Antigravity (evaluate each window independently regardless of global/3P staleness)
    $ag = $Status.antigravity
    if ($ag -and $ag.status -eq 'ok') {
        $agParts = @()
        foreach ($item in (Get-QuotaPeriods $ag 'Ag')) {
            $w = $item.Win
            $item.lbl = 'Antigravity ' + $item.Compact
            if (-not $w) { continue }
            if (Test-WindowExpired $w $nowMs) {
                $agParts += ("{0}:待同步" -f $item.Compact)
                continue
            }
            if ($null -ne $w.remainingPercent) {
                $rem = [math]::Round([double]$w.remainingPercent)
                $agParts += ("{0}:{1}%" -f $item.Compact, $rem)
                $winUsable = $w.quotaSource -eq 'official' -or $w.quotaSource -eq 'cap'
                if ($winUsable) {
                    if ($rem -le 10) {
                        $color = 'red'
                        . $setNotice 'antigravity' 2 0 "$($item.lbl) 剩余额度较低 (${rem}%)"
                    } elseif ($rem -le $warn) {
                        if ($color -eq 'green') { $color = 'amber' }
                        . $setNotice 'antigravity' 1 9e18 "$($item.lbl) 剩余额度较低 (${rem}%)"
                    }
                    . $evalPacing 'antigravity' $item.lbl $w $item.Threshold
                }
            } else {
                $agParts += ("{0}:{1}" -f $item.Compact, (Format-CompactTokens ([double]$w.netTokens)))
            }
        }
        $lines += if ($agParts.Count -gt 0) { 'AGY ' + ($agParts -join ' ') } else { 'AGY 无数据' }
    } else {
        $lines += 'AGY 无记录'
    }

    # Line 3: DeepSeek
    $ds = $Status.deepseek
    if ($ds -and $ds.status -eq 'ok' -and $ds.balances -and $ds.balances.Count -gt 0) {
        $b = $ds.balances | Where-Object { $_.currency -eq 'CNY' } | Select-Object -First 1
        if (-not $b) { $b = $ds.balances[0] }
        $sym = if ($b.currency -eq 'USD') { '$' } else { '¥' }
        $tot = [double]$b.totalBalance
        $lines += ("DS {0}{1:0.00}" -f $sym, $tot)
        if (-not $ds.isAvailable -or $tot -le $lowDs) {
            . $setNotice 'deepseek' 2 0 ("DeepSeek 余额较低: {0}{1:0.00}" -f $sym, $tot)
            $color = 'red'
        }
    } elseif ($ds -and $ds.status -eq 'unconfigured') {
        $lines += 'DS 未配置'
    } else {
        $lines += 'DS 异常'
        if ($color -eq 'green') { $color = 'amber' }
    }

    Set-TrayState $color ($lines -join "`n")
    foreach ($prefix in 'Cx','Ag') {
        $pool = if ($prefix -eq 'Cx') { $cx } else { $ag }
        if ($pool.status -ne 'ok') { continue }
        $entries = @(Get-QuotaPeriods $pool $prefix)
        $context = if ($pool.noticeContext) { $pool.noticeContext } else { "$($pool.planLabel)/$($entries.Slot -join ',')" }
        if ($script:NoticeContexts[$prefix] -ne $context) {
            # Clear only this provider's remembered state before dispatching any new alerts.
            $source = if ($prefix -eq 'Cx') { 'codex' } else { 'antigravity' }
            $script:LastNotice.Remove($source)
            foreach ($slot in '5h','Wk') {
                $script:NoticeState.Remove($prefix + $slot)
                $script:LastNotice.Remove($prefix + $slot + '_recovery')
                $script:IslandSeen.Remove($prefix + $slot)
            }
            $script:NoticeContexts[$prefix] = $context
        }
        foreach ($id in '5h','Wk') {
            if ($id -notin $entries.Slot) { $script:NoticeState.Remove($prefix + $id) }
        }
        foreach ($entry in $entries) {
            $label = $entry.Provider + ' ' + $entry.Compact
            Update-WindowRecoveryAlert $entry.Id $label $entry.Win $warn $nowMs $pool.planLabel
        }
    }
    foreach ($n in $notices.GetEnumerator()) { Show-TrayNotice $n.Key $n.Value.Message $n.Value.Severity }
    try {
        if ($null -ne $Status.codex.resetCardExpiries) {
            Send-ResetCardNotices $Status.codex.resetCardExpiries $nowMs (Join-Path $PSScriptRoot 'data\reset-card-notices.txt')
        }
    } catch { Write-TrayLog 'Unable to process Codex reset card reminders.' }
}

$script:HttpClient = New-Object System.Net.Http.HttpClient
$script:HttpClient.Timeout = [TimeSpan]::FromSeconds(25)
$script:RequestEpoch = 0
$script:ActiveRequestEpoch = 0
$script:PendingRefreshQueue = New-Object 'System.Collections.Generic.List[string]'

function Enqueue-PendingRefresh([string]$Target) {
    if ($Target -eq 'all') {
        $script:PendingRefreshQueue.Clear()
        $script:PendingRefreshQueue.Add('all')
        return
    }
    if ($script:PendingRefreshQueue.Contains('all') -or $script:PendingRefreshQueue.Contains($Target)) { return }
    $script:PendingRefreshQueue.Add($Target)
}

function Start-AsyncStatusFetch {
    param(
        [bool]$ForceRefresh = $false,
        [string]$Target = ''
    )
    if (-not $script:ServerVerified) { return }
    $resolvedTarget = if ($Target) { $Target } elseif ($ForceRefresh) { 'all' } else { 'poll' }
    if ($script:ActiveHttpTask) {
        if ($resolvedTarget -ne 'poll') { Enqueue-PendingRefresh $resolvedTarget }
        return
    }
    $req = $null
    try {
        $script:RequestEpoch++
        $script:ActiveRequestEpoch = $script:RequestEpoch
        $url = switch ($resolvedTarget) {
            'all'         { "$baseUrl/api/refresh" }
            'codex'       { "$baseUrl/api/refresh/codex" }
            'antigravity' { "$baseUrl/api/antigravity/sync-official" }
            'deepseek'    { "$baseUrl/api/refresh/deepseek" }
            default       { "$baseUrl/api/status" }
        }
        $isPost = ($resolvedTarget -ne 'poll')
        $method = if ($isPost) { [System.Net.Http.HttpMethod]::Post } else { [System.Net.Http.HttpMethod]::Get }
        $req = New-Object System.Net.Http.HttpRequestMessage($method, $url)
        if ($isPost) {
            $req.Content = New-Object System.Net.Http.StringContent('{}', [System.Text.Encoding]::UTF8, 'application/json')
        }
        $script:ActiveHttpTask = $script:HttpClient.SendAsync($req)
        $script:ActiveHttpReq = $req
    } catch {
        if ($req) { $req.Dispose() }
        $script:ActiveHttpTask = $null
        $script:ActiveHttpReq = $null
        Write-TrayLog "Start-AsyncStatusFetch failed: $($_.Exception.Message)"
        $script:IsOffline = $true
        Update-WpfOffline $script:FlyoutWin $script:PillWin
        Update-TraySummary $null
    }
}

function Convert-HotkeyString([string]$Hotkey) {
    if ([string]::IsNullOrWhiteSpace($Hotkey)) { return $null }
    $parts = $Hotkey.Trim().Split('+')
    if ($parts.Count -lt 2 -or $parts.Count -gt 4) { return $null }
    [uint32]$mods = 0x4000 # MOD_NOREPEAT
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    for ($i = 0; $i -lt ($parts.Count - 1); $i++) {
        $m = $parts[$i]
        if (-not $seen.Add($m)) { return $null }
        switch -Regex ($m) {
            '^Ctrl$'  { $mods = $mods -bor 0x0002 }
            '^Alt$'   { $mods = $mods -bor 0x0001 }
            '^Shift$' { $mods = $mods -bor 0x0004 }
            '^Win$'   { $mods = $mods -bor 0x0008 }
            default   { return $null }
        }
    }
    $keyToken = $parts[$parts.Count - 1].ToUpperInvariant()
    [uint32]$vk = 0
    if ($keyToken -match '^[A-Z0-9]$') {
        $vk = [uint32][char]$keyToken[0]
    } elseif ($keyToken -match '^F([1-9]|1[0-2])$') {
        $vk = [uint32](0x70 + [int]$Matches[1] - 1)
    } else {
        return $null
    }
    return @{ Mods = $mods; Vk = $vk; Normalized = $Hotkey.Trim() }
}

$script:HotkeyId = 0x514D
$script:HotkeyRegistered = $false
$script:CurrentHotkeyText = $null
$script:HotkeyStatusText = ''
$script:HotkeyHwnd = [IntPtr]::Zero
$script:HotkeySource = $null
$script:HotkeyHook = $null

function Unregister-GlobalHotkey {
    if ($script:HotkeyRegistered -and $script:HotkeyHwnd -ne [IntPtr]::Zero) {
        try { [void][QuotaTrayWin32]::UnregisterHotKey($script:HotkeyHwnd, $script:HotkeyId) } catch { }
    }
    $script:HotkeyRegistered = $false
}

function Apply-GlobalHotkey([string]$HotkeyText) {
    $norm = if ($null -eq $HotkeyText) { '' } else { $HotkeyText.Trim() }
    if ($norm -eq $script:CurrentHotkeyText -and (($norm -eq '') -or $script:HotkeyRegistered)) { return }
    Unregister-GlobalHotkey
    if ([string]::IsNullOrEmpty($norm)) {
        $script:CurrentHotkeyText = ''
        $script:HotkeyStatusText = '全局热键已禁用'
        return
    }
    $parsed = Convert-HotkeyString $norm
    if (-not $parsed) {
        $script:HotkeyStatusText = "热键格式无效: $norm"
        return
    }
    if ($script:HotkeyHwnd -eq [IntPtr]::Zero -and $script:FlyoutWin) {
        try {
            $helper = New-Object System.Windows.Interop.WindowInteropHelper($script:FlyoutWin)
            $script:HotkeyHwnd = $helper.EnsureHandle()
            $script:HotkeySource = [System.Windows.Interop.HwndSource]::FromHwnd($script:HotkeyHwnd)
            if ($script:HotkeySource -and -not $script:HotkeyHook) {
                $script:HotkeyHook = [System.Windows.Interop.HwndSourceHook]{
                    param($hwnd, $msg, $wParam, $lParam, [ref]$handled)
                    if ($msg -eq 0x0312 -and $wParam.ToInt32() -eq $script:HotkeyId) {
                        $handled.Value = $true
                        Show-FlyoutWindow -Toggle
                    }
                    return [IntPtr]::Zero
                }
                $script:HotkeySource.AddHook($script:HotkeyHook)
            }
        } catch {
            Write-TrayLog "Hotkey EnsureHandle failed: $($_.Exception.Message)"
        }
    }
    if ($script:HotkeyHwnd -eq [IntPtr]::Zero) {
        $script:HotkeyStatusText = '窗口句柄未就绪'
        return
    }
    if ([QuotaTrayWin32]::RegisterHotKey($script:HotkeyHwnd, $script:HotkeyId, $parsed.Mods, $parsed.Vk)) {
        $script:HotkeyRegistered = $true
        $script:CurrentHotkeyText = $norm
        $script:HotkeyStatusText = "热键已激活 ($norm)"
    } else {
        $err = [System.Runtime.InteropServices.Marshal]::GetLastWin32Error()
        $script:HotkeyRegistered = $false
        $script:CurrentHotkeyText = $norm
        $script:HotkeyStatusText = "热键冲突或被占用 ($norm, err=$err)"
        Write-TrayLog "RegisterHotKey failed for $norm (Win32=$err)"
    }
}

function Format-QuotaSummary($st, [long]$nowMs) {
    $lines = @('[AI 配额实况]')
    foreach ($provider in @(
        @{ Pool=$st.codex; Prefix='Cx'; Label='Codex' },
        @{ Pool=$st.antigravity; Prefix='Ag'; Label='Antigravity Gemini' },
        @{ Pool=$st.antigravity.thirdParty; Prefix='Tp'; Label='Antigravity 3P' }
    )) {
        if ($provider.Prefix -eq 'Tp') {
            if ($st.antigravity.status -ne 'ok') { continue }
        } elseif ($provider.Pool.status -ne 'ok') { continue }
        $parts = foreach ($entry in (Get-QuotaPeriods $provider.Pool $provider.Prefix)) {
            $win = $entry.Win
            if (!$win -and $provider.Prefix -eq 'Tp') { continue }
            $value = if ((Test-FiniteNumber $win.remainingPercent) -and !(Test-WindowExpired $win $nowMs)) {
                '{0:0}%' -f [double]$win.remainingPercent
            } else { '待同步' }
            $entry.Compact + ' ' + $value
        }
        if ($parts) { $lines += "- $($provider.Label): " + ($parts -join ' | ') }
    }
    if ($st.deepseek -and $st.deepseek.status -eq 'ok' -and $st.deepseek.balances -and $st.deepseek.balances.Count -gt 0) {
        $b = $st.deepseek.balances | Where-Object { $_.currency -eq 'CNY' } | Select-Object -First 1
        if (-not $b) { $b = $st.deepseek.balances[0] }
        $sym = if ($b.currency -eq 'USD') { '$' } else { '¥' }
        $days = if ($st.deepseek.insights -and (Test-FiniteNumber $st.deepseek.insights.estimatedDaysLeft)) { " (约可用 $($st.deepseek.insights.estimatedDaysLeft) 天)" } else { '' }
        $lines += ("- DeepSeek: $sym{0:0.00}$days" -f [double]$b.totalBalance)
    }
    return $lines -join "`r`n"
}

function Copy-QuotaSummary {
    if (-not $script:LatestStatus) { return $false }
    $text = Format-QuotaSummary $script:LatestStatus ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())
    $ok = $false
    for ($i = 0; $i -lt 3; $i++) {
        try {
            [System.Windows.Clipboard]::SetText($text)
            $ok = $true
            break
        } catch {
            Start-Sleep -Milliseconds 40
        }
    }
    $btn = if ($script:FlyoutWin) { $script:FlyoutWin.FindName('BtnCopy') } else { $null }
    if ($btn) {
        $btn.ToolTip = if ($ok) { '已复制到剪贴板' } else { '剪贴板正被占用，复制失败' }
    }
    $pCopy = if ($script:PillWin) { $script:PillWin.FindName('BtnPillCopy') } else { $null }
    Set-WpfCopyFeedback $script:FlyoutWin $script:PillWin $(if ($ok) { 'ok' } else { 'fail' })
    if ($btn -or $pCopy) {
        if ($script:CopyFeedbackTimer) { $script:CopyFeedbackTimer.Stop() }
        $script:CopyFeedbackTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:CopyFeedbackTimer.Interval = [TimeSpan]::FromMilliseconds(1400)
        $script:CopyFeedbackTimer.add_Tick({
            param($s, $ev)
            $s.Stop()
            if ($script:FlyoutWin) {
                $fb = $script:FlyoutWin.FindName('BtnCopy')
                if ($fb) { $fb.ToolTip = '复制当前配额状态摘要' }
            }
            Set-WpfCopyFeedback $script:FlyoutWin $script:PillWin 'idle'
        })
        $script:CopyFeedbackTimer.Start()
    }
    return $ok
}

function Apply-StatusPayload($st) {
    $script:IsOffline = $false
    $script:LatestStatus = $st
    if ($st.config -and $st.config.refreshIntervalSec -and $pollTimer) {
        $sec = [math]::Max(15, [int]$st.config.refreshIntervalSec)
        if ($pollTimer.Interval.TotalSeconds -ne $sec) {
            $pollTimer.Interval = [TimeSpan]::FromSeconds($sec)
        }
    }
    if ($st.config) {
        if ($null -ne $st.config.pillHoverOpenFlyout) {
            $script:PillHoverOpenFlyout = [bool]$st.config.pillHoverOpenFlyout
        }
        $hk = if ($null -ne $st.config.hotkey) { [string]$st.config.hotkey } else { 'Ctrl+Alt+Q' }
        Apply-GlobalHotkey $hk
    }
    if (-not $script:ConfigAppliedOnce -and $st.config) {
        $script:ConfigAppliedOnce = $true
        $script:FlyoutPinned = if ($null -ne $st.config.flyoutPinned) { [bool]$st.config.flyoutPinned } else { $true }
        $script:FlyoutWin.Topmost = $script:FlyoutPinned
        if ($script:PinMenuItem) { $script:PinMenuItem.Checked = $script:FlyoutPinned }
        if (-not $script:AutoHideChangedByUser) {
            $script:PillAutoHide = if ($null -ne $st.config.pillAutoHide) { [bool]$st.config.pillAutoHide } else { $true }
        }
        if (-not $script:DockChangedByUser) {
            $script:PillDockEdge = if ($st.config.pillDockEdge -in @('none', 'top', 'left', 'right')) { $st.config.pillDockEdge } else { 'top' }
            $script:PillAnchor = [double]::NaN
            if ($null -ne $st.config.pillX -and $null -ne $st.config.pillY) {
                $px = [double]$st.config.pillX; $py = [double]$st.config.pillY
                $psz = Get-PillSize $script:PillWin
                if (Test-PointVisibleOnAnyScreen $px $py $psz[0] $psz[1] $script:PillWin) {
                    $script:PillWin.Left = $px
                    $script:PillWin.Top = $py
                    if ($script:PillDockEdge -eq 'top') { $script:PillAnchor = $px + ($psz[0] / 2.0) }
                    elseif ($script:PillDockEdge -in @('left', 'right')) { $script:PillAnchor = $py + ($psz[1] / 2.0) }
                }
            }
        }
        if (-not $script:PillToggledByUser) {
            $script:PillEnabled = ($st.config.uiMode -eq 'pill')
        }
        if ($script:PillEnabled) {
            Show-PillWindow -InitialCollapsed ($script:PillAutoHide -and $script:PillDockEdge -ne 'none' -and -not $script:FlyoutWin.IsVisible)
        } else {
            Hide-PillWindow
        }
        Update-PillMenuChecks
        if ($script:FlyoutWin.IsVisible) {
            Position-FlyoutWindow $script:FlyoutWin $script:PillWin
        }
    }
    Update-WpfViews $script:FlyoutWin $script:PillWin $st
    Update-TraySummary $st
}

function Poll-AsyncResult {
    if (-not $script:ActiveHttpTask) { return }
    if (-not $script:ActiveHttpTask.IsCompleted) { return }
    $task = $script:ActiveHttpTask
    $req = $script:ActiveHttpReq
    $epoch = $script:ActiveRequestEpoch
    $script:ActiveHttpTask = $null
    $script:ActiveHttpReq = $null
    $resp = $null
    try {
        if ($epoch -lt $script:RequestEpoch) { return }
        if ($task.IsFaulted -or $task.IsCanceled) {
            Write-TrayLog 'HTTP task faulted'
            $script:IsOffline = $true
            Update-WpfOffline $script:FlyoutWin $script:PillWin
            Update-TraySummary $null
            return
        }
        $resp = $task.GetAwaiter().GetResult()
        if (-not $resp.IsSuccessStatusCode) {
            Write-TrayLog "HTTP status $($resp.StatusCode)"
            $script:IsOffline = $true
            Update-WpfOffline $script:FlyoutWin $script:PillWin
            Update-TraySummary $null
            return
        }
        $bytes = $resp.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
        $jsonText = [System.Text.Encoding]::UTF8.GetString($bytes)
        $st = $jsonText | ConvertFrom-Json
        Apply-StatusPayload $st
    } catch {
        Write-TrayLog "Poll-AsyncResult failed: $($_.Exception.Message)"
        $script:IsOffline = $true
        Update-WpfOffline $script:FlyoutWin $script:PillWin
        Update-TraySummary $null
    } finally {
        if ($resp) { $resp.Dispose() }
        if ($req) { $req.Dispose() }
        if ($script:PendingRefreshQueue.Count -gt 0) {
            $nextTarget = $script:PendingRefreshQueue[0]
            $script:PendingRefreshQueue.RemoveAt(0)
            Start-AsyncStatusFetch -Target $nextTarget
        }
    }
}

function Save-UiPrefsAsync([hashtable]$Patch) {
    if (-not $script:ServerVerified) { return }
    try {
        $json = $Patch | ConvertTo-Json -Compress
        $content = New-Object System.Net.Http.StringContent($json, [System.Text.Encoding]::UTF8, 'application/json')
        $t = $script:HttpClient.PostAsync("$baseUrl/api/config", $content)
        $null = $t.ContinueWith([Action[System.Threading.Tasks.Task[System.Net.Http.HttpResponseMessage]]]{
            param($done)
            try { if ($done.Status -eq 'RanToCompletion' -and $done.Result) { $done.Result.Dispose() } } catch { }
            $content.Dispose()
        })
    } catch { }
}

$script:IslandSeen = @{}
$script:IslandUntil = 0

function Close-IslandNotice {
    $script:IslandUntil = 0
    $script:PillWin.FindName('IslandNotice').Visibility = 'Collapsed'
    Request-PillAutoCollapse
}

function Update-IslandNotice($status, [long]$nowMs) {
    $pill = $script:PillWin
    if (-not $pill -or -not $status -or $script:IsOffline -or $script:WpfIsOffline) {
        if ($script:IslandUntil) { Close-IslandNotice }
        return
    }
    $risks = @(Get-IslandRisks $status $nowMs | Sort-Object @{Expression='Level';Descending=$true}, Eta)
    $next = @{}
    $show = $null
    foreach ($risk in $risks) {
        $prev = $script:IslandSeen[$risk.Id]
        $fresh = -not $prev -or $prev.Cycle -ne $risk.Cycle -or $risk.Level -gt $prev.Level
        if ($fresh -and -not $show) { $show = $risk }
        $next[$risk.Id] = if ($fresh) { $risk } else { $prev }
        if ($risk.Id -eq $script:IslandCurrent -and $script:IslandUntil) {
            $pill.FindName('IslandMessage').Text = $risk.Text
        }
    }
    $script:IslandSeen = $next
    foreach ($id in 'Cx','Ag','Ds') {
        $active = $risks | Where-Object { $_.Id.StartsWith($id) } | Select-Object -First 1
        $marker = $pill.FindName("Risk$id")
        $marker.Visibility = if ($active) { 'Visible' } else { 'Hidden' }
        $marker.ToolTip = $active.Text
        $color = if (-not $active) { $script:ProviderColors[$id].Mark } elseif ($active.Level -gt 1) { '#FF918B' } else { '#FFD094' }
        $marker.Background = Convert-HexBrush $color
        $pill.FindName("PillLed$id").Background = $marker.Background
    }
    if ($script:IslandUntil -and ($nowMs -ge $script:IslandUntil -or -not $next.ContainsKey($script:IslandCurrent))) {
        Close-IslandNotice
    }
    if (-not $show -or -not $pill.IsVisible -or $script:FlyoutWin.IsVisible -or $script:SettingsOpen -or
        $script:IsDraggingPill -or $pill.ContextMenu.IsOpen) { return }
    $script:IslandCurrent = $show.Id
    $script:IslandUntil = $nowMs + 5000
    Stop-PillHideTimer
    $pill.FindName('IslandMessage').Text = $show.Text
    $notice = $pill.FindName('IslandNotice')
    $notice.Visibility = 'Visible'
    $script:PillCollapsed = $false
    Set-PillVisualState $pill $script:PillDockEdge $false $script:PillAnchor
    Show-QuotaTransition $notice -Unfold
}

function Show-FlyoutWindow {
    param(
        [switch]$Toggle,
        [switch]$NoActivate
    )
    if ($Toggle -and $script:FlyoutWin.IsVisible) {
        $script:FlyoutWin.Hide()
        return
    }
    if ($script:PillWin -and $script:PillWin.IsVisible -and $script:PillCollapsed) {
        Expand-PillIfDocked
    }
    $script:FlyoutWin.Topmost = $script:FlyoutPinned
    $script:FlyoutWin.ShowActivated = (-not $NoActivate)
    if (-not $script:FlyoutWin.IsVisible) {
        if ($script:IslandUntil) { Close-IslandNotice }
        $script:FlyoutWin.Show()
        Show-QuotaTransition $script:FlyoutWin.FindName('PanelBody')
    }
    $script:FlyoutWin.UpdateLayout()
    Position-FlyoutWindow $script:FlyoutWin $script:PillWin
    if ($script:IsOffline) { Update-WpfOffline $script:FlyoutWin $script:PillWin }
    elseif ($script:LatestStatus) { Update-WpfViews $script:FlyoutWin $script:PillWin $script:LatestStatus }
    if (-not $NoActivate) {
        $script:FlyoutWin.Activate() | Out-Null
        try {
            $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($script:FlyoutWin)).Handle
            if ($hwnd -ne [IntPtr]::Zero) { [void][QuotaTrayWin32]::SetForegroundWindow($hwnd) }
        } catch { }
    }
}

function Stop-PillHideTimer {
    if ($script:PillHideTimer) { $script:PillHideTimer.Stop() }
}

function Update-PillMenuChecks {
    if ($script:PillMenuItem) { $script:PillMenuItem.Checked = $script:PillEnabled }
    if ($script:TrayAutoHideItem) { $script:TrayAutoHideItem.Checked = $script:PillAutoHide }
    if ($script:PillAutoHideItem) { $script:PillAutoHideItem.IsChecked = $script:PillAutoHide }
}

function Get-CurrentPillAnchor {
    $sz = Get-PillSize $script:PillWin
    if ($script:PillDockEdge -eq 'top') { return $script:PillWin.Left + $sz[0] / 2.0 }
    return $script:PillWin.Top + $sz[1] / 2.0
}

function Expand-PillIfDocked {
    Stop-PillHideTimer
    if ($script:PillCollapsed -and $script:PillWin) {
        Set-PillVisualState $script:PillWin $script:PillDockEdge $false $script:PillAnchor
        $script:PillCollapsed = $false
        if ($script:FlyoutWin -and $script:FlyoutWin.IsVisible) {
            Position-FlyoutWindow $script:FlyoutWin $script:PillWin
        }
    }
}

function Request-PillAutoCollapse {
    Stop-PillHideTimer
    if ($script:IslandUntil) { return }
    if (-not $script:PillHideTimer -or -not $script:PillWin -or -not $script:PillWin.IsVisible) { return }
    if (-not $script:PillAutoHide -or $script:PillDockEdge -eq 'none' -or $script:IsDraggingPill) { return }
    if ($script:FlyoutWin -and $script:FlyoutWin.IsVisible) { return }
    if ($script:PillWin.ContextMenu -and $script:PillWin.ContextMenu.IsOpen) { return }
    $script:PillHideTimer.Start()
}

function Snap-PillToTopEdge {
    Stop-PillHideTimer
    $script:PillEnabled = $true
    $script:PillToggledByUser = $true
    $script:DockChangedByUser = $true
    $script:PillDockEdge = 'top'
    $script:PillCollapsed = $false
    $wa = Get-DpiWorkAreaForScreen ([System.Windows.Forms.Screen]::PrimaryScreen) $script:PillWin
    $script:PillAnchor = $wa.Left + $wa.Width / 2.0
    $script:PillWin.Topmost = $true
    Set-PillVisualState $script:PillWin 'top' $false $script:PillAnchor $wa
    if (-not $script:PillWin.IsVisible) {
        $script:PillWin.Show()
        $script:PillWin.UpdateLayout()
        $wa = Get-DpiWorkAreaForScreen ([System.Windows.Forms.Screen]::PrimaryScreen) $script:PillWin
        $script:PillAnchor = $wa.Left + $wa.Width / 2.0
        Set-PillVisualState $script:PillWin 'top' $false $script:PillAnchor $wa
    }
    Update-PillMenuChecks
    Save-UiPrefsAsync @{
        uiMode       = 'pill'
        pillDockEdge = 'top'
        pillX        = [math]::Round($script:PillWin.Left)
        pillY        = [math]::Round($script:PillWin.Top)
    }
    Request-PillAutoCollapse
}

function Show-PillWindow([switch]$InitialCollapsed) {
    $script:PillEnabled = $true
    $script:PillWin.Topmost = $true
    $primaryWa = Get-DpiWorkAreaForScreen ([System.Windows.Forms.Screen]::PrimaryScreen) $script:PillWin
    $curSz = Get-PillSize $script:PillWin
    $curW = $curSz[0]; $curH = $curSz[1]
    $hasValidPos = (-not [double]::IsNaN($script:PillWin.Left)) -and (-not [double]::IsNaN($script:PillWin.Top)) -and
        (Test-PointVisibleOnAnyScreen $script:PillWin.Left $script:PillWin.Top $curW $curH $script:PillWin)
    $wa = if ($hasValidPos) {
        Get-WorkAreaForPoint ($script:PillWin.Left + $curW / 2.0) ($script:PillWin.Top + $curH / 2.0) $script:PillWin
    } else {
        $primaryWa
    }
    if (-not $hasValidPos) {
        if ($script:PillDockEdge -eq 'none') {
            $script:PillWin.Left = [math]::Max($wa.Left + 12, $wa.Right - $curW - 14)
            $script:PillWin.Top  = [math]::Max($wa.Top + 12,  $wa.Bottom - $curH - 14)
        } else {
            $script:PillAnchor = if ($script:PillDockEdge -eq 'top') { $wa.Left + $wa.Width / 2.0 } else { $wa.Top + $wa.Height / 2.0 }
        }
    } elseif ($script:PillDockEdge -ne 'none' -and [double]::IsNaN($script:PillAnchor)) {
        $script:PillAnchor = if ($script:PillDockEdge -eq 'top') { $script:PillWin.Left + $curW / 2.0 } else { $script:PillWin.Top + $curH / 2.0 }
    }

    $collapsed = [bool]($InitialCollapsed -and $script:PillAutoHide -and $script:PillDockEdge -ne 'none')
    $wasVisible = $script:PillWin.IsVisible
    Set-PillVisualState $script:PillWin $script:PillDockEdge $collapsed $script:PillAnchor $wa
    if (-not $wasVisible) {
        $script:PillWin.Show()
        $script:PillWin.UpdateLayout()
        $postSz = Get-PillSize $script:PillWin
        $wa2 = Get-WorkAreaForPoint ($script:PillWin.Left + $postSz[0] / 2.0) ($script:PillWin.Top + $postSz[1] / 2.0) $script:PillWin
        Set-PillVisualState $script:PillWin $script:PillDockEdge $collapsed $script:PillAnchor $wa2
    }
    $script:PillCollapsed = $collapsed
    Update-PillMenuChecks
}

function Hide-PillWindow {
    if ($script:IslandUntil) { Close-IslandNotice }
    Stop-PillHideTimer
    $script:PillEnabled = $false
    $script:PillCollapsed = $false
    if ($script:PillWin.IsVisible) { $script:PillWin.Hide() }
    Update-PillMenuChecks
}

# Session-local single instance guard (no cross-session conflict, no hardcoded path kill)
$created = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\AIQuotaMonitorTray', [ref]$created)
if (-not $created) {
    if (-not $OpenWindow) {
        $mutex.Dispose()
        return
    }
    for ($i = 0; $i -lt 10; $i++) {
        try {
            $ev = [System.Threading.EventWaitHandle]::OpenExisting('Local\AIQuotaMonitorShowEvent')
            [void]$ev.Set()
            $ev.Dispose()
            break
        } catch {
            Start-Sleep -Milliseconds 200
        }
    }
    $mutex.Dispose()
    return
}

$showEvent = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, 'Local\AIQuotaMonitorShowEvent')
$script:NotifyIcon = $null
$script:Icons = @{}
$script:LastNotice = @{}
$script:LatestStatus = $null
$script:ActiveHttpTask = $null
$script:ActiveHttpReq = $null
$script:PendingForceRefresh = $false
$script:IsOffline = $false
$script:IsExiting = $false
$script:FlyoutPinned = $true
$script:SettingsOpen = $false
$script:ConfigAppliedOnce = $false
$script:PillEnabled = $true
$script:PillToggledByUser = $false
$script:AutoHideChangedByUser = $false
$script:DockChangedByUser = $false
$script:PillAutoHide = $true
$script:PillDockEdge = 'top'
$script:PillCollapsed = $false
$script:PillAnchor = [double]::NaN
$script:IsDraggingPill = $false
$script:PillHideTimer = $null
$script:PillHoverOpenFlyout = $false
$script:PillHoverOpenTimer = $null
$script:PillHoverCloseTimer = $null
$script:OpenedByHover = $false
$script:PillAutoHideItem = $null
$script:TrayAutoHideItem = $null

try {
    if (Test-ServerPortInUse) {
        Write-TrayLog "Port $port is already occupied. The isolated server was not started."
        if ($OpenWindow) {
            [System.Windows.MessageBox]::Show("本地端口 $port 已被其他程序占用，AI Quota Monitor 将保持离线。", 'AI Quota Monitor') | Out-Null
        }
    } else {
        try {
            $script:IsolatedServer = [QuotaServerLauncher]::Start((Find-Node), $PSScriptRoot, $script:InstanceToken)
            if ($script:IsolatedServer.Success) {
                $deadline = [DateTime]::UtcNow.AddSeconds(6)
                do {
                    if (Test-OwnedServer) {
                        $script:ServerVerified = $true
                        break
                    }
                    Start-Sleep -Milliseconds 150
                } while ([DateTime]::UtcNow -lt $deadline -and [QuotaServerLauncher]::IsRunning($script:IsolatedServer))
                if (-not $script:ServerVerified) {
                    Write-TrayLog "Isolated server failed ownership verification on port $port."
                }
            } else {
                Write-TrayLog ("Isolated server failed to start: " + $script:IsolatedServer.Error)
            }
        } catch {
            Write-TrayLog ("Isolated server startup failed: " + $_.Exception.Message)
        }
    }

    $script:IsOffline = -not $script:ServerVerified
    if ($script:IsOffline) { Stop-IsolatedServer }

    $app = New-Object System.Windows.Application
    $app.ShutdownMode = [System.Windows.ShutdownMode]::OnExplicitShutdown

    $script:FlyoutWin = New-FlyoutWindow
    $script:PillWin = New-PillWindow
    try { Apply-GlobalHotkey 'Ctrl+Alt+Q' } catch { Write-TrayLog ("Initial hotkey setup note: " + $_.Exception.Message) }

    $script:PillHoverOpenTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:PillHoverOpenTimer.Interval = [TimeSpan]::FromMilliseconds(260)
    $script:PillHoverOpenTimer.add_Tick({
        $script:PillHoverOpenTimer.Stop()
        if (-not $script:PillHoverOpenFlyout -or $script:IsDraggingPill -or $script:SettingsOpen -or $script:IslandUntil) { return }
        if ($script:PillWin -and $script:PillWin.IsMouseOver -and -not $script:FlyoutWin.IsVisible) {
            $script:OpenedByHover = $true
            Show-FlyoutWindow -NoActivate
        }
    })

    $script:PillHoverCloseTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:PillHoverCloseTimer.Interval = [TimeSpan]::FromMilliseconds(280)
    $script:PillHoverCloseTimer.add_Tick({
        $script:PillHoverCloseTimer.Stop()
        if (-not $script:OpenedByHover) { return }
        if ($script:PillWin -and $script:PillWin.IsMouseOver) { return }
        if ($script:FlyoutWin -and $script:FlyoutWin.IsMouseOver) { return }
        if ($script:FlyoutWin -and $script:FlyoutWin.IsVisible) {
            $script:OpenedByHover = $false
            $script:FlyoutWin.Hide()
        }
    })

    $script:PillHideTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:PillHideTimer.Interval = [TimeSpan]::FromMilliseconds(450)
    $script:PillHideTimer.add_Tick({
        Stop-PillHideTimer
        if (-not $script:PillWin -or -not $script:PillWin.IsVisible) { return }
        if (-not $script:PillAutoHide -or $script:PillDockEdge -eq 'none' -or $script:IsDraggingPill) { return }
        if ($script:PillWin.IsMouseOver) { return }
        if ($script:FlyoutWin -and $script:FlyoutWin.IsVisible) { return }
        if ($script:PillWin.ContextMenu -and $script:PillWin.ContextMenu.IsOpen) { return }
        Set-PillHoverState $script:PillWin $false $script:PillDockEdge $script:PillAnchor
        $script:PillAnchor = Get-CurrentPillAnchor
        Set-PillVisualState $script:PillWin $script:PillDockEdge $true $script:PillAnchor
        $script:PillCollapsed = $true
    })

    $script:FlyoutWin.add_Closing({
        param($s, $e)
        if (-not $script:IsExiting) { $e.Cancel = $true; $s.Hide() }
    })
    $script:FlyoutWin.add_IsVisibleChanged({
        if (-not $script:FlyoutWin.IsVisible) {
            $script:FlyoutWin.FindName('MorePanel').Visibility = 'Collapsed'
            $script:OpenedByHover = $false
            Request-PillAutoCollapse
        }
    })
    $script:FlyoutWin.add_MouseEnter({
        if ($script:PillHoverCloseTimer) { $script:PillHoverCloseTimer.Stop() }
    })
    $script:FlyoutWin.add_MouseLeave({
        if ($script:OpenedByHover -and $script:PillHoverCloseTimer) { $script:PillHoverCloseTimer.Start() }
    })
    $script:PillWin.add_Closing({
        param($s, $e)
        if (-not $script:IsExiting) { $e.Cancel = $true; $s.Hide() }
    })
    $script:FlyoutWin.add_KeyDown({
        param($s, $e)
        if ($e.Key -eq [System.Windows.Input.Key]::Escape) {
            $menu = $s.FindName('MorePanel')
            if ($menu.IsVisible) { $menu.Visibility = 'Collapsed'; [void]$s.FindName('More').Focus() }
            else { $s.Hide() }
        }
    })
    $script:FlyoutWin.FindName('More').add_Click({
        $menu = $script:FlyoutWin.FindName('MorePanel')
        $menu.Visibility = if ($menu.IsVisible) { 'Collapsed' } else { 'Visible' }
        if ($menu.IsVisible) { Show-QuotaTransition $menu; [void]$script:FlyoutWin.FindName('BtnCopy').Focus() }
    })
    $script:FlyoutWin.add_PreviewMouseDown({
        $menu = $script:FlyoutWin.FindName('MorePanel')
        if ($menu.IsVisible -and -not $menu.IsMouseOver -and -not $script:FlyoutWin.FindName('More').IsMouseOver) {
            $menu.Visibility = 'Collapsed'
        }
    })
    foreach ($name in 'BtnCopy','BtnPin','BtnPill','BtnSettings','BtnClose') {
        $script:FlyoutWin.FindName($name).add_Click({ $script:FlyoutWin.FindName('MorePanel').Visibility = 'Collapsed' })
    }
    $script:FlyoutWin.FindName('ToggleAll').Tag = 'All'
    foreach ($name in 'CxToggle','AgToggle','DsToggle','ToggleAll') {
        $script:FlyoutWin.FindName($name).add_Click({
            param($button,$e)
            Set-QuotaDetails $script:FlyoutWin $button.Tag
            Position-FlyoutWindow $script:FlyoutWin $script:PillWin
        })
    }
    $script:PillWin.FindName('IslandNotice').add_Click({
        $script:OpenedByHover = $false
        $win = $script:FlyoutWin
        if ($script:IslandCurrent -eq 'Ds') {
            Set-FlyoutActiveTab $win monitor
            if ($win.FindName('DsDetails').Visibility -eq 'Collapsed') { Set-QuotaDetails $win Ds }
        } else {
            $pool = $win.FindName($script:IslandCurrent + 'AlertWrap').Tag
            Set-TrendsSelectedPool $win $pool
            Set-FlyoutActiveTab $win trends
        }
        Show-FlyoutWindow
        if ($script:IslandCurrent -eq 'Ds') { $win.FindName('DsDetails').BringIntoView() }
    })
    foreach ($name in 'Cx5hAlertWrap','CxWkAlertWrap','Ag5hAlertWrap','AgWkAlertWrap') {
        $script:FlyoutWin.FindName($name).add_Click({
            param($button,$e)
            $win = $script:FlyoutWin
            Set-TrendsSelectedPool $win $button.Tag
            Set-FlyoutActiveTab $win trends
            Update-BurnDownChart $win $script:LatestStatus ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())
            Position-FlyoutWindow $win $script:PillWin
            [void]$win.FindName('TabTrends').Focus()
        })
    }
    $script:FlyoutWin.FindName('HeaderBar').add_MouseLeftButtonDown({
        param($s, $e)
        if ($e.OriginalSource -is [System.Windows.Controls.Button]) { return }
        if ($e.ButtonState -eq [System.Windows.Input.MouseButtonState]::Pressed) {
            try { $script:FlyoutWin.DragMove() } catch { }
        }
    })
    $script:FlyoutWin.FindName('TabMonitor').add_Click({ Set-FlyoutActiveTab $script:FlyoutWin 'monitor' })
    $script:FlyoutWin.FindName('TabTrends').add_Click({ Set-FlyoutActiveTab $script:FlyoutWin 'trends' })
    $script:FlyoutWin.FindName('TabBilling').add_Click({ Set-FlyoutActiveTab $script:FlyoutWin 'billing' })
    foreach ($name in 'TabMonitor','TabTrends','TabBilling') {
        $script:FlyoutWin.FindName($name).add_Click({ Position-FlyoutWindow $script:FlyoutWin $script:PillWin })
    }
    $script:FlyoutWin.FindName('PoolBtnAgWk').add_Click({
        Set-TrendsSelectedPool $script:FlyoutWin 'gemini-weekly'
        if ($script:LatestStatus) { Update-BurnDownChart $script:FlyoutWin $script:LatestStatus ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()) }
    })
    $script:FlyoutWin.FindName('PoolBtnAg5h').add_Click({
        Set-TrendsSelectedPool $script:FlyoutWin 'gemini-5h'
        if ($script:LatestStatus) { Update-BurnDownChart $script:FlyoutWin $script:LatestStatus ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()) }
    })
    $script:FlyoutWin.FindName('PoolBtnCx5h').add_Click({
        Set-TrendsSelectedPool $script:FlyoutWin 'codex-5h'
        if ($script:LatestStatus) { Update-BurnDownChart $script:FlyoutWin $script:LatestStatus ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()) }
    })
    $script:FlyoutWin.FindName('PoolBtnCxWk').add_Click({
        Set-TrendsSelectedPool $script:FlyoutWin 'codex-weekly'
        if ($script:LatestStatus) { Update-BurnDownChart $script:FlyoutWin $script:LatestStatus ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()) }
    })
    $script:FlyoutWin.FindName('BtnCopy').add_Click({ [void](Copy-QuotaSummary) })
    $script:FlyoutWin.FindName('BtnRefresh').add_Click({
        $script:FlyoutWin.FindName('UpdatedText').Text = '正在同步...'
        Start-AsyncStatusFetch -Target 'all'
    })
    $script:FlyoutWin.FindName('BtnRefreshCodex').add_Click({
        $script:FlyoutWin.FindName('UpdatedText').Text = '同步 Codex...'
        Start-AsyncStatusFetch -Target 'codex'
    })
    $script:FlyoutWin.FindName('BtnSyncAg').add_Click({
        $script:FlyoutWin.FindName('UpdatedText').Text = '同步官方...'
        Start-AsyncStatusFetch -Target 'antigravity'
    })
    $script:FlyoutWin.FindName('BtnRefreshDs').add_Click({
        $script:FlyoutWin.FindName('UpdatedText').Text = '同步 DeepSeek...'
        Start-AsyncStatusFetch -Target 'deepseek'
    })
    $script:FlyoutWin.FindName('BtnClose').add_Click({ $script:FlyoutWin.Hide() })
    $script:FlyoutWin.FindName('BtnPin').add_Click({
        $script:FlyoutPinned = -not $script:FlyoutPinned
        $script:FlyoutWin.Topmost = $script:FlyoutPinned
        if ($script:PinMenuItem) { $script:PinMenuItem.Checked = $script:FlyoutPinned }
        if ($script:LatestStatus) { Update-WpfViews $script:FlyoutWin $script:PillWin $script:LatestStatus }
        Save-UiPrefsAsync @{ flyoutPinned = $script:FlyoutPinned }
    })
    $script:FlyoutWin.FindName('BtnPill').add_Click({
        $script:PillToggledByUser = $true
        if ($script:PillWin.IsVisible) {
            Hide-PillWindow
            Save-UiPrefsAsync @{ uiMode = 'flyout' }
        } else {
            Show-PillWindow
            Save-UiPrefsAsync @{ uiMode = 'pill' }
            Request-PillAutoCollapse
        }
    })
    $script:FlyoutWin.FindName('BtnSettings').add_Click({
        if (-not $script:LatestStatus) { return }
        Show-SettingsDialog -Status $script:LatestStatus -BaseUrl $baseUrl -StartupShortcutPath $startupShortcut -ServerVerified $script:ServerVerified -OnSaved {
            param($acceptedStatus)
            $script:RequestEpoch++
            if ($acceptedStatus) {
                Apply-StatusPayload $acceptedStatus
                if ($acceptedStatus.config -and -not [string]::IsNullOrWhiteSpace([string]$acceptedStatus.config.hotkey) -and -not $script:HotkeyRegistered) {
                    Show-TrayNotice 'hotkey' $script:HotkeyStatusText 1
                }
            } else {
                Start-AsyncStatusFetch -Target 'all'
            }
        }
    })

    $script:PillWin.FindName('BtnPillRefresh').add_Click({
        param($s, $e)
        $e.Handled = $true
        Start-AsyncStatusFetch -Target 'all'
    })
    $script:PillWin.FindName('BtnPillCopy').add_Click({
        param($s, $e)
        $e.Handled = $true
        [void](Copy-QuotaSummary)
    })

    $script:PillWin.add_MouseEnter({
        if ([System.Windows.Input.Mouse]::LeftButton -eq [System.Windows.Input.MouseButtonState]::Pressed) { return }
        if ($script:PillHoverCloseTimer) { $script:PillHoverCloseTimer.Stop() }
        Expand-PillIfDocked
        Set-PillHoverState $script:PillWin $true $script:PillDockEdge $script:PillAnchor
        if ($script:PillHoverOpenFlyout -and $script:PillHoverOpenTimer) { $script:PillHoverOpenTimer.Start() }
    })
    $script:PillWin.add_MouseLeave({
        if ($script:PillHoverOpenTimer) { $script:PillHoverOpenTimer.Stop() }
        Set-PillHoverState $script:PillWin $false $script:PillDockEdge $script:PillAnchor
        if ($script:OpenedByHover -and $script:PillHoverCloseTimer) { $script:PillHoverCloseTimer.Start() }
        Request-PillAutoCollapse
    })

    $script:PillDownPos = $null
    $script:PillWin.add_MouseLeftButtonDown({
        param($s, $e)
        $src = $e.OriginalSource
        while ($src -is [System.Windows.DependencyObject]) {
            if ($src -is [System.Windows.Controls.Button]) { return }
            $src = [System.Windows.Media.VisualTreeHelper]::GetParent($src)
        }
        if ($script:PillCollapsed) { Expand-PillIfDocked }
        Stop-PillHideTimer
        $script:PillDownPos = New-Object System.Windows.Point($script:PillWin.Left, $script:PillWin.Top)
        $script:IsDraggingPill = $true
        try {
            $script:PillWin.DragMove()
        } catch {
        } finally {
            $script:IsDraggingPill = $false
        }
        if ($script:PillDownPos) {
            $dx = [math]::Abs($script:PillWin.Left - $script:PillDownPos.X)
            $dy = [math]::Abs($script:PillWin.Top - $script:PillDownPos.Y)
            if ($dx -lt 4 -and $dy -lt 4) {
                $script:OpenedByHover = $false
                Show-FlyoutWindow -Toggle
            } else {
                $sz = Get-PillSize $script:PillWin
                $wa = Get-WorkAreaForRect $script:PillWin.Left $script:PillWin.Top $sz[0] $sz[1] $script:PillWin
                $edge = Get-PillDockEdge $script:PillWin 18.0 $wa
                $script:PillDockEdge = $edge
                $script:PillToggledByUser = $true
                $script:DockChangedByUser = $true
                if ($edge -ne 'none') {
                    $script:PillAnchor = if ($edge -eq 'top') { $script:PillWin.Left + $sz[0] / 2.0 } else { $script:PillWin.Top + $sz[1] / 2.0 }
                    Set-PillVisualState $script:PillWin $edge $false $script:PillAnchor $wa
                } else {
                    $script:PillAnchor = [double]::NaN
                    Set-PillVisualState $script:PillWin 'none' $false ([double]::NaN) $wa
                }
                Save-UiPrefsAsync @{
                    pillX        = [math]::Round($script:PillWin.Left)
                    pillY        = [math]::Round($script:PillWin.Top)
                    pillDockEdge = $edge
                    uiMode       = 'pill'
                }
                Request-PillAutoCollapse
            }
        }
    })
    $pillMenu = New-Object System.Windows.Controls.ContextMenu
    $pmOpen = New-Object System.Windows.Controls.MenuItem; $pmOpen.Header = '展开 / 收起详情面板'
    $pmOpen.add_Click({ Show-FlyoutWindow -Toggle })
    $pmCopy = New-Object System.Windows.Controls.MenuItem; $pmCopy.Header = '复制当前配额摘要'
    $pmCopy.add_Click({ [void](Copy-QuotaSummary) })
    $pmRef = New-Object System.Windows.Controls.MenuItem; $pmRef.Header = '立即刷新全部'
    $pmRef.add_Click({ Start-AsyncStatusFetch -ForceRefresh $true })
    $script:PillAutoHideItem = New-Object System.Windows.Controls.MenuItem
    $script:PillAutoHideItem.Header = '贴边自动隐藏'
    $script:PillAutoHideItem.IsCheckable = $true
    $script:PillAutoHideItem.IsChecked = $script:PillAutoHide
    $script:PillAutoHideItem.add_Click({
        $script:AutoHideChangedByUser = $true
        $script:PillAutoHide = [bool]$script:PillAutoHideItem.IsChecked
        Update-PillMenuChecks
        Save-UiPrefsAsync @{ pillAutoHide = $script:PillAutoHide }
        if (-not $script:PillAutoHide) { Expand-PillIfDocked } else { Request-PillAutoCollapse }
    })
    $pmSnapTop = New-Object System.Windows.Controls.MenuItem; $pmSnapTop.Header = '吸附到屏幕顶边'
    $pmSnapTop.add_Click({ Snap-PillToTopEdge })
    $pmHide = New-Object System.Windows.Controls.MenuItem; $pmHide.Header = '隐藏悬浮胶囊到托盘'
    $pmHide.add_Click({
        $script:PillToggledByUser = $true
        Hide-PillWindow
        Save-UiPrefsAsync @{ uiMode = 'flyout' }
    })
    $pmExit = New-Object System.Windows.Controls.MenuItem; $pmExit.Header = '退出'
    $pmExit.add_Click({ $script:IsExiting = $true; $app.Shutdown() })
    [void]$pillMenu.Items.Add($pmOpen)
    [void]$pillMenu.Items.Add($pmCopy)
    [void]$pillMenu.Items.Add($pmRef)
    [void]$pillMenu.Items.Add($script:PillAutoHideItem)
    [void]$pillMenu.Items.Add($pmSnapTop)
    [void]$pillMenu.Items.Add($pmHide)
    [void]$pillMenu.Items.Add((New-Object System.Windows.Controls.Separator))
    [void]$pillMenu.Items.Add($pmExit)
    $pillMenu.add_Closed({ Request-PillAutoCollapse })
    $script:PillWin.ContextMenu = $pillMenu

    $script:Icons = @{
        green = New-GaugeIcon 'green'
        amber = New-GaugeIcon 'amber'
        red   = New-GaugeIcon 'red'
    }
    $trayMenu = New-Object System.Windows.Forms.ContextMenuStrip
    $script:NotifyIcon = New-Object System.Windows.Forms.NotifyIcon
    $script:NotifyIcon.ContextMenuStrip = $trayMenu
    if ($script:IsOffline) {
        Set-TrayState 'red' 'AI Quota Monitor · 服务离线'
        Update-WpfOffline $script:FlyoutWin $script:PillWin
    } else {
        Set-TrayState 'amber' 'AI Quota Monitor · 启动中'
    }
    $script:NotifyIcon.Visible = $true

    $trayMenu.Items.Add('打开 / 隐藏详情面板').add_Click({ Show-FlyoutWindow -Toggle })
    $trayMenu.Items.Add('复制当前配额摘要').add_Click({ [void](Copy-QuotaSummary) })
    $script:PillMenuItem = $trayMenu.Items.Add('桌面迷你悬浮胶囊')
    $script:PillMenuItem.add_Click({
        $script:PillToggledByUser = $true
        if ($script:PillWin.IsVisible) {
            Hide-PillWindow
            Save-UiPrefsAsync @{ uiMode = 'flyout' }
        } else {
            Show-PillWindow
            Save-UiPrefsAsync @{ uiMode = 'pill' }
            Request-PillAutoCollapse
        }
    })
    $script:TrayAutoHideItem = $trayMenu.Items.Add('贴边自动隐藏')
    $script:TrayAutoHideItem.Checked = $script:PillAutoHide
    $script:TrayAutoHideItem.add_Click({
        $script:AutoHideChangedByUser = $true
        $script:PillAutoHide = -not $script:PillAutoHide
        Update-PillMenuChecks
        Save-UiPrefsAsync @{ pillAutoHide = $script:PillAutoHide }
        if (-not $script:PillAutoHide) { Expand-PillIfDocked } else { Request-PillAutoCollapse }
    })
    $trayMenu.Items.Add('吸附到屏幕顶边').add_Click({ Snap-PillToTopEdge })
    $script:PinMenuItem = $trayMenu.Items.Add('面板置顶显示')
    $script:PinMenuItem.Checked = $script:FlyoutPinned
    $script:PinMenuItem.add_Click({
        $script:FlyoutPinned = -not $script:FlyoutPinned
        $script:FlyoutWin.Topmost = $script:FlyoutPinned
        $script:PinMenuItem.Checked = $script:FlyoutPinned
        if ($script:LatestStatus) { Update-WpfViews $script:FlyoutWin $script:PillWin $script:LatestStatus }
        Save-UiPrefsAsync @{ flyoutPinned = $script:FlyoutPinned }
    })
    $trayMenu.Items.Add('立即刷新全部').add_Click({ Start-AsyncStatusFetch -ForceRefresh $true })
    $trayMenu.Items.Add('在浏览器打开网页版').add_Click({ if ($script:ServerVerified) { Start-Process $baseUrl } })
    $script:StartupMenuItem = $trayMenu.Items.Add('开机自启动')
    $script:StartupMenuItem.Checked = Test-Path -LiteralPath $startupShortcut -PathType Leaf
    $script:StartupMenuItem.add_Click({
        $has = Test-Path -LiteralPath $startupShortcut -PathType Leaf
        Set-StartupShortcut -Enable (-not $has)
    })
    $trayMenu.Items.Add('退出').add_Click({ $script:IsExiting = $true; $app.Shutdown() })

    $script:NotifyIcon.add_MouseClick({
        param($sender, $event)
        if ($event.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
            Show-FlyoutWindow -Toggle
        }
    })

    $fastTimer = New-Object System.Windows.Threading.DispatcherTimer
    $fastTimer.Interval = [TimeSpan]::FromMilliseconds(500)
    $script:TickCounter = 0
    $fastTimer.add_Tick({
        Poll-AsyncResult
        if ($showEvent.WaitOne(0)) {
            if ($script:PillEnabled) {
                Show-PillWindow -InitialCollapsed ($script:PillAutoHide -and $script:PillDockEdge -ne 'none')
            }
            Show-FlyoutWindow
        }
        $script:TickCounter++
        if ($script:TickCounter % 2 -eq 0) {
            $beforeCountdown = $script:LastWpfBoundaryKey
            Update-WpfCountdowns $script:FlyoutWin $script:LatestStatus
            if ($beforeCountdown -ne $script:LastWpfBoundaryKey -and -not $script:IsOffline) {
                Update-TraySummary $script:LatestStatus
            }
            Update-IslandNotice $script:LatestStatus ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())
        }
    })
    $fastTimer.Start()

    $pollTimer = New-Object System.Windows.Threading.DispatcherTimer
    $pollTimer.Interval = [TimeSpan]::FromSeconds(60)
    $pollTimer.add_Tick({ Start-AsyncStatusFetch -ForceRefresh $false })
    $pollTimer.Start()

    Start-AsyncStatusFetch -ForceRefresh $false
    if ($OpenWindow) {
        Show-FlyoutWindow
    }

    [void]$app.Run()
} catch {
    Write-TrayLog ("Fatal tray error: " + $_.Exception.ToString())
} finally {
    $script:IsExiting = $true
    Unregister-GlobalHotkey
    if ($script:HotkeySource -and $script:HotkeyHook) {
        try { $script:HotkeySource.RemoveHook($script:HotkeyHook) } catch { }
    }
    Stop-IsolatedServer
    Stop-PillHideTimer
    if ($script:PillHoverOpenTimer) { $script:PillHoverOpenTimer.Stop() }
    if ($script:PillHoverCloseTimer) { $script:PillHoverCloseTimer.Stop() }
    if ($fastTimer) { $fastTimer.Stop() }
    if ($pollTimer) { $pollTimer.Stop() }
    if ($script:HttpClient) { $script:HttpClient.Dispose() }
    if ($script:FlyoutWin) { $script:FlyoutWin.Close() }
    if ($script:PillWin) { $script:PillWin.Close() }
    if ($script:NotifyIcon) {
        $script:NotifyIcon.Visible = $false
        $script:NotifyIcon.Dispose()
    }
    if ($trayMenu) { $trayMenu.Dispose() }
    foreach ($icon in $script:Icons.Values) { $icon.Dispose() }
    if ($showEvent) { $showEvent.Dispose() }
    try { $mutex.ReleaseMutex() } catch { }
    $mutex.Dispose()
}
