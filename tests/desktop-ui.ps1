# Run with Windows PowerShell -STA. Synthetic data only, no tray, network or settings writes.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, System.Windows.Forms, System.Drawing
$root = Split-Path $PSScriptRoot
. (Join-Path $root 'wpf-ui.ps1')

# Load just the timer callbacks without running tray.ps1's startup sequence.
$errors = $null
$tree = [Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'tray.ps1'), [ref]$null, [ref]$errors)
if ($errors) { throw $errors[0] }
$callbacks = 'Update-IslandNotice','Close-IslandNotice','Request-PillAutoCollapse','Stop-PillHideTimer','Send-ResetCardNotices','Format-QuotaSummary','Update-TraySummary','Update-WindowRecoveryAlert'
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
function Set-TrayState($color, $tip) { $script:trayTip = $tip }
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
    $usage = @{ tokens=1200; input=1100; cached=800; output=100; costUsd=287.33; roiMultiple=2.87; model='test'; label='12/12' }
    $usage.cacheHitRatePct = 72.727
    $agUse = $usage.Clone()
    $agUse.costUsd = 7.5
    $agUse.roiMultiple = 0.38
    $snapshot.antigravity.autoMonthly = $true
    $snapshot.antigravity.suggestedMonthlyUsd = 20
    $snapshot.codex.autoMonthly = $false
    $snapshot.antigravity.billing = @{today=$agUse; week=$agUse; month=$agUse; models=@($agUse) * 6; monthlyUsd=20}
    $snapshot.codex.billing = @{today=$usage; week=$usage; month=$usage; comparison=@{costUsd=65.60; roiMultiple=14.18; tokens=900}; models=@($usage); daily=@($usage); monthlyUsd=100}
    Update-WpfViews $FlyoutWin $PillWin $snapshot $now
    Set-FlyoutActiveTab $FlyoutWin billing
    foreach ($id in 'Ag','Ds','Overview','Codex') {
        $FlyoutWin.FindName('BillTab' + $id).RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Button]::ClickEvent))
        $page = if ($id -in 'Ag','Codex') { 'Provider' } else { $id }
        if ($id -eq 'Ag') {
            Assert-Desktop ($FlyoutWin.FindName('BillCost').Text -eq '$7.50') 'Wrong Antigravity cost'
            Assert-Desktop ($FlyoutWin.FindName('BillMultiple').Text -eq '0.38× 月费') 'Wrong Antigravity multiple'
            Assert-Desktop ($FlyoutWin.FindName('BillBaseline').Text -eq '参考月费 $20.00') 'Wrong automatic fee'
            Assert-Desktop ($FlyoutWin.FindName('BillModels').Children.Count -eq 5) 'Expected only top five'
        }
        Assert-Desktop ($FlyoutWin.FindName('BillPage' + $page).Visibility -eq 'Visible') 'Billing navigation failed'
    }
    Assert-Desktop ($FlyoutWin.FindName('BillNote0').Text.StartsWith('14.18× 同期订阅费')) 'Wrong overview multiple'
    Assert-Desktop ($FlyoutWin.FindName('BillCost').Text -eq '$287.33') 'Wrong Codex cost'
    Assert-Desktop ($FlyoutWin.FindName('BillMultiple').Text -eq '2.87× 月费') 'Wrong Codex multiple'
    Assert-Desktop ($FlyoutWin.FindName('BillBaseline').Text -eq '实付月费 $100.00') 'Wrong manual fee'
    Assert-Desktop ($FlyoutWin.FindName('BillModels').Children.Count -eq 1) 'Missing model row'
    Set-FlyoutActiveTab $FlyoutWin monitor
    Set-QuotaDetails $FlyoutWin Ag
    Set-TrendsSelectedPool $FlyoutWin $FlyoutWin.FindName('Cx5hAlertWrap').Tag
    Set-FlyoutActiveTab $FlyoutWin trends
    Assert-Desktop ($FlyoutWin.Tag.ActivePool -eq 'codex-5h') 'Wrong trend'
    Set-FlyoutActiveTab $FlyoutWin monitor
    Update-WpfViews $FlyoutWin $PillWin $snapshot $now
    Assert-Desktop ($FlyoutWin.FindName('AgDetails').Visibility -eq 'Visible') 'Lost expansion after refresh'

    # Change plans without rebuilding the native windows. Hidden data must not affect any summary.
    $one = @{
        config=@{}
        codex=@{status='ok'; planLabel='PRO 100'; activeWindows=@('secondary')
            secondary=@{remainingPercent=100; resetsAt=$now+468000000; windowMinutes=10080}}
        antigravity=@{status='ok'; planLabel='ULTRA'; activeWindows=@('weekly')
            fiveHour=@{quotaSource='cap'; remainingPercent=0; officialDisabled=$true}
            weekly=@{quotaSource='official'; remainingPercent=73; resetsAt=$now+20000000}
            thirdParty=@{activeWindows=@()}}
    }
    Update-WpfViews $FlyoutWin $PillWin $one $now
    foreach ($prefix in 'Cx','Ag') {
        $weekTile = $FlyoutWin.FindName($prefix+'WkTile')
        Assert-Desktop ($FlyoutWin.FindName($prefix+'5hTile').Visibility -eq 'Collapsed') 'Short slot still visible'
        Assert-Desktop ($FlyoutWin.FindName($prefix+'5hCd').Parent.Visibility -eq 'Collapsed') 'Stale countdown'
        Assert-Desktop ([Windows.Controls.Grid]::GetColumn($weekTile) -eq 0 -and [Windows.Controls.Grid]::GetColumnSpan($weekTile) -eq 3) 'Week not full width'
        Assert-Desktop ($FlyoutWin.FindName('PoolBtn'+$prefix+'5h').Visibility -eq 'Collapsed') 'Stale trend tab'
        Assert-Desktop ($PillWin.FindName('Pill'+$prefix+'5hBg').Visibility -eq 'Collapsed') 'Stale short arc'
        Assert-Desktop ($PillWin.FindName('Pill'+$prefix+'WkBg').Data.Figures[0].Segments[0].IsLargeArc) 'Expected whole ring'
    }
    Assert-Desktop ($FlyoutWin.FindName('CxPlanText').Text -eq 'PRO 100' -and $FlyoutWin.FindName('AgPlanText').Text -eq 'ULTRA') 'Missing plan labels'
    Assert-Desktop ($FlyoutWin.Tag.ActivePool -eq 'codex-weekly') 'Trend did not switch to the only available Codex period'
    Assert-Desktop ($FlyoutWin.FindName('Ag3pSummaryText').Parent.Visibility -eq 'Collapsed') 'Stale 3P'
    Assert-Desktop ($PillWin.FindName('PillCxHit').ToolTip -eq '每周限额 · 剩余 100%') 'Stale short tooltip'
    Assert-Desktop ($PillWin.FindName('PillAgVal').Text -eq '73%') 'Disabled slot affected pill'
    Assert-Desktop (@(Get-IslandRisks $one $now).Count -eq 0) 'Inactive slot alerted'
    $copy = Format-QuotaSummary $one $now
    Assert-Desktop ($copy -match 'Codex: 周 100%' -and $copy -match 'Gemini: 周 73%' -and $copy -notmatch '5h|3P') 'Inactive period copied'
    $script:NoticeState = @{}
    $script:NoticeContexts = @{}
    $script:LastNotice = @{}
    $script:messages = @()
    Update-TraySummary $one
    Assert-Desktop ($script:trayTip -match '周:100%' -and $script:trayTip -notmatch '5h' -and !$messages.Count) 'Tray showed or alerted on inactive window'
    # Use the real throttling code against a simulated Windows notification sink.
    $showNotice = $tree.EndBlock.Statements | Where-Object { $_.Name -eq 'Show-TrayNotice' }
    . ([scriptblock]::Create($showNotice.Extent.Text))
    $script:NotifyIcon = New-Object PSObject
    $script:NotifyIcon | Add-Member ScriptMethod ShowBalloonTip { param($ms, $title, $message, $icon) $script:messages += $message }
    $script:LastNotice = @{}
    $script:NoticeState = @{}
    $script:NoticeContexts = @{}
    $one.codex.planLabel = 'PLUS'
    $one.codex.noticeContext = 'account-a'
    $one.antigravity.noticeContext = 'other-a'
    $one.codex.secondary.remainingPercent = 3
    $one.antigravity.weekly.remainingPercent = 3
    Update-TraySummary $one
    Update-TraySummary $one
    Assert-Desktop ($messages.Count -eq 2) 'Same-account repeated low warning not throttled'
    $one.codex.noticeContext = 'account-b'
    $one.antigravity.noticeContext = 'other-b'
    $one.codex.secondary.remainingPercent = 97
    $one.antigravity.weekly.remainingPercent = 97
    $one.codex.secondary.resetsAt += 60000
    $one.antigravity.weekly.resetsAt += 60000
    Update-TraySummary $one
    Assert-Desktop ($messages.Count -eq 2) 'Switch falsely triggered a same-plan recovery'
    $one.codex.secondary.remainingPercent = 3
    $one.antigravity.weekly.remainingPercent = 3
    Update-TraySummary $one
    Assert-Desktop ($messages.Count -eq 4) 'Different account inherited low-quota throttle'
    $one.codex.planLabel = 'PRO 100'
    $one.codex.noticeContext = 'account-b-upgraded'
    Update-TraySummary $one
    Assert-Desktop ($messages.Count -eq 5) 'Plan change inherited throttle or reset the other provider'
    $one.codex.secondary.remainingPercent = 98
    $one.antigravity.weekly.remainingPercent = 98
    $one.codex.secondary.resetsAt += 3600000
    $one.antigravity.weekly.resetsAt += 3600000
    Update-TraySummary $one
    Assert-Desktop ($messages.Count -eq 7 -and @($messages | Where-Object { $_ -match '恢复' }).Count -eq 2) 'Real reset should notify for both providers'
    $one.antigravity.weekly.resetsAt = $now-1000
    $one.antigravity.weekly.remainingPercent = 4
    Update-TraySummary $one
    Assert-Desktop ($script:trayTip -match 'AGY 周:待同步' -and $script:trayTip -notmatch '4%' -and $messages.Count -eq 7) 'Antigravity tray retained expired data'
    $one.antigravity.weekly.resetsAt = $now+3600000
    $one.antigravity.weekly.isExpired = $true
    Update-TraySummary $one
    Assert-Desktop ($script:trayTip -match 'AGY 周:待同步') 'Explicit Antigravity expiration ignored'

    # Exercise the backend-to-tray path with a configured cap and an expired official quota.
    $expiredJson = @'
