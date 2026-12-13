param(
  [string]$ExePath,
  [string]$LogFile,
  [string]$WorkDir,
  [string]$StdoutFile,
  [string]$DllPath,
  [string]$SourceFile,
  [long]$DeadlineUtcMs,
  [int]$MaxStdoutBytes = 262144,
  [int]$MaxStderrBytes = 65536,
  [string]$CheckConHostScript = ""
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $ExePath -PathType Leaf)) { Write-Output 'NO_EXE'; exit 0 }
if (-not $CheckConHostScript) { $CheckConHostScript = Join-Path $PSScriptRoot 'check-conhost.ps1' }

$dllLoaded = $false
if (Test-Path -LiteralPath $DllPath -PathType Leaf) {
  try {
    Add-Type -LiteralPath $DllPath
    $dllLoaded = $true
  } catch {
    Remove-Item -LiteralPath $DllPath -Force
  }
}
if (-not $dllLoaded) {
  $dllDir = Split-Path -Parent $DllPath
  [void][System.IO.Directory]::CreateDirectory($dllDir)
  $tmpName = 'agy-job-' + $PID + '.tmp.dll'
  $tmpDll = Join-Path $dllDir $tmpName
  # PowerShell 5.1 treats absolute OutputAssembly paths as wildcard patterns.
  Push-Location -LiteralPath $dllDir
  try {
    $src = [System.IO.File]::ReadAllText($SourceFile)
    Add-Type -TypeDefinition $src -OutputAssembly $tmpName
    try {
      [System.IO.File]::Move($tmpDll, $DllPath)
    } catch {
      if (-not (Test-Path -LiteralPath $DllPath -PathType Leaf)) { throw }
    }
  } finally {
    Pop-Location
    Remove-Item -LiteralPath $tmpDll -Force -ErrorAction SilentlyContinue
  }
  $dllWrittenAt = (Get-Item -LiteralPath $DllPath).LastWriteTimeUtc
  Get-ChildItem -LiteralPath $dllDir -Filter 'agy-job-*.dll' -File -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -ne $DllPath -and $_.Name -notlike '*.tmp.dll' -and $_.LastWriteTimeUtc -lt $dllWrittenAt } |
    Remove-Item -Force -ErrorAction SilentlyContinue
  if (-not ([System.Management.Automation.PSTypeName]'AgyJobExec').Type) {
    # The CLR can cache the failed load of the old file at this path.
    [void][System.Reflection.Assembly]::Load([System.IO.File]::ReadAllBytes($DllPath))
  }
}

$conHostStatus = 'read_failed'
try {
  $LASTEXITCODE = 0
  $conHostRaw = & $CheckConHostScript
  if (-not $? -or $LASTEXITCODE -ne 0) { throw 'ConHost check failed' }
  $conHostParsed = $conHostRaw | ConvertFrom-Json
  if ($conHostParsed -and $conHostParsed.status -is [string]) {
    $conHostStatus = $conHostParsed.status
  }
} catch {
  $conHostStatus = 'read_failed'
}
if ($conHostStatus -eq 'policy_conflict') { Write-Output 'CONHOST_POLICY_CONFLICT'; exit 0 }
if ($conHostStatus -ne 'ok') { Write-Output 'CONHOST_REQUIRED'; exit 0 }

$remainingMs = $DeadlineUtcMs - [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() - 1500
if ($remainingMs -lt 2000) { Write-Output 'TIMEOUT'; exit 0 }

Write-Output ([AgyJobExec]::Run($ExePath, $LogFile, $WorkDir, $StdoutFile, [int]$remainingMs, $MaxStdoutBytes, $MaxStderrBytes))
