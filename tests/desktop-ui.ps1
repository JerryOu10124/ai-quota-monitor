# Run with Windows PowerShell -STA. Synthetic data only, no tray, network or settings writes.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, System.Windows.Forms, System.Drawing
$root = Split-Path $PSScriptRoot
. (Join-Path $root 'wpf-ui.ps1')

# Load just the timer callbacks without running tray.ps1's startup sequence.
$errors = $null
$tree = [Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'tray.ps1'), [ref]$null, [ref]$errors)
if ($errors) { throw $errors[0] }
$callbacks = 'Update-IslandNotice','Close-IslandNotice','Request-PillAutoCollapse','Stop-PillHideTimer','Send-ResetCardNotices'
foreach ($fn in $tree.EndBlock.Statements) {
    if ($fn -is [Management.Automation.Language.FunctionDefinitionAst] -and $fn.Name -in $callbacks) {
        . ([scriptblock]::Create($fn.Extent.Text))
    }
}

function Assert-Desktop($condition, $message) {
    if (-not $condition) { throw $message }
}

$now = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
$script:messages = @()
function Show-TrayNotice($key, $message) { $script:messages += $message }
$state = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString() + '.tmp')
try {
    foreach ($left in 604800001,604800000,86400000,3600000,0) {
        1..2 | ForEach-Object { Send-ResetCardNotices @($now) ($now-$left) $state }
    }
    Assert-Desktop ($messages.Count -eq 3 -and $messages[0] -match '1 周' -and $messages[1] -match '1 天' -and $messages[2] -match '1 小时') 'Incorrect card alerts'
    Remove-Item -LiteralPath $state
    $script:messages = @()
    Send-ResetCardNotices $null ($now-1800000) $state
    Send-ResetCardNotices @() ($now-1800000) $state
    Assert-Desktop ($messages.Count -eq 0 -and -not (Test-Path -LiteralPath $state)) 'Unknown or empty reset cards should not write notice state'
    1..2 | ForEach-Object { Send-ResetCardNotices @($now, $now) ($now-1800000) $state }
    $sent = @(Get-Content -LiteralPath $state)
    Assert-Desktop ($messages.Count -eq 1 -and $sent.Count -eq 2) 'Same-expiry reset cards should each have a persisted notice'
    Assert-Desktop (@($sent | Where-Object { $_ -notmatch '/[12]/1 小时$' }).Count -eq 0) 'Late refresh must skip missed reset-card alerts'
} finally { if (Test-Path $state) { Remove-Item -LiteralPath $state } }
$short = @{
    remainingPercent = 92
    resetsAt = $now + 17640000
    pacing = @{status='warn'; burnRatePctPerHour=98; etaMs=$now+3360000; willExhaustBeforeReset=$true}
}
$snapshot = @{
    config = @{}
    codex = @{status='ok'; primary=$short; secondary=@{remainingPercent=81; resetsAt=$now+468000000}}
    antigravity = @{status='ok'; weekly=@{quotaSource='tokens'; netTokens=30240000}}
    deepseek = @{status='ok'; balances=@(@{currency='CNY'; totalBalance=48.94; toppedUpBalance=48.94})}
}
$script:FlyoutWin = New-FlyoutWindow
$script:PillWin = New-PillWindow
$script:PillDockEdge = 'none'
$script:PillAnchor = [double]::NaN
$script:IslandSeen = @{}
try {
    $PillWin.Opacity = 0
    $PillWin.ShowActivated = $false
    $PillWin.Show()
    $snapshot.codex.resetCardExpiries = @(($now+3600000),($now+7200000))
    Update-WpfViews $FlyoutWin $PillWin $snapshot $now
    Assert-Desktop ($FlyoutWin.FindName('CxResetCards').Text -match '2 张.*\d\d:\d\d、.*\d\d:\d\d') 'Missing card dates'
    $snapshot.codex.resetCardExpiries = @()
    Update-WpfViews $FlyoutWin $PillWin $snapshot $now
    Assert-Desktop ($FlyoutWin.FindName('CxResetCards').Text -eq '暂无可用重置卡') 'Missing empty card state'
    $snapshot.codex.Remove('resetCardExpiries')
    Update-WpfViews $FlyoutWin $PillWin $snapshot $now
    Assert-Desktop ($FlyoutWin.FindName('CxResetCards').Text -match '待同步') 'Missing unknown card state'
    foreach ($window in $FlyoutWin, $PillWin) {
        $brush = $window.FindName('PanelFrame').Background
        $colors = if ($brush -is [Windows.Media.SolidColorBrush]) { $brush.Color } else { $brush.GradientStops.Color }
        Assert-Desktop ($brush.Opacity -eq 1 -and ($colors.A | Measure-Object -Minimum).Minimum -eq 255) 'Desktop visible through the panel'
    }
    Set-PillHoverState $PillWin $true
    Set-PillHoverState $PillWin $false
    Assert-Desktop ($PillWin.FindName('PillCard').Opacity -eq 1) 'Pill became translucent after hover'
    Assert-Desktop ($PillWin.FindName('PillCxVal').Text -eq '81%') 'Wrong limiting window'
    $PillWin.UpdateLayout()
    foreach ($id in 'Cx','Ag') {
        $hit = $PillWin.FindName("Pill${id}Hit")
        foreach ($y in 3,13,23) {
            $point = $hit.TranslatePoint([Windows.Point]::new(13,$y), $PillWin)
            Assert-Desktop ($PillWin.InputHitTest($point) -eq $hit) "Split $id hover area at y=$y"
        }
    }
    Assert-Desktop ($PillWin.FindName('PillCxHit').ToolTip -eq "5 小时限额 · 剩余 92%`n每周限额 · 剩余 81%") 'Codex should show both limits together'
    Assert-Desktop ($PillWin.FindName('PillAgVal').Text -eq '--') 'Missing official percentage became zero'
    Assert-Desktop ($FlyoutWin.FindName('AgWkLabel').Text -match 'Token') 'Missing token unit'
    Assert-Desktop ($FlyoutWin.FindName('AgWkPending').Visibility -eq 'Visible') 'Missing token fallback notice'
    Assert-Desktop ($FlyoutWin.FindName('AgWkFillCol').Width.Value -eq 0) 'Token count shown as quota'
    Assert-Desktop ($FlyoutWin.FindName('DsToppedFillCol').Width.Value -eq 100) 'Incorrect topped-up share'
    $mixed = $snapshot.Clone()
    $mixed.antigravity = @{status='ok'; weekly=@{quotaSource='official';remainingPercent=62;resetsAt=$now+3600000}}
    $mixed.deepseek = @{status='ok';balances=@(@{currency='CNY';totalBalance=20;toppedUpBalance=15;grantedBalance=5})}
    Update-WpfViews $FlyoutWin $PillWin $mixed $now
    Assert-Desktop ($PillWin.FindName('PillAgHit').ToolTip -eq "5 小时限额 · 暂无数据`n每周限额 · 剩余 62%") 'Missing Antigravity window should retain weekly quota'
    $both = $mixed.Clone()
    $both.antigravity = $mixed.antigravity.Clone()
    $both.antigravity.fiveHour = @{quotaSource='official';remainingPercent=0;resetsAt=$now+3600000}
    Update-WpfViews $FlyoutWin $PillWin $both $now
    Assert-Desktop ($PillWin.FindName('PillAgHit').ToolTip -eq "5 小时限额 · 剩余 0%`n每周限额 · 剩余 62%") 'Antigravity should show both limits together'
    Update-WpfViews $FlyoutWin $PillWin $mixed $now
    foreach ($id in 'Cx','Ag','Ds') {
        $logo = $PillWin.FindName("Pill${id}Icon").Child.Children[0].Fill
        $arc = if ($id -eq 'Ds') { 'PillDsArc' } else { "Pill${id}WkArc" }
        Assert-Desktop ($logo.GradientStops[-1].Color.ToString() -eq ('#FF' + $ProviderColors[$id].Brand.Substring(1))) "Wrong $id icon"
        Assert-Desktop ($PillWin.FindName($arc).Stroke.Color.ToString() -eq ('#FF' + $ProviderColors[$id].Mark.Substring(1))) "Wrong $id arc"
    }
    Assert-Desktop ($PillWin.FindName('PillCxVal').Foreground.Color.ToString() -eq '#FFBFB2FF') 'Wrong Codex value color'
    Assert-Desktop ($FlyoutWin.FindName('AgWkPending').Visibility -eq 'Collapsed' -and $FlyoutWin.FindName('AgWkFillCol').Width.Value -eq 62) 'Official quota did not replace token fallback'
    Assert-Desktop ($FlyoutWin.FindName('DsGrantedFillCol').Width.Value -eq 25) 'Incorrect granted share'
    $tpExhausted = $snapshot.Clone()
    $tpExhausted.codex = @{ status='ok'; primary=@{remainingPercent=40; resetsAt=$now+3600000}; secondary=@{remainingPercent=50; resetsAt=$now+86400000} }
    $tpExhausted.antigravity = @{
        status='ok'
        fiveHour=@{quotaSource='tokens'; netTokens=1000}
        weekly=@{quotaSource='tokens'; netTokens=2000}
        thirdParty=@{
            fiveHour=@{remainingPercent=0; resetsAt=$now+3600000; pacing=@{status='exhausted'}}
            weekly=@{remainingPercent=95; resetsAt=$now+86400000}
        }
    }
    Update-WpfViews $FlyoutWin $PillWin $tpExhausted $now
    Assert-Desktop ($FlyoutWin.FindName('DispatchRecText').Text -eq 'Codex') 'Exhausted 3P 5h must not be recommended over healthy Codex'
    $mixed.deepseek = @{status='unconfigured'}
    Update-WpfViews $FlyoutWin $PillWin $mixed $now
    Assert-Desktop ($FlyoutWin.FindName('DsBreakdown').Visibility -eq 'Collapsed') 'Stale balance breakdown'
    Update-WpfViews $FlyoutWin $PillWin $snapshot $now
    Assert-Desktop ($FlyoutWin.FindName('AgDetails').Visibility -eq 'Collapsed') 'Expected compact view'
    $usage = @{ tokens=1200; input=1100; cached=800; output=100; costUsd=2.5; roiMultiple=1.5; model='test'; label='12/12' }
    $usage.cacheHitRatePct = 72.727
    $agUse = $usage.Clone()
    $agUse.costUsd = 7.5
    $snapshot.antigravity.billing = @{today=$agUse; week=$agUse; month=$agUse; models=@($agUse) * 6; monthlyUsd=20}
    $snapshot.codex.billing = @{today=$usage; week=$usage; month=$usage; comparison=$usage; models=@($usage); daily=@($usage); monthlyUsd=20}
    Update-WpfViews $FlyoutWin $PillWin $snapshot $now
    Set-FlyoutActiveTab $FlyoutWin billing
    foreach ($id in 'Ag','Ds','Overview','Codex') {
        $FlyoutWin.FindName('BillTab' + $id).RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        $page = if ($id -in 'Ag','Codex') { 'Provider' } else { $id }
        if ($id -eq 'Ag') {
            Assert-Desktop ($FlyoutWin.FindName('BillCost').Text -eq '$7.50') 'Wrong Antigravity cost'
            Assert-Desktop ($FlyoutWin.FindName('BillModels').Children.Count -eq 5) 'Expected only top five'
        }
        Assert-Desktop ($FlyoutWin.FindName('BillPage' + $page).Visibility -eq 'Visible') 'Billing navigation failed'
    }
    Assert-Desktop ($FlyoutWin.FindName('BillCost').Text -eq '$2.50') 'Wrong Codex cost'
    Assert-Desktop ($FlyoutWin.FindName('BillModels').Children.Count -eq 1) 'Missing model row'
    Set-FlyoutActiveTab $FlyoutWin monitor
    Set-QuotaDetails $FlyoutWin Ag
    Set-TrendsSelectedPool $FlyoutWin $FlyoutWin.FindName('Cx5hAlertWrap').Tag
    Set-FlyoutActiveTab $FlyoutWin trends
    Assert-Desktop ($FlyoutWin.Tag.ActivePool -eq 'codex-5h') 'Wrong trend'
    Set-FlyoutActiveTab $FlyoutWin monitor
    Update-WpfViews $FlyoutWin $PillWin $snapshot $now
    Assert-Desktop ($FlyoutWin.FindName('AgDetails').Visibility -eq 'Visible') 'Lost expansion after refresh'

    Update-IslandNotice $snapshot $now
    Assert-Desktop ($script:IslandUntil -eq $now+5000) 'No initial alert'
    $short.pacing.etaMs -= 60000
    Update-IslandNotice $snapshot ($now+3000)
    Assert-Desktop ($script:IslandUntil -eq $now+5000) 'Refresh restarted the timer'
    Update-IslandNotice $snapshot ($now+5000)
    Assert-Desktop (-not $PillWin.FindName('IslandNotice').IsVisible) 'Alert did not collapse'
    Assert-Desktop $PillWin.FindName('RiskCx').IsVisible 'Missing persistent marker'
    $short.pacing.etaMs = $now + 900000
    Update-IslandNotice $snapshot ($now+7000)
    Assert-Desktop ($script:IslandUntil -eq $now+12000) 'Missing escalation'
    Update-IslandNotice $snapshot ($now+910000)
    Assert-Desktop ($PillWin.FindName('PillLedCx').Background.Color.ToString() -eq '#FF9987EF') 'Alert did not restore Codex LED'
    Assert-Desktop (-not $PillWin.FindName('RiskCx').IsVisible) 'Stale prediction'
    $snapshot.deepseek.balances[0].totalBalance = 4
    Update-IslandNotice $snapshot ($now+911000)
    Assert-Desktop $PillWin.FindName('RiskDs').IsVisible 'Missing balance warning'
    Update-WpfOffline $FlyoutWin $PillWin
    foreach ($id in 'Cx','Ag') {
        Assert-Desktop ($PillWin.FindName("Pill${id}Hit").ToolTip -eq '离线') "Stale $id tooltip after disconnect"
    }
    Assert-Desktop (-not $PillWin.FindName('IslandNotice').IsVisible) 'Offline alert still visible'
    'Desktop UI checks passed'
} finally {
    $PillWin.Close()
    $FlyoutWin.Close()
}