import os from 'node:os';
import fs from 'node:fs/promises';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
const root = await fs.mkdtemp(path.join(os.tmpdir(), 'aqm-expired-'));
try {
  os.homedir = () => root;
  const { getAntigravityStatus } = await import(pathToFileURL(path.join(process.argv[2], 'lib/antigravity.mjs')));
  const snapshot = {status: 'ok', snapshotAt: Date.now() - 2000, buckets: [
    { id: 'gemini-5h', disabled: true, remainingPercent: null, resetsAt: null },
    { id: 'gemini-weekly', remainingPercent: 4, resetsAt: Date.now() - 1000 }
  ]};
  console.log(JSON.stringify(await getAntigravityStatus({weeklyCapUsd: 50}, false, root, 0, snapshot,
    20, {AI_QUOTA_ISOLATED_DESKTOP: '0'})));
} finally {
  await fs.rm(root, {recursive: true, force: true});
}
'@ | node --input-type=module - $root
    Assert-Desktop ($LASTEXITCODE -eq 0) 'Failed to create synthetic Antigravity status'
    $expiredStatus = @{ config=@{}; antigravity=($expiredJson | ConvertFrom-Json) }
    Update-TraySummary $expiredStatus
    Assert-Desktop ($script:trayTip -match 'AGY 周:待同步' -and $messages.Count -eq 7) "Expired backend quota reached tray as $script:trayTip"
    Assert-Desktop ((Format-QuotaSummary $expiredStatus $now) -match 'Gemini: 周 待同步') 'Expired estimate copied as a current quota'

    $one.codex = @{status='ok';activeWindows=@('primary');primary=@{windowMinutes=1440; remainingPercent=0; resetsAt=$now+3600000}}
    Update-WpfViews $FlyoutWin $PillWin $one $now
    Assert-Desktop ($FlyoutWin.FindName('Cx5hLabel').Text -match '24 小时' -and $PillWin.FindName('PillCxPeriod').Text -eq '24h') 'Custom duration mislabeled'
    Assert-Desktop ($FlyoutWin.FindName('CxPlanText').Text -eq '未知套餐' -and $PillWin.FindName('PillCxVal').Text -eq '0%') 'Unknown plan or zero quota incorrect'
    Update-WpfViews $FlyoutWin $PillWin $snapshot $now
    Assert-Desktop ($PillWin.FindName('PillCx5hBg').Visibility -eq 'Visible' -and [Windows.Controls.Grid]::GetColumnSpan($FlyoutWin.FindName('CxWkTile')) -eq 1) 'Dual layout not restored'
    Assert-Desktop ($FlyoutWin.FindName('PoolBtnAg5h').Visibility -eq 'Visible' -and $FlyoutWin.FindName('Ag5hCd').Parent.Visibility -eq 'Visible') 'Missing restored trend or reset'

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
