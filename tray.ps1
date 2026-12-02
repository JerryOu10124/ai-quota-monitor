param([switch]$OpenWindow, [switch]$RestoreDefaultTerminal)

$ErrorActionPreference = 'Stop'

$script:LogPath = Join-Path $PSScriptRoot 'tray.log'
function Write-TrayLog([string]$Msg) {
    try {
        $line = "[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Msg
        Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8
    } catch { }
}

$script:ConHostGuid = '{B23D10C0-E52E-411E-9D5B-C09FDF709C7D}'
$script:DelegationNames = @('DelegationConsole', 'DelegationTerminal')

function Get-ConsoleDelegationState([string]$SubKeyPath = 'Console\%%Startup') {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($SubKeyPath, $false)
    $values = @{}
    $isConHost = $true
    try {
        $names = if ($key) { $key.GetValueNames() }
        foreach ($name in $script:DelegationNames) {
            $entry = @{ Exists = [bool]($names -contains $name); Kind = $null; Value = $null }
            if ($entry.Exists) {
                $entry.Kind = $key.GetValueKind($name).ToString()
                $entry.Value = $key.GetValue($name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            }
            if (-not $entry.Exists -or $entry.Kind -ne 'String' -or $entry.Value -ine $script:ConHostGuid) {
                $isConHost = $false
            }
            $values[$name] = $entry
        }
    } finally {
        if ($key) { $key.Dispose() }
    }
    return @{ IsConHost = $isConHost; Values = $values }
}

function Test-ConsolePolicyConflict {
    foreach ($hive in @([Microsoft.Win32.Registry]::LocalMachine, [Microsoft.Win32.Registry]::CurrentUser)) {
        foreach ($path in @('SOFTWARE\Policies\Microsoft\Windows\Console',
                            'SOFTWARE\Policies\Microsoft\Windows\Console\%%Startup')) {
            $key = $hive.OpenSubKey($path, $false)
            if (-not $key) { continue }
            try {
                $names = $key.GetValueNames()
                foreach ($name in $script:DelegationNames) {
                    if ($names -notcontains $name) { continue }
                    $kind = $key.GetValueKind($name).ToString()
                    $value = $key.GetValue($name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                    if ($kind -ne 'String' -or $value -isnot [string] -or $value -ine $script:ConHostGuid) {
                        return @{ HasConflict = $true; Reason = "$($key.Name)\$name selects another default terminal." }
                    }
                }
            } finally {
                $key.Dispose()
            }
        }
    }
    return @{ HasConflict = $false; Reason = '' }
}

function Write-AtomicConsoleJson($Value, [string]$Path, [switch]$Replace) {
    $temporary = '{0}.{1}.{2}.tmp' -f $Path, $PID, [Guid]::NewGuid().ToString('N')
    $bytes = [System.Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $Value -Depth 100))
    try {
        $stream = [System.IO.File]::Open($temporary, [System.IO.FileMode]::CreateNew,
            [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        try { $stream.Write($bytes, 0, $bytes.Length) }
        finally { $stream.Dispose() }

        if ($Replace) {
            [System.IO.File]::Replace($temporary, $Path, [NullString]::Value)
        } else {
            [System.IO.File]::Move($temporary, $Path)
        }
    } catch {
        if ([System.IO.File]::Exists($temporary)) {
            [System.IO.File]::Delete($temporary)
        }
        throw
    }
}

function Read-ConsoleDelegationBackup([string]$BackupPath, [switch]$SkipMachineCheck) {
    if (-not [System.IO.File]::Exists($BackupPath)) { throw 'Console delegation backup is missing.' }
    $backup = [System.IO.File]::ReadAllText($BackupPath) | ConvertFrom-Json
    $savedAt = [DateTimeOffset]::MinValue
    if ($backup.version -ne 1 -or [string]::IsNullOrWhiteSpace($backup.machine) -or
        [string]::IsNullOrWhiteSpace($backup.sid) -or
        -not [DateTimeOffset]::TryParse([string]$backup.savedAt, [ref]$savedAt)) {
        throw 'Console delegation backup metadata is invalid.'
    }
    if (-not $SkipMachineCheck -and ($backup.machine -ine $env:COMPUTERNAME -or
            $backup.sid -ne [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value)) {
        throw 'Console delegation backup belongs to a different machine or Windows user.'
    }
    foreach ($name in $script:DelegationNames) {
        $entry = $backup.values.$name
        if ($entry.Exists -isnot [bool] -or -not $entry.PSObject.Properties['Value']) {
            throw "Console delegation backup entry for $name is invalid."
        }
        if (-not $entry.Exists) { continue }
        $value = $entry.Value
        switch ($entry.Kind) {
            { $_ -in 'String', 'ExpandString' } { $valid = $value -is [string] }
            { $_ -in 'DWord', 'QWord' } {
                $valid = ($value -is [int] -or $value -is [long]) -and
                    ($entry.Kind -eq 'QWord' -or ($value -ge [int]::MinValue -and $value -le [int]::MaxValue))
                if ($valid -and $entry.Kind -eq 'QWord') { $entry.Value = [long]$value }
            }
            { $_ -in 'Binary', 'None' } {
                $valid = $value -is [array] -and @($value | Where-Object {
                    $_ -isnot [int] -or $_ -lt 0 -or $_ -gt 255
                }).Count -eq 0
                if ($valid) { $entry.Value = [byte[]]$value }
            }
            'MultiString' {
                $valid = $value -is [array] -and @($value | Where-Object { $_ -isnot [string] }).Count -eq 0
                if ($valid) { $entry.Value = [string[]]$value }
            }
            default { $valid = $false }
        }
        if (-not $valid) { throw "Console delegation backup value for $name is invalid." }
    }
    return $backup
}

function Set-ConsoleDelegationValue($Key, [string]$Name, $Entry) {
    if ($Entry.Exists) {
        $Key.SetValue($Name, $Entry.Value, [Microsoft.Win32.RegistryValueKind]$Entry.Kind)
    } else {
        $Key.DeleteValue($Name, $false)
    }
}

function Ensure-ConHostDelegation {
    param(
        [bool]$Enabled = $true,
        [string]$SubKeyPath = 'Console\%%Startup',
        [string]$BackupPath = (Join-Path $PSScriptRoot 'data\console-delegation-backup.json'),
        [switch]$SkipPolicyCheck
    )
    try {
        if (-not $SkipPolicyCheck) {
            $policy = Test-ConsolePolicyConflict
            if ($policy.HasConflict) {
                Write-TrayLog $policy.Reason
                return @{ Ok = $false; Changed = $false; Status = 'policy_conflict'; Error = $policy.Reason }
            }
        }
        $state = Get-ConsoleDelegationState $SubKeyPath
    } catch {
        return @{ Ok = $false; Changed = $false; Status = 'read_failed'; Error = $_.Exception.Message }
    }

    if ($state.IsConHost) { return @{ Ok = $true; Changed = $false; Status = 'already_conhost' } }
    if (-not $Enabled) {
        Write-TrayLog 'Automatic Windows Console Host configuration is disabled.'
        return @{ Ok = $false; Changed = $false; Status = 'disabled' }
    }

    try {
        if (-not [System.IO.File]::Exists($BackupPath)) {
            [void][System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($BackupPath)))
            Write-AtomicConsoleJson @{
                version = 1
                machine = $env:COMPUTERNAME
                sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
                savedAt = [DateTimeOffset]::UtcNow.ToString('o')
                values = $state.Values
            } $BackupPath
        }
        $null = Read-ConsoleDelegationBackup $BackupPath
    } catch {
        return @{ Ok = $false; Changed = $false; Status = 'backup_failed'; Error = $_.Exception.Message }
    }

    try {
        $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($SubKeyPath)
        try {
            $key.SetValue('DelegationConsole', $script:ConHostGuid, [Microsoft.Win32.RegistryValueKind]::String)
            try {
                $key.SetValue('DelegationTerminal', $script:ConHostGuid, [Microsoft.Win32.RegistryValueKind]::String)
            } catch {
                try { Set-ConsoleDelegationValue $key 'DelegationConsole' $state.Values.DelegationConsole }
                catch { Write-TrayLog ("Console delegation rollback failed: " + $_.Exception.Message) }
                throw
            }
        } finally {
            $key.Dispose()
        }
    } catch {
        Write-TrayLog ("Console delegation write failed: " + $_.Exception.Message)
        return @{ Ok = $false; Changed = $false; Status = 'write_failed'; Error = $_.Exception.Message }
    }

    try {
        if ((Get-ConsoleDelegationState $SubKeyPath).IsConHost) {
            return @{ Ok = $true; Changed = $true; Status = 'configured' }
        }
        throw 'The registry did not return both Windows Console Host values after writing.'
    } catch {
        Write-TrayLog ("Console delegation verification failed: " + $_.Exception.Message)
        return @{ Ok = $false; Changed = $false; Status = 'verify_failed'; Error = $_.Exception.Message }
    }
}

function Get-TrayStartupConfig([string]$RootDir = $PSScriptRoot) {
    $cfgPort = 18765
    $portRead = $false
    $cfgAutoConHost = $true
    foreach ($name in 'config.json', 'config.example.json') {
        $file = Join-Path $RootDir $name
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { continue }
        try {
            $settings = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
            $value = $settings.port
            if (-not $portRead -and ($value -is [int] -or $value -is [long] -or $value -is [double]) -and
                $value -ge 1 -and $value -le 65535 -and $value -eq [Math]::Truncate($value)) {
                $cfgPort = [int]$value
            }
            if ($settings.PSObject.Properties['autoConfigureConHost']) {
                if ($settings.autoConfigureConHost -is [bool]) { $cfgAutoConHost = $settings.autoConfigureConHost }
                break
            }
        } catch { }
        $portRead = $true
    }
    return @{ Port = $cfgPort; AutoConfigureConHost = $cfgAutoConHost; BaseUrl = "http://127.0.0.1:$cfgPort" }
}

function Disable-AutoConHostConfig {
    param(
        [string]$ConfigPath = (Join-Path $PSScriptRoot 'config.json'),
        [string]$BaseUrl = '',
        [string]$ExpectedRoot = $PSScriptRoot,
        [switch]$SkipLiveServer
    )
    if (-not $SkipLiveServer -and -not [string]::IsNullOrWhiteSpace($BaseUrl)) {
        $health = $null
        try {
            $health = Invoke-RestMethod -Uri "$BaseUrl/api/health" -TimeoutSec 1 -MaximumRedirection 0
        } catch {
            $health = $null
        }
        $matchesApp = $health -and ($health.ok -is [bool]) -and $health.ok -and
            ($health.app -is [string]) -and ($health.app -ceq 'ai-quota-monitor') -and
            ($health.appRoot -is [string]) -and [string]::Equals($health.appRoot, $ExpectedRoot, [StringComparison]::OrdinalIgnoreCase)
        if ($matchesApp) {
            try {
                $resp = Invoke-RestMethod -Method Post -Uri "$BaseUrl/api/config" `
                    -ContentType 'application/json; charset=utf-8' `
                    -Body '{"autoConfigureConHost":false}' `
                    -TimeoutSec 3 -MaximumRedirection 0
                if (-not $resp -or -not $resp.config -or $resp.config.autoConfigureConHost -ne $false) {
                    throw 'Running server did not confirm autoConfigureConHost=false.'
                }
                return
            } catch {
                throw ("Failed to persist autoConfigureConHost=false through running server: " + $_.Exception.Message)
            }
        }
    }

    [void][System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($ConfigPath)))
    if ([System.IO.File]::Exists($ConfigPath)) {
        try {
            $settings = [System.IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json
            if ($settings -isnot [pscustomobject]) { throw 'Expected a JSON object.' }
            $settings | Add-Member -NotePropertyName autoConfigureConHost -NotePropertyValue $false -Force
            Write-AtomicConsoleJson $settings $ConfigPath -Replace
        } catch {
            throw 'Unable to disable automatic Windows Console Host configuration in config.json.'
        }
    } else {
        Write-AtomicConsoleJson @{ autoConfigureConHost = $false } $ConfigPath
    }
}

function Restore-ConHostDelegation {
    param(
        [string]$SubKeyPath = 'Console\%%Startup',
        [string]$BackupPath = (Join-Path $PSScriptRoot 'data\console-delegation-backup.json'),
        [string]$ConfigPath = (Join-Path $PSScriptRoot 'config.json'),
        [string]$BaseUrl = '',
        [string]$ExpectedRoot = $PSScriptRoot,
        [switch]$SkipLiveServer,
        [switch]$SkipMachineCheck
    )
    $changed = $false
    $conflicts = @()
    try {
        $backup = Read-ConsoleDelegationBackup $BackupPath -SkipMachineCheck:$SkipMachineCheck
        $state = Get-ConsoleDelegationState $SubKeyPath
        Disable-AutoConHostConfig -ConfigPath $ConfigPath -BaseUrl $BaseUrl -ExpectedRoot $ExpectedRoot -SkipLiveServer:$SkipLiveServer
        $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($SubKeyPath, $true)
        try {
            foreach ($name in $script:DelegationNames) {
                $entry = $state.Values[$name]
                if (-not $key -or $entry.Kind -ne 'String' -or $entry.Value -ine $script:ConHostGuid) {
                    $conflicts += $name
                    Write-TrayLog "Console delegation restore conflict: $name no longer selects Windows Console Host."
                    continue
                }
                Set-ConsoleDelegationValue $key $name $backup.values.$name
                $changed = $true
            }
        } finally {
            if ($key) { $key.Dispose() }
        }
        $status = if ($conflicts.Count) { 'conflict' } else { 'restored' }
        return @{ Ok = $true; Changed = $changed; Status = $status; Conflicts = $conflicts }
    } catch {
        return @{ Ok = $false; Changed = $changed; Status = 'restore_failed'; Error = $_.Exception.Message }
    }
}

$script:StartupConfig = Get-TrayStartupConfig

if ($RestoreDefaultTerminal) {
    $result = Restore-ConHostDelegation -BaseUrl $script:StartupConfig.BaseUrl | ConvertTo-Json -Compress
    Write-TrayLog "Console delegation restore: $result"
    Write-Output $result
    return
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

    static IntPtr BuildEnvironment(string token, bool conHostVerified) {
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
        entries["AI_QUOTA_CONHOST_VERIFIED"] = conHostVerified ? "1" : "0";
        var block = new StringBuilder();
        foreach (var entry in entries) block.Append(entry.Key).Append('=').Append(entry.Value).Append('\0');
        return Marshal.StringToHGlobalUni(block.ToString());
    }

    public static LaunchResult Start(string nodePath, string workDir, string token, bool conHostVerified) {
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

                environment = BuildEnvironment(token, conHostVerified);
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

$port = $script:StartupConfig.Port
$autoConfigureConHost = $script:StartupConfig.AutoConfigureConHost
$baseUrl = $script:StartupConfig.BaseUrl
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
                @{ Start = -134; Sweep = 88; C1 = '#34D399'; C2 = '#10B981'; Angle = 0 },
                @{ Start = -14;  Sweep = 88; C1 = '#38BDF8'; C2 = '#0284C7'; Angle = 120 },
                @{ Start = 106;  Sweep = 88; C1 = '#C084FC'; C2 = '#7C3AED'; Angle = 240 }
            )
            Star1 = '#FFFFFF'; Star2 = '#BAE6FD'; Halo = '#38BDF8'; HaloAlpha = 36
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

function Show-TrayNotice([string]$Source, [string]$Message, [int]$Severity = 1) {
    $now = [DateTime]::UtcNow
    if ($script:LastNotice.ContainsKey($Source)) {
        $prev = $script:LastNotice[$Source]
        $prevAt = if ($prev -is [hashtable]) { $prev.At } else { $prev }
        $prevSev = if ($prev -is [hashtable]) { [int]$prev.Severity } else { 1 }
        if (($now - $prevAt).TotalMinutes -lt 30 -and $Severity -le $prevSev) { return }
    }
    $script:NotifyIcon.ShowBalloonTip(5000, 'AI Quota Monitor', $Message, [System.Windows.Forms.ToolTipIcon]::Warning)
    $script:LastNotice[$Source] = @{ At = $now; Severity = $Severity }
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
        foreach ($item in @(@{ k = '5h'; w = $cx.primary; thr = 1.0 }, @{ k = 'W'; w = $cx.secondary; thr = 12.0 })) {
            $w = $item.w
            if ($null -eq $w -or $null -eq $w.remainingPercent) { continue }
            $hasReset = Test-ValidTimestamp $w.resetsAt
            $expired = $hasReset -and ($nowMs -ge [double]$w.resetsAt)
            $rem = if ($expired) { 100 } else { [math]::Round([double]$w.remainingPercent) }
            $cxParts += ("{0}:{1}%" -f $item.k, $rem)
            if (-not $expired) {
                if ($rem -le 10) {
                    $color = 'red'
                    . $setNotice 'codex' 2 0 "ChatGPT $($item.k) 剩余额度较低 (${rem}%)"
                } elseif ($rem -le $warn) {
                    if ($color -eq 'green') { $color = 'amber' }
                    . $setNotice 'codex' 1 9e18 "ChatGPT $($item.k) 剩余额度较低 (${rem}%)"
                }
                . $evalPacing 'codex' ("ChatGPT $($item.k)") $w $item.thr
            }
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
        foreach ($item in @(@{ k = '5h'; lbl = 'Antigravity 5h'; w = $ag.fiveHour; thr = 1.0 }, @{ k = 'W'; lbl = 'Antigravity 周'; w = $ag.weekly; thr = 12.0 })) {
            $w = $item.w
            if (-not $w) { continue }
            if ($null -ne $w.remainingPercent) {
                $rem = [math]::Round([double]$w.remainingPercent)
                $agParts += ("{0}:{1}%" -f $item.k, $rem)
                $winUsable = ($w.quotaSource -eq 'official' -or $w.quotaSource -eq 'cap') -and -not $w.isExpired -and (-not (Test-ValidTimestamp $w.resetsAt) -or $nowMs -lt [double]$w.resetsAt)
                if ($winUsable) {
                    if ($rem -le 10) {
                        $color = 'red'
                        . $setNotice 'antigravity' 2 0 "$($item.lbl) 剩余额度较低 (${rem}%)"
                    } elseif ($rem -le $warn) {
                        if ($color -eq 'green') { $color = 'amber' }
                        . $setNotice 'antigravity' 1 9e18 "$($item.lbl) 剩余额度较低 (${rem}%)"
                    }
                    . $evalPacing 'antigravity' $item.lbl $w $item.thr
                }
            } else {
                $agParts += ("{0}:{1}" -f $item.k, (Format-CompactTokens ([double]$w.netTokens)))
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
    foreach ($n in $notices.GetEnumerator()) { Show-TrayNotice $n.Key $n.Value.Message $n.Value.Severity }
}

$script:HttpClient = New-Object System.Net.Http.HttpClient
$script:HttpClient.Timeout = [TimeSpan]::FromSeconds(25)

function Start-AsyncStatusFetch([bool]$ForceRefresh) {
    if (-not $script:ServerVerified) { return }
    if ($script:ActiveHttpTask) {
        if ($ForceRefresh) { $script:PendingForceRefresh = $true }
        return
    }
    $req = $null
    try {
        $url = if ($ForceRefresh) { "$baseUrl/api/refresh" } else { "$baseUrl/api/status" }
        $method = if ($ForceRefresh) { [System.Net.Http.HttpMethod]::Post } else { [System.Net.Http.HttpMethod]::Get }
        $req = New-Object System.Net.Http.HttpRequestMessage($method, $url)
        if ($ForceRefresh) {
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

function Poll-AsyncResult {
    if (-not $script:ActiveHttpTask) { return }
    if (-not $script:ActiveHttpTask.IsCompleted) { return }
    $task = $script:ActiveHttpTask
    $req = $script:ActiveHttpReq
    $script:ActiveHttpTask = $null
    $script:ActiveHttpReq = $null
    $resp = $null
    try {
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
        $script:IsOffline = $false
        $script:LatestStatus = $st

        if ($st.config -and $st.config.refreshIntervalSec -and $pollTimer) {
            $sec = [math]::Max(15, [int]$st.config.refreshIntervalSec)
            if ($pollTimer.Interval.TotalSeconds -ne $sec) {
                $pollTimer.Interval = [TimeSpan]::FromSeconds($sec)
            }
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
                    if (Test-PointVisibleOnAnyScreen $px $py 342 65 $script:PillWin) {
                        $script:PillWin.Left = $px
                        $script:PillWin.Top = $py
                        if ($script:PillDockEdge -eq 'top') { $script:PillAnchor = $px + 171.0 }
                        elseif ($script:PillDockEdge -in @('left', 'right')) { $script:PillAnchor = $py + 28.5 }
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
    } catch {
        Write-TrayLog "Poll-AsyncResult failed: $($_.Exception.Message)"
        $script:IsOffline = $true
        Update-WpfOffline $script:FlyoutWin $script:PillWin
        Update-TraySummary $null
    } finally {
        if ($resp) { $resp.Dispose() }
        if ($req) { $req.Dispose() }
        if ($script:PendingForceRefresh) {
            $script:PendingForceRefresh = $false
            Start-AsyncStatusFetch -ForceRefresh $true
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

function Show-FlyoutWindow([switch]$Toggle) {
    if ($Toggle -and $script:FlyoutWin.IsVisible) {
        $script:FlyoutWin.Hide()
        return
    }
    if ($script:PillWin -and $script:PillWin.IsVisible -and $script:PillCollapsed) {
        Expand-PillIfDocked
    }
    $script:FlyoutWin.Topmost = $script:FlyoutPinned
    if (-not $script:FlyoutWin.IsVisible) {
        $script:FlyoutWin.Show()
    }
    $script:FlyoutWin.UpdateLayout()
    Position-FlyoutWindow $script:FlyoutWin $script:PillWin
    if ($script:IsOffline) { Update-WpfOffline $script:FlyoutWin $script:PillWin }
    elseif ($script:LatestStatus) { Update-WpfViews $script:FlyoutWin $script:PillWin $script:LatestStatus }
    $script:FlyoutWin.Activate() | Out-Null
    try {
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($script:FlyoutWin)).Handle
        if ($hwnd -ne [IntPtr]::Zero) { [void][QuotaTrayWin32]::SetForegroundWindow($hwnd) }
    } catch { }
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
            $script:PillWin.Left = [math]::Max($wa.Left + 12, $wa.Right - 356)
            $script:PillWin.Top  = [math]::Max($wa.Top + 12,  $wa.Bottom - 76)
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
            $nodePath = Find-Node
            $conHostRes = Ensure-ConHostDelegation -Enabled $autoConfigureConHost
            if (-not $conHostRes.Ok) {
                Write-TrayLog "Windows Console Host verification failed ($($conHostRes.Status)): $($conHostRes.Error)"
            }
            $script:IsolatedServer = [QuotaServerLauncher]::Start($nodePath, $PSScriptRoot, $script:InstanceToken, [bool]$conHostRes.Ok)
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

    $script:PillHideTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:PillHideTimer.Interval = [TimeSpan]::FromMilliseconds(450)
    $script:PillHideTimer.add_Tick({
        Stop-PillHideTimer
        if (-not $script:PillWin -or -not $script:PillWin.IsVisible) { return }
        if (-not $script:PillAutoHide -or $script:PillDockEdge -eq 'none' -or $script:IsDraggingPill) { return }
        if ($script:PillWin.IsMouseOver) { return }
        if ($script:FlyoutWin -and $script:FlyoutWin.IsVisible) { return }
        if ($script:PillWin.ContextMenu -and $script:PillWin.ContextMenu.IsOpen) { return }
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
            Request-PillAutoCollapse
        }
    })
    $script:PillWin.add_Closing({
        param($s, $e)
        if (-not $script:IsExiting) { $e.Cancel = $true; $s.Hide() }
    })
    $script:FlyoutWin.add_KeyDown({
        param($s, $e)
        if ($e.Key -eq [System.Windows.Input.Key]::Escape) { $script:FlyoutWin.Hide() }
    })
    $script:FlyoutWin.FindName('HeaderBar').add_MouseLeftButtonDown({
        param($s, $e)
        if ($e.ButtonState -eq [System.Windows.Input.MouseButtonState]::Pressed) {
            try { $script:FlyoutWin.DragMove() } catch { }
        }
    })
    $script:FlyoutWin.FindName('BtnRefresh').add_Click({
        $script:FlyoutWin.FindName('UpdatedText').Text = '正在同步...'
        Start-AsyncStatusFetch -ForceRefresh $true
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
            Start-AsyncStatusFetch -ForceRefresh $true
        }
    })

    $script:PillWin.add_MouseEnter({
        if ([System.Windows.Input.Mouse]::LeftButton -eq [System.Windows.Input.MouseButtonState]::Pressed) { return }
        Expand-PillIfDocked
    })
    $script:PillWin.add_MouseLeave({
        Request-PillAutoCollapse
    })

    $script:PillDownPos = $null
    $script:PillWin.add_MouseLeftButtonDown({
        param($s, $e)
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
            Update-WpfCountdowns $script:FlyoutWin $script:LatestStatus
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
    Stop-IsolatedServer
    Stop-PillHideTimer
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
