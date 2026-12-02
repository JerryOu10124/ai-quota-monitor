param(
  [string]$SettingsFile,
  [string]$WorkDir,
  [string]$CaptureFile,
  [string]$DllPath,
  [string]$SourceFile,
  [int]$TimeoutMs = 12000
)

$ErrorActionPreference = 'Stop'
$exe = (Get-Command agy.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (-not $exe) {
  foreach ($name in 'agy.exe', 'agy-real.exe') {
    $candidate = Join-Path $env:LOCALAPPDATA ('agy\bin\' + $name)
    if (Test-Path -LiteralPath $candidate -PathType Leaf) { $exe = $candidate; break }
  }
}
if (-not $exe) {
  $exe = (Get-Command agy-real.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
}
if (-not $exe) { Write-Output 'NO_EXE'; exit 0 }
$real = Join-Path (Split-Path $exe) 'agy-real.exe'
if (Test-Path -LiteralPath $real -PathType Leaf) { $exe = $real }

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
  $tmpName = 'agy-conpty-' + $PID + '.tmp.dll'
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
  Get-ChildItem -LiteralPath $dllDir -Filter 'agy-conpty-*.dll' -File -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -ne $DllPath -and $_.Name -notlike '*.tmp.dll' } |
    Remove-Item -Force -ErrorAction SilentlyContinue
  if (-not ([System.Management.Automation.PSTypeName]'AgyConPty').Type) {
    # The CLR can cache the failed load of the old file at this path.
    [void][System.Reflection.Assembly]::Load([System.IO.File]::ReadAllBytes($DllPath))
  }
}

$conHostStatus = 'read_failed'
try {
  $conHostRaw = & (Join-Path $PSScriptRoot 'check-conhost.ps1')
  $conHostParsed = $conHostRaw | ConvertFrom-Json
  if ($conHostParsed -and $conHostParsed.status -is [string]) {
    $conHostStatus = $conHostParsed.status
  }
} catch {
  $conHostStatus = 'read_failed'
}
if ($conHostStatus -eq 'policy_conflict') { Write-Output 'CONHOST_POLICY_CONFLICT'; exit 0 }
if ($conHostStatus -ne 'ok') { Write-Output 'CONHOST_REQUIRED'; exit 0 }

Write-Output ([AgyConPty]::RunCapture($exe, $SettingsFile, $WorkDir, $CaptureFile, $TimeoutMs))
