$ErrorActionPreference = 'Stop'

function Resolve-ConHostStatus {
  param(
    [object]$BuildNumber,
    [object]$Ubr,
    [ValidateSet('conhost', 'missing', 'other')][string]$StartupState,
    [ValidateSet('none', 'conflict')][string]$PolicyState
  )

  if ($PolicyState -eq 'conflict') { return 'policy_conflict' }
  if ($StartupState -eq 'conhost') { return 'ok' }
  if ($StartupState -eq 'other') { return 'not_conhost' }

  $build = 0
  if ($null -eq $BuildNumber -or -not [int]::TryParse([string]$BuildNumber, [ref]$build) -or $build -le 0) {
    return 'read_failed'
  }
  if ($build -lt 19044) { return 'ok' }
  if ($build -eq 19044 -or $build -eq 19045) {
    $ubrInt = -1
    if ($null -eq $Ubr -or -not [int]::TryParse([string]$Ubr, [ref]$ubrInt) -or $ubrInt -lt 0) {
      return 'read_failed'
    }
    if ($ubrInt -lt 2311) { return 'ok' }
  }
  return 'not_conhost'
}

if ($MyInvocation.InvocationName -ne '.') {
  $guid = '{B23D10C0-E52E-411E-9D5B-C09FDF709C7D}'
  $startupPath = 'Console\%%Startup'
  $policyBase = 'SOFTWARE\Policies\Microsoft\Windows\Console'
  $policyPaths = @($policyBase, ($policyBase + '\%%Startup'))
  $delegationNames = @('DelegationConsole', 'DelegationTerminal')

  try {
    $policyState = 'none'
    $startupState = 'missing'
    $buildNumber = $null
    $ubr = $null

    foreach ($hive in @([Microsoft.Win32.RegistryHive]::CurrentUser, [Microsoft.Win32.RegistryHive]::LocalMachine)) {
      $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey($hive, [Microsoft.Win32.RegistryView]::Registry64)
      try {
        foreach ($path in $policyPaths) {
          $key = $base.OpenSubKey($path, $false)
          if ($null -eq $key) { continue }
          try {
            $names = $key.GetValueNames()
            foreach ($name in $delegationNames) {
              if ($names -notcontains $name) { continue }
              if ($key.GetValueKind($name) -ne [Microsoft.Win32.RegistryValueKind]::String -or
                  $key.GetValue($name) -ine $guid) {
                $policyState = 'conflict'
                break
              }
            }
          } finally {
            $key.Dispose()
          }
          if ($policyState -eq 'conflict') { break }
        }
        if ($policyState -eq 'conflict') { break }

        if ($hive -eq [Microsoft.Win32.RegistryHive]::CurrentUser) {
          $key = $base.OpenSubKey($startupPath, $false)
          if ($null -ne $key) {
            try {
              $names = $key.GetValueNames()
              $presentCount = 0
              foreach ($name in $delegationNames) {
                if ($names -notcontains $name) { continue }
                if ($key.GetValueKind($name) -ne [Microsoft.Win32.RegistryValueKind]::String -or
                    $key.GetValue($name) -ine $guid) {
                  $startupState = 'other'
                  break
                }
                $presentCount++
              }
              if ($startupState -ne 'other' -and $presentCount -eq $delegationNames.Count) {
                $startupState = 'conhost'
              }
            } finally {
              $key.Dispose()
            }
          }
        } elseif ($startupState -eq 'missing') {
          $cvKey = $base.OpenSubKey('SOFTWARE\Microsoft\Windows NT\CurrentVersion', $false)
          if ($null -ne $cvKey) {
            try {
              $buildNumber = $cvKey.GetValue('CurrentBuildNumber', $null)
              $ubr = $cvKey.GetValue('UBR', $null)
            } finally {
              $cvKey.Dispose()
            }
          }
        }
      } finally {
        $base.Dispose()
      }
      if ($policyState -eq 'conflict') { break }
    }

    $status = Resolve-ConHostStatus -BuildNumber $buildNumber -Ubr $ubr -StartupState $startupState -PolicyState $policyState
  } catch {
    $status = 'read_failed'
  }

  @{ status = $status } | ConvertTo-Json -Compress
}
