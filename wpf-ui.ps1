# Native Windows WPF desktop interface

# Brand is the canonical hue. Mark and Text keep small glyphs legible on dark surfaces.
$script:ProviderColors = @{
    Cx = @{ Brand='#6554C0'; Mark='#9987EF'; Text='#BFB2FF'; Panel='#312C49'; Rim='#4C426B' }
    Ag = @{ Brand='#22C7A9'; Mark='#22C7A9'; Text='#6BE3CB'; Panel='#1C3935'; Rim='#30564F' }
    Ds = @{ Brand='#4D6BFE'; Mark='#6481FF'; Text='#9AACFF'; Panel='#232E4F'; Rim='#3D4B78' }
}

$script:CodexIconData = 'M22.2819 9.8211a5.9847 5.9847 0 0 0-.5157-4.9108 6.0462 6.0462 0 0 0-6.5098-2.9A6.0651 6.0651 0 0 0 4.9807 4.1818a5.9847 5.9847 0 0 0-3.9977 2.9 6.0462 6.0462 0 0 0 .7427 7.0966 5.98 5.98 0 0 0 .511 4.9107 6.051 6.051 0 0 0 6.5146 2.9001A5.9847 5.9847 0 0 0 13.2599 24a6.0557 6.0557 0 0 0 5.7718-4.2058 5.9894 5.9894 0 0 0 3.9977-2.9001 6.0557 6.0557 0 0 0-.7475-7.0729zm-9.022 12.6081a4.4755 4.4755 0 0 1-2.8764-1.0408l.1419-.0804 4.7783-2.7582a.7948.7948 0 0 0 .3927-.6813v-6.7369l2.02 1.1686a.071.071 0 0 1 .038.052v5.5826a4.504 4.504 0 0 1-4.4945 4.4944zm-9.6607-4.1254a4.4708 4.4708 0 0 1-.5346-3.0137l.142.0852 4.783 2.7582a.7712.7712 0 0 0 .7806 0l5.8428-3.3685v2.3324a.0804.0804 0 0 1-.0332.0615L9.74 19.9502a4.4992 4.4992 0 0 1-6.1408-1.6464zM2.3408 7.8956a4.485 4.485 0 0 1 2.3655-1.9728V11.6a.7664.7664 0 0 0 .3879.6765l5.8144 3.3543-2.0201 1.1685a.0757.0757 0 0 1-.071 0l-4.8303-2.7865A4.504 4.504 0 0 1 2.3408 7.872zm16.5963 3.8558L13.1038 8.364 15.1192 7.2a.0757.0757 0 0 1 .071 0l4.8303 2.7913a4.4944 4.4944 0 0 1-.6765 8.1042v-5.6772a.79.79 0 0 0-.407-.667zm2.0107-3.0231l-.142-.0852-4.7735-2.7818a.7759.7759 0 0 0-.7854 0L9.409 9.2297V6.8974a.0662.0662 0 0 1 .0284-.0615l4.8303-2.7866a4.4992 4.4992 0 0 1 6.6802 4.66zM8.3065 12.863l-2.02-1.1638a.0804.0804 0 0 1-.038-.0567V6.0742a4.4992 4.4992 0 0 1 7.3757-3.4537l-.142.0805L8.704 5.459a.7948.7948 0 0 0-.3927.6813zm1.0976-2.3654l2.602-1.4998 2.6069 1.4998v2.9994l-2.5974 1.4997-2.6067-1.4997Z'
$script:AntigravityIconData = 'M19.94 20.59c1.09.82 2.73.27 1.23-1.23C16.67 15 17.62 3 12.03 3S7.39 15 2.89 19.36c-1.64 1.64.14 2.05 1.23 1.23c4.23-2.86 3.95-7.91 7.91-7.91s3.68 5.05 7.91 7.91Z'
$script:DeepSeekIconData = 'M48.8354 10.0479C48.3232 9.79199 48.1025 10.2798 47.8032 10.5278C47.7007 10.6079 47.6143 10.7119 47.5273 10.8076C46.7793 11.624 45.9048 12.1597 44.7622 12.0957C43.0923 12 41.666 12.5356 40.4058 13.8398C40.1377 12.2319 39.2476 11.272 37.8926 10.6558C37.1836 10.3359 36.4668 10.0156 35.9702 9.31982C35.6235 8.82373 35.5293 8.27197 35.356 7.72754C35.2456 7.3999 35.1353 7.06396 34.7651 7.00781C34.3633 6.94385 34.2056 7.2876 34.0479 7.57568C33.418 8.75195 33.1733 10.0479 33.1973 11.3599C33.2524 14.312 34.4736 16.6641 36.8999 18.3359C37.1758 18.5278 37.2466 18.7197 37.1597 19C36.9946 19.5757 36.7974 20.1357 36.624 20.7119C36.5137 21.0801 36.3486 21.1597 35.9624 21C34.6309 20.4321 33.481 19.5918 32.4644 18.5757C30.7393 16.8721 29.1792 14.9917 27.2334 13.52C26.7764 13.1758 26.3193 12.856 25.8467 12.5518C23.8618 10.584 26.1069 8.96777 26.627 8.77588C27.1704 8.57568 26.8159 7.8877 25.0591 7.896C23.3022 7.90381 21.6953 8.50391 19.647 9.30371C19.3477 9.42383 19.0322 9.51172 18.7095 9.58398C16.8501 9.22363 14.9199 9.14355 13.0645 9.40771C10.7412 9.73975 8.77344 10.7476 7.15039 12.4316C4.85156 14.8159 3.25977 17.6562 2.61816 20.9521C1.93555 24.4482 2.37891 27.8 3.87109 31.0483C5.43164 34.4082 7.74707 37.1763 10.8223 39.3521C13.9121 41.5356 17.3828 42.7119 21.2344 42.8799C23.5918 42.9839 25.9648 42.6641 28.3223 41.9277C29.7461 41.4878 31.1074 40.896 32.417 40.1519C33.3242 39.6396 34.2236 39.7598 35.123 40.1919C36.2109 40.7119 37.3145 41.208 38.4102 41.7197C39.4668 42.208 40.3574 42.0156 41.0762 41.1357C41.7637 40.2876 42.459 39.4316 43.1465 38.5757C43.5244 38.1035 43.4614 37.6719 43.1074 37.2397C42.4277 36.4077 41.748 35.5679 41.0527 34.7358C40.6426 34.2397 40.6826 33.8398 41.0928 33.4556C42.8105 31.8555 44.1797 29.9839 45.1953 27.8477C46.6016 24.8955 47.168 21.7275 46.9043 18.4556C46.8574 17.896 46.8027 17.3359 46.748 16.7837C46.668 15.8955 46.9795 15.3516 47.7812 15.0078C48.5195 14.6875 49.2578 14.3594 49.9961 14.0317C50.2285 13.9277 50.1582 13.5679 49.9961 13.4399C48.7188 12.4399 48.2461 11.2397 48.8354 10.0479Z'

# Crisp Lucide 1.5px vector icon paths (24x24 viewBox)
$script:LucideCopyData     = 'M10 8H20A2 2 0 0 1 22 10V20A2 2 0 0 1 20 22H10A2 2 0 0 1 8 20V10A2 2 0 0 1 10 8Z M4 16C2.9 16 2 15.1 2 14V4C2 2.9 2.9 2 4 2H14C15.1 2 16 2.9 16 4'
$script:LucideCheckData    = 'M20 6L9 17L4 12'
$script:LucideRefreshData  = 'M3 12A9 9 0 0 1 18.74 5.74L21 8 M21 3V8H16 M21 12A9 9 0 0 1 5.26 18.26L3 16 M8 16H3V21'
$script:LucidePinData      = 'M12 17V22 M9 10.76A2 2 0 0 1 7.89 12.55L6.11 13.45A2 2 0 0 0 5 15.24V16A1 1 0 0 0 6 17H18A1 1 0 0 0 19 16V15.24A2 2 0 0 0 17.89 13.45L16.11 12.55A2 2 0 0 1 15 10.76V7A1 1 0 0 1 16 6A2 2 0 0 0 16 2H8A2 2 0 0 0 8 6A1 1 0 0 1 9 7Z'
$script:LucideSettingsData = 'M21 4H14 M10 4H3 M21 12H12 M8 12H3 M21 20H16 M12 20H3 M14 2V6 M8 10V14 M16 18V22'
$script:LucideCloseData    = 'M18 6L6 18 M6 6L18 18'
$script:LucidePillData     = 'M7 6H17A6 6 0 0 1 17 18H7A6 6 0 0 1 7 6Z'

$script:BrushConv = New-Object System.Windows.Media.BrushConverter
$script:BrushCache = @{}
function Convert-HexBrush([string]$hex) {
    if (-not $hex) { $hex = '#8B8B8B' }
    if ($script:BrushCache.ContainsKey($hex)) { return $script:BrushCache[$hex] }
    $b = $script:BrushConv.ConvertFromString($hex)
    if ($b -and $b.CanFreeze) { $b.Freeze() }
    $script:BrushCache[$hex] = $b
    return $b
}

function Convert-HexColor([string]$hex) {
    try { return [System.Windows.Media.ColorConverter]::ConvertFromString($hex) }
    catch { return [System.Windows.Media.Colors]::Gray }
}

function Test-FiniteNumber($v) {
    if ($null -eq $v) { return $false }
    if (-not ($v -is [int] -or $v -is [long] -or $v -is [double] -or $v -is [decimal] -or $v -is [float])) { return $false }
    $d = [double]$v
    return (-not [double]::IsNaN($d) -and -not [double]::IsInfinity($d))
}

function Format-CompactTokens([double]$n) {
    if ([double]::IsNaN($n) -or [double]::IsInfinity($n) -or $n -lt 0) { $n = 0 }
    if ($n -ge 1e9) { return ('{0:0.00}B' -f ($n / 1e9)) }
    if ($n -ge 1e6) { return ('{0:0.00}M' -f ($n / 1e6)) }
    if ($n -ge 1e3) { return ('{0:0.0}K' -f ($n / 1e3)) }
    return ([math]::Round($n)).ToString()
}

function Test-ValidTimestamp($msObj) {
    if (-not (Test-FiniteNumber $msObj)) { return $false }
    return ([double]$msObj -gt 86400000.0)
}

function Test-WindowExpired($win, [long]$nowMs) {
    if ($null -eq $win) { return $true }
    if ($win.isExpired -eq $true) { return $true }
    if (Test-ValidTimestamp $win.resetsAt) {
        return ($nowMs -ge [long][double]$win.resetsAt)
    }
    return $false
}

function Format-ResetStamp($msObj) {
    if (-not (Test-ValidTimestamp $msObj)) { return '--' }
    $dt = [DateTimeOffset]::FromUnixTimeMilliseconds([long][double]$msObj).LocalDateTime
    $today = [DateTime]::Today
    $days = ($dt.Date - $today).Days
    $hm = $dt.ToString('HH:mm')
    if ($days -eq 0) { return "今日 $hm" }
    if ($days -eq 1) { return "明日 $hm" }
    return ($dt.ToString('MM-dd HH:mm'))
}

function Format-CountdownText($msObj, [long]$nowMsOverride = 0) {
    if (-not (Test-ValidTimestamp $msObj)) { return '' }
    $ms = [long][double]$msObj
    $nowMs = if ($nowMsOverride -gt 0) { $nowMsOverride } else { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
    $diffSec = [long][math]::Floor(($ms - $nowMs) / 1000.0)
    if ($diffSec -le 0) { return '已重置' }
    $d = [math]::Floor($diffSec / 86400)
    $h = [math]::Floor(($diffSec % 86400) / 3600)
    $m = [math]::Floor(($diffSec % 3600) / 60)
    $s = $diffSec % 60
    if ($d -gt 0) { return "${d}天${h}h" }
    if ($h -gt 0) { return ("{0}h {1:00}m" -f $h, $m) }
    return ("{0}m {1:00}s" -f $m, $s)
}

function Format-EtaDuration($msObj, [long]$nowMsOverride = 0) {
    if (-not (Test-ValidTimestamp $msObj)) { return '' }
    $nowMs = if ($nowMsOverride -gt 0) { $nowMsOverride } else { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
    $sec = [math]::Max(0, [long][math]::Floor(([double]$msObj - $nowMs) / 1000.0))
    if ($sec -lt 60) { return '不足 1 分钟' }
    $d = [math]::Floor($sec / 86400)
    $h = [math]::Floor(($sec % 86400) / 3600)
    $m = [math]::Floor(($sec % 3600) / 60)
    if ($d -gt 0) { return "${d}天${h}h" }
    if ($h -gt 0) { return "${h}小时${m}分" }
    return "$m 分钟"
}

function Format-PastAge($msObj, [long]$nowMsOverride = 0) {
    if (-not (Test-ValidTimestamp $msObj)) { return '' }
    $nowMs = if ($nowMsOverride -gt 0) { $nowMsOverride } else { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
    $min = [math]::Max(0, [math]::Floor(($nowMs - [double]$msObj) / 60000.0))
    if ($min -lt 1) { return '刚刚' }
    if ($min -lt 60) { return "${min}m前" }
    $h = [math]::Floor($min / 60)
    if ($h -lt 24) { return "${h}h前" }
    return ([math]::Floor($h / 24)).ToString() + 'd前'
}

function Test-ValidHotkeyString([string]$hotkey) {
    if ([string]::IsNullOrWhiteSpace($hotkey)) { return $true }
    $parts = $hotkey.Trim().Split('+')
    if ($parts.Count -lt 2 -or $parts.Count -gt 4) { return $false }
    $mods = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    for ($i = 0; $i -lt ($parts.Count - 1); $i++) {
        $m = $parts[$i]
        if ($m -notin @('Ctrl', 'Alt', 'Shift', 'Win')) { return $false }
        if (-not $mods.Add($m)) { return $false }
    }
    $key = $parts[$parts.Count - 1]
    return ($key -match '^(?:[A-Za-z]|[0-9]|F(?:[1-9]|1[0-2]))$')
}

function Set-ArcGaugePath($pathEl, [double]$pct, [double]$cx, [double]$cy, [double]$radius, [double]$startDeg = 135.0, [double]$totalSweepDeg = 270.0) {
    if (-not $pathEl) { return }
    if ([double]::IsNaN($pct) -or [double]::IsInfinity($pct)) { $pct = 0.0 }
    $clamped = [math]::Max(0.0, [math]::Min(100.0, $pct))
    $geom = New-Object System.Windows.Media.PathGeometry
    if ($clamped -le 0.01) {
        $pathEl.Data = $geom
        return
    }
    $sweep = $totalSweepDeg * ($clamped / 100.0)
    if ([math]::Abs($totalSweepDeg) -ge 359.9 -and $clamped -ge 99.9) {
        $sweep = if ($totalSweepDeg -lt 0) { -359.9 } else { 359.9 }
    }
    $rad1 = ($startDeg * [math]::PI) / 180.0
    $rad2 = (($startDeg + $sweep) * [math]::PI) / 180.0
    $x1 = $cx + $radius * [math]::Cos($rad1)
    $y1 = $cy + $radius * [math]::Sin($rad1)
    $x2 = $cx + $radius * [math]::Cos($rad2)
    $y2 = $cy + $radius * [math]::Sin($rad2)
    $fig = New-Object System.Windows.Media.PathFigure
    $fig.StartPoint = New-Object System.Windows.Point($x1, $y1)
    $fig.IsClosed = $false
    $seg = New-Object System.Windows.Media.ArcSegment
    $seg.Point = New-Object System.Windows.Point($x2, $y2)
    $seg.Size = New-Object System.Windows.Size($radius, $radius)
    $seg.SweepDirection = if ($sweep -lt 0) { [System.Windows.Media.SweepDirection]::Counterclockwise } else { [System.Windows.Media.SweepDirection]::Clockwise }
    $seg.IsLargeArc = ([math]::Abs($sweep) -gt 180.0)
    $fig.Segments.Add($seg)
    $geom.Figures.Add($fig)
    $pathEl.Data = $geom
}

function Resolve-WpfPacingState($win, [long]$nowMs) {
    if ((Test-WindowExpired $win $nowMs)) {
        return [pscustomobject]@{ Kind = 'expired'; Text = ''; Color = '#8B8B8B'; EtaMs = $null; Level = 'none' }
    }
    $rem = if (Test-FiniteNumber $win.remainingPercent) { [double]$win.remainingPercent } else { $null }
    $p = $win.pacing
    if (($null -ne $rem -and $rem -le 0.0) -or ($p -and $p.status -eq 'exhausted')) {
        return [pscustomobject]@{ Kind = 'exhausted'; Text = '已耗尽'; Color = '#070707'; EtaMs = $null; Level = 'danger' }
    }
    if (-not $p -or -not $p.status -or $p.status -eq 'idle' -or -not (Test-FiniteNumber $p.burnRatePctPerHour)) {
        return [pscustomobject]@{ Kind = 'idle'; Text = '暂无预测'; Color = '#8B8B8B'; EtaMs = $null; Level = 'none' }
    }
    if ((Test-ValidTimestamp $p.etaMs) -and [long][double]$p.etaMs -le $nowMs) {
        return [pscustomobject]@{ Kind = 'stale_eta'; Text = '待确认'; Color = '#070707'; EtaMs = $null; Level = 'warn' }
    }
    if ($p.willExhaustBeforeReset) {
        if (-not (Test-ValidTimestamp $p.etaMs)) {
            return [pscustomobject]@{ Kind = 'idle'; Text = '暂无预测'; Color = '#8B8B8B'; EtaMs = $null; Level = 'none' }
        }
        $lvl = if (($null -ne $rem -and $rem -le 10.0) -or $p.status -eq 'danger') { 'danger' } else { 'warn' }
        return [pscustomobject]@{ Kind = 'will_exhaust'; Text = ((Format-EtaDuration $p.etaMs $nowMs) + ' 后耗尽'); Color = '#070707'; EtaMs = $p.etaMs; Level = $lvl }
    }
    return [pscustomobject]@{ Kind = 'sustainable'; Text = ('{0:0.0}%/h · 可撑到重置' -f [double]$p.burnRatePctPerHour); Color = '#8B8B8B'; EtaMs = $null; Level = 'ok' }
}

function Set-PaceBlock($tb, $win, [bool]$showPoolCap, [long]$nowMsOverride = 0) {
    if (-not $tb) { return }
    $wrap = [Windows.Window]::GetWindow($tb).FindName($tb.Name.Replace('Pace','AlertWrap'))
    $nowMs = if ($nowMsOverride -gt 0) { $nowMsOverride } else { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
    if (-not $win) {
        $tb.Text = ''; $tb.Visibility = [System.Windows.Visibility]::Collapsed
        if ($wrap) { $wrap.Visibility = [System.Windows.Visibility]::Collapsed }
        return
    }
    $ps = Resolve-WpfPacingState $win $nowMs
    if ($ps.Kind -notin @('will_exhaust', 'exhausted', 'stale_eta')) {
        $tb.Text = ''; $tb.Visibility = [System.Windows.Visibility]::Collapsed
        if ($wrap) { $wrap.Visibility = [System.Windows.Visibility]::Collapsed }
        return
    }
    $tb.Text = if ($ps.Kind -eq 'will_exhaust') { "预计 $($ps.Text)" } else { $ps.Text }
    $tb.Foreground = Convert-HexBrush '#FFD094'
    $tb.Visibility = [System.Windows.Visibility]::Visible
    if ($wrap) {
        $wrap.Visibility = [System.Windows.Visibility]::Visible
    }
}

function Get-BarSeverityHex([double]$remPct, [double]$warnPct, [string]$brandHex = '#FFFFFF') {
    if ($remPct -le 10) { return '#FF998D' }
    if ($remPct -le $warnPct) { return '#FFD094' }
    return $brandHex
}

function Get-SeverityHex([double]$remPct, [double]$warnPct) {
    if ($remPct -le 10) { return '#FFFFFF' }
    if ($remPct -le $warnPct) { return '#FFD094' }
    return '#8B8B8B'
}

function Set-StarProgressBar($fillCol, $remCol, $barEl, [double]$pct, [string]$colorHex) {
    if (-not $fillCol -or -not $remCol -or -not $barEl) { return }
    if ([double]::IsNaN($pct) -or [double]::IsInfinity($pct)) { $pct = 0.0 }
    $clamped = [math]::Max(0.0, [math]::Min(100.0, $pct))
    $fillCol.Width = New-Object System.Windows.GridLength($clamped, [System.Windows.GridUnitType]::Star)
    $remCol.Width = New-Object System.Windows.GridLength((100.0 - $clamped), [System.Windows.GridUnitType]::Star)
    $barEl.Visibility = if ($clamped -le 0.01) { [System.Windows.Visibility]::Collapsed } else { [System.Windows.Visibility]::Visible }
    $barEl.Background = Convert-HexBrush $colorHex
}

function Set-ProgressBarWidth($barEl, [double]$pct, [string]$colorHex) {
    if (-not $barEl) { return }
    if ([double]::IsNaN($pct) -or [double]::IsInfinity($pct)) { $pct = 0.0 }
    $clamped = [math]::Max(0.0, [math]::Min(100.0, $pct))
    $track = $barEl.Parent
    $trackWidth = if ($track -and $track.ActualWidth -gt 20) { $track.ActualWidth } elseif ($track -and $track.Width -gt 10) { $track.Width } else { 144.0 }
    $barEl.Width = [math]::Round($trackWidth * ($clamped / 100.0), 1)
    $barEl.Background = Convert-HexBrush $colorHex
}

function Get-DpiWorkAreaForScreen($screen, $visual) {
    $sx = 1.0; $sy = 1.0
    try {
        $src = if ($visual) { [System.Windows.PresentationSource]::FromVisual($visual) } else { $null }
        if ($src -and $src.CompositionTarget) {
            $m = $src.CompositionTarget.TransformFromDevice
            $sx = $m.M11; $sy = $m.M22
        } else {
            $g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
            try { $sx = 96.0 / $g.DpiX; $sy = 96.0 / $g.DpiY } finally { $g.Dispose() }
        }
    } catch { }
    $wa = $screen.WorkingArea
    return [System.Windows.Rect]::new($wa.Left * $sx, $wa.Top * $sy, $wa.Width * $sx, $wa.Height * $sy)
}

function Get-WorkAreaForPoint([double]$x, [double]$y, $visual) {
    $areas = @()
    foreach ($scr in [System.Windows.Forms.Screen]::AllScreens) {
        $r = Get-DpiWorkAreaForScreen $scr $visual
        $areas += $r
        if ($x -ge $r.Left -and $x -le $r.Right -and $y -ge $r.Top -and $y -le $r.Bottom) {
            return $r
        }
    }
    $nearest = $null
    $bestDistSq = [double]::PositiveInfinity
    foreach ($r in $areas) {
        $nx = [math]::Max($r.Left, [math]::Min($r.Right, $x))
        $ny = [math]::Max($r.Top, [math]::Min($r.Bottom, $y))
        $d2 = ($x - $nx) * ($x - $nx) + ($y - $ny) * ($y - $ny)
        if ($d2 -lt $bestDistSq) {
            $bestDistSq = $d2
            $nearest = $r
        }
    }
    if ($nearest) { return $nearest }
    return [System.Windows.SystemParameters]::WorkArea
}

function Get-WorkAreaForRect([double]$left, [double]$top, [double]$w, [double]$h, $visual) {
    $areas = @()
    foreach ($scr in [System.Windows.Forms.Screen]::AllScreens) {
        $areas += (Get-DpiWorkAreaForScreen $scr $visual)
    }
    $rw = [math]::Max(1.0, $w)
    $rh = [math]::Max(1.0, $h)
    $right = $left + $rw
    $bottom = $top + $rh
    $cx = $left + $rw / 2.0
    $cy = $top + $rh / 2.0

    $bestArea = $null
    $bestOverlap = 0.0
    foreach ($r in $areas) {
        $ox = [math]::Max(0.0, [math]::Min($right, $r.Right) - [math]::Max($left, $r.Left))
        $oy = [math]::Max(0.0, [math]::Min($bottom, $r.Bottom) - [math]::Max($top, $r.Top))
        $area = $ox * $oy
        if ($area -gt $bestOverlap) {
            $bestOverlap = $area
            $bestArea = $r
        }
    }
    if ($bestArea) { return $bestArea }

    $nearest = $null
    $bestDistSq = [double]::PositiveInfinity
    foreach ($r in $areas) {
        $nx = [math]::Max($r.Left, [math]::Min($r.Right, $cx))
        $ny = [math]::Max($r.Top, [math]::Min($r.Bottom, $cy))
        $d2 = ($cx - $nx) * ($cx - $nx) + ($cy - $ny) * ($cy - $ny)
        if ($d2 -lt $bestDistSq) {
            $bestDistSq = $d2
            $nearest = $r
        }
    }
    if ($nearest) { return $nearest }
    return [System.Windows.SystemParameters]::WorkArea
}

function Test-PointVisibleOnAnyScreen([double]$x, [double]$y, [double]$w, [double]$h, $visual) {
    $cx = $x + $w / 2.0
    $cy = $y + $h / 2.0
    foreach ($scr in [System.Windows.Forms.Screen]::AllScreens) {
        $r = Get-DpiWorkAreaForScreen $scr $visual
        if ($cx -ge $r.Left -and $cx -le $r.Right -and $cy -ge $r.Top -and $cy -le $r.Bottom) {
            return $true
        }
    }
    return $false
}

# Keep the content opaque. Only the rounded corners and shadow reveal the desktop.
$script:QuotaSurfaceXaml = @"
    <!-- Shadow only the backing shape so text stays at native resolution. -->
    <Style x:Key="PanelShadow" TargetType="Border">
      <Setter Property="IsHitTestVisible" Value="False"/>
      <Setter Property="Background" Value="Black"/>
      <Setter Property="CornerRadius" Value="16"/>
      <Setter Property="Effect">
        <Setter.Value>
          <DropShadowEffect BlurRadius="13" ShadowDepth="3" Color="Black" Opacity="0.55"/>
        </Setter.Value>
      </Setter>
    </Style>
    <LinearGradientBrush x:Key="CxLogo" StartPoint="0,0" EndPoint="0.7,1">
      <GradientStop Color="$($script:ProviderColors.Cx.Text)" Offset="0"/>
      <GradientStop Color="$($script:ProviderColors.Cx.Mark)" Offset="0.65"/>
      <GradientStop Color="$($script:ProviderColors.Cx.Brand)" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="AgLogo" StartPoint="0,0" EndPoint="1,0.6">
      <GradientStop Color="#91AEFF" Offset="0"/>
      <GradientStop Color="$($script:ProviderColors.Ag.Text)" Offset="0.35"/>
      <GradientStop Color="$($script:ProviderColors.Ag.Mark)" Offset="0.65"/>
      <GradientStop Color="$($script:ProviderColors.Ag.Brand)" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="DsLogo" StartPoint="0,0" EndPoint="0.7,1">
      <GradientStop Color="$($script:ProviderColors.Ds.Text)" Offset="0"/>
      <GradientStop Color="$($script:ProviderColors.Ds.Mark)" Offset="0.65"/>
      <GradientStop Color="$($script:ProviderColors.Ds.Brand)" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="PanelSurface" StartPoint="0,0" EndPoint="0,1">
      <GradientStop Color="#23282A" Offset="0"/>
      <GradientStop Color="#181B1E" Offset="0.25"/>
      <GradientStop Color="#141619" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="PanelRim" StartPoint="0,0" EndPoint="0,1">
      <GradientStop Color="#656669" Offset="0"/>
      <GradientStop Color="#454649" Offset="0.28"/>
      <GradientStop Color="#393A3D" Offset="1"/>
    </LinearGradientBrush>
    <LinearGradientBrush x:Key="RaisedButton" StartPoint="0,0" EndPoint="0,1">
      <GradientStop Color="#494A4E" Offset="0"/>
      <GradientStop Color="#3C3D40" Offset="1"/>
    </LinearGradientBrush>
"@

function New-FlyoutWindow {
    [xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" Title="AI Quota Monitor"
        Width="440" SizeToContent="Height"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ShowInTaskbar="False" ResizeMode="NoResize" Topmost="True"
        SnapsToDevicePixels="True" UseLayoutRounding="True"
        TextOptions.TextFormattingMode="Ideal" TextOptions.TextRenderingMode="ClearType">
  <Window.Resources>
$script:QuotaSurfaceXaml
    <Style x:Key="ToolBtn" TargetType="Button">
      <Setter Property="Width" Value="26"/>
      <Setter Property="Height" Value="26"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#B9C6DA"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#3D3E41"/>
                <Setter TargetName="Bd" Property="BorderBrush" Value="#303030"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#151515"/>
                <Setter TargetName="Bd" Property="Opacity" Value="0.82"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="CardActBtn" TargetType="Button">
      <Setter Property="Width" Value="24"/>
      <Setter Property="Height" Value="24"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#B9C6DA"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#3D3E41"/>
                <Setter TargetName="Bd" Property="BorderBrush" Value="#303030"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#151515"/>
                <Setter TargetName="Bd" Property="Opacity" Value="0.82"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="SegTabBtn" TargetType="Button">
      <Setter Property="Height" Value="30"/>
      <Setter Property="Margin" Value="0,0,17,0"/>
      <Setter Property="Padding" Value="3,0,3,4"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#B9C6DA"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="BorderThickness" Value="0,0,0,2"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="Medium"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="PoolPickBtn" TargetType="Button">
      <Setter Property="Background" Value="#12FFFFFF"/>
      <Setter Property="BorderBrush" Value="#28FFFFFF"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="6,6"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="9" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#181818"/>
                <Setter TargetName="Bd" Property="BorderBrush" Value="#303030"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="CardBorder" TargetType="Border">
      <Setter Property="Background" Value="#12FFFFFF"/>
      <Setter Property="BorderBrush" Value="#28FFFFFF"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="13"/>
      <Setter Property="Margin" Value="0,9,0,0"/>
      <Setter Property="Padding" Value="13,12"/>
      <Setter Property="ClipToBounds" Value="True"/>
    </Style>
    <Style x:Key="BadgePill" TargetType="Border">
      <Setter Property="Background" Value="#323336"/>
      <Setter Property="BorderBrush" Value="#444548"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="5"/>
      <Setter Property="Padding" Value="6,1.5"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>
    <DrawingBrush x:Key="MeterTicks" TileMode="Tile" Viewport="0,0,0.04,1" Viewbox="0,0,10,10" ViewboxUnits="Absolute">
      <DrawingBrush.Drawing>
        <GeometryDrawing Brush="White">
          <GeometryDrawing.Geometry>
            <RectangleGeometry Rect="0,0,7.5,10" RadiusX="1.6" RadiusY="1.1"/>
          </GeometryDrawing.Geometry>
        </GeometryDrawing>
      </DrawingBrush.Drawing>
    </DrawingBrush>
    <Style x:Key="RowAction" TargetType="Button">
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#F0F5FF"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Surface" CornerRadius="7" Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}">
              <ContentPresenter VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Surface" Property="Background" Value="#24FFFFFF"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="Surface" Property="Opacity" Value="0.7"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Grid Margin="10">
    <Border Style="{StaticResource PanelShadow}"/>
    <Border x:Name="PanelFrame" CornerRadius="16" BorderThickness="1" Padding="15,13,15,14" Background="{StaticResource PanelSurface}" BorderBrush="{StaticResource PanelRim}">
      <Grid x:Name="PanelBody">
      <Grid.RowDefinitions>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
      </Grid.RowDefinitions>

      <!-- Header -->
      <Grid x:Name="HeaderBar" Grid.Row="0" Background="Transparent" Margin="0,0,0,6">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="Auto"/>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="Auto"/>
        </Grid.ColumnDefinitions>



        <Border Grid.Column="1" HorizontalAlignment="Left" Padding="0">
          <StackPanel Orientation="Horizontal">
            <Button x:Name="TabMonitor" Content="监控" Style="{StaticResource SegTabBtn}" BorderBrush="#76E4CB" Foreground="#FFFFFF" FontWeight="SemiBold"/>
            <Button x:Name="TabTrends" Content="趋势" Style="{StaticResource SegTabBtn}"/>
            <Button x:Name="TabBilling" Content="账单" Style="{StaticResource SegTabBtn}"/>
          </StackPanel>
        </Border>

        <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">

          <Button x:Name="BtnRefresh" Style="{StaticResource ToolBtn}" Margin="0,0,2,0" ToolTip="立即刷新全部">
            <Viewbox Width="13" Height="13">
              <Canvas Width="24" Height="24">
                <Path Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="$($script:LucideRefreshData)"/>
              </Canvas>
            </Viewbox>
          </Button>
          <Button x:Name="More" Style="{StaticResource ToolBtn}" ToolTip="更多操作" Content="•••"/>
          <Button x:Name="BtnClose" Style="{StaticResource ToolBtn}" ToolTip="隐藏面板 (Esc)">
            <Viewbox Width="13" Height="13">
              <Canvas Width="24" Height="24">
                <Path Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.7" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="$($script:LucideCloseData)"/>
              </Canvas>
            </Viewbox>
          </Button>
        </StackPanel>
      </Grid>

      <!-- Scrollable Body -->
      <ScrollViewer x:Name="BodyScroll" Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" MaxHeight="660">
        <Grid>
          <StackPanel>
            <Border x:Name="OfflineBar" Visibility="Collapsed" Margin="0,0,0,9" CornerRadius="10" Background="#323336" BorderBrush="#373737" BorderThickness="1" Padding="11,8">
              <TextBlock x:Name="OfflineText" Text="服务离线，当前为上次快照。请稍后刷新。" FontSize="11.5" Foreground="#FFFFFF" TextWrapping="Wrap"/>
            </Border>

            <!-- ==================== VIEW 1: MONITOR ==================== -->
            <StackPanel x:Name="ViewMonitor" Visibility="Visible">

            <!-- Codex -->
            <Border CornerRadius="13" BorderThickness="1" BorderBrush="$($script:ProviderColors.Cx.Rim)" Padding="13,9,13,13" Margin="0,5,0,4">
              <Border.Background>
                <LinearGradientBrush StartPoint="0,0" EndPoint="0.8,0.8">
                  <GradientStop Color="$($script:ProviderColors.Cx.Panel)" Offset="0"/>
                  <GradientStop Color="#232329" Offset="0.9"/>
                </LinearGradientBrush>
              </Border.Background>
            <StackPanel>
              <Button x:Name="CxToggle" Tag="Cx" Style="{StaticResource RowAction}" ToolTip="展开或收起Codex明细">
                <DockPanel Height="32">
                  <TextBlock DockPanel.Dock="Right" x:Name="CxChevron" Text="⌄" FontSize="15" Foreground="#BFC0C4" Margin="6,0,3,5" VerticalAlignment="Center"/>

                      <Border DockPanel.Dock="Right" x:Name="CxSourceTag" Style="{StaticResource BadgePill}" Margin="0,0,5,0" Visibility="Collapsed">
                        <TextBlock x:Name="CxSourceText" Text="本地日志" FontSize="10" FontWeight="SemiBold" Foreground="#B9C6DA"/>
                      </Border>
                  <StackPanel Orientation="Horizontal" VerticalAlignment="Center" ClipToBounds="True">
                      <Viewbox Width="20" Height="20" Margin="0,0,7,0" VerticalAlignment="Center">
                        <Canvas Width="24" Height="24">
                          <Path Fill="{StaticResource CxLogo}" Data="$($script:CodexIconData)"/>
                        </Canvas>
                      </Viewbox>
                    <TextBlock Text="Codex" FontWeight="SemiBold" Foreground="#F7F7F8" FontSize="16" VerticalAlignment="Center"/>
                      <TextBlock x:Name="CxPlanText" Text="未知套餐" MaxWidth="145" TextTrimming="CharacterEllipsis" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontSize="10.5" Foreground="#AAB8CF" Margin="7,1,0,0" VerticalAlignment="Center"/>
                  </StackPanel>
                </DockPanel>
              </Button>
              <Grid Margin="0,8,0,0">
                <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="20"/><ColumnDefinition/></Grid.ColumnDefinitions>
                <StackPanel x:Name="Cx5hTile" Grid.Column="0" Background="Transparent">
                  <TextBlock x:Name="Cx5hLabel" Text="5 小时剩余" Foreground="#C3C4C8" FontSize="12"/>
                  <Viewbox StretchDirection="DownOnly" HorizontalAlignment="Left">
                    <TextBlock x:Name="Cx5hVal" Text="—" FontWeight="SemiBold" FontSize="30" Foreground="#F5F8FF"/>
                  </Viewbox>
                  <Border x:Name="Cx5hTrack" Height="10" OpacityMask="{StaticResource MeterTicks}" Background="#24FFFFFF" Margin="0,6,0,2">
                    <Grid>
                      <Grid.ColumnDefinitions>
                        <ColumnDefinition x:Name="Cx5hFillCol" Width="0*"/>
                        <ColumnDefinition x:Name="Cx5hRemCol" Width="100*"/>
                      </Grid.ColumnDefinitions>
                      <Border x:Name="Cx5hBar" Background="$($script:ProviderColors.Cx.Mark)"/>
                    </Grid>
                  </Border>
                  <Button x:Name="Cx5hAlertWrap" Tag="codex-5h" Style="{StaticResource RowAction}" Margin="0,7,0,0" Visibility="Collapsed" ToolTip="查看对应趋势">
                    <DockPanel Margin="1,1">
                      <Ellipse DockPanel.Dock="Left" Width="5" Height="5" Margin="0,0,8,0" Fill="#EDB76F"/>
                      <TextBlock DockPanel.Dock="Right" Text="›" Foreground="#D4B48E" FontSize="15"/>
                      <TextBlock x:Name="Cx5hPace" Foreground="#FFD094" FontSize="11.5" TextWrapping="Wrap" VerticalAlignment="Center"/>
                    </DockPanel>
                  </Button>
                </StackPanel>
                <StackPanel x:Name="CxWkTile" Grid.Column="2" Background="Transparent">
                  <TextBlock x:Name="CxWkLabel" Text="每周剩余" Foreground="#C3C4C8" FontSize="12"/>
                  <Viewbox StretchDirection="DownOnly" HorizontalAlignment="Left">
                    <TextBlock x:Name="CxWkVal" Text="—" FontWeight="SemiBold" FontSize="30" Foreground="#F5F8FF"/>
                  </Viewbox>
                  <Border x:Name="CxWkTrack" Height="10" OpacityMask="{StaticResource MeterTicks}" Background="#24FFFFFF" Margin="0,6,0,2">
                    <Grid>
                      <Grid.ColumnDefinitions>
                        <ColumnDefinition x:Name="CxWkFillCol" Width="0*"/>
                        <ColumnDefinition x:Name="CxWkRemCol" Width="100*"/>
                      </Grid.ColumnDefinitions>
                      <Border x:Name="CxWkBar" Background="$($script:ProviderColors.Cx.Mark)"/>
                    </Grid>
                  </Border>
                  <Button x:Name="CxWkAlertWrap" Tag="codex-weekly" Style="{StaticResource RowAction}" Margin="0,7,0,0" Visibility="Collapsed" ToolTip="查看对应趋势">
                    <DockPanel Margin="1,1">
                      <Ellipse DockPanel.Dock="Left" Width="5" Height="5" Margin="0,0,8,0" Fill="#EDB76F"/>
                      <TextBlock DockPanel.Dock="Right" Text="›" Foreground="#D4B48E" FontSize="15"/>
                      <TextBlock x:Name="CxWkPace" Foreground="#FFD094" FontSize="11.5" TextWrapping="Wrap" VerticalAlignment="Center"/>
                    </DockPanel>
                  </Button>
                </StackPanel>
              </Grid>
              <TextBlock x:Name="CxResetCards" Margin="0,8,0,0" FontSize="11.5" Foreground="#B9C6DA" TextWrapping="Wrap"/>
              <StackPanel x:Name="CxDetails" Visibility="Collapsed" Margin="0,9,0,0">
                <DockPanel Margin="0,2">
                  <TextBlock Text="5 小时" Foreground="#B4C1D5"/>
                  <TextBlock x:Name="Cx5hCd" Foreground="#EFF4FF" HorizontalAlignment="Right"/>
                </DockPanel>
                <DockPanel Margin="0,2">
                  <TextBlock Text="每周" Foreground="#B4C1D5"/>
                  <TextBlock x:Name="CxWkCd" Foreground="#EFF4FF" HorizontalAlignment="Right"/>
                </DockPanel>

                <DockPanel Margin="0,6,0,0">
                      <Button DockPanel.Dock="Right" x:Name="BtnRefreshCodex" Style="{StaticResource CardActBtn}" ToolTip="仅刷新 Codex 配额">
                        <Viewbox Width="12" Height="12">
                          <Canvas Width="24" Height="24">
                            <Path Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.7" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="$($script:LucideRefreshData)"/>
                          </Canvas>
                        </Viewbox>
                      </Button>
                      <TextBlock x:Name="CxAge" Text="" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontSize="10.5" Foreground="#AAB8CF" Margin="0" VerticalAlignment="Center"/>
                </DockPanel>
              </StackPanel>
            </StackPanel>
            </Border>

            <!-- Antigravity -->
            <Border CornerRadius="13" BorderThickness="1" BorderBrush="$($script:ProviderColors.Ag.Rim)" Padding="13,9,13,13" Margin="0,5,0,4">
              <Border.Background>
                <LinearGradientBrush StartPoint="0,0" EndPoint="0.8,0.8">
                  <GradientStop Color="$($script:ProviderColors.Ag.Panel)" Offset="0"/>
                  <GradientStop Color="#202628" Offset="0.9"/>
                </LinearGradientBrush>
              </Border.Background>
            <StackPanel>
              <Button x:Name="AgToggle" Tag="Ag" Style="{StaticResource RowAction}" ToolTip="展开或收起Antigravity明细">
                <DockPanel Height="32">
                  <TextBlock DockPanel.Dock="Right" x:Name="AgChevron" Text="⌄" FontSize="15" Foreground="#BFC0C4" Margin="6,0,3,5" VerticalAlignment="Center"/>

                      <Border DockPanel.Dock="Right" x:Name="AgSourceTag" Style="{StaticResource BadgePill}" Margin="0,0,5,0" Visibility="Collapsed">
                        <TextBlock x:Name="AgSourceText" Text="官方待刷新" FontSize="10" FontWeight="SemiBold" Foreground="#B9C6DA"/>
                      </Border>
                  <StackPanel Orientation="Horizontal" VerticalAlignment="Center" ClipToBounds="True">
                      <Viewbox Width="20" Height="20" Margin="0,0,7,0" VerticalAlignment="Center">
                        <Canvas Width="24" Height="24">
                          <Path Fill="{StaticResource AgLogo}" Data="$($script:AntigravityIconData)"/>
                        </Canvas>
                      </Viewbox>
                    <TextBlock Text="Antigravity" FontWeight="SemiBold" Foreground="#F7F7F8" FontSize="16" VerticalAlignment="Center"/>
                      <TextBlock x:Name="AgPlanText" Text="未知套餐" MaxWidth="145" TextTrimming="CharacterEllipsis" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontSize="10.5" Foreground="#AAB8CF" Margin="7,1,0,0" VerticalAlignment="Center"/>
                  </StackPanel>
                </DockPanel>
              </Button>
              <Grid Margin="0,8,0,0">
                <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="20"/><ColumnDefinition/></Grid.ColumnDefinitions>
                <StackPanel x:Name="Ag5hTile" Grid.Column="0" Background="Transparent">
                  <TextBlock x:Name="Ag5hLabel" Text="5 小时剩余" Foreground="#C3C4C8" FontSize="12"/>
                  <Viewbox StretchDirection="DownOnly" HorizontalAlignment="Left">
                    <TextBlock x:Name="Ag5hVal" Text="—" FontWeight="SemiBold" FontSize="30" Foreground="#F5F8FF"/>
                  </Viewbox>
                  <Border x:Name="Ag5hTrack" Height="10" OpacityMask="{StaticResource MeterTicks}" Background="#24FFFFFF" Margin="0,6,0,2">
                    <Grid>
                      <Grid.ColumnDefinitions>
                        <ColumnDefinition x:Name="Ag5hFillCol" Width="0*"/>
                        <ColumnDefinition x:Name="Ag5hRemCol" Width="100*"/>
                      </Grid.ColumnDefinitions>
                      <Border x:Name="Ag5hBar" Background="$($script:ProviderColors.Ag.Mark)"/>
                    </Grid>
                  </Border>
                  <TextBlock x:Name="Ag5hPending" Text="额度待同步" Foreground="$($script:ProviderColors.Ag.Text)" FontSize="11.5" Margin="0,8,0,0" Visibility="Collapsed"/>
                  <Button x:Name="Ag5hAlertWrap" Tag="gemini-5h" Style="{StaticResource RowAction}" Margin="0,7,0,0" Visibility="Collapsed" ToolTip="查看对应趋势">
                    <DockPanel Margin="1,1">
                      <Ellipse DockPanel.Dock="Left" Width="5" Height="5" Margin="0,0,8,0" Fill="#EDB76F"/>
                      <TextBlock DockPanel.Dock="Right" Text="›" Foreground="#D4B48E" FontSize="15"/>
                      <TextBlock x:Name="Ag5hPace" Foreground="#FFD094" FontSize="11.5" TextWrapping="Wrap" VerticalAlignment="Center"/>
                    </DockPanel>
                  </Button>
                </StackPanel>
                <StackPanel x:Name="AgWkTile" Grid.Column="2" Background="Transparent">
                  <TextBlock x:Name="AgWkLabel" Text="每周剩余" Foreground="#C3C4C8" FontSize="12"/>
                  <Viewbox StretchDirection="DownOnly" HorizontalAlignment="Left">
                    <TextBlock x:Name="AgWkVal" Text="—" FontWeight="SemiBold" FontSize="30" Foreground="#F5F8FF"/>
                  </Viewbox>
                  <Border x:Name="AgWkTrack" Height="10" OpacityMask="{StaticResource MeterTicks}" Background="#24FFFFFF" Margin="0,6,0,2">
                    <Grid>
                      <Grid.ColumnDefinitions>
                        <ColumnDefinition x:Name="AgWkFillCol" Width="0*"/>
                        <ColumnDefinition x:Name="AgWkRemCol" Width="100*"/>
                      </Grid.ColumnDefinitions>
                      <Border x:Name="AgWkBar" Background="$($script:ProviderColors.Ag.Mark)"/>
                    </Grid>
                  </Border>
                  <TextBlock x:Name="AgWkPending" Text="额度待同步" Foreground="$($script:ProviderColors.Ag.Text)" FontSize="11.5" Margin="0,8,0,0" Visibility="Collapsed"/>
                  <Button x:Name="AgWkAlertWrap" Tag="gemini-weekly" Style="{StaticResource RowAction}" Margin="0,7,0,0" Visibility="Collapsed" ToolTip="查看对应趋势">
                    <DockPanel Margin="1,1">
                      <Ellipse DockPanel.Dock="Left" Width="5" Height="5" Margin="0,0,8,0" Fill="#EDB76F"/>
                      <TextBlock DockPanel.Dock="Right" Text="›" Foreground="#D4B48E" FontSize="15"/>
                      <TextBlock x:Name="AgWkPace" Foreground="#FFD094" FontSize="11.5" TextWrapping="Wrap" VerticalAlignment="Center"/>
                    </DockPanel>
                  </Button>
                </StackPanel>
              </Grid>
              <StackPanel x:Name="AgDetails" Visibility="Collapsed" Margin="0,9,0,0">
                <DockPanel Margin="0,2">
                  <TextBlock Text="5 小时" Foreground="#B4C1D5"/>
                  <TextBlock x:Name="Ag5hCd" Foreground="#EFF4FF" HorizontalAlignment="Right"/>
                </DockPanel>
                <DockPanel Margin="0,2">
                  <TextBlock Text="每周" Foreground="#B4C1D5"/>
                  <TextBlock x:Name="AgWkCd" Foreground="#EFF4FF" HorizontalAlignment="Right"/>
                </DockPanel>
                  <Border BorderBrush="#3D3E41" BorderThickness="0,1,0,0" Margin="0,12,0,0" Padding="0,9,0,0">
                    <WrapPanel>
                      <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                        <TextBlock Text="3P 共享" FontSize="11" Foreground="#B9C6DA" Margin="0,0,6,0" VerticalAlignment="Center"/>
                        <TextBlock x:Name="Ag3pSummaryText" Text="--" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontSize="11" Foreground="#FFFFFF" VerticalAlignment="Center"/>
                      </StackPanel>
                      <StackPanel Orientation="Horizontal" Margin="14,0,0,0" VerticalAlignment="Center">
                        <TextBlock Text="近 1h" FontSize="11" Foreground="#B9C6DA" Margin="0,0,6,0" VerticalAlignment="Center"/>
                        <TextBlock x:Name="Ag1hSummaryText" Text="--" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontSize="11" Foreground="#FFFFFF" VerticalAlignment="Center"/>
                      </StackPanel>
                    </WrapPanel>
                  </Border>
                <DockPanel Margin="0,6,0,0">
                      <Button DockPanel.Dock="Right" x:Name="BtnSyncAg" Style="{StaticResource CardActBtn}" ToolTip="同步 Antigravity 官方配额">
                        <Viewbox Width="12" Height="12">
                          <Canvas Width="24" Height="24">
                            <Path Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.7" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="$($script:LucideRefreshData)"/>
                          </Canvas>
                        </Viewbox>
                      </Button>
                      <TextBlock x:Name="AgAge" Text="" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontSize="10.5" Foreground="#AAB8CF" Margin="0" VerticalAlignment="Center"/>
                </DockPanel>
              </StackPanel>
            </StackPanel>
            </Border>

            <!-- DeepSeek -->
            <Border CornerRadius="13" BorderThickness="1" BorderBrush="$($script:ProviderColors.Ds.Rim)" Padding="13,9,13,13" Margin="0,5,0,4">
              <Border.Background>
                <LinearGradientBrush StartPoint="0,0" EndPoint="0.8,0.8">
                  <GradientStop Color="$($script:ProviderColors.Ds.Panel)" Offset="0"/>
                  <GradientStop Color="#202429" Offset="0.9"/>
                </LinearGradientBrush>
              </Border.Background>
            <StackPanel>
              <Button x:Name="DsToggle" Tag="Ds" Style="{StaticResource RowAction}" ToolTip="展开或收起DeepSeek明细">
                <DockPanel Height="32">
                  <TextBlock DockPanel.Dock="Right" x:Name="DsChevron" Text="⌄" FontSize="15" Foreground="#BFC0C4" Margin="6,0,3,5" VerticalAlignment="Center"/>
                  <TextBlock DockPanel.Dock="Right" x:Name="DsBalanceVal" Text="—" FontSize="20" MaxWidth="135" TextTrimming="CharacterEllipsis" FontWeight="SemiBold" Foreground="White" VerticalAlignment="Center"/>
                      <Border DockPanel.Dock="Right" x:Name="DsStatusTag" Style="{StaticResource BadgePill}" Margin="0,0,5,0" Visibility="Collapsed">
                        <TextBlock x:Name="DsStatusText" Text="可用" FontSize="10" FontWeight="SemiBold" Foreground="#070707"/>
                      </Border>
                  <StackPanel Orientation="Horizontal" VerticalAlignment="Center" ClipToBounds="True">
                      <Viewbox Width="20" Height="20" Margin="0,0,7,0" VerticalAlignment="Center">
                        <Canvas Width="50" Height="50">
                          <Path Fill="{StaticResource DsLogo}" Data="$($script:DeepSeekIconData)"/>
                        </Canvas>
                      </Viewbox>
                    <TextBlock Text="DeepSeek" FontWeight="SemiBold" Foreground="#F7F7F8" FontSize="16" VerticalAlignment="Center"/>

                  </StackPanel>
                </DockPanel>
              </Button>
              <Grid x:Name="DsBreakdown" Margin="0,8,0,0" Visibility="Collapsed">
                <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="20"/><ColumnDefinition/></Grid.ColumnDefinitions>
                <StackPanel Grid.Column="0">
                  <TextBlock Text="充值余额" Foreground="#C3C4C8" FontSize="12"/>
                  <Viewbox StretchDirection="DownOnly" HorizontalAlignment="Left" Height="40">
                    <TextBlock x:Name="DsToppedVal" Text="—" FontWeight="SemiBold" FontSize="30" Foreground="#FFFFFF"/>
                  </Viewbox>
                  <Grid Height="10" OpacityMask="{StaticResource MeterTicks}" Background="#24FFFFFF" Margin="0,6,0,2">
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition x:Name="DsToppedFillCol" Width="0*"/>
                      <ColumnDefinition x:Name="DsToppedRemCol" Width="100*"/>
                    </Grid.ColumnDefinitions>
                    <Border x:Name="DsToppedBar"/>
                  </Grid>
                  <TextBlock x:Name="DsToppedShare" Margin="0,8,0,0" Foreground="$($script:ProviderColors.Ds.Text)" FontSize="11.5"/>
                </StackPanel>
                <StackPanel Grid.Column="2">
                  <TextBlock Text="赠送余额" Foreground="#C3C4C8" FontSize="12"/>
                  <Viewbox StretchDirection="DownOnly" HorizontalAlignment="Left" Height="40">
                    <TextBlock x:Name="DsGrantedVal" Text="—" FontWeight="SemiBold" FontSize="30" Foreground="#FFFFFF"/>
                  </Viewbox>
                  <Grid Height="10" OpacityMask="{StaticResource MeterTicks}" Background="#24FFFFFF" Margin="0,6,0,2">
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition x:Name="DsGrantedFillCol" Width="0*"/>
                      <ColumnDefinition x:Name="DsGrantedRemCol" Width="100*"/>
                    </Grid.ColumnDefinitions>
                    <Border x:Name="DsGrantedBar"/>
                  </Grid>
                  <TextBlock x:Name="DsGrantedShare" Margin="0,8,0,0" Foreground="$($script:ProviderColors.Ds.Text)" FontSize="11.5"/>
                </StackPanel>
              </Grid>
              <StackPanel x:Name="DsDetails" Visibility="Collapsed" Margin="0,9,0,0">
                <TextBlock x:Name="DsSubText" Foreground="#CFD9E7" TextWrapping="Wrap"/>
                <DockPanel Margin="0,6,0,0">
                      <Button DockPanel.Dock="Right" x:Name="BtnRefreshDs" Style="{StaticResource CardActBtn}" ToolTip="仅刷新 DeepSeek 余额">
                        <Viewbox Width="12" Height="12">
                          <Canvas Width="24" Height="24">
                            <Path Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.7" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="$($script:LucideRefreshData)"/>
                          </Canvas>
                        </Viewbox>
                      </Button>
                      <TextBlock x:Name="DsKeySourceText" Text="" FontSize="10.5" Foreground="#AAB8CF" Margin="7,1,0,0" VerticalAlignment="Center"/>
                </DockPanel>
              </StackPanel>
            </StackPanel>
            </Border>
            <DockPanel Margin="2,8,0,0">
              <Button x:Name="ToggleAll" Content="展开全部" Foreground="#9BCAFF" DockPanel.Dock="Right" Style="{StaticResource RowAction}" Padding="8,4"/>
              <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
          <Ellipse x:Name="GlobalDot" Width="5" Height="5" Fill="#B9C6DA" Margin="0,1,6,0" VerticalAlignment="Center" Visibility="Collapsed"/>
          <TextBlock x:Name="UpdatedText" Text="同步中..." FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontSize="10" Foreground="#AAB8CF" Margin="6,2,0,0" VerticalAlignment="Center"/>
                <TextBlock x:Name="DispatchRecTag" Margin="10,0,4,0" Foreground="#B5C1D5"/>
                <TextBlock x:Name="DispatchRecText" Foreground="#BCC5D0" MaxWidth="114" TextTrimming="CharacterEllipsis"/>
              </StackPanel>
            </DockPanel>
            </StackPanel>

            <!-- ==================== VIEW 2: TRENDS ==================== -->
            <StackPanel x:Name="ViewTrends" Visibility="Collapsed">
              <UniformGrid Rows="1" Margin="-3,0">
                <Button x:Name="PoolBtnAgWk" Margin="3,0" Style="{StaticResource PoolPickBtn}" BorderBrush="$($script:ProviderColors.Ag.Mark)" Background="$($script:ProviderColors.Ag.Panel)">
                  <StackPanel HorizontalAlignment="Center">
                    <TextBlock Text="Gemini 周" FontSize="10.5" Foreground="#B9C6DA" HorizontalAlignment="Center"/>
                    <TextBlock x:Name="PoolValAgWk" Text="--" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontSize="12" FontWeight="Bold" Foreground="#FFFFFF" HorizontalAlignment="Center"/>
                  </StackPanel>
                </Button>
                <Button x:Name="PoolBtnAg5h" Margin="3,0" Style="{StaticResource PoolPickBtn}">
                  <StackPanel HorizontalAlignment="Center">
                    <TextBlock Text="Gemini 5h" FontSize="10.5" Foreground="#B9C6DA" HorizontalAlignment="Center"/>
                    <TextBlock x:Name="PoolValAg5h" Text="--" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontSize="12" FontWeight="Bold" Foreground="#FFFFFF" HorizontalAlignment="Center"/>
                  </StackPanel>
                </Button>
                <Button x:Name="PoolBtnCx5h" Margin="3,0" Style="{StaticResource PoolPickBtn}">
                  <StackPanel HorizontalAlignment="Center">
                    <TextBlock Text="Codex 5h" FontSize="10.5" Foreground="#B9C6DA" HorizontalAlignment="Center"/>
                    <TextBlock x:Name="PoolValCx5h" Text="--" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontSize="12" FontWeight="Bold" Foreground="#FFFFFF" HorizontalAlignment="Center"/>
                  </StackPanel>
                </Button>
                <Button x:Name="PoolBtnCxWk" Margin="3,0" Style="{StaticResource PoolPickBtn}">
                  <StackPanel HorizontalAlignment="Center">
                    <TextBlock Text="Codex 周" FontSize="10.5" Foreground="#B9C6DA" HorizontalAlignment="Center"/>
                    <TextBlock x:Name="PoolValCxWk" Text="--" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontSize="12" FontWeight="Bold" Foreground="#FFFFFF" HorizontalAlignment="Center"/>
                  </StackPanel>
                </Button>
              </UniformGrid>

              <!-- Burn-Down Chart Card -->
              <Border Style="{StaticResource CardBorder}">
                <StackPanel>
                  <Grid Margin="0,0,0,8">
                    <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                    <StackPanel Margin="0,0,6,0">
                      <TextBlock TextWrapping="Wrap" x:Name="ChartTitle" Text="Gemini 每周配额燃尽预测" FontSize="13" FontWeight="SemiBold" Foreground="#FFFFFF"/>
                      <TextBlock TextWrapping="Wrap" x:Name="ChartSub" Text="当前周期采样轨迹" FontSize="10.5" Foreground="#B9C6DA" Margin="0,1,0,0"/>
                    </StackPanel>
                    <Border Grid.Column="1" x:Name="ChartBadge" Style="{StaticResource BadgePill}" HorizontalAlignment="Right" VerticalAlignment="Top">
                      <TextBlock x:Name="ChartBadgeText" Text="--" FontSize="10.5" FontWeight="SemiBold" Foreground="#B9C6DA"/>
                    </Border>
                  </Grid>

                  <Grid MinHeight="114" MaxHeight="186" Margin="0,0,0,8">
                    <Viewbox Stretch="Uniform" VerticalAlignment="Center" HorizontalAlignment="Center">
                      <Canvas x:Name="BurnChartCanvas" Width="384" Height="186" ClipToBounds="True"/>
                    </Viewbox>
                    <TextBlock TextWrapping="Wrap" x:Name="BurnEmptyText" Text="暂无本周期历史曲线点，后台将随使用自动累计" FontSize="11.5" Foreground="#AAB8CF"
                               HorizontalAlignment="Center" VerticalAlignment="Center" Visibility="Collapsed"/>
                  </Grid>

                  <Border Background="#141619" BorderBrush="#3D3E41" BorderThickness="1" CornerRadius="9" Padding="10,7">
                    <Grid>
                      <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="*"/>
                      </Grid.ColumnDefinitions>
                      <StackPanel Grid.Column="0">
                        <TextBlock Text="平均消耗速度" FontSize="10" Foreground="#B9C6DA"/>
                        <TextBlock TextWrapping="Wrap" x:Name="ChartKpiRate" Text="--" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontSize="12" FontWeight="SemiBold" Foreground="#FFFFFF"/>
                      </StackPanel>
                      <StackPanel Grid.Column="1">
                        <TextBlock Text="耗尽预测" FontSize="10" Foreground="#B9C6DA"/>
                        <TextBlock TextWrapping="Wrap" x:Name="ChartKpiEta" Text="--" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontSize="12" FontWeight="SemiBold" Foreground="#FFFFFF"/>
                      </StackPanel>
                      <StackPanel Grid.Column="2">
                        <TextBlock Text="估算上限 / 重置" FontSize="10" Foreground="#B9C6DA"/>
                        <TextBlock TextWrapping="Wrap" x:Name="ChartKpiCap" Text="--" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontSize="12" FontWeight="SemiBold" Foreground="#FFFFFF"/>
                      </StackPanel>
                    </Grid>
                  </Border>
                </StackPanel>
              </Border>

              <!-- Reset Timeline Card -->
              <Border Style="{StaticResource CardBorder}">
                <StackPanel>
                  <Grid Margin="0,0,0,9">
                    <TextBlock Text="重置时间" FontSize="13" FontWeight="SemiBold" Foreground="#FFFFFF"/>
                    <TextBlock Text="按时间排序 · 进度为已过时间" FontSize="10.5" Foreground="#AAB8CF" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                  </Grid>
                  <StackPanel x:Name="ResetTimelinePanel"/>
                </StackPanel>
              </Border>
            </StackPanel>

            <!-- ==================== VIEW 3: BILLING ==================== -->
            <StackPanel x:Name="ViewBilling" Visibility="Collapsed">
              <UniformGrid Columns="4" Margin="0,2,0,9">
                <Button x:Name="BillTabOverview" Tag="Overview" Content="总览" Style="{StaticResource PoolPickBtn}" Foreground="#F2F6FF" FontSize="11.5" Margin="2,0"/>
                <Button x:Name="BillTabCodex" Tag="Codex" Content="Codex" Style="{StaticResource PoolPickBtn}" Foreground="#F2F6FF" FontSize="11.5" Margin="2,0"/>
                <Button x:Name="BillTabAg" Tag="Ag" Content="Antigravity" Style="{StaticResource PoolPickBtn}" Foreground="#F2F6FF" FontSize="11.5" Margin="2,0"/>
                <Button x:Name="BillTabDs" Tag="Ds" Content="DeepSeek" Style="{StaticResource PoolPickBtn}" Foreground="#F2F6FF" FontSize="11.5" Margin="2,0"/>
              </UniformGrid>
              <StackPanel x:Name="BillPageOverview">
                <TextBlock x:Name="BillScope" Foreground="#B9C6DA" TextWrapping="Wrap" Margin="2,4,0,1"/>
                <Border Style="{StaticResource CardBorder}">
                  <StackPanel>
                    <TextBlock Text="Codex · 同期等效 API 成本" Foreground="$($script:ProviderColors.Cx.Text)" FontWeight="SemiBold"/>
                    <TextBlock x:Name="BillSum0" Foreground="White" FontSize="23" FontWeight="SemiBold" Margin="0,2"/>
                    <TextBlock x:Name="BillNote0" Foreground="#C3C8D1" FontSize="11" TextWrapping="Wrap"/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource CardBorder}">
                  <StackPanel>
                    <TextBlock Text="Antigravity · 同期等效 API 成本" Foreground="$($script:ProviderColors.Ag.Text)" FontWeight="SemiBold"/>
                    <TextBlock x:Name="BillSum1" Foreground="White" FontSize="23" FontWeight="SemiBold" Margin="0,2"/>
                    <TextBlock x:Name="BillNote1" Foreground="#C3C8D1" FontSize="11" TextWrapping="Wrap"/>
                  </StackPanel>
                </Border>
                <Border Style="{StaticResource CardBorder}">
                  <StackPanel>
                    <TextBlock Text="DeepSeek · 当前余额" Foreground="$($script:ProviderColors.Ds.Text)" FontWeight="SemiBold"/>
                    <TextBlock x:Name="BillSum2" Foreground="White" FontSize="23" FontWeight="SemiBold" Margin="0,2"/>
                    <TextBlock x:Name="BillNote2" Foreground="#C3C8D1" FontSize="11" TextWrapping="Wrap"/>
                  </StackPanel>
                </Border>
                <TextBlock Text="等效费用为估算，非实际扣款。倍数按月费 × 同期天数 ÷ 30 折算。" TextWrapping="Wrap" Foreground="#AAB8CF" Margin="2,10,2,0" FontSize="11"/>
              </StackPanel>
              <StackPanel x:Name="BillPageProvider" Visibility="Collapsed">
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="9"/><ColumnDefinition/></Grid.ColumnDefinitions>
                  <Border x:Name="BillCostTile" CornerRadius="13" Padding="12,10" BorderThickness="1">
                    <StackPanel>
                      <TextBlock Text="本月等效 API 成本" Foreground="#D4DBE5" FontSize="11.5"/>
                      <Viewbox Height="36" StretchDirection="DownOnly" HorizontalAlignment="Left">
                        <TextBlock x:Name="BillCost" Foreground="White" FontWeight="SemiBold" FontSize="23"/>
                      </Viewbox>
                      <TextBlock x:Name="BillMultiple" FontWeight="SemiBold" FontSize="11.5"/>
                      <TextBlock x:Name="BillBaseline" Foreground="#BDC6D4" FontSize="10.5" Margin="0,5,0,0"/>
                    </StackPanel>
                  </Border>
                  <Border Grid.Column="2" CornerRadius="13" Padding="12,10" BorderThickness="1" BorderBrush="#28FFFFFF" Background="#12FFFFFF">
                    <StackPanel>
                      <TextBlock Text="缓存命中率" Foreground="#D4DBE5" FontSize="11.5"/>
                      <TextBlock x:Name="BillHit" Height="36" Foreground="White" FontWeight="SemiBold" FontSize="23"/>
                      <TextBlock x:Name="BillSaved" FontWeight="SemiBold" FontSize="11.5"/>
                      <TextBlock x:Name="BillReads" Foreground="#BDC6D4" FontSize="10.5" Margin="0,5,0,0"/>
                    </StackPanel>
                  </Border>
                </Grid>
                <UniformGrid Columns="3" Margin="0,14,0,2">
                  <StackPanel Margin="4,0">
                    <TextBlock Text="今日 Token" Foreground="#BCC5D0" FontSize="11.5"/>
                    <TextBlock x:Name="BillTokens0" Foreground="White" FontSize="17" FontWeight="SemiBold"/>
                    <TextBlock x:Name="BillUsd0" FontSize="11"/>
                  </StackPanel>
                  <StackPanel Margin="4,0">
                    <TextBlock Text="本周 Token" Foreground="#BCC5D0" FontSize="11.5"/>
                    <TextBlock x:Name="BillTokens1" Foreground="White" FontSize="17" FontWeight="SemiBold"/>
                    <TextBlock x:Name="BillUsd1" FontSize="11"/>
                  </StackPanel>
                  <StackPanel Margin="4,0">
                    <TextBlock Text="本月 Token" Foreground="#BCC5D0" FontSize="11.5"/>
                    <TextBlock x:Name="BillTokens2" Foreground="White" FontSize="17" FontWeight="SemiBold"/>
                    <TextBlock x:Name="BillUsd2" FontSize="11"/>
                  </StackPanel>
                </UniformGrid>
                <TextBlock x:Name="BillDetail" Foreground="#C3CBD6" FontSize="11" TextWrapping="Wrap" Margin="4,7,0,3"/>
                <Border Style="{StaticResource CardBorder}">
                  <StackPanel>
                    <DockPanel Margin="0,0,0,10">
                      <TextBlock Text="本月模型前五" FontWeight="SemiBold" Foreground="White" FontSize="13"/>
                      <TextBlock Text="按等效费用排序" Foreground="#B9C6DA" HorizontalAlignment="Right" VerticalAlignment="Center" FontSize="10.5"/>
                    </DockPanel>
                    <StackPanel x:Name="BillModels"/>
                    <TextBlock x:Name="BillEmpty" Text="本月暂无模型用量" Foreground="#BAC3CF"/>
                  </StackPanel>
                </Border>
                <TextBlock x:Name="BillCoverage" Margin="4,9,0,0" Foreground="#AFB8C5" TextWrapping="Wrap" FontSize="10.5"/>
              </StackPanel>
              <StackPanel x:Name="BillPageDs" Visibility="Collapsed">
              <TextBlock x:Name="BillDsBalance" TextWrapping="Wrap" Foreground="#B7D8FF" FontWeight="SemiBold" Margin="4,7"/>
              <Border Margin="0,9,0,0" Background="#12FFFFFF" BorderBrush="#28FFFFFF" BorderThickness="1" CornerRadius="12" Padding="11,9">
                <StackPanel>
                  <StackPanel VerticalAlignment="Center">
                    <TextBlock x:Name="BillDsTitle" Text="DeepSeek 14 日余额快照" FontSize="11.5" FontWeight="SemiBold" Foreground="#FFFFFF"/>
                    <TextBlock TextWrapping="Wrap" x:Name="BillDsSub" Text="余额快照将随使用留存" FontSize="10" Foreground="#B9C6DA" Margin="0,1,0,0"/>
                  </StackPanel>
                  <Canvas x:Name="DsSparkCanvas" Width="320" Height="72" Margin="0,12,0,0" HorizontalAlignment="Left" VerticalAlignment="Center"/>
                </StackPanel>
              </Border>
              </StackPanel>
            </StackPanel>
          </StackPanel>
        </Grid>
      </ScrollViewer>
      <TextBlock x:Name="CopyFeedback" Grid.RowSpan="2" IsHitTestVisible="False" Visibility="Collapsed" HorizontalAlignment="Center" VerticalAlignment="Top" Margin="0,38,0,0" Background="#EEF4FF" Foreground="#152236" Padding="12,5"/>
      <Border x:Name="MorePanel" Visibility="Collapsed" Grid.RowSpan="2" Margin="0,36,22,0" VerticalAlignment="Top" HorizontalAlignment="Right" Background="#23282A" CornerRadius="15" BorderBrush="#42FFFFFF" BorderThickness="1" Padding="6">
        <StackPanel>
          <Button x:Name="BtnCopy" Style="{StaticResource RowAction}" Padding="10,6" Margin="0,0,2,0" ToolTip="复制当前配额状态摘要">
            <StackPanel Orientation="Horizontal"><Viewbox Width="13" Height="13">
              <Canvas Width="24" Height="24">
                <Path x:Name="CopyIconPath" Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="$($script:LucideCopyData)"/>
              </Canvas>
            </Viewbox><TextBlock Margin="8,0,0,0" Text="复制摘要"/></StackPanel>
          </Button>
          <Button x:Name="BtnPin" Style="{StaticResource RowAction}" Padding="10,6" Margin="0,0,2,0" ToolTip="切换窗口置顶">
            <StackPanel Orientation="Horizontal"><Viewbox Width="13" Height="13">
              <Canvas Width="24" Height="24">
                <Path x:Name="PinIcon" Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="$($script:LucidePinData)"/>
              </Canvas>
            </Viewbox><TextBlock Margin="8,0,0,0" Text="切换置顶"/></StackPanel>
          </Button>
          <Button x:Name="BtnPill" Style="{StaticResource RowAction}" Padding="10,6" Margin="0,0,2,0" ToolTip="显示/隐藏悬浮胶囊" >
            <StackPanel Orientation="Horizontal"><Viewbox Width="13" Height="13">
              <Canvas Width="24" Height="24">
                <Path x:Name="PillIcon" Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="$($script:LucidePillData)"/>
              </Canvas>
            </Viewbox><TextBlock Margin="8,0,0,0" Text="显示或隐藏悬浮条"/></StackPanel>
          </Button>
          <Button x:Name="BtnSettings" Style="{StaticResource RowAction}" Padding="10,6" Margin="0,0,2,0" ToolTip="设置与校准">
            <StackPanel Orientation="Horizontal"><Viewbox Width="13" Height="13">
              <Canvas Width="24" Height="24">
                <Path Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="$($script:LucideSettingsData)"/>
              </Canvas>
            </Viewbox><TextBlock Margin="8,0,0,0" Text="设置"/></StackPanel>
          </Button>
        </StackPanel>
      </Border>
      </Grid>
    </Border>
  </Grid>
</Window>
"@
    $reader = New-Object System.Xml.XmlNodeReader $xaml
    $win = [Windows.Markup.XamlReader]::Load($reader)
    $win.Tag = @{ ActiveTab = 'monitor'; ActivePool = 'gemini-weekly'; LatestStatus = $null }
    if ([Windows.SystemParameters]::HighContrast) { $win.FindName('PanelFrame').Background = [Windows.Media.Brushes]::Black }
    foreach ($id in 'Overview','Codex','Ag','Ds') {
        $win.FindName('BillTab' + $id).add_Click({ param($sender, $e) Set-BillingPage ([Windows.Window]::GetWindow($sender)) $sender.Tag })
    }
    Set-BillingPage $win Overview
    Set-FlyoutActiveTab $win monitor
    Set-TrendsSelectedPool $win gemini-weekly
    return $win
}

function Show-QuotaTransition($element, [switch]$Unfold) {
    if (-not [System.Windows.SystemParameters]::ClientAreaAnimation -or [System.Windows.SystemParameters]::HighContrast) { return }
    $duration = [Windows.Duration]::new([TimeSpan]::FromMilliseconds(190))
    $fade = [Windows.Media.Animation.DoubleAnimation]::new(0.35, 1, $duration)
    $fade.FillBehavior = 'Stop'
    $element.BeginAnimation([Windows.UIElement]::OpacityProperty, $fade)
    if ($Unfold) {
        $element.Measure([Windows.Size]::new(300, [double]::PositiveInfinity))
        $expand = [Windows.Media.Animation.DoubleAnimation]::new(0, $element.DesiredSize.Height, $duration)
        $expand.DecelerationRatio = 1
        $expand.FillBehavior = 'Stop'
        $element.BeginAnimation([Windows.FrameworkElement]::MaxHeightProperty, $expand)
    }
    $shift = [Windows.Media.TranslateTransform]::new()
    $element.RenderTransform = $shift
    $motion = [Windows.Media.Animation.DoubleAnimation]::new(-5, 0, $duration)
    $motion.DecelerationRatio = 1
    $motion.FillBehavior = 'Stop'
    $shift.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $motion)
}

function Set-QuotaDetails($flyout, [string]$service) {
    $all = $flyout.FindName('ToggleAll')
    $expand = $all.Content -eq '展开全部'
    $complete = $true
    foreach ($id in 'Cx','Ag','Ds') {
        $details = $flyout.FindName($id + 'Details')
        if ($service -eq $id -or $service -eq 'All') {
            $open = if ($service -eq 'All') { $expand } else { $details.Visibility -ne 'Visible' }
            $details.Visibility = if ($open) { 'Visible' } else { 'Collapsed' }
            $flyout.FindName($id + 'Chevron').Text = if ($open) { '⌃' } else { '⌄' }
            if ($open) { Show-QuotaTransition $details }
        }
        if ($details.Visibility -ne 'Visible') { $complete = $false }
    }
    $all.Content = if ($complete) { '收起全部' } else { '展开全部' }
}

function Set-FlyoutActiveTab($flyout, [string]$TabName) {
    if (-not $flyout) { return }
    if ($TabName -notin @('monitor', 'trends', 'billing')) { $TabName = 'monitor' }
    if ($flyout.Tag -is [hashtable]) { $flyout.Tag.ActiveTab = $TabName }
    $flyout.FindName('BodyScroll').ScrollToTop()
    $map = @{
        monitor = @{ Btn = 'TabMonitor'; View = 'ViewMonitor' }
        trends  = @{ Btn = 'TabTrends';  View = 'ViewTrends' }
        billing = @{ Btn = 'TabBilling'; View = 'ViewBilling' }
    }

    foreach ($k in $map.Keys) {
        $isAct = ($k -eq $TabName)
        $btn = $flyout.FindName($map[$k].Btn)
        $view = $flyout.FindName($map[$k].View)
        if ($btn) {
            $btn.BorderBrush = if ($isAct) { Convert-HexBrush '#76E4CB' } else { [System.Windows.Media.Brushes]::Transparent }
            $btn.Foreground = Convert-HexBrush $(if ($isAct) { '#FFFFFF' } else { '#B9C6DA' })
            $btn.FontWeight = if ($isAct) { [System.Windows.FontWeights]::SemiBold } else { [System.Windows.FontWeights]::Medium }
        }
        if ($view) {
            $view.Visibility = if ($isAct) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
            if ($isAct -and $flyout.IsVisible) { Show-QuotaTransition $view }
        }
    }
}

function Set-TrendsSelectedPool($flyout, [string]$PoolId) {
    if (-not $flyout) { return }
    if ($PoolId -notin @('gemini-weekly', 'gemini-5h', 'codex-5h', 'codex-weekly')) { $PoolId = 'gemini-weekly' }
    if ($flyout.Tag -is [hashtable]) { $flyout.Tag.ActivePool = $PoolId }
    $btns = @{
        'gemini-weekly' = 'PoolBtnAgWk'
        'gemini-5h'     = 'PoolBtnAg5h'
        'codex-5h'      = 'PoolBtnCx5h'
        'codex-weekly'  = 'PoolBtnCxWk'
    }
    foreach ($k in $btns.Keys) {
        $btn = $flyout.FindName($btns[$k])
        if (-not $btn) { continue }
        $act = ($k -eq $PoolId)
        $palette = if ($k -like 'codex-*') { $script:ProviderColors.Cx } else { $script:ProviderColors.Ag }
        $btn.BorderBrush = Convert-HexBrush $(if ($act) { $palette.Mark } else { '#28FFFFFF' })
        $btn.Background  = Convert-HexBrush $(if ($act) { $palette.Panel } else { '#12FFFFFF' })
    }
}

function New-PillWindow {
    [xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" Title="AI Quota Pill"
        SizeToContent="WidthAndHeight"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ShowInTaskbar="False" ResizeMode="NoResize" Topmost="True" ShowActivated="False"
        SnapsToDevicePixels="True" UseLayoutRounding="True"
        TextOptions.TextFormattingMode="Ideal" TextOptions.TextRenderingMode="ClearType">
  <Window.Resources>
$script:QuotaSurfaceXaml
    <Style x:Key="PillActionBtn" TargetType="Button">
      <Setter Property="Height" Value="23"/>
      <Setter Property="Padding" Value="8,0"/>
      <Setter Property="Background" Value="{StaticResource RaisedButton}"/>
      <Setter Property="Foreground" Value="#F2F2F3"/>
      <Setter Property="BorderBrush" Value="#24FFFFFF"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="FontSize" Value="10.5"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="11.5" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#34FFFFFF"/>
                <Setter TargetName="Bd" Property="BorderBrush" Value="#46FFFFFF"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#141414"/>
                <Setter TargetName="Bd" Property="Opacity" Value="0.82"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ToolTip">
      <Setter Property="HasDropShadow" Value="False"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ToolTip">
            <Border Background="#F8151515" BorderBrush="#303030" BorderThickness="1" CornerRadius="10" Padding="10,5">
              <TextBlock Text="{TemplateBinding Content}" Foreground="#F4F4F4" FontFamily="Segoe UI Variable Text, Microsoft YaHei UI" FontSize="11.5"/>
            </Border>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <Grid>
    <Grid x:Name="PillCard" Margin="8" MinHeight="46" Cursor="Hand">
      <Border Style="{StaticResource PanelShadow}" CornerRadius="23"/>
      <Border x:Name="PanelFrame" CornerRadius="23" BorderThickness="1" Padding="13,0" Background="{StaticResource PanelSurface}" BorderBrush="{StaticResource PanelRim}">
    <StackPanel>
      <StackPanel Height="44" Orientation="Horizontal" VerticalAlignment="Center">
        <Ellipse x:Name="PillGlobalDot" Visibility="Collapsed" Width="5.5" Height="5.5" Fill="#7D7D7D" Opacity="0.92" Margin="0,0,10,0" VerticalAlignment="Center"/>

        <!-- Codex Ring -->
        <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
          <Grid Width="26" Height="26" VerticalAlignment="Center" Margin="0,0,7,0" Background="Transparent" RenderTransformOrigin="0.5,0.5">
            <Grid.RenderTransform><ScaleTransform ScaleX="1" ScaleY="1"/></Grid.RenderTransform>
            <Grid.Triggers>
              <EventTrigger RoutedEvent="UIElement.MouseEnter"><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleX)" To="1.15" Duration="0:0:0.14"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <DoubleAnimation Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleY)" To="1.15" Duration="0:0:0.14"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <DoubleAnimation Storyboard.TargetName="PillCxHalo" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.14"/>
              </Storyboard></BeginStoryboard></EventTrigger>
              <EventTrigger RoutedEvent="UIElement.MouseLeave"><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleX)" To="1" Duration="0:0:0.14"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <DoubleAnimation Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleY)" To="1" Duration="0:0:0.14"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <DoubleAnimation Storyboard.TargetName="PillCxHalo" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.14"/>
              </Storyboard></BeginStoryboard></EventTrigger>
            </Grid.Triggers>
            <Border x:Name="PillCxHalo" CornerRadius="13" Background="$($script:ProviderColors.Cx.Mark.Replace('#','#28'))" Opacity="0" IsHitTestVisible="False"/>
            <Canvas Width="26" Height="26" IsHitTestVisible="False">
              <Path x:Name="PillCx5hBg" Stroke="$($script:ProviderColors.Cx.Mark.Replace('#','#50'))" StrokeThickness="2.1" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
              <Path x:Name="PillCxWkBg" Stroke="$($script:ProviderColors.Cx.Mark.Replace('#','#50'))" StrokeThickness="2.1" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
              <Path x:Name="PillCx5hArc" Stroke="$($script:ProviderColors.Cx.Mark)" StrokeThickness="2.1" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
              <Path x:Name="PillCxWkArc" Stroke="$($script:ProviderColors.Cx.Mark)" StrokeThickness="2.1" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
            </Canvas>
            <Viewbox x:Name="PillCxIcon" Width="13" Height="13" Opacity="1" HorizontalAlignment="Center" VerticalAlignment="Center" IsHitTestVisible="False">
              <Canvas Width="24" Height="24">
                <Path Fill="{StaticResource CxLogo}" Data="$($script:CodexIconData)"/>
              </Canvas>
            </Viewbox>
            <Border x:Name="PillCxHit" Background="Transparent" ToolTipService.InitialShowDelay="120" ToolTipService.BetweenShowDelay="1200" ToolTipService.ShowDuration="15000" ToolTipService.Placement="Top" ToolTipService.VerticalOffset="-8"/>
            <Border x:Name="RiskCx" CornerRadius="7" Width="14" Height="14" Background="#FFD094" BorderBrush="#28292B" BorderThickness="1" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,-4,-4,0" Visibility="Hidden">
              <TextBlock Text="!" FontSize="10" FontWeight="Bold" Foreground="#472100" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
          </Grid>
          <TextBlock MinWidth="34" TextAlignment="Center" x:Name="PillCxVal" Text="--" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontWeight="SemiBold" FontSize="14" Foreground="#FFFFFF" VerticalAlignment="Center"/>
          <TextBlock x:Name="PillCxPeriod" Foreground="#BBC7DA" MinWidth="12" FontSize="10" VerticalAlignment="Center" Margin="1,0,0,0"/>
        </StackPanel>

        <Rectangle Width="1" Height="13" Fill="#34FFFFFF" Margin="11,0" VerticalAlignment="Center"/>

        <!-- Antigravity Ring -->
        <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
          <Grid Width="26" Height="26" VerticalAlignment="Center" Margin="0,0,7,0" Background="Transparent" RenderTransformOrigin="0.5,0.5">
            <Grid.RenderTransform><ScaleTransform ScaleX="1" ScaleY="1"/></Grid.RenderTransform>
            <Grid.Triggers>
              <EventTrigger RoutedEvent="UIElement.MouseEnter"><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleX)" To="1.15" Duration="0:0:0.14"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <DoubleAnimation Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleY)" To="1.15" Duration="0:0:0.14"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <DoubleAnimation Storyboard.TargetName="PillAgHalo" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.14"/>
              </Storyboard></BeginStoryboard></EventTrigger>
              <EventTrigger RoutedEvent="UIElement.MouseLeave"><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleX)" To="1" Duration="0:0:0.14"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <DoubleAnimation Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleY)" To="1" Duration="0:0:0.14"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <DoubleAnimation Storyboard.TargetName="PillAgHalo" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.14"/>
              </Storyboard></BeginStoryboard></EventTrigger>
            </Grid.Triggers>
            <Border x:Name="PillAgHalo" CornerRadius="13" Background="$($script:ProviderColors.Ag.Mark.Replace('#','#28'))" Opacity="0" IsHitTestVisible="False"/>
            <Canvas Width="26" Height="26" IsHitTestVisible="False">
              <Path x:Name="PillAg5hBg" Stroke="$($script:ProviderColors.Ag.Mark.Replace('#','#50'))" StrokeThickness="2.1" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
              <Path x:Name="PillAgWkBg" Stroke="$($script:ProviderColors.Ag.Mark.Replace('#','#50'))" StrokeThickness="2.1" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
              <Path x:Name="PillAg5hArc" Stroke="$($script:ProviderColors.Ag.Mark)" StrokeThickness="2.1" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
              <Path x:Name="PillAgWkArc" Stroke="$($script:ProviderColors.Ag.Mark)" StrokeThickness="2.1" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
            </Canvas>
            <Viewbox x:Name="PillAgIcon" Width="13" Height="13" Opacity="1" HorizontalAlignment="Center" VerticalAlignment="Center" IsHitTestVisible="False">
              <Canvas Width="24" Height="24">
                <Path Fill="{StaticResource AgLogo}" Data="$($script:AntigravityIconData)"/>
              </Canvas>
            </Viewbox>
            <Border x:Name="PillAgHit" Background="Transparent" ToolTipService.InitialShowDelay="120" ToolTipService.BetweenShowDelay="1200" ToolTipService.ShowDuration="15000" ToolTipService.Placement="Top" ToolTipService.VerticalOffset="-8"/>
            <Border x:Name="RiskAg" CornerRadius="7" Width="14" Height="14" Background="#FFD094" BorderBrush="#28292B" BorderThickness="1" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,-4,-4,0" Visibility="Hidden">
              <TextBlock Text="!" FontSize="10" FontWeight="Bold" Foreground="#472100" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
          </Grid>
          <TextBlock MinWidth="34" TextAlignment="Center" x:Name="PillAgVal" Text="--" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontWeight="SemiBold" FontSize="14" Foreground="#FFFFFF" VerticalAlignment="Center"/>
          <TextBlock x:Name="PillAgPeriod" Foreground="#BBC7DA" MinWidth="12" FontSize="10" VerticalAlignment="Center" Margin="1,0,0,0"/>
        </StackPanel>

        <Rectangle Width="1" Height="13" Fill="#34FFFFFF" Margin="11,0" VerticalAlignment="Center"/>

        <!-- DeepSeek Ring -->
        <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
          <Grid Width="26" Height="26" VerticalAlignment="Center" Margin="0,0,7,0" Background="Transparent" RenderTransformOrigin="0.5,0.5">
            <Grid.RenderTransform><ScaleTransform ScaleX="1" ScaleY="1"/></Grid.RenderTransform>
            <Grid.Triggers>
              <EventTrigger RoutedEvent="UIElement.MouseEnter"><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleX)" To="1.15" Duration="0:0:0.14"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <DoubleAnimation Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleY)" To="1.15" Duration="0:0:0.14"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <DoubleAnimation Storyboard.TargetName="PillDsHalo" Storyboard.TargetProperty="Opacity" To="1" Duration="0:0:0.14"/>
                <DoubleAnimation Storyboard.TargetName="PillDsArc" Storyboard.TargetProperty="StrokeThickness" To="2.8" Duration="0:0:0.11"/>
              </Storyboard></BeginStoryboard></EventTrigger>
              <EventTrigger RoutedEvent="UIElement.MouseLeave"><BeginStoryboard><Storyboard>
                <DoubleAnimation Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleX)" To="1" Duration="0:0:0.14"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <DoubleAnimation Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleY)" To="1" Duration="0:0:0.14"><DoubleAnimation.EasingFunction><CubicEase EasingMode="EaseOut"/></DoubleAnimation.EasingFunction></DoubleAnimation>
                <DoubleAnimation Storyboard.TargetName="PillDsHalo" Storyboard.TargetProperty="Opacity" To="0" Duration="0:0:0.14"/>
                <DoubleAnimation Storyboard.TargetName="PillDsArc" Storyboard.TargetProperty="StrokeThickness" To="2.1" Duration="0:0:0.11"/>
              </Storyboard></BeginStoryboard></EventTrigger>
            </Grid.Triggers>
            <Border x:Name="PillDsHalo" CornerRadius="13" Background="$($script:ProviderColors.Ds.Mark.Replace('#','#28'))" Opacity="0" IsHitTestVisible="False"/>
            <Canvas Width="26" Height="26" IsHitTestVisible="False">
              <Path x:Name="PillDsBg" Stroke="$($script:ProviderColors.Ds.Mark.Replace('#','#50'))" StrokeThickness="2.1" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
              <Path x:Name="PillDsArc" Stroke="$($script:ProviderColors.Ds.Mark)" StrokeThickness="2.1" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
            </Canvas>
            <Viewbox x:Name="PillDsIcon" Width="13" Height="13" Opacity="1" HorizontalAlignment="Center" VerticalAlignment="Center" IsHitTestVisible="False">
              <Canvas Width="50" Height="50">
                <Path Fill="{StaticResource DsLogo}" Data="$($script:DeepSeekIconData)"/>
              </Canvas>
            </Viewbox>
            <Border x:Name="PillDsHit" Background="Transparent" ToolTip="余额 · --" ToolTipService.InitialShowDelay="120" ToolTipService.BetweenShowDelay="1200" ToolTipService.ShowDuration="15000" ToolTipService.Placement="Bottom" ToolTipService.VerticalOffset="8"/>
            <Border x:Name="RiskDs" CornerRadius="7" Width="14" Height="14" Background="#FFD094" BorderBrush="#28292B" BorderThickness="1" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,-4,-4,0" Visibility="Hidden">
              <TextBlock Text="!" FontSize="10" FontWeight="Bold" Foreground="#472100" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
          </Grid>
          <TextBlock MinWidth="44" x:Name="PillDsText" Text="--" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontWeight="SemiBold" FontSize="14" Foreground="#FFFFFF" VerticalAlignment="Center"/>
        </StackPanel>

        <!-- Hover Micro Actions (Lucide Vectors) -->
        <StackPanel x:Name="PillHoverActions" Orientation="Horizontal" Visibility="Collapsed" Margin="10,0,0,0" VerticalAlignment="Center">
          <Button x:Name="BtnPillRefresh" Style="{StaticResource PillActionBtn}" Margin="0,0,4,0">
            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
              <Viewbox Width="10.5" Height="10.5" Margin="0,0,4,0" VerticalAlignment="Center">
                <Canvas Width="24" Height="24">
                  <Path Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.8" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="$($script:LucideRefreshData)"/>
                </Canvas>
              </Viewbox>
              <TextBlock Text="刷新" VerticalAlignment="Center"/>
            </StackPanel>
          </Button>
          <Button x:Name="BtnPillCopy" Style="{StaticResource PillActionBtn}">
            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
              <Viewbox Width="10.5" Height="10.5" Margin="0,0,4,0" VerticalAlignment="Center">
                <Canvas Width="24" Height="24">
                  <Path x:Name="PillCopyIconPath" Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.8" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="$($script:LucideCopyData)"/>
                </Canvas>
              </Viewbox>
              <TextBlock x:Name="PillCopyLabel" Text="复制" VerticalAlignment="Center"/>
            </StackPanel>
          </Button>
        </StackPanel>
      </StackPanel>
      <Button x:Name="IslandNotice" Visibility="Collapsed" Margin="0,0,0,10" Cursor="Hand" ToolTip="查看预警详情">
        <Button.Template>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Surface" Background="#38322B" CornerRadius="9" Padding="9,6">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Surface" Property="Background" Value="#39FFAD46"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Button.Template>
        <TextBlock x:Name="IslandMessage" Foreground="#FFD197" HorizontalAlignment="Center" FontSize="12" TextWrapping="Wrap" MaxWidth="242"/>
      </Button>
    </StackPanel>
      </Border>
    </Grid>

    <!-- Docked 3-Segment LED Strip with Generous Hit Target -->
    <Border x:Name="PillEdgeHit" Visibility="Collapsed" Background="#01000000" Width="180" Height="12" HorizontalAlignment="Left" VerticalAlignment="Top" Cursor="Hand">
      <Border x:Name="PillEdgeFrame" Width="168" Height="5" CornerRadius="2.5" Background="#191A1B" BorderBrush="#5D5E61" BorderThickness="0.7" Padding="4,1" HorizontalAlignment="Center" VerticalAlignment="Top">
        <Grid x:Name="PillEdgeSegGrid">
          <Grid.ColumnDefinitions>
            <ColumnDefinition Width="*"/>
            <ColumnDefinition Width="4"/>
            <ColumnDefinition Width="*"/>
            <ColumnDefinition Width="4"/>
            <ColumnDefinition Width="*"/>
          </Grid.ColumnDefinitions>
          <Border x:Name="PillLedCx" Grid.Column="0" Height="2.5" CornerRadius="1.25" Background="$($script:ProviderColors.Cx.Mark)"/>
          <Border x:Name="PillLedAg" Grid.Column="2" Height="2.5" CornerRadius="1.25" Background="$($script:ProviderColors.Ag.Mark)"/>
          <Border x:Name="PillLedDs" Grid.Column="4" Height="2.5" CornerRadius="1.25" Background="$($script:ProviderColors.Ds.Mark)"/>
        </Grid>
      </Border>
    </Border>
  </Grid>
</Window>
"@
    $reader = New-Object System.Xml.XmlNodeReader $xaml
    $pill = [Windows.Markup.XamlReader]::Load($reader)
    if ([Windows.SystemParameters]::HighContrast) { $pill.FindName('PanelFrame').Background = [Windows.Media.Brushes]::Black }
    if (-not [Windows.SystemParameters]::ClientAreaAnimation -or [Windows.SystemParameters]::HighContrast) {
        foreach ($id in 'Cx','Ag','Ds') {
            $pill.FindName("Pill$($id)Icon").Parent.Triggers.Clear()
            if ($id -ne 'Ds') {
                foreach ($period in '5h','Wk') { $pill.FindName("Pill$($id)$($period)Hit").Triggers.Clear() }
            }
        }
    }
    Set-ArcGaugePath ($pill.FindName('PillDsBg')) 100.0 13.0 13.0 10.2 -90.0 360.0
    foreach ($bgName in @('PillCx5hBg', 'PillAg5hBg')) { Set-ArcGaugePath ($pill.FindName($bgName)) 100.0 13.0 13.0 10.2 -138.0 96.0 }
    foreach ($bgName in @('PillCxWkBg', 'PillAgWkBg')) { Set-ArcGaugePath ($pill.FindName($bgName)) 100.0 13.0 13.0 10.2 180.0 -180.0 }
    Set-ArcGaugePath ($pill.FindName('PillDsArc')) 75.0 13.0 13.0 10.2 -90.0 360.0
    return $pill
}

function Set-WpfCopyFeedback($flyout, $pill, [string]$State) {
    $iconData = switch ($State) {
        'ok'   { $script:LucideCheckData }
        'fail' { $script:LucideCloseData }
        default { $script:LucideCopyData }
    }
    $geom = [System.Windows.Media.Geometry]::Parse($iconData)
    if ($flyout) {
        $p = $flyout.FindName('CopyIconPath')
        $feedback = $flyout.FindName('CopyFeedback')
        $feedback.Text = if ($State -eq 'ok') { '已复制摘要' } else { '复制失败' }
        $feedback.Visibility = if ($State -eq 'idle') { 'Collapsed' } else { 'Visible' }
        if ($p) { $p.Data = $geom }
    }
    if ($pill) {
        $pp = $pill.FindName('PillCopyIconPath')
        if ($pp) { $pp.Data = $geom }
        $lbl = $pill.FindName('PillCopyLabel')
        if ($lbl) {
            $lbl.Text = switch ($State) {
                'ok'   { '已复制' }
                'fail' { '失败' }
                default { '复制' }
            }
        }
    }
}

function Show-SettingsDialog($Status, [string]$BaseUrl, [string]$StartupShortcutPath, [bool]$ServerVerified, [scriptblock]$OnSaved) {
    if (-not $ServerVerified) {
        [System.Windows.MessageBox]::Show("本地服务身份未确认，已禁用设置提交。", 'AI Quota Monitor') | Out-Null
        return
    }
    $script:SettingsOpen = $true
    [xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" Title="AI Quota Monitor 设置"
        Width="440" SizeToContent="Height"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        WindowStartupLocation="CenterScreen" ShowInTaskbar="False" ResizeMode="NoResize" Topmost="True"
        SnapsToDevicePixels="True" UseLayoutRounding="True">
  <Window.Resources>
$script:QuotaSurfaceXaml
    <Style TargetType="TextBlock">
      <Setter Property="Foreground" Value="#B9C6DA"/>
      <Setter Property="FontSize" Value="11"/>
    </Style>
    <Style TargetType="TextBox">
      <Setter Property="Height" Value="30"/>
      <Setter Property="Background" Value="#1D1E20"/>
      <Setter Property="Foreground" Value="#FFFFFF"/>
      <Setter Property="CaretBrush" Value="#FFFFFF"/>
      <Setter Property="BorderBrush" Value="#4B4C50"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="8,5"/>
      <Setter Property="FontSize" Value="11.5"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TextBox">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8">
              <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsKeyboardFocused" Value="True">
                <Setter TargetName="Bd" Property="BorderBrush" Value="#97CCFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="PasswordBox">
      <Setter Property="Height" Value="30"/>
      <Setter Property="Background" Value="#1D1E20"/>
      <Setter Property="Foreground" Value="#FFFFFF"/>
      <Setter Property="CaretBrush" Value="#FFFFFF"/>
      <Setter Property="BorderBrush" Value="#4B4C50"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="8,5"/>
      <Setter Property="FontSize" Value="11.5"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="PasswordBox">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8">
              <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsKeyboardFocused" Value="True">
                <Setter TargetName="Bd" Property="BorderBrush" Value="#97CCFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="CheckBox">
      <Setter Property="Foreground" Value="#E5E5E5"/>
      <Setter Property="FontSize" Value="11.5"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Grid Background="Transparent">
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
              </Grid.ColumnDefinitions>
              <ContentPresenter Grid.Column="0" VerticalAlignment="Center" Margin="0,0,10,0"/>
              <Border x:Name="Track" Grid.Column="1" Width="34" Height="19" CornerRadius="9.5" Background="#494A4E" BorderBrush="#303030" BorderThickness="1" VerticalAlignment="Center">
                <Ellipse x:Name="Thumb" Width="13" Height="13" Fill="#B9C6DA" HorizontalAlignment="Left" Margin="2,0,0,0" VerticalAlignment="Center"/>
              </Border>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Track" Property="Background" Value="#50D5AC"/>
                <Setter TargetName="Track" Property="BorderBrush" Value="#76E1C5"/>
                <Setter TargetName="Thumb" Property="Fill" Value="#FFFFFF"/>
                <Setter TargetName="Thumb" Property="HorizontalAlignment" Value="Right"/>
                <Setter TargetName="Thumb" Property="Margin" Value="0,0,2,0"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Track" Property="BorderBrush" Value="#4E4E4E"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="SetSecBtn" TargetType="Button">
      <Setter Property="Height" Value="30"/>
      <Setter Property="Padding" Value="12,0"/>
      <Setter Property="Background" Value="#323336"/>
      <Setter Property="Foreground" Value="#E5E5E5"/>
      <Setter Property="BorderBrush" Value="#2D2D2D"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="FontSize" Value="11.5"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#34FFFFFF"/>
                <Setter TargetName="Bd" Property="BorderBrush" Value="#3D3D3D"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="SetPriBtn" TargetType="Button">
      <Setter Property="Height" Value="30"/>
      <Setter Property="Padding" Value="13,0"/>
      <Setter Property="Background" Value="#FFFFFF"/>
      <Setter Property="Foreground" Value="#070707"/>
      <Setter Property="BorderThickness" Value="0"/>
      <Setter Property="FontSize" Value="11.5"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" CornerRadius="8" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#E5E5E5"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="SetCloseBtn" TargetType="Button">
      <Setter Property="Width" Value="26"/>
      <Setter Property="Height" Value="26"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#B9C6DA"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#202020"/>
                <Setter TargetName="Bd" Property="BorderBrush" Value="#373737"/>
                <Setter Property="Foreground" Value="#FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <Grid Margin="10">
    <Border Style="{StaticResource PanelShadow}"/>
    <Border x:Name="PanelFrame" CornerRadius="16" BorderThickness="1" Padding="15" Background="{StaticResource PanelSurface}" BorderBrush="{StaticResource PanelRim}">
      <Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
      <Grid Margin="0,0,0,10">
        <TextBlock Text="监控设置" FontFamily="Segoe UI Variable Text, Segoe UI, Microsoft YaHei UI" FontWeight="SemiBold" FontSize="13.5" Foreground="#FFFFFF" VerticalAlignment="Center"/>
        <Button x:Name="SetClose" Style="{StaticResource SetCloseBtn}" HorizontalAlignment="Right">
          <Viewbox Width="13" Height="13">
            <Canvas Width="24" Height="24">
              <Path Stroke="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" StrokeThickness="1.7" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" Data="$($script:LucideCloseData)"/>
            </Canvas>
          </Viewbox>
        </Button>
      </Grid>
      <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel Margin="0,2,9,0">
      <TextBlock Text="DeepSeek API" FontWeight="SemiBold" Foreground="#97CCFF" Margin="0,10,0,3"/>
      <TextBlock x:Name="SetDsHint" Text="Key 来源: --" FontSize="10.5" Foreground="#B9C6DA" Margin="0,0,0,4"/>
      <PasswordBox x:Name="SetDsKey" Margin="0,0,0,8" ToolTip="留空表示保持原有 Key 或自动继承系统环境变量"/>
      <CheckBox x:Name="SetDsClear" Content="清除本机保存的 Key（恢复继承环境变量）" Margin="0,0,0,8" Visibility="Collapsed"/>

      <Grid Margin="0,0,0,9">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="8"/>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="8"/>
          <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>
        <StackPanel Grid.Column="0">
          <TextBlock Text="余额预警线" Margin="0,0,0,3"/>
          <TextBox x:Name="SetDsLow"/>
        </StackPanel>
        <StackPanel Grid.Column="2">
          <TextBlock Text="Codex 预警 (%)" Margin="0,0,0,3"/>
          <TextBox x:Name="SetCxWarn"/>
        </StackPanel>
        <StackPanel Grid.Column="4">
          <TextBlock Text="Antigravity 月费 ($)" Margin="0,0,0,3"/>
          <TextBox x:Name="SetSubUsd"/>
        </StackPanel>
      </Grid>

      <TextBlock Text="Codex 月费 ($) · 两项均可留空自动，填 0 关闭倍数" Margin="0,0,0,3"/>
      <TextBlock x:Name="SetReference" FontSize="11" Foreground="#B9C6DA" Margin="0,0,0,3"/>
      <TextBox x:Name="SetCxSubUsd"/>
      <TextBlock Text="Antigravity 官方与备选上限" FontWeight="SemiBold" Foreground="#97CCFF" Margin="0,10,0,4"/>
      <Grid Margin="0,0,0,8">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="10"/>
          <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>
        <StackPanel Grid.Column="0">
          <TextBlock Text="5 小时备选上限 ($)" Margin="0,0,0,3"/>
          <TextBox x:Name="SetAg5hCap"/>
        </StackPanel>
        <StackPanel Grid.Column="2">
          <TextBlock Text="周备选上限 ($)" Margin="0,0,0,3"/>
          <TextBox x:Name="SetAgWkCap"/>
        </StackPanel>
      </Grid>
      <CheckBox x:Name="SetAgMerge" Content="合并跨设备归档" Margin="0,2,0,6"/>
      <TextBox x:Name="SetAgDir" Margin="0,0,0,9" ToolTip="跨设备归档 JSON 目录"/>

      <TextBlock Text="桌面交互" FontWeight="SemiBold" Foreground="#97CCFF" Margin="0,10,0,4"/>
      <Grid Margin="0,0,0,8">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="10"/>
          <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>
        <StackPanel Grid.Column="0">
          <TextBlock Text="呼出热键（留空禁用）" Margin="0,0,0,3"/>
          <TextBox x:Name="SetHotkey" ToolTip="例如 Ctrl+Alt+Q，支持 Ctrl/Alt/Shift/Win + A-Z/0-9/F1-F12"/>
        </StackPanel>
        <StackPanel Grid.Column="2" VerticalAlignment="Bottom">
          <TextBlock x:Name="SetHotkeyStatus" Text="" FontSize="10" Foreground="#B9C6DA" Margin="0,0,0,6" TextWrapping="Wrap"/>
        </StackPanel>
      </Grid>
      <CheckBox x:Name="SetHoverOpen" Content="鼠标悬停胶囊时自动弹出主面板（不抢焦点）" Margin="0,0,0,8"/>

      <CheckBox x:Name="SetAutoStart" Content="Windows 开机自动启动（静默进托盘）" Margin="0,0,0,13"/>
      </StackPanel></ScrollViewer>
      <Grid Grid.Row="2" Margin="0,12,0,0">
        <Button x:Name="SetOpenWeb" Content="浏览器打开网页版" Style="{StaticResource SetSecBtn}" HorizontalAlignment="Left"/>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
          <Button x:Name="SetCancel" Content="取消" Style="{StaticResource SetSecBtn}" Margin="0,0,6,0"/>
          <Button x:Name="SetSave" Content="保存并刷新" Style="{StaticResource SetPriBtn}"/>
        </StackPanel>
      </Grid>
      </Grid>
    </Border>
  </Grid>
</Window>
"@
    $reader = New-Object System.Xml.XmlNodeReader $xaml
    $dlg = [Windows.Markup.XamlReader]::Load($reader)
    $dlg.MaxHeight = [System.Windows.SystemParameters]::WorkArea.Height - 12
    if ([Windows.SystemParameters]::HighContrast) { $dlg.FindName('PanelFrame').Background = [Windows.Media.Brushes]::Black }

    $cfg = $Status.config
    $agCfg = $cfg.antigravity
    $srcMap = @{
        'config' = '当前来自本机 config.json'
        'env' = '已自动继承进程环境变量 DEEPSEEK_API_KEY'
        'user_env' = '已自动继承 Windows 用户环境变量 DEEPSEEK_API_KEY'
        'deepseek_config' = '已自动继承 ~/.deepseek/config.json'
        'none' = '尚未检测到 Key（可在此覆盖填入）'
    }
    $keySrc = if ($cfg.deepseekKeySource) { $cfg.deepseekKeySource } else { 'none' }
    $dlg.FindName('SetDsHint').Text = ($srcMap[$keySrc] + $(if ($cfg.deepseekApiKeyHint) { " ($($cfg.deepseekApiKeyHint))" } else { '' }))
    $clearDsChk = $dlg.FindName('SetDsClear')
    $clearDsChk.IsChecked = $false
    $clearDsChk.Visibility = if ($keySrc -eq 'config') { 'Visible' } else { 'Collapsed' }
    $dlg.FindName('SetDsLow').Text = [string]$cfg.deepseekLowBalance
    $dlg.FindName('SetCxWarn').Text = [string]$cfg.codexWarnRemainingPct
    $dlg.FindName('SetCxSubUsd').Text = if (!$cfg.codexAutoMonthly) { [string]$cfg.codexSubscriptionUsd } else { '' }
    $dlg.FindName('SetSubUsd').Text = if (!$cfg.antigravityAutoMonthly) { [string]$cfg.subscriptionUsd } else { '' }
    $cxRef = Format-BillUsd $Status.codex.suggestedMonthlyUsd
    $agRef = Format-BillUsd $Status.antigravity.suggestedMonthlyUsd
    $dlg.FindName('SetReference').Text = "参考月费 · Codex $cxRef   Antigravity $agRef"
    $dlg.FindName('SetAg5hCap').Text = [string]$agCfg.fiveHourCapUsd
    $dlg.FindName('SetAgWkCap').Text = [string]$agCfg.weeklyCapUsd
    $dlg.FindName('SetAgMerge').IsChecked = [bool]$agCfg.mergeCrossDevice
    $dlg.FindName('SetAgDir').Text = [string]$agCfg.dataDir
    $dlg.FindName('SetHotkey').Text = if ($null -ne $cfg.hotkey) { [string]$cfg.hotkey } else { 'Ctrl+Alt+Q' }
    $dlg.FindName('SetHoverOpen').IsChecked = [bool]$cfg.pillHoverOpenFlyout
    if ($script:HotkeyStatusText) {
        $dlg.FindName('SetHotkeyStatus').Text = $script:HotkeyStatusText
    }
    $dlg.FindName('SetAutoStart').IsChecked = Test-Path -LiteralPath $StartupShortcutPath -PathType Leaf

    $closeAction = { $dlg.Close() }
    $dlg.FindName('SetClose').add_Click($closeAction)
    $dlg.FindName('SetCancel').add_Click($closeAction)
    $dlg.FindName('SetOpenWeb').add_Click({ Start-Process $BaseUrl })
    $dlg.FindName('SetSave').add_Click({
        $cxAuto = [string]::IsNullOrWhiteSpace($dlg.FindName('SetCxSubUsd').Text)
        $agAuto = [string]::IsNullOrWhiteSpace($dlg.FindName('SetSubUsd').Text)
        $dsLow = 0.0; $cxWarn = 0.0; $subUsd = [double]$cfg.subscriptionUsd; $cxSub = [double]$cfg.codexSubscriptionUsd; $ag5Cap = 0.0; $agWCap = 0.0
        if (-not [double]::TryParse($dlg.FindName('SetDsLow').Text, [ref]$dsLow) -or $dsLow -lt 0 -or
            -not [double]::TryParse($dlg.FindName('SetCxWarn').Text, [ref]$cxWarn) -or $cxWarn -lt 0 -or $cxWarn -gt 100 -or
            (!$cxAuto -and ![double]::TryParse($dlg.FindName('SetCxSubUsd').Text, [ref]$cxSub)) -or !(Test-FiniteNumber $cxSub) -or $cxSub -lt 0 -or $cxSub -gt 10000 -or
            (!$agAuto -and ![double]::TryParse($dlg.FindName('SetSubUsd').Text, [ref]$subUsd)) -or !(Test-FiniteNumber $subUsd) -or $subUsd -lt 0 -or $subUsd -gt 10000 -or
            -not [double]::TryParse($dlg.FindName('SetAg5hCap').Text, [ref]$ag5Cap) -or $ag5Cap -lt 0 -or
            -not [double]::TryParse($dlg.FindName('SetAgWkCap').Text, [ref]$agWCap) -or $agWCap -lt 0) {
            [System.Windows.MessageBox]::Show('请输入有效的非负数值（Codex 阈值为 0~100，月费为 0~10000）。', 'AI Quota Monitor') | Out-Null
            return
        }
        $hotkeyStr = $dlg.FindName('SetHotkey').Text.Trim()
        if (-not (Test-ValidHotkeyString $hotkeyStr)) {
            [System.Windows.MessageBox]::Show('热键格式无效，请使用 Ctrl+Alt+Q 形式（修饰键 Ctrl/Alt/Shift/Win + A-Z/0-9/F1-F12，或留空禁用）。', 'AI Quota Monitor') | Out-Null
            return
        }
        $payload = @{
            deepseekLowBalance = $dsLow
            codexWarnRemainingPct = $cxWarn
            codexAutoMonthly = $cxAuto
            antigravityAutoMonthly = $agAuto
            codexSubscriptionUsd = $cxSub
            subscriptionUsd = $subUsd
            hotkey = $hotkeyStr
            pillHoverOpenFlyout = [bool]$dlg.FindName('SetHoverOpen').IsChecked
            antigravity = @{
                fiveHourCapUsd = $ag5Cap
                weeklyCapUsd = $agWCap
                mergeCrossDevice = [bool]$dlg.FindName('SetAgMerge').IsChecked
                dataDir = $dlg.FindName('SetAgDir').Text.Trim()
            }
        }
        $newKey = $dlg.FindName('SetDsKey').Password.Trim()
        if ($newKey) { $payload.deepseekApiKey = $newKey }
        elseif ($clearDsChk.Visibility -eq 'Visible' -and $clearDsChk.IsChecked) { $payload.clearDeepseekApiKey = $true }

        $saveBtn = $dlg.FindName('SetSave')
        $saveBtn.IsEnabled = $false
        $saveBtn.Content = '保存中...'
        try {
            $script:RequestEpoch++
            $bodyJson = $payload | ConvertTo-Json -Depth 5
            $content = New-Object System.Net.Http.StringContent($bodyJson, [System.Text.Encoding]::UTF8, 'application/json')
            $acceptedStatus = $null
            try {
                $task = $script:HttpClient.PostAsync("$BaseUrl/api/config", $content)
                while (-not $task.IsCompleted) {
                    [System.Windows.Forms.Application]::DoEvents()
                    Start-Sleep -Milliseconds 30
                }
                $resp = $task.GetAwaiter().GetResult()
                try {
                    if (-not $resp.IsSuccessStatusCode) {
                        $errMsg = "HTTP $([int]$resp.StatusCode)"
                        try {
                            $errBytes = $resp.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
                            $errObj = ([System.Text.Encoding]::UTF8.GetString($errBytes)) | ConvertFrom-Json
                            if ($errObj -and $errObj.error) { $errMsg = [string]$errObj.error }
                        } catch { }
                        throw $errMsg
                    }
                    $respBytes = $resp.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
                    $respJson = [System.Text.Encoding]::UTF8.GetString($respBytes)
                    $acceptedStatus = $respJson | ConvertFrom-Json
                } finally { $resp.Dispose() }
            } finally { $content.Dispose() }

            $wantStartup = [bool]$dlg.FindName('SetAutoStart').IsChecked
            $hasStartup = Test-Path -LiteralPath $StartupShortcutPath -PathType Leaf
            if ($wantStartup -and -not $hasStartup) {
                Set-StartupShortcut -Enable $true
            } elseif (-not $wantStartup -and $hasStartup) {
                Set-StartupShortcut -Enable $false
            }
            $dlg.Close()
            if ($OnSaved) { & $OnSaved $acceptedStatus }
        } catch {
            [System.Windows.MessageBox]::Show("保存失败: $($_.Exception.Message)", 'AI Quota Monitor') | Out-Null
        } finally {
            $saveBtn.IsEnabled = $true
            $saveBtn.Content = '保存并刷新'
        }
    })
    try {
        [void]$dlg.ShowDialog()
    } finally {
        $script:SettingsOpen = $false
    }
}

function Get-PillSize($pill) {
    if ($pill -and $pill.ActualWidth -gt 4 -and $pill.ActualHeight -gt 4) {
        return @([double]$pill.ActualWidth, [double]$pill.ActualHeight)
    }
    if ($pill) {
        $hit = $pill.FindName('PillEdgeHit')
        if ($hit -and $hit.Visibility -eq [System.Windows.Visibility]::Visible) {
            return @([double]$hit.Width, [double]$hit.Height)
        }
    }
    return @(308.0, 60.0)
}

function Get-PillDockEdge($pill, [double]$Threshold = 18.0, $ScreenWorkArea = $null) {
    if (-not $pill) { return 'none' }
    $sz = Get-PillSize $pill
    $pw = $sz[0]; $ph = $sz[1]
    $wa = if ($ScreenWorkArea) { $ScreenWorkArea } else { Get-WorkAreaForRect $pill.Left $pill.Top $pw $ph $pill }
    $candidates = @(@(
        [pscustomobject]@{ Edge = 'top';   Dist = [math]::Max(0.0, $pill.Top - $wa.Top);            Order = 0 }
        [pscustomobject]@{ Edge = 'right'; Dist = [math]::Max(0.0, $wa.Right - ($pill.Left + $pw)); Order = 1 }
        [pscustomobject]@{ Edge = 'left';  Dist = [math]::Max(0.0, $pill.Left - $wa.Left);          Order = 2 }
    ) | Where-Object { $_.Dist -le $Threshold } | Sort-Object Dist, Order)
    if ($candidates.Count -gt 0) { return $candidates[0].Edge }
    return 'none'
}

function Set-PillEdgeGlowColor($pill, [string]$HexColor) {
    if (-not $pill -or -not $HexColor) { return }
    $led = $pill.FindName('PillLedAg')
    if ($led) { $led.Background = Convert-HexBrush $HexColor }
}

# Each provider can advertise one or both slots. Older snapshots have no activeWindows.
function Get-QuotaPeriods($pool, [string]$prefix) {
    $codex = $prefix -eq 'Cx'
    $provider = if ($codex) { 'Codex' } else { 'Gemini' }
    $keys = if ($codex) { 'primary','secondary' } else { 'fiveHour','weekly' }
    foreach ($key in $keys) {
        if ($null -ne $pool.activeWindows -and $key -notin $pool.activeWindows) { continue }
        $short = $key -eq $keys[0]
        $win = $pool.$key
        $mins = if ($win.windowMinutes -gt 0) { [double]$win.windowMinutes } elseif ($short) { 300 } else { 10080 }
        $period = if ($mins -eq 10080) { '每周' } elseif ($mins % 60) { "$mins 分钟" } else { "$($mins / 60) 小时" }
        $compact = if ($mins -eq 10080) { '周' } elseif ($mins % 60) { "${mins}m" } else { "$($mins / 60)h" }
        $slot = if ($short) { '5h' } else { 'Wk' }
        $id = $provider.ToLowerInvariant() + $(if ($short) { '-5h' } else { '-weekly' })
        @{
            Id = $prefix + $slot; PoolId = $id; Key = $key; Prefix = $prefix; Slot = $slot
            Provider = $provider; Win = $win; Compact = $compact; Period = $period
            WindowMs = $mins * 60000.0; Threshold = $(if ($short) { 1.0 } else { 12.0 })
        }
    }
}

function Set-QuotaLayout($flyout, [string]$Prefix, [bool]$hasShort, [bool]$hasWeek) {
    $t5 = $flyout.FindName("${Prefix}5hTile")
    $tw = $flyout.FindName("${Prefix}WkTile")
    $t5.Visibility = if ($hasShort) { 'Visible' } else { 'Collapsed' }
    $tw.Visibility = if ($hasWeek) { 'Visible' } else { 'Collapsed' }
    $flyout.FindName("${Prefix}5hCd").Parent.Visibility = $t5.Visibility
    $flyout.FindName("${Prefix}WkCd").Parent.Visibility = $tw.Visibility
    [System.Windows.Controls.Grid]::SetColumnSpan($t5, $(if ($hasShort -and !$hasWeek) { 3 } else { 1 }))
    [System.Windows.Controls.Grid]::SetColumn($tw, $(if ($hasWeek -and !$hasShort) { 0 } else { 2 }))
    [System.Windows.Controls.Grid]::SetColumnSpan($tw, $(if ($hasWeek -and !$hasShort) { 3 } else { 1 }))
}

function Get-IslandRisks($status, [long]$nowMs) {
    $cx = $status.codex
    $ag = $status.antigravity
    $warn = if ($null -ne $status.config.codexWarnRemainingPct) { $status.config.codexWarnRemainingPct } else { 20 }
    $active = @(Get-QuotaPeriods $cx 'Cx') + @(Get-QuotaPeriods $ag 'Ag')
    foreach ($item in $active) {
        $w = $item.Win
        $source = if ($item.Prefix -eq 'Cx') { $cx } else { $ag }
        $item.Label = $item.Provider + ' ' + $item.Period
        $item.Minutes = $item.Threshold * 60
        if ($source.status -ne 'ok' -or $w.quotaSource -eq 'tokens' -or
            (Test-WindowExpired $w $nowMs) -or -not (Test-FiniteNumber $w.remainingPercent)) { continue }
        $pace = Resolve-WpfPacingState $w $nowMs
        $minutes = ($pace.EtaMs - $nowMs) / 60000.0
        $level = 1
        $eta = [long]::MaxValue
        if ($pace.Kind -eq 'exhausted') {
            $message = '已耗尽'
            $level = 3
        } elseif ($pace.Kind -eq 'will_exhaust' -and $minutes -le $item.Minutes) {
            $message = "预计 $($pace.Text)"
            $eta = $pace.EtaMs
            if ($minutes -le 15 -or $w.remainingPercent -le 10) { $level = 2 }
        } elseif ($w.remainingPercent -le $warn) {
            $message = "仅剩 $([math]::Round([double]$w.remainingPercent))%"
            if ($w.remainingPercent -le 10) { $level = 2 }
        } else { continue }
        [pscustomobject]@{ Id=$item.Id; Cycle=$w.resetsAt; Level=$level; Eta=$eta; Text="$($item.Label) · $message" }
    }
    $ds = $status.deepseek
    if ($ds.status -ne 'ok' -or -not $ds.balances) { return }
    $balance = $ds.balances | Where-Object currency -eq 'CNY' | Select-Object -First 1
    if (-not $balance) { $balance = $ds.balances[0] }
    $low = if ($null -ne $status.config.deepseekLowBalance) { $status.config.deepseekLowBalance } else { 10 }
    if ($ds.isAvailable -eq $false -or ((Test-FiniteNumber $balance.totalBalance) -and $balance.totalBalance -le $low)) {
        $unavailable = $ds.isAvailable -eq $false
        $message = if ($unavailable) { '账户不可用' } else { '余额偏低' }
        [pscustomobject]@{ Id='Ds'; Cycle=$balance.currency; Level=(1 + [int]$unavailable); Eta=[long]::MaxValue; Text="DeepSeek · $message" }
    }
}

function Set-PillLedSegments($pill, [string]$CxColor, [string]$AgColor, [string]$DsColor) {
    if (-not $pill) { return }
    $map = @{ PillLedCx = $CxColor; PillLedAg = $AgColor; PillLedDs = $DsColor }
    foreach ($k in $map.Keys) {
        $el = $pill.FindName($k)
        if ($el -and $map[$k]) { $el.Background = Convert-HexBrush $map[$k] }
    }
}

function Get-PillToneHex([double]$remPct, [double]$warnPct, [string]$normal) {
    if ($remPct -le 10.0) { return '#FF938C' }
    if ($remPct -le $warnPct) { return '#FFD094' }
    return $normal
}

function Set-PillSegment($pill, [string]$Prefix, [string]$Key, [string]$Label, $Info, [double]$WarnPct, [bool]$Single=$false, [bool]$Visible=$true) {
    $arc = $pill.FindName("Pill$Prefix${Key}Arc")
    $bg = $pill.FindName("Pill$Prefix${Key}Bg")
    $arc.Visibility = if ($Visible) { 'Visible' } else { 'Collapsed' }
    $bg.Visibility = $arc.Visibility
    if (!$Visible) { return }
    if ($Single) { $start = -90.0; $sweep = 360.0 }
    elseif ($Key -eq '5h') { $start = -138.0; $sweep = 96.0 }
    else { $start = 180.0; $sweep = -180.0 }
    Set-ArcGaugePath $bg 100.0 13.0 13.0 10.2 $start $sweep
    if ($Info -and $Info.State -eq 'ok') { $pct = [double]$Info.Rem; $col = Get-PillToneHex $pct $WarnPct $script:ProviderColors[$Prefix].Mark; $tip = ("$Label · 剩余 {0:0}%" -f $pct) }
    elseif ($Info -and $Info.State -eq 'expired') { $pct = [double]$Info.Rem; $col = '#484848'; $tip = "$Label · 已重置 · 待同步" }
    else { $pct = 0.0; $col = '#484848'; $tip = "$Label · 暂无数据" }
    $arc.Stroke = Convert-HexBrush $col
    Set-ArcGaugePath $arc $pct 13.0 13.0 10.2 $start $sweep
    return $tip
}

function Set-PillHoverState($pill, [bool]$ShowActions, [string]$DockEdge = 'none', [double]$AnchorCoord = [double]::NaN) {
    if (-not $pill) { return }
    $act = $pill.FindName('PillHoverActions')
    $card = $pill.FindName('PillCard')
    if (-not $act -or -not $card -or $card.Visibility -ne [System.Windows.Visibility]::Visible) { return }
    $wantVis = if ($ShowActions) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
    if ($act.Visibility -eq $wantVis) { return }

    $oldW = if ($pill.ActualWidth -gt 40) { [double]$pill.ActualWidth } else { 308.0 }
    $oldH = if ($pill.ActualHeight -gt 16) { [double]$pill.ActualHeight } else { 60.0 }
    $centerX = if ($DockEdge -eq 'top' -and -not [double]::IsNaN($AnchorCoord)) { $AnchorCoord } elseif (-not [double]::IsNaN($pill.Left)) { $pill.Left + $oldW / 2.0 } else { $AnchorCoord }
    $centerY = if (($DockEdge -eq 'left' -or $DockEdge -eq 'right') -and -not [double]::IsNaN($AnchorCoord)) { $AnchorCoord } elseif (-not [double]::IsNaN($pill.Top)) { $pill.Top + $oldH / 2.0 } else { [double]::NaN }
    $act.Visibility = $wantVis
    $pill.UpdateLayout()
    if (-not [double]::IsNaN($pill.Left) -and -not [double]::IsNaN($pill.Top)) {
        $newW = if ($pill.ActualWidth -gt 40) { [double]$pill.ActualWidth } else { $oldW }
        $newH = if ($pill.ActualHeight -gt 16) { [double]$pill.ActualHeight } else { $oldH }
        $wa = Get-WorkAreaForRect $pill.Left $pill.Top $newW $newH $pill
        if ($DockEdge -eq 'left') {
            $pill.Left = $wa.Left
            if (-not [double]::IsNaN($centerY)) {
                $pill.Top = [math]::Max($wa.Top + 4, [math]::Min($wa.Bottom - $newH - 4, $centerY - $newH / 2.0))
            }
        } elseif ($DockEdge -eq 'right') {
            $pill.Left = $wa.Right - $newW
            if (-not [double]::IsNaN($centerY)) {
                $pill.Top = [math]::Max($wa.Top + 4, [math]::Min($wa.Bottom - $newH - 4, $centerY - $newH / 2.0))
            }
        } elseif (-not [double]::IsNaN($centerX)) {
            $pill.Left = [math]::Max($wa.Left + 4, [math]::Min($wa.Right - $newW - 4, $centerX - $newW / 2.0))
        }
    }
}

function Set-PillVisualState($pill, [string]$Edge, [bool]$Collapsed, [double]$AnchorCoord = [double]::NaN, $ScreenWorkArea = $null) {
    if (-not $pill) { return }
    if ($Edge -notin @('top', 'left', 'right', 'none')) { $Edge = 'none' }
    $card = $pill.FindName('PillCard')
    $hit  = $pill.FindName('PillEdgeHit')
    $frame = $pill.FindName('PillEdgeFrame')

    $wa = if ($ScreenWorkArea) {
        $ScreenWorkArea
    } elseif (-not [double]::IsNaN($pill.Left) -and -not [double]::IsNaN($pill.Top)) {
        $cur = Get-PillSize $pill
        Get-WorkAreaForRect $pill.Left $pill.Top $cur[0] $cur[1] $pill
    } else {
        Get-DpiWorkAreaForScreen ([System.Windows.Forms.Screen]::PrimaryScreen) $pill
    }

    $card.Margin = switch ($Edge) {
        'top'   { New-Object System.Windows.Thickness(8, 0, 8, 8) }
        'left'  { New-Object System.Windows.Thickness(0, 8, 8, 8) }
        'right' { New-Object System.Windows.Thickness(8, 8, 0, 8) }
        default { New-Object System.Windows.Thickness(8, 8, 8, 8) }
    }

    if ($Collapsed -and $Edge -ne 'none') {
        $act = $pill.FindName('PillHoverActions')
        if ($act) { $act.Visibility = [System.Windows.Visibility]::Collapsed }
        $card.Visibility = [System.Windows.Visibility]::Collapsed
        $hit.Visibility  = [System.Windows.Visibility]::Visible
        $segGrid = $pill.FindName('PillEdgeSegGrid')
        if ($Edge -eq 'top') {
            $hit.Width = 180; $hit.Height = 12
            $frame.Width = 168; $frame.Height = 5
            $frame.HorizontalAlignment = 'Center'; $frame.VerticalAlignment = 'Top'
            $frame.Margin = New-Object System.Windows.Thickness(0, 1, 0, 0)
            $frame.Padding = New-Object System.Windows.Thickness(4, 1, 4, 1)
            if ($segGrid) { $segGrid.LayoutTransform = [System.Windows.Media.Transform]::Identity }
        } elseif ($Edge -eq 'left') {
            $hit.Width = 12; $hit.Height = 120
            $frame.Width = 5; $frame.Height = 108
            $frame.HorizontalAlignment = 'Left'; $frame.VerticalAlignment = 'Center'
            $frame.Margin = New-Object System.Windows.Thickness(1, 0, 0, 0)
            $frame.Padding = New-Object System.Windows.Thickness(1, 4, 1, 4)
            if ($segGrid) { $segGrid.LayoutTransform = New-Object System.Windows.Media.RotateTransform(90) }
        } else {
            $hit.Width = 12; $hit.Height = 120
            $frame.Width = 5; $frame.Height = 108
            $frame.HorizontalAlignment = 'Right'; $frame.VerticalAlignment = 'Center'
            $frame.Margin = New-Object System.Windows.Thickness(0, 0, 1, 0)
            $frame.Padding = New-Object System.Windows.Thickness(1, 4, 1, 4)
            if ($segGrid) { $segGrid.LayoutTransform = New-Object System.Windows.Media.RotateTransform(90) }
        }
        $pill.UpdateLayout()
        $hw = if ($pill.ActualWidth -gt 4) { [double]$pill.ActualWidth } else { [double]$hit.Width }
        $hh = if ($pill.ActualHeight -gt 4) { [double]$pill.ActualHeight } else { [double]$hit.Height }
        if ($Edge -eq 'top') {
            $a = if ([double]::IsNaN($AnchorCoord)) { $wa.Left + $wa.Width / 2.0 } else { $AnchorCoord }
            if ($wa.Width -gt 350) { $a = [math]::Max($wa.Left + 175, [math]::Min($wa.Right - 175, $a)) }
            $pill.Left = [math]::Max($wa.Left + 4, [math]::Min($wa.Right - $hw - 4, $a - $hw / 2.0))
            $pill.Top = $wa.Top
        } else {
            $a = if ([double]::IsNaN($AnchorCoord)) { $wa.Top + $wa.Height / 2.0 } else { $AnchorCoord }
            if ($wa.Height -gt 120) { $a = [math]::Max($wa.Top + 60, [math]::Min($wa.Bottom - 60, $a)) }
            $pill.Top = [math]::Max($wa.Top + 4, [math]::Min($wa.Bottom - $hh - 4, $a - $hh / 2.0))
            $pill.Left = if ($Edge -eq 'left') { $wa.Left } else { $wa.Right - $hw }
        }
    } else {
        $hit.Visibility  = [System.Windows.Visibility]::Collapsed
        $card.Visibility = [System.Windows.Visibility]::Visible
        $pill.UpdateLayout()
        $pw = if ($pill.ActualWidth -gt 40) { [double]$pill.ActualWidth } else { 308.0 }
        $ph = if ($pill.ActualHeight -gt 16) { [double]$pill.ActualHeight } else { 60.0 }
        if ($Edge -eq 'top') {
            $a = if ([double]::IsNaN($AnchorCoord)) { $wa.Left + $wa.Width / 2.0 } else { $AnchorCoord }
            $pill.Left = [math]::Max($wa.Left + 4, [math]::Min($wa.Right - $pw - 4, $a - $pw / 2.0))
            $pill.Top = $wa.Top
        } elseif ($Edge -eq 'left') {
            $a = if ([double]::IsNaN($AnchorCoord)) { $wa.Top + $wa.Height / 2.0 } else { $AnchorCoord }
            $pill.Left = $wa.Left
            $pill.Top = [math]::Max($wa.Top + 4, [math]::Min($wa.Bottom - $ph - 4, $a - $ph / 2.0))
        } elseif ($Edge -eq 'right') {
            $a = if ([double]::IsNaN($AnchorCoord)) { $wa.Top + $wa.Height / 2.0 } else { $AnchorCoord }
            $pill.Left = $wa.Right - $pw
            $pill.Top = [math]::Max($wa.Top + 4, [math]::Min($wa.Bottom - $ph - 4, $a - $ph / 2.0))
        } elseif (-not [double]::IsNaN($pill.Left) -and -not [double]::IsNaN($pill.Top)) {
            $pill.Left = [math]::Max($wa.Left, [math]::Min($wa.Right - $pw, $pill.Left))
            $pill.Top  = [math]::Max($wa.Top,  [math]::Min($wa.Bottom - $ph, $pill.Top))
        }
    }
}

function Position-FlyoutWindow($flyout, $pill) {
    $wa = $null
    if ($pill -and $pill.IsVisible) {
        $sz = Get-PillSize $pill
        $wa = Get-WorkAreaForRect $pill.Left $pill.Top $sz[0] $sz[1] $pill
    } else {
        $wa = Get-DpiWorkAreaForScreen ([System.Windows.Forms.Screen]::PrimaryScreen) $flyout
    }
    $scroll = $flyout.FindName('BodyScroll')
    if ($scroll -and $wa) {
        $scroll.MaxHeight = [math]::Max(220.0, $wa.Height - 120.0)
    }
    if ($wa -and $wa.Width -lt 440.0) {
        $flyout.Width = [math]::Max(320.0, $wa.Width - 16.0)
    } else {
        $flyout.Width = 440.0
    }
    $flyout.UpdateLayout()
    $w = if ($flyout.ActualWidth -gt 100) { [double]$flyout.ActualWidth } else { [double]$flyout.Width }
    $h = if ($flyout.ActualHeight -gt 100) { [double]$flyout.ActualHeight } else { 620.0 }
    if ($pill -and $pill.IsVisible) {
        $sz = Get-PillSize $pill
        $pw = $sz[0]; $ph = $sz[1]
        $fitsRight = ($pill.Left + $pw + 6 + $w) -le ($wa.Right - 8)
        $fitsLeft  = ($pill.Left - $w - 6) -ge ($wa.Left + 8)
        if ($pill.Left -le $wa.Left + 24 -and $fitsRight) {
            $left = $pill.Left + $pw + 6
            $top = $pill.Top
        } elseif (($wa.Right - ($pill.Left + $pw)) -le 24 -and $fitsLeft) {
            $left = $pill.Left - $w - 6
            $top = $pill.Top
        } else {
            $left = $pill.Left + ($pw - $w) / 2.0
            $top = $pill.Top - $h - 4
            if ($top -lt $wa.Top + 8) { $top = $pill.Top + $ph + 4 }
        }
        $maxLeft = [math]::Max($wa.Left + 4, $wa.Right - $w - 4)
        $maxTop  = [math]::Max($wa.Top + 4,  $wa.Bottom - $h - 4)
        $flyout.Left = [math]::Max($wa.Left + 4, [math]::Min($maxLeft, $left))
        $flyout.Top  = [math]::Max($wa.Top + 4,  [math]::Min($maxTop,  $top))
    } else {
        $flyout.Left = [math]::Max($wa.Left + 8, $wa.Right - $w - 10)
        $flyout.Top  = [math]::Max($wa.Top + 8,  $wa.Bottom - $h - 10)
    }
}

function Set-SourcePillStyle($borderEl, $textEl, [string]$Text, [string]$Level) {
    if (-not $borderEl -or -not $textEl) { return }
    $textEl.Text = $Text
    switch ($Level) {
        'danger' {
            $borderEl.Background = Convert-HexBrush '#472C38'
            $borderEl.BorderBrush = Convert-HexBrush '#472C38'
            $textEl.Foreground = Convert-HexBrush '#FFABA4'
        }
        'warn' {
            $borderEl.Background = Convert-HexBrush '#393A3D'
            $borderEl.BorderBrush = Convert-HexBrush '#505155'
            $textEl.Foreground = Convert-HexBrush '#FFFFFF'
        }
        default {
            $borderEl.Background = Convert-HexBrush '#323336'
            $borderEl.BorderBrush = Convert-HexBrush '#444548'
            $textEl.Foreground = Convert-HexBrush '#B9C6DA'
        }
    }
}

function Get-WpfBoundaryKey($Status, [long]$nowMs) {
    if (-not $Status) { return 'none' }
    $parts = @()
    foreach ($expiry in $Status.codex.resetCardExpiries) {
        if ($expiry -gt $nowMs) { $parts += "card/$expiry" }
    }
    foreach ($entry in @(
        @{ k = 'c5'; w = $Status.codex.primary },
        @{ k = 'cw'; w = $Status.codex.secondary },
        @{ k = 'a5'; w = $Status.antigravity.fiveHour },
        @{ k = 'aw'; w = $Status.antigravity.weekly },
        @{ k = 't5'; w = $(if ($Status.antigravity.thirdParty) { $Status.antigravity.thirdParty.fiveHour } else { $null }) },
        @{ k = 'tw'; w = $(if ($Status.antigravity.thirdParty) { $Status.antigravity.thirdParty.weekly } else { $null }) }
    )) {
        $w = $entry.w
        if (-not $w) { $parts += "$($entry.k):null"; continue }
        $exp = if (Test-WindowExpired $w $nowMs) { '1' } else { '0' }
        $etaPast = if ($w.pacing -and (Test-ValidTimestamp $w.pacing.etaMs) -and [long][double]$w.pacing.etaMs -le $nowMs) { '1' } else { '0' }
        $parts += "$($entry.k):$exp/$etaPast"
    }
    return ($parts -join '|')
}

function Render-MiniSparkline($canvas, $series, [string]$strokeHex = '#D5D5D5') {
    if (-not $canvas) { return }
    $canvas.Children.Clear()
    $w = if ($canvas.Width -gt 10) { [double]$canvas.Width } else { 140.0 }
    $h = if ($canvas.Height -gt 6) { [double]$canvas.Height } else { 20.0 }
    $pts = @()
    if ($series) {
        foreach ($pt in $series) {
            $v = if ($null -ne $pt.pct) { $pt.pct } elseif ($null -ne $pt.balance) { $pt.balance } else { $null }
            if ((Test-FiniteNumber $pt.t) -and (Test-FiniteNumber $v)) {
                $pts += [pscustomobject]@{ t = [double]$pt.t; v = [double]$v }
            }
        }
    }
    if ($pts.Count -eq 0) { return }
    if ($pts.Count -eq 1) {
        $dot = New-Object System.Windows.Shapes.Ellipse
        $dot.Width = 5; $dot.Height = 5; $dot.Fill = Convert-HexBrush $strokeHex
        [System.Windows.Controls.Canvas]::SetLeft($dot, $w - 6)
        [System.Windows.Controls.Canvas]::SetTop($dot, ($h - 5) / 2.0)
        [void]$canvas.Children.Add($dot)
        return
    }
    $minT = ($pts | Measure-Object -Property t -Minimum).Minimum
    $maxT = ($pts | Measure-Object -Property t -Maximum).Maximum
    $minV = ($pts | Measure-Object -Property v -Minimum).Minimum
    $maxV = ($pts | Measure-Object -Property v -Maximum).Maximum
    $spanT = [math]::Max(1.0, $maxT - $minT)
    $spanV = $maxV - $minV
    if ($spanV -lt 0.5) {
        $mid = ($minV + $maxV) / 2.0
        $minV = $mid - 5.0; $maxV = $mid + 5.0; $spanV = 10.0
    }
    $padX = 3.0; $padY = 3.0
    $uw = $w - 2 * $padX; $uh = $h - 2 * $padY
    $pl = New-Object System.Windows.Shapes.Polyline
    $pl.Stroke = Convert-HexBrush $strokeHex
    $pl.StrokeThickness = 1.6
    $pl.StrokeLineJoin = [System.Windows.Media.PenLineJoin]::Round
    $pl.StrokeStartLineCap = [System.Windows.Media.PenLineCap]::Round
    $pl.StrokeEndLineCap = [System.Windows.Media.PenLineCap]::Round
    $lastX = $padX; $lastY = $h / 2.0
    foreach ($p in $pts) {
        $px = $padX + (($p.t - $minT) / $spanT) * $uw
        $py = $padY + (1.0 - (($p.v - $minV) / $spanV)) * $uh
        if (-not [double]::IsNaN($px) -and -not [double]::IsNaN($py)) {
            $pl.Points.Add((New-Object System.Windows.Point($px, $py)))
            $lastX = $px; $lastY = $py
        }
    }
    [void]$canvas.Children.Add($pl)
    $endDot = New-Object System.Windows.Shapes.Ellipse
    $endDot.Width = 4.5; $endDot.Height = 4.5; $endDot.Fill = Convert-HexBrush $strokeHex
    [System.Windows.Controls.Canvas]::SetLeft($endDot, $lastX - 2.25)
    [System.Windows.Controls.Canvas]::SetTop($endDot, $lastY - 2.25)
    [void]$canvas.Children.Add($endDot)
}

function Add-ChartText($canvas, [string]$text, [double]$x, [double]$y, [string]$colorHex, [double]$fontSize = 9.5, [bool]$bold = $false) {
    $tb = New-Object System.Windows.Controls.TextBlock
    $tb.Text = $text
    $tb.Foreground = Convert-HexBrush $colorHex
    $tb.FontSize = $fontSize
    $tb.FontFamily = New-Object System.Windows.Media.FontFamily('Cascadia Mono, Consolas, Microsoft YaHei UI')
    if ($bold) { $tb.FontWeight = [System.Windows.FontWeights]::SemiBold }
    [System.Windows.Controls.Canvas]::SetLeft($tb, $x)
    [System.Windows.Controls.Canvas]::SetTop($tb, $y)
    [void]$canvas.Children.Add($tb)
}

function Add-ChartLine($canvas, [double]$x1, [double]$y1, [double]$x2, [double]$y2, [string]$colorHex, [double]$thick = 1.0, [double[]]$dash = $null) {
    $ln = New-Object System.Windows.Shapes.Line
    $ln.X1 = $x1; $ln.Y1 = $y1; $ln.X2 = $x2; $ln.Y2 = $y2
    $ln.Stroke = Convert-HexBrush $colorHex
    $ln.StrokeThickness = $thick
    if ($dash) {
        $col = New-Object System.Windows.Media.DoubleCollection
        foreach ($d in $dash) { [void]$col.Add($d) }
        $ln.StrokeDashArray = $col
    }
    [void]$canvas.Children.Add($ln)
}

function Update-BurnDownChart($flyout, $Status, [long]$nowMs) {
    if (-not $flyout) { return }
    $canvas = $flyout.FindName('BurnChartCanvas')
    $emptyTb = $flyout.FindName('BurnEmptyText')
    if (-not $canvas) { return }
    $canvas.Children.Clear()

    $ag = $Status.antigravity; $cx = $Status.codex
    $pools = @{}
    foreach ($entry in (@(Get-QuotaPeriods $ag 'Ag') + @(Get-QuotaPeriods $cx 'Cx'))) {
        $pools[$entry.Id] = $entry
    }
    $visible = @()
    foreach ($id in 'AgWk','Ag5h','Cx5h','CxWk') {
        $btn = $flyout.FindName('PoolBtn' + $id)
        $entry = $pools[$id]
        $btn.Visibility = if ($entry) { 'Visible' } else { 'Collapsed' }
        if (!$entry) { continue }
        $visible += $entry
        $tb = $flyout.FindName('PoolVal' + $id)
        $tb.Parent.Children[0].Text = $entry.Provider + ' ' + $entry.Compact
        $w = $entry.Win
        $tb.Text = if ($w -and (Test-FiniteNumber $w.remainingPercent) -and -not (Test-WindowExpired $w $nowMs)) {
            '{0:0.0}%' -f [double]$w.remainingPercent
        } else { '--' }
    }
    $poolId = [string]$flyout.Tag.ActivePool
    $selected = $visible | Where-Object { $_.PoolId -eq $poolId }
    if (!$selected -and $visible.Count) {
        $selected = $visible | Where-Object { $_.PoolId.Split('-')[0] -eq $poolId.Split('-')[0] } | Select-Object -First 1
        if (!$selected) { $selected = $visible[0] }
        Set-TrendsSelectedPool $flyout $selected.PoolId
    }
    $win = $selected.Win
    $accent = if ($selected) { $script:ProviderColors[$selected.Prefix].Mark } else { '#FFFFFF' }
    $flyout.FindName('ChartTitle').Text = if ($selected) {
        "$($selected.Provider) $($selected.Compact) 配额燃尽预测"
    } else { '配额燃尽预测' }

    $badge = $flyout.FindName('ChartBadge')
    $badgeTxt = $flyout.FindName('ChartBadgeText')
    $rateTb = $flyout.FindName('ChartKpiRate')
    $etaTb = $flyout.FindName('ChartKpiEta')
    $capTb = $flyout.FindName('ChartKpiCap')

    if ($emptyTb) { $emptyTb.Text = '暂无本周期历史曲线点，后台将随使用自动累计' }
    if ($script:IsOffline -or $script:WpfIsOffline -or -not $win -or (Test-WindowExpired $win $nowMs)) {
        $flyout.FindName('ChartSub').Text = $(if ($script:IsOffline -or $script:WpfIsOffline) { '服务离线' } else { '当前窗口已重置或无可用预测' })
        Set-SourcePillStyle $badge $badgeTxt '待同步' 'muted'
        $rateTb.Text = '--'; $etaTb.Text = '--'; $etaTb.Foreground = Convert-HexBrush '#B9C6DA'; $capTb.Text = '--'
        if ($emptyTb) { $emptyTb.Visibility = [System.Windows.Visibility]::Visible }
        return
    }

    if ($win.quotaSource -eq 'tokens') {
        $flyout.FindName('ChartSub').Text = '本地用量 · ' + (Format-CompactTokens $win.netTokens) + ' Token'
        Set-SourcePillStyle $badge $badgeTxt '官方待同步' 'muted'
        $rateTb.Text = '--'; $etaTb.Text = '--'; $capTb.Text = '--'
        $emptyTb.Text = '缺少官方剩余额度，暂不预测耗尽时间'
        $emptyTb.Visibility = 'Visible'
        return
    }
    $rawSeries = @()
    if ($win.pacing -and $win.pacing.series) {
        foreach ($pt in $win.pacing.series) {
            if ((Test-FiniteNumber $pt.t) -and (Test-FiniteNumber $pt.pct)) {
                $pctClamped = [math]::Max(0.0, [math]::Min(100.0, [double]$pt.pct))
                $rawSeries += [pscustomobject]@{ t = [double]$pt.t; pct = $pctClamped }
            }
        }
    }
    $rawSeries = @($rawSeries | Sort-Object t)

    $remNow = if (Test-FiniteNumber $win.remainingPercent) { [double]$win.remainingPercent } else { $null }
    $ps = Resolve-WpfPacingState $win $nowMs
    $flyout.FindName('ChartSub').Text = "$($rawSeries.Count) 个周期快照 · 当前余量 " + $(if ($null -ne $remNow) { '{0:0.0}%' -f $remNow } else { '--' })

    if ($ps.Kind -eq 'will_exhaust') { Set-SourcePillStyle $badge $badgeTxt '将在重置前耗尽' 'danger' }
    elseif ($ps.Kind -eq 'exhausted') { Set-SourcePillStyle $badge $badgeTxt '本周期已耗尽' 'danger' }
    elseif ($ps.Kind -eq 'sustainable') { Set-SourcePillStyle $badge $badgeTxt '预计可用至重置' 'ok' }
    elseif ($ps.Kind -eq 'stale_eta') { Set-SourcePillStyle $badge $badgeTxt '预测待确认' 'warn' }
    else { Set-SourcePillStyle $badge $badgeTxt '样本不足' 'muted' }

    $rateTb.Text = if ($win.pacing -and (Test-FiniteNumber $win.pacing.burnRatePctPerHour)) { ('{0:0.00}% / h' -f [double]$win.pacing.burnRatePctPerHour) } else { '--' }
    if ($ps.Kind -eq 'will_exhaust') {
        $etaTb.Text = (Format-EtaDuration $ps.EtaMs $nowMs) + '后'
        $etaTb.Foreground = Convert-HexBrush '#FFD094'
    } elseif ($ps.Kind -eq 'sustainable') {
        $etaTb.Text = '安全'; $etaTb.Foreground = Convert-HexBrush '#D5D5D5'
    } else {
        $etaTb.Text = '--'; $etaTb.Foreground = Convert-HexBrush '#B9C6DA'
    }
    $capTb.Text = if ($win.pacing -and (Test-FiniteNumber $win.pacing.estimatedCapUsd)) { '$' + ('{0:0.00}' -f [double]$win.pacing.estimatedCapUsd) } elseif (Test-ValidTimestamp $win.resetsAt) { Format-ResetStamp $win.resetsAt } else { '--' }

    if ($rawSeries.Count -eq 0) {
        if ($emptyTb) { $emptyTb.Visibility = [System.Windows.Visibility]::Visible }
        return
    }
    if ($emptyTb) { $emptyTb.Visibility = [System.Windows.Visibility]::Collapsed }

    $W = 384.0; $H = 186.0
    $x0 = 32.0; $x1 = 370.0; $y0 = 16.0; $y1 = 154.0
    $plotW = $x1 - $x0; $plotH = $y1 - $y0

    Add-ChartLine $canvas $x0 $y0 $x1 $y0 '#41506A' 1.0 @(3, 3)
    Add-ChartLine $canvas $x0 (($y0 + $y1) / 2.0) $x1 (($y0 + $y1) / 2.0) '#41506A' 1.0 @(3, 3)
    Add-ChartLine $canvas $x0 $y1 $x1 $y1 '#353535' 1.0 $null
    Add-ChartText $canvas '100%' 2 ($y0 - 6) '#AAB8CF' 9.0
    Add-ChartText $canvas '50%' 8 (($y0 + $y1) / 2.0 - 6) '#AAB8CF' 9.0
    Add-ChartText $canvas '0%' 14 ($y1 - 6) '#B9C6DA' 9.0

    $minT = $rawSeries[0].t
    if ($win.pacing -and (Test-ValidTimestamp $win.pacing.cycleStartMs)) {
        $minT = [math]::Min($minT, [double]$win.pacing.cycleStartMs)
    }
    $maxT = $rawSeries[$rawSeries.Count - 1].t
    if (Test-ValidTimestamp $win.resetsAt) { $maxT = [math]::Max($maxT, [double]$win.resetsAt) }
    if ($ps.Kind -eq 'will_exhaust' -and (Test-ValidTimestamp $ps.EtaMs)) { $maxT = [math]::Max($maxT, [double]$ps.EtaMs) }
    $spanT = [math]::Max(60000.0, $maxT - $minT)

    $mapX = { param([double]$tVal) $x0 + ([math]::Max(0.0, [math]::Min(1.0, ($tVal - $minT) / $spanT)) * $plotW) }
    $mapY = { param([double]$pVal) $y1 - ([math]::Max(0.0, [math]::Min(100.0, $pVal)) / 100.0) * $plotH }

    if (Test-ValidTimestamp $win.resetsAt) {
        $rx = . $mapX ([double]$win.resetsAt)
        Add-ChartLine $canvas $rx ($y0 - 4) $rx ($y1 + 4) '#6E6E6E' 1.2 @(4, 3)
        Add-ChartText $canvas '重置' ([math]::Min($x1 - 24, $rx - 12)) ($y0 - 14) '#A4A4A4' 9.0 $true
        Add-ChartText $canvas (Format-ResetStamp $win.resetsAt).Split(' ')[0] ([math]::Min($x1 - 36, $rx - 16)) ($y1 + 6) '#B9C6DA' 9.0
    }

    if ($rawSeries.Count -eq 1) {
        $sx = . $mapX $rawSeries[0].t
        $sy = . $mapY $rawSeries[0].pct
        $d1 = New-Object System.Windows.Shapes.Ellipse
        $d1.Width = 8; $d1.Height = 8; $d1.Fill = Convert-HexBrush '#12FFFFFF'
        $d1.Stroke = Convert-HexBrush $accent; $d1.StrokeThickness = 2
        [System.Windows.Controls.Canvas]::SetLeft($d1, $sx - 4)
        [System.Windows.Controls.Canvas]::SetTop($d1, $sy - 4)
        [void]$canvas.Children.Add($d1)
        Add-ChartText $canvas ('当前 {0:0.0}%' -f $rawSeries[0].pct) ([math]::Max($x0, $sx - 24)) ($y1 + 6) '#B9C6DA' 9.0
        return
    }

    $poly = New-Object System.Windows.Shapes.Polyline
    $poly.Stroke = Convert-HexBrush $accent
    $poly.StrokeThickness = 2.0
    $poly.StrokeLineJoin = [System.Windows.Media.PenLineJoin]::Round
    $areaPts = New-Object System.Windows.Media.PointCollection
    $firstX = $x0; $lastX = $x0; $lastY = $y1
    for ($i = 0; $i -lt $rawSeries.Count; $i++) {
        $px = . $mapX $rawSeries[$i].t
        $py = . $mapY $rawSeries[$i].pct
        if ($i -eq 0) { $firstX = $px }
        $lastX = $px; $lastY = $py
        $pt = New-Object System.Windows.Point($px, $py)
        $poly.Points.Add($pt)
        $areaPts.Add($pt)
    }
    $areaPts.Add((New-Object System.Windows.Point($lastX, $y1)))
    $areaPts.Add((New-Object System.Windows.Point($firstX, $y1)))

    $area = New-Object System.Windows.Shapes.Polygon
    $area.Points = $areaPts
    $grad = New-Object System.Windows.Media.LinearGradientBrush
    $grad.StartPoint = New-Object System.Windows.Point(0, 0)
    $grad.EndPoint = New-Object System.Windows.Point(0, 1)
    $cTop = Convert-HexColor $accent
    $cTop.A = 36
    $cBot = Convert-HexColor $accent
    $cBot.A = 0
    $grad.GradientStops.Add((New-Object System.Windows.Media.GradientStop($cTop, 0)))
    $grad.GradientStops.Add((New-Object System.Windows.Media.GradientStop($cBot, 1)))
    $area.Fill = $grad
    [void]$canvas.Children.Add($area)
    [void]$canvas.Children.Add($poly)

    if ($ps.Kind -eq 'will_exhaust' -and (Test-ValidTimestamp $ps.EtaMs) -and [double]$ps.EtaMs -gt $rawSeries[$rawSeries.Count - 1].t) {
        $ex = . $mapX ([double]$ps.EtaMs)
        Add-ChartLine $canvas $lastX $lastY $ex $y1 '#FFBF77' 1.5 @(4, 3)
        $hitDot = New-Object System.Windows.Shapes.Ellipse
        $hitDot.Width = 7; $hitDot.Height = 7; $hitDot.Fill = Convert-HexBrush '#FFBF77'
        [System.Windows.Controls.Canvas]::SetLeft($hitDot, $ex - 3.5)
        [System.Windows.Controls.Canvas]::SetTop($hitDot, $y1 - 3.5)
        [void]$canvas.Children.Add($hitDot)
        $badgeLeft = [math]::Max($x0, [math]::Min($ex + 6, $x1 - 112))
        Add-ChartText $canvas ('预计 ' + (Format-EtaDuration $ps.EtaMs $nowMs) + ' 耗尽') $badgeLeft ($y1 - 22) '#FFD094' 9.5 $true
    }

    $curDot = New-Object System.Windows.Shapes.Ellipse
    $curDot.Width = 8; $curDot.Height = 8; $curDot.Fill = Convert-HexBrush '#12FFFFFF'
    $curDot.Stroke = Convert-HexBrush $accent; $curDot.StrokeThickness = 2
    [System.Windows.Controls.Canvas]::SetLeft($curDot, $lastX - 4)
    [System.Windows.Controls.Canvas]::SetTop($curDot, $lastY - 4)
    [void]$canvas.Children.Add($curDot)
    Add-ChartText $canvas '起点' $x0 ($y1 + 6) '#AAB8CF' 9.0
    Add-ChartText $canvas ('此刻 {0:0}%' -f $rawSeries[$rawSeries.Count - 1].pct) ([math]::Max($x0 + 36, [math]::Min($x1 - 85, $lastX - 24))) ($y1 + 6) '#B9C6DA' 9.0
}

function Update-ResetTimeline($flyout, $Status, [long]$nowMs, [double]$warnPct) {
    $panel = $flyout.FindName('ResetTimelinePanel')
    if (-not $panel) { return }
    $panel.Children.Clear()
    $ag = $Status.antigravity; $cx = $Status.codex
    $items = @()
    $candidates = @(Get-QuotaPeriods $cx 'Cx') + @(Get-QuotaPeriods $ag 'Ag')
    foreach ($c in $candidates) {
        $c.Label = $c.Provider + ' ' + $c.Compact
        $c.Color = $script:ProviderColors[$c.Prefix].Mark
        $w = $c.Win
        if (-not $w) { continue }
        $hasReset = Test-ValidTimestamp $w.resetsAt
        $exp = Test-WindowExpired $w $nowMs
        $rem = if (Test-FiniteNumber $w.remainingPercent) { [double]$w.remainingPercent } else { $null }
        $col = if ($null -ne $rem) { Get-BarSeverityHex $rem $warnPct $c.Color } else { '#AAB8CF' }
        $sortKey = if ($hasReset -and -not $exp) { [double]$w.resetsAt } else { 9e18 }
        $progressPct = if ($hasReset -and -not $exp) {
            $elapsedRatio = 1.0 - (([double]$w.resetsAt - $nowMs) / $c.WindowMs)
            [math]::Max(0.0, [math]::Min(100.0, $elapsedRatio * 100.0))
        } else { 0.0 }
        $timeTxt = if ($exp) { '已重置 · 待同步' } elseif ($hasReset) { (Format-CountdownText $w.resetsAt $nowMs) + ' 后' } else { '待机 / 未知' }
        $items += [pscustomobject]@{ Label = $c.Label; Progress = $progressPct; Color = $col; Time = $timeTxt; Sort = $sortKey }
    }
    foreach ($third in (Get-QuotaPeriods $ag.thirdParty 'Tp')) {
        $tpw = $third.Win
        if (!(Test-FiniteNumber $tpw.remainingPercent)) { continue }
        $hasR = Test-ValidTimestamp $tpw.resetsAt
        $standby = !$hasR -and $tpw.remainingPercent -ge 100
        $exp = !$standby -and (Test-WindowExpired $tpw $nowMs)
        $items += [pscustomobject]@{
            Label = '3P ' + $third.Compact
            Progress = if ($hasR -and -not $exp) { [math]::Max(0.0, [math]::Min(100.0, 100.0 * (1 - ($tpw.resetsAt - $nowMs) / $third.WindowMs))) } else { 0.0 }
            Color = $script:ProviderColors.Ag.Mark
            Time = if ($exp) { '已重置 · 待同步' } elseif ($hasR) { (Format-CountdownText $tpw.resetsAt $nowMs) + ' 后' } elseif ($standby) { '100% 待机' } else { '重置未知' }
            Sort = if ($hasR -and -not $exp) { [double]$tpw.resetsAt } else { 9e18 }
        }
    }

    $sorted = @($items | Sort-Object Sort)
    for ($i = 0; $i -lt $sorted.Count; $i++) {
        $it = $sorted[$i]
        $row = New-Object System.Windows.Controls.Grid
        $row.Margin = New-Object System.Windows.Thickness(0, 0, 0, $(if ($i -lt $sorted.Count - 1) { 7 } else { 0 }))
        $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = New-Object System.Windows.GridLength(74)
        $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = New-Object System.Windows.GridLength(88)
        $row.ColumnDefinitions.Add($c0); $row.ColumnDefinitions.Add($c1); $row.ColumnDefinitions.Add($c2)

        $lbl = New-Object System.Windows.Controls.TextBlock
        $lbl.Text = $it.Label; $lbl.FontSize = 11; $lbl.Foreground = Convert-HexBrush '#E5E5E5'; $lbl.VerticalAlignment = 'Center'
        [System.Windows.Controls.Grid]::SetColumn($lbl, 0)

        $track = New-Object System.Windows.Controls.Grid
        $track.Height = 4; $track.VerticalAlignment = 'Center'
        $track.Margin = New-Object System.Windows.Thickness(6, 0, 8, 0)
        $trackBg = New-Object System.Windows.Controls.Border
        $trackBg.CornerRadius = New-Object System.Windows.CornerRadius(2)
        $trackBg.Background = Convert-HexBrush '#28FFFFFF'
        $fillGrid = New-Object System.Windows.Controls.Grid
        $fc0 = New-Object System.Windows.Controls.ColumnDefinition
        $fc1 = New-Object System.Windows.Controls.ColumnDefinition
        $fillGrid.ColumnDefinitions.Add($fc0); $fillGrid.ColumnDefinitions.Add($fc1)
        $fill = New-Object System.Windows.Controls.Border
        $fill.CornerRadius = New-Object System.Windows.CornerRadius(2)
        [System.Windows.Controls.Grid]::SetColumn($fill, 0)
        [void]$fillGrid.Children.Add($fill)
        Set-StarProgressBar $fc0 $fc1 $fill $it.Progress $it.Color
        [void]$track.Children.Add($trackBg); [void]$track.Children.Add($fillGrid)
        [System.Windows.Controls.Grid]::SetColumn($track, 1)

        $tm = New-Object System.Windows.Controls.TextBlock
        $tm.Text = $it.Time; $tm.FontSize = 10.5; $tm.Foreground = Convert-HexBrush '#B9C6DA'
        $tm.HorizontalAlignment = 'Right'; $tm.VerticalAlignment = 'Center'
        $tm.FontFamily = New-Object System.Windows.Media.FontFamily('Cascadia Mono, Consolas, Microsoft YaHei UI')
        [System.Windows.Controls.Grid]::SetColumn($tm, 2)

        [void]$row.Children.Add($lbl); [void]$row.Children.Add($track); [void]$row.Children.Add($tm)
        [void]$panel.Children.Add($row)
    }
}

function Add-BreakdownRow($panel, [string]$LeftText, [string]$RightText, [double]$SharePct, [string]$BarColor) {
    $wrap = New-Object System.Windows.Controls.StackPanel
    $wrap.Margin = New-Object System.Windows.Thickness(0, 0, 0, 7)
    $head = New-Object System.Windows.Controls.Grid
    $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
    $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = [System.Windows.GridLength]::Auto
    $head.ColumnDefinitions.Add($c0); $head.ColumnDefinitions.Add($c1)

    $lTb = New-Object System.Windows.Controls.TextBlock
    $lTb.Text = $LeftText; $lTb.FontSize = 11; $lTb.Foreground = Convert-HexBrush '#FFFFFF'
    $lTb.ToolTip = $LeftText; $lTb.TextTrimming = [System.Windows.TextTrimming]::CharacterEllipsis
    [System.Windows.Controls.Grid]::SetColumn($lTb, 0)

    $rTb = New-Object System.Windows.Controls.TextBlock
    $rTb.Text = $RightText; $rTb.FontSize = 10.5; $rTb.Foreground = Convert-HexBrush '#B9C6DA'
    $rTb.FontFamily = New-Object System.Windows.Media.FontFamily('Cascadia Mono, Consolas, Microsoft YaHei UI')
    $rTb.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
    [System.Windows.Controls.Grid]::SetColumn($rTb, 1)

    [void]$head.Children.Add($lTb); [void]$head.Children.Add($rTb)

    $bg = New-Object System.Windows.Controls.Grid
    $bg.Height = 3.5; $bg.Margin = New-Object System.Windows.Thickness(0, 5, 0, 0)
    $bgTrack = New-Object System.Windows.Controls.Border
    $bgTrack.CornerRadius = New-Object System.Windows.CornerRadius(1.75)
    $bgTrack.Background = Convert-HexBrush '#28FFFFFF'
    $fgGrid = New-Object System.Windows.Controls.Grid
    $fgc0 = New-Object System.Windows.Controls.ColumnDefinition
    $fgc1 = New-Object System.Windows.Controls.ColumnDefinition
    $fgGrid.ColumnDefinitions.Add($fgc0); $fgGrid.ColumnDefinitions.Add($fgc1)
    $fg = New-Object System.Windows.Controls.Border
    $fg.CornerRadius = New-Object System.Windows.CornerRadius(1.75)
    [System.Windows.Controls.Grid]::SetColumn($fg, 0)
    [void]$fgGrid.Children.Add($fg)
    $clamped = if ($SharePct -le 0) { 0.0 } else { [math]::Max(2.0, [math]::Min(100.0, $SharePct)) }
    Set-StarProgressBar $fgc0 $fgc1 $fg $clamped $BarColor
    [void]$bg.Children.Add($bgTrack); [void]$bg.Children.Add($fgGrid)

    [void]$wrap.Children.Add($head); [void]$wrap.Children.Add($bg)
    [void]$panel.Children.Add($wrap)
}

function Set-BillingPage($flyout, $selected) {
    $flyout.Tag.BillTab = $selected
    $page = if ($selected -in 'Codex','Ag') { 'Provider' } else { $selected }
    foreach ($id in 'Overview','Provider','Ds') {
        $flyout.FindName('BillPage' + $id).Visibility = if ($id -eq $page) { 'Visible' } else { 'Collapsed' }
    }
    $key = if ($selected -eq 'Codex') { 'Cx' } else { $selected }
    $accent = if ($key -eq 'Overview') { '#88919D' } else { $script:ProviderColors[$key].Brand }
    foreach ($id in 'Overview','Codex','Ag','Ds') {
        $button = $flyout.FindName('BillTab' + $id)
        $button.Background = Convert-HexBrush $(if ($id -eq $selected) { $accent.Replace('#','#40') } else { '#12FFFFFF' })
        $button.BorderBrush = Convert-HexBrush $(if ($id -eq $selected) { $accent } else { '#28FFFFFF' })
    }
    if ($page -eq 'Provider') {
        $tint = $script:ProviderColors[$key].Text
        $flyout.FindName('BillCostTile').Background = Convert-HexBrush $accent.Replace('#','#29')
        $flyout.FindName('BillCostTile').BorderBrush = Convert-HexBrush $accent.Replace('#','#80')
        foreach ($name in 'BillMultiple','BillSaved','BillUsd0','BillUsd1','BillUsd2') {
            $flyout.FindName($name).Foreground = Convert-HexBrush $tint
        }
        Update-ProviderBill $flyout $flyout.Tag.LatestStatus
    }
    $flyout.FindName('BodyScroll').ScrollToTop()
}

function Update-ProviderBill($flyout, $status) {
    $codex = $flyout.Tag.BillTab -eq 'Codex'
    $bill = if ($codex) { $status.codex.billing } else { $status.antigravity.billing }
    $m = $bill.month
    $flyout.FindName('BillCost').Text = Format-BillUsd $m.costUsd
    $flyout.FindName('BillMultiple').Text = Format-BillMultiple $m.roiMultiple '月费'
    $source = if ($codex) { $status.codex } else { $status.antigravity }
    $flyout.FindName('BillBaseline').Text = if ($source.autoMonthly -and $null -eq $source.suggestedMonthlyUsd) { '暂无月费参考' }
        elseif ($source.autoMonthly) { '参考月费 ' + (Format-BillUsd $bill.monthlyUsd) }
        elseif ($bill.monthlyUsd -eq 0) { '已关闭倍数' }
        else { '实付月费 ' + (Format-BillUsd $bill.monthlyUsd) }
    $flyout.FindName('BillHit').Text = if (Test-FiniteNumber $m.cacheHitRatePct) { '{0:0.0}%' -f $m.cacheHitRatePct } else { '—' }
    $flyout.FindName('BillSaved').Text = '缓存节省 ' + (Format-BillUsd $m.savingsUsd)
    $flyout.FindName('BillReads').Text = '缓存读取 ' + (Format-CompactTokens $m.cached)
    $i = 0
    foreach ($period in $bill.today,$bill.week,$m) {
        $flyout.FindName("BillTokens$i").Text = if ($period) { Format-CompactTokens $period.tokens } else { '—' }
        $flyout.FindName("BillUsd$i").Text = Format-BillUsd $period.costUsd
        $i++
    }
    $flyout.FindName('BillDetail').Text = '本月输入 ' + (Format-CompactTokens $m.input) + '（含缓存）  ·  输出 ' + (Format-CompactTokens $m.output)
    $models = $flyout.FindName('BillModels')
    $models.Children.Clear()
    $color = if ($codex) { $script:ProviderColors.Cx.Mark } else { $script:ProviderColors.Ag.Mark }
    foreach ($row in ($bill.models | Select-Object -First 5)) {
        $price = if ($null -eq $row.costUsd) { '未计价' } else { Format-BillUsd $row.costUsd }
        $label = $row.model + $(if ($row.isFallbackRate) { ' (估算价)' } else { '' })
        $share = if ($m.costUsd -gt 0) { 100 * $row.costUsd / $m.costUsd } else { 0 }
        Add-BreakdownRow $models $label ((Format-CompactTokens $row.tokens) + ' · ' + $price) $share $color
    }
    $flyout.FindName('BillEmpty').Visibility = if ($models.Children.Count) { 'Collapsed' } else { 'Visible' }
    $note = '等效费用为估算，非实际扣款'
    if ($m.unpricedTokens) { $note += ' · 未计价 ' + (Format-CompactTokens $m.unpricedTokens) + ' Token' }
    if ($bill.partial) { $note += ' · 仅含已读日志' }
    $flyout.FindName('BillCoverage').Text = $note
}

function Format-BillUsd($value) {
    if (-not (Test-FiniteNumber $value)) { return '—' }
    if ($value -gt 0 -and $value -lt 0.01) { return '<$0.01' }
    return '$' + ('{0:0.00}' -f $value)
}

function Format-BillMultiple($value, $basis = '同期订阅费') {
    if (Test-FiniteNumber $value) { return ('{0:0.##}× {1}' -f $value, $basis) }
    return '未折算倍数'
}

function Update-BillingView($flyout, $Status) {
    $bill = $Status.codex.billing
    $ag = $Status.antigravity.insights
    $ds = $Status.deepseek
    $cmp = $bill.comparison
    $flyout.FindName('BillScope').Text = if ($ag) {
        $start = [DateTimeOffset]::FromUnixTimeMilliseconds([long]$ag.periodStartMs).LocalDateTime
        $end = [DateTimeOffset]::FromUnixTimeMilliseconds([long]$ag.periodEndMs).LocalDateTime
        '同期对比  {0:MM/dd HH:mm} — {1:MM/dd HH:mm}' -f $start, $end
    } else { '本周 · 暂无 Antigravity 同期数据' }
    $flyout.FindName('BillSum0').Text = Format-BillUsd $cmp.costUsd
    $flyout.FindName('BillSum1').Text = Format-BillUsd $ag.totalCostUsd
    $flyout.FindName('BillSum2').Text = $flyout.FindName('DsBalanceVal').Text
    $scope = if ($cmp.unpricedTokens -gt 0) { ' · 部分未计价' } else { '' }
    if ($bill.partial) { $scope += ' · 部分日志不可读' }
    $flyout.FindName('BillNote0').Text = (Format-BillMultiple $cmp.roiMultiple) + ' · 本机 ' + (Format-CompactTokens $cmp.tokens) + ' Token' + $scope
    $flyout.FindName('BillNote1').Text = (Format-BillMultiple $ag.roiMultiple) + $(if ($ag.partialArchiveCoverage) { ' · 部分归档' } else { '' })
    $flyout.FindName('BillNote2').Text = $flyout.FindName('DsSubText').Text
    $flyout.FindName('BillDsBalance').Text = '账户余额  ' + $flyout.FindName('DsBalanceVal').Text + '   ·   ' + $flyout.FindName('DsSubText').Text
    if ($flyout.Tag.BillTab -in 'Codex','Ag') { Update-ProviderBill $flyout $Status }
    $dsIns = if ($ds) { $ds.insights } else { $null }
    if ($dsIns -and $dsIns.series -and $dsIns.series.Count -gt 0) {
        $sym = if ($dsIns.currency -eq 'USD') { '$' } else { '¥' }
        $flyout.FindName('BillDsTitle').Text = "DeepSeek 14 日余额快照 ($($dsIns.currency))"
        if (Test-FiniteNumber $dsIns.dailyBurn) {
            $flyout.FindName('BillDsSub').Text = ("有效段 $($dsIns.sampleCount) 点 · 日均 $sym{0:0.00}" -f [double]$dsIns.dailyBurn)
        } else {
            $flyout.FindName('BillDsSub').Text = "已采样 $($dsIns.sampleCount) 点 · 跨度或消耗不足 1h 暂不外推"
        }
        Render-MiniSparkline ($flyout.FindName('DsSparkCanvas')) $dsIns.series $script:ProviderColors.Ds.Brand
    } else {
        $flyout.FindName('BillDsTitle').Text = 'DeepSeek 14 日余额快照'
        $flyout.FindName('BillDsSub').Text = '余额快照将随后台轮询留存'
        $c = $flyout.FindName('DsSparkCanvas')
        if ($c) { $c.Children.Clear() }
    }
}

function Update-WpfOffline($flyout, $pill) {
    if ($flyout) { $flyout.FindName('CxResetCards').Text = '重置卡 · 待同步' }
    $script:WpfIsOffline = $true
    $script:LastWpfBoundaryKey = ''
    if ($flyout) {
        $flyout.FindName('UpdatedText').Text = '服务离线'
        $flyout.FindName('GlobalDot').Fill = Convert-HexBrush '#FFFFFF'
        $flyout.FindName('OfflineBar').Visibility = [System.Windows.Visibility]::Visible
        $flyout.FindName('DispatchRecTag').Text = '中断'
        $flyout.FindName('DispatchRecText').Text = '本地服务未响应'
        $flyout.FindName('DispatchRecText').ToolTip = $null
        $flyout.FindName('DispatchRecText').Foreground = Convert-HexBrush '#BCC5D0'

        foreach ($pn in @('Cx5hPace', 'CxWkPace', 'Ag5hPace', 'AgWkPace')) {
            $pe = $flyout.FindName($pn)
            if ($pe) {
                $pe.Text = ''; $pe.Visibility = [System.Windows.Visibility]::Collapsed
                $flyout.FindName($pn.Replace('Pace','AlertWrap')).Visibility = 'Collapsed'
            }
        }
        $bc = $flyout.FindName('BurnChartCanvas'); if ($bc) { $bc.Children.Clear() }
        $be = $flyout.FindName('BurnEmptyText'); if ($be) { $be.Text = '服务离线，趋势暂不可用'; $be.Visibility = [System.Windows.Visibility]::Visible }
    }
    if ($pill) {
        foreach ($prefix in 'Cx','Ag','Ds') { $pill.FindName("Risk$prefix").Visibility = 'Hidden' }
        $pill.FindName('PillCxPeriod').Text = ''
        $pill.FindName('PillAgPeriod').Text = ''
        $pill.FindName('IslandNotice').Visibility = 'Collapsed'
        $pill.FindName('PillGlobalDot').Fill = Convert-HexBrush '#FFFFFF'
        $pill.FindName('PillCxVal').Text = '离线'
        $pill.FindName('PillAgVal').Text = '离线'
        $pill.FindName('PillDsText').Text = '--'
        foreach ($n in @('PillCx5hArc', 'PillCxWkArc', 'PillAg5hArc', 'PillAgWkArc', 'PillDsArc')) {
            Set-ArcGaugePath ($pill.FindName($n)) 0.0 13.0 13.0 10.2 -90.0 360.0
        }
        Set-PillLedSegments $pill '#FFFFFF' '#FFFFFF' '#FFFFFF'
        foreach ($n in @('PillCxHit', 'PillAgHit', 'PillDsHit')) { $pill.FindName($n).ToolTip = '离线' }
    }
}

function Format-WindowCountdownLine($win, [long]$nowMs, [string]$qSrc = '') {
    if (-not $win) { return '无数据' }
    $hasReset = Test-ValidTimestamp $win.resetsAt
    if (Test-WindowExpired $win $nowMs) { return '已重置 · 待同步' }
    if ($hasReset) { return ((Format-CountdownText $win.resetsAt $nowMs) + ' 后重置') }
    if ($qSrc -eq 'official') { return '满额待机' }
    if ($qSrc -eq 'cap') { return $(if ($win.isActive) { '参考上限' } else { '待机' }) }
    return '重置未知'
}

function Format-WindowDetailTooltip($win, [long]$nowMs, [bool]$showPoolCap) {
    if (-not $win) { return $null }
    $parts = @()
    if (Test-WindowExpired $win $nowMs) {
        $parts += '已重置 · 待同步'
    } elseif (Test-ValidTimestamp $win.resetsAt) {
        $parts += ('重置 ' + (Format-ResetStamp $win.resetsAt))
    }
    $ps = Resolve-WpfPacingState $win $nowMs
    if ($ps.Kind -eq 'sustainable') { $parts += $ps.Text }
    elseif ($ps.Kind -in @('will_exhaust', 'exhausted', 'stale_eta')) { $parts += $ps.Text }
    if ($showPoolCap -and $win.pacing -and (Test-FiniteNumber $win.pacing.estimatedCapUsd)) {
        $cap = [double]$win.pacing.estimatedCapUsd
        $fmt = if ($cap -ge 100) { '{0:0}' } else { '{0:0.0}' }
        $parts += ('≈$' + ($fmt -f $cap) + '池')
    }
    if ($parts.Count -eq 0) { return $null }
    return ($parts -join ' · ')
}

function Update-WpfViews($flyout, $pill, $Status, [long]$nowMsOverride = 0) {
    if (-not $flyout -or -not $Status) { return }
    $script:WpfIsOffline = $false
    if ($flyout.Tag -is [hashtable]) { $flyout.Tag.LatestStatus = $Status }

    $nowMs = if ($nowMsOverride -gt 0) { $nowMsOverride } else { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
    $script:LastWpfBoundaryKey = Get-WpfBoundaryKey $Status $nowMs
    $warnPct = if ($Status.config -and $null -ne $Status.config.codexWarnRemainingPct) { [double]$Status.config.codexWarnRemainingPct } else { 20.0 }
    $lowDs = if ($Status.config -and $null -ne $Status.config.deepseekLowBalance) { [double]$Status.config.deepseekLowBalance } else { 10.0 }

    $flyout.FindName('OfflineBar').Visibility = [System.Windows.Visibility]::Collapsed
    $pinColor = if ($script:FlyoutPinned) { '#FFFFFF' } else { '#888888' }
    $pinIcon = $flyout.FindName('PinIcon'); if ($pinIcon) { $pinIcon.Stroke = Convert-HexBrush $pinColor }

    $upd = ''
    if ($Status.updatedAt) {
        try { $upd = ([DateTimeOffset]::Parse($Status.updatedAt)).ToString('HH:mm') }
        catch { $upd = [string]$Status.updatedAt }
    }
    $flyout.FindName('UpdatedText').Text = $(if ($upd) { $upd } else { '已同步' })

    # --- DISPATCH HAIRLINE ---
    $cx = $Status.codex; $ag = $Status.antigravity; $ds = $Status.deepseek
    $cxPeriods = @(Get-QuotaPeriods $cx 'Cx')
    $agPeriods = @(Get-QuotaPeriods $ag 'Ag')
    $tpPeriods = @(Get-QuotaPeriods $ag.thirdParty 'Tp')
    Set-QuotaLayout $flyout 'Cx' ($cxPeriods.Slot -contains '5h') ($cxPeriods.Slot -contains 'Wk')
    Set-QuotaLayout $flyout 'Ag' ($agPeriods.Slot -contains '5h') ($agPeriods.Slot -contains 'Wk')
    $flyout.FindName('Ag3pSummaryText').Parent.Visibility = if ($tpPeriods.Count) { 'Visible' } else { 'Collapsed' }
    $flyout.FindName('CxPlanText').Text = if ($cx.planLabel) { $cx.planLabel } elseif ($cx.planType) { ([string]$cx.planType).ToUpperInvariant() } else { '未知套餐' }
    $flyout.FindName('AgPlanText').Text = if ($ag.planLabel) { $ag.planLabel } elseif ($ag.planTier) { ([string]$ag.planTier -replace '^Google\s+(?:AI\s+)?', '').ToUpperInvariant() } else { '未知套餐' }
    foreach ($prefix in 'Cx','Ag') {
        $planText = $flyout.FindName($prefix + 'PlanText')
        $planText.ToolTip = $planText.Text
    }
    foreach ($entry in ($cxPeriods + $agPeriods)) {
        $pool = if ($entry.Prefix -eq 'Cx') { $cx } else { $ag }
        if ($pool.status -ne 'ok') {
            $flyout.FindName($entry.Id + 'Label').Text = $entry.Period + '剩余'
            $flyout.FindName($entry.Id + 'Tile').ToolTip = $null
            $flyout.FindName($entry.Id + 'Cd').Parent.Children[0].Text = $entry.Period
            $flyout.FindName($entry.Prefix + 'Age').Text = ''
        }
    }
    $poolEligible = {
        param([string]$name, $periods, [bool]$requireOfficial)
        if (!$periods.Count) { return }
        $score = 100.0
        $parts = @()
        foreach ($p in $periods) {
            $win = $p.Win
            if ($requireOfficial -and $win.quotaSource -ne 'official') { return }
            if (-not (Test-FiniteNumber $win.remainingPercent) -or (Test-WindowExpired $win $nowMs)) { return }
            $rem = [double]$win.remainingPercent
            if ($rem -le 10 -or (Resolve-WpfPacingState $win $nowMs).Kind -in @('exhausted', 'will_exhaust', 'expired')) { return }
            $score = [math]::Min($score, $rem)
            $parts += ('{0} {1:0}%' -f $p.Compact, $rem)
        }
        [pscustomobject]@{ Name=$name; Score=$score; Rem5h=$periods[0].Win.remainingPercent; Desc=($parts -join ' / ') }
    }
    $pools = @(
        if ($cx.status -eq 'ok') { & $poolEligible 'Codex' $cxPeriods $false }
        if ($ag.status -eq 'ok') {
            & $poolEligible 'Gemini' $agPeriods $true
            & $poolEligible '3P 共享' $tpPeriods $false
        }
    )
    if ($pools.Count -gt 0) {
        $best = $pools | Sort-Object @{Expression='Score';Descending=$true}, @{Expression='Rem5h';Descending=$true} | Select-Object -First 1
        $flyout.FindName('DispatchRecTag').Text = '余量优先'
        $flyout.FindName('DispatchRecText').Text = "$($best.Name)"
        $flyout.FindName('DispatchRecText').ToolTip = $best.Desc
        $flyout.FindName('DispatchRecText').Foreground = Convert-HexBrush $(if ($best.Name -eq 'Codex') { $script:ProviderColors.Cx.Text } else { $script:ProviderColors.Ag.Text })
    } else {
        $flyout.FindName('DispatchRecTag').Text = '推荐'
        $flyout.FindName('DispatchRecText').Text = '待同步'
        $flyout.FindName('DispatchRecText').ToolTip = $null
        $flyout.FindName('DispatchRecText').Foreground = Convert-HexBrush '#BCC5D0'
    }



    # --- 1. CODEX ---
    $cards = $flyout.FindName('CxResetCards')
    $dates = @(foreach ($expiry in $cx.resetCardExpiries) {
        if ($expiry -gt $nowMs) { [DateTimeOffset]::FromUnixTimeMilliseconds($expiry).LocalDateTime.ToString('MM-dd HH:mm') }
    })
    $cards.Text = if ($null -eq $cx.resetCardExpiries) { '重置卡 · 待同步' }
        elseif (!$dates.Count) { '暂无可用重置卡' }
        else { "重置卡 $($dates.Count) 张 · 到期 " + ($dates -join '、') }
    $pillSegs = @{}
    $cxDotColor = '#6B6B6B'; $cxMinRem = $null
    $cxTag = $flyout.FindName('CxSourceTag'); $cxTagTxt = $flyout.FindName('CxSourceText')
    if ($cx -and $cx.status -eq 'ok') {
        $cxAge = if (Test-ValidTimestamp $cx.snapshotAt) { Format-PastAge $cx.snapshotAt $nowMs } else { '' }
        $flyout.FindName('CxAge').Text = $(if ($cxAge) { "$cxAge 更新" } else { '配额快照' })
        if ($cx.source -eq 'live') {
            $cxTag.Visibility = [System.Windows.Visibility]::Collapsed
        } else {
            $cxTag.Visibility = [System.Windows.Visibility]::Visible
            Set-SourcePillStyle $cxTag $cxTagTxt '本地日志' 'warn'
        }

        $cxMins = @()
        foreach ($entry in $cxPeriods) {
            $id = $entry.Id
            $w = @{ Fill=$id+'FillCol'; RemC=$id+'RemCol'; Bar=$id+'Bar'; Seg=$id; Cd=$id+'Cd'; Pace=$id+'Pace' }
            $obj = $entry.Win
            $valEl = $flyout.FindName($id + 'Val')
            $tileEl = $flyout.FindName($id + 'Tile')
            $period = $entry.Period
            $flyout.FindName($w.Cd).Parent.Children[0].Text = $period
            $label = $flyout.FindName($tileEl.Name.Replace('Tile','Label'))
            $label.Text = if (Test-WindowExpired $obj $nowMs) { "$period · 待同步" }
                elseif ($cxPeriods.Count -eq 1 -and (Test-ValidTimestamp $obj.resetsAt)) { "$($period)剩余 · $(Format-ResetStamp $obj.resetsAt) 重置" }
                else { "$($period)剩余" }
            $fillC = $flyout.FindName($w.Fill); $remC = $flyout.FindName($w.RemC); $barEl = $flyout.FindName($w.Bar)
            if ($null -eq $obj -or -not (Test-FiniteNumber $obj.remainingPercent)) {
                $valEl.Text = '--'; $valEl.Foreground = Convert-HexBrush '#AAB8CF'
                Set-StarProgressBar $fillC $remC $barEl 0.0 '#FFFFFF'
                $flyout.FindName($w.Cd).Text = '无数据'
                if ($tileEl) { $tileEl.ToolTip = $null }
                Set-PaceBlock ($flyout.FindName($w.Pace)) $null $false $nowMs
                continue
            }
            $rem = [double]$obj.remainingPercent
            if (Test-WindowExpired $obj $nowMs) {
                $valEl.Text = ('{0:0}%' -f $rem); $valEl.Foreground = Convert-HexBrush '#888888'
                $pillSegs[$w.Seg] = @{ State = 'expired'; Rem = $rem }
                Set-StarProgressBar $fillC $remC $barEl $rem '#555555'
                $flyout.FindName($w.Cd).Text = '已重置 · 待同步'
                if ($tileEl) { $tileEl.ToolTip = ("上次快照 {0:0}% · 已重置 · 待同步" -f $rem) }
                Set-PaceBlock ($flyout.FindName($w.Pace)) $obj $false $nowMs
                continue
            }
            $cxMins += $rem
            $pillSegs[$w.Seg] = @{ State = 'ok'; Rem = $rem }
            $valEl.Text = ('{0:0}%' -f $rem)
            $valEl.Foreground = Convert-HexBrush '#FFFFFF'
            Set-StarProgressBar $fillC $remC $barEl $rem (Get-BarSeverityHex $rem $warnPct $script:ProviderColors.Cx.Mark)
            $flyout.FindName($w.Cd).Text = Format-WindowCountdownLine $obj $nowMs
            if ($tileEl) { $tileEl.ToolTip = Format-WindowDetailTooltip $obj $nowMs $false }
            Set-PaceBlock ($flyout.FindName($w.Pace)) $obj $false $nowMs
        }
        if ($cxMins.Count -gt 0) {
            $cxMinRem = ($cxMins | Measure-Object -Minimum).Minimum
            $cxDotColor = Get-SeverityHex $cxMinRem $warnPct
        } else { $cxDotColor = '#555555' }
    } else {
        $cxDotColor = if ($cx -and $cx.status -eq 'error') { '#FFFFFF' } else { '#555555' }
        $cxTag.Visibility = [System.Windows.Visibility]::Visible
        Set-SourcePillStyle $cxTag $cxTagTxt $(if ($cx -and $cx.status -eq 'error') { '读取失败' } else { '无日志' }) $(if ($cx -and $cx.status -eq 'error') { 'danger' } else { 'muted' })
        Set-StarProgressBar ($flyout.FindName('Cx5hFillCol')) ($flyout.FindName('Cx5hRemCol')) ($flyout.FindName('Cx5hBar')) 0.0 '#FFFFFF'
        Set-StarProgressBar ($flyout.FindName('CxWkFillCol')) ($flyout.FindName('CxWkRemCol')) ($flyout.FindName('CxWkBar')) 0.0 '#FFFFFF'
        $flyout.FindName('Cx5hVal').Text = '--'; $flyout.FindName('CxWkVal').Text = '--'
        $flyout.FindName('Cx5hCd').Text = '无数据'; $flyout.FindName('CxWkCd').Text = '无数据'
        Set-PaceBlock ($flyout.FindName('Cx5hPace')) $null $false $nowMs
        Set-PaceBlock ($flyout.FindName('CxWkPace')) $null $false $nowMs
    }

    # --- 2. ANTIGRAVITY ---
    $agDotColor = '#6B6B6B'; $agMinRem = $null
    $agTag = $flyout.FindName('AgSourceTag'); $agTagTxt = $flyout.FindName('AgSourceText')
    if ($ag -and $ag.status -eq 'ok') {
        $fh = $ag.fiveHour; $wk = $ag.weekly
        $fhOff = ($fh.quotaSource -eq 'official') -and (-not (Test-WindowExpired $fh $nowMs))
        $wkOff = ($wk.quotaSource -eq 'official') -and (-not (Test-WindowExpired $wk $nowMs))
        if (($fhOff -and $wkOff) -or ($agPeriods.Count -eq 1 -and $fhOff -and $agPeriods[0].Slot -eq '5h')) {
            $agTag.Visibility = [System.Windows.Visibility]::Collapsed
        } else {
            $agTag.Visibility = [System.Windows.Visibility]::Visible
            if (!$agPeriods.Count) { Set-SourcePillStyle $agTag $agTagTxt '未启用 Gemini 额度' 'muted' }
            elseif (($fh.officialDisabled -or $agPeriods.Count -eq 1) -and $wkOff) { Set-SourcePillStyle $agTag $agTagTxt '官方周额度' 'muted' }
            elseif ($fhOff -or $wkOff) { Set-SourcePillStyle $agTag $agTagTxt '混合回退' 'warn' }
            elseif ($ag.officialStale) { Set-SourcePillStyle $agTag $agTagTxt '官方待刷新' 'warn' }
            else { Set-SourcePillStyle $agTag $agTagTxt '本地统计' 'muted' }
        }
        $agAge = if (Test-ValidTimestamp $ag.officialSnapshotAt) { Format-PastAge $ag.officialSnapshotAt $nowMs } else { '' }
        $flyout.FindName('AgAge').Text = $(if ($agAge) { "官方快照 · $agAge" } else { '官方额度' })

        $agMins = @()
        foreach ($entry in $agPeriods) {
            $id = $entry.Id
            $aw = @{ Fill=$id+'FillCol'; RemC=$id+'RemCol'; Bar=$id+'Bar'; Seg=$id; Cd=$id+'Cd'; Pace=$id+'Pace' }
            $win = $entry.Win
            $valEl = $flyout.FindName($id + 'Val')
            $tileEl = $flyout.FindName($id + 'Tile')
            $period = $entry.Period
            $isToken = $win -and ($win.quotaSource -eq "tokens" -or -not (Test-FiniteNumber $win.remainingPercent))
            $label = $flyout.FindName($tileEl.Name.Replace('Tile','Label'))
            $label.Text = if ($isToken) { "$period · 本地 Token" }
                elseif (Test-WindowExpired $win $nowMs) { "$period · 待同步" }
                elseif ($agPeriods.Count -eq 1 -and (Test-ValidTimestamp $win.resetsAt)) { "$($period)剩余 · $(Format-ResetStamp $win.resetsAt) 重置" }
                else { "$($period)剩余" }
            $pending = $flyout.FindName($aw.Seg + 'Pending')
            $pending.Visibility = if ($isToken) { 'Visible' } else { 'Collapsed' }
            $pending.Text = if ($win.officialDisabled) { '官方未启用该窗口' } else { '额度待同步' }
            $fillC = $flyout.FindName($aw.Fill); $remC = $flyout.FindName($aw.RemC); $barEl = $flyout.FindName($aw.Bar)
            $qSrc = if ($win -and $win.quotaSource) { [string]$win.quotaSource } else { '' }
            if ($win -and $qSrc -ne 'tokens' -and (Test-FiniteNumber $win.remainingPercent)) {
                $rem = [double]$win.remainingPercent
                if (Test-WindowExpired $win $nowMs) {
                    $valEl.Text = ('{0:0}%' -f $rem); $valEl.Foreground = Convert-HexBrush '#888888'
                    $pillSegs[$aw.Seg] = @{ State = 'expired'; Rem = $rem }
                    Set-StarProgressBar $fillC $remC $barEl $rem '#555555'
                    $flyout.FindName($aw.Cd).Text = '已重置 · 待同步'
                    if ($tileEl) { $tileEl.ToolTip = ("上次快照 {0:0}% · 已重置 · 待同步" -f $rem) }
                    Set-PaceBlock ($flyout.FindName($aw.Pace)) $win $true $nowMs
                    continue
                }
                $agMins += $rem
                $pillSegs[$aw.Seg] = @{ State = 'ok'; Rem = $rem }
                $valEl.Text = ('{0:0}%' -f $rem)
                $valEl.Foreground = Convert-HexBrush '#FFFFFF'
                Set-StarProgressBar $fillC $remC $barEl $rem (Get-BarSeverityHex $rem $warnPct $script:ProviderColors.Ag.Mark)
                $flyout.FindName($aw.Cd).Text = Format-WindowCountdownLine $win $nowMs $qSrc
                if ($tileEl) { $tileEl.ToolTip = Format-WindowDetailTooltip $win $nowMs $true }
                Set-PaceBlock ($flyout.FindName($aw.Pace)) $win $true $nowMs
            } else {
                $tokTxt = if ($win) { Format-CompactTokens ([double]$win.netTokens) } else { '--' }
                $valEl.Text = $tokTxt; $valEl.Foreground = Convert-HexBrush '#FFFFFF'
                Set-StarProgressBar $fillC $remC $barEl 0.0 '#FFFFFF'
                $flyout.FindName($aw.Cd).Text = if ($win -and (Test-ValidTimestamp $win.resetsAt)) { (Format-CountdownText $win.resetsAt $nowMs) + ' 后重置' } else { '本地统计' }
                if ($tileEl) { $tileEl.ToolTip = if ($win.officialDisabled) { '官方未启用该窗口，仅显示本地 Token' } else { '本地 Token 统计（点击右上角刷新可同步官方百分比）' } }
                Set-PaceBlock ($flyout.FindName($aw.Pace)) $null $true $nowMs
            }
        }
        if ($agMins.Count -gt 0) {
            $agMinRem = ($agMins | Measure-Object -Minimum).Minimum
            $agDotColor = Get-SeverityHex $agMinRem $warnPct
        } else { $agDotColor = '#555555' }

        # 1-Line 3P + Last 1h Summary
        $tp5 = if ($ag.thirdParty) { $ag.thirdParty.fiveHour } else { $null }
        $tpw = if ($ag.thirdParty) { $ag.thirdParty.weekly } else { $null }
        $tpParts = @()
        if ($tpPeriods.Slot -contains '5h' -and $tp5 -and (Test-FiniteNumber $tp5.remainingPercent)) {
            $r5 = [double]$tp5.remainingPercent
            $tpParts += if ($r5 -ge 100.0 -and -not (Test-ValidTimestamp $tp5.resetsAt)) { '5h 待机' } elseif (Test-WindowExpired $tp5 $nowMs) { '5h 待同步' } else { ('5h {0:0}%' -f $r5) }
        }
        if ($tpPeriods.Slot -contains 'Wk' -and $tpw -and (Test-FiniteNumber $tpw.remainingPercent)) {
            $rw = [double]$tpw.remainingPercent
            $tpParts += if (Test-WindowExpired $tpw $nowMs) { '周 待同步' } else { ('周 {0:0}%' -f $rw) }
        }
        $flyout.FindName('Ag3pSummaryText').Text = if ($tpParts.Count -gt 0) { $tpParts -join ' · ' } else { '暂无配额' }
        $flyout.FindName('Ag1hSummaryText').Text = if ($ag.last1h) {
            (Format-CompactTokens ([double]$ag.last1h.netTokens)) + ' · $' + ('{0:0.00}' -f [double]$ag.last1h.estimatedCostUsd)
        } else { '0 · $0.00' }
    } else {
        $agDotColor = if ($ag -and $ag.status -eq 'error') { '#FFFFFF' } else { '#555555' }
        $agTag.Visibility = [System.Windows.Visibility]::Visible
        Set-SourcePillStyle $agTag $agTagTxt $(if ($ag -and $ag.status -eq 'error') { '读取失败' } else { '无数据' }) $(if ($ag -and $ag.status -eq 'error') { 'danger' } else { 'muted' })
        Set-StarProgressBar ($flyout.FindName('Ag5hFillCol')) ($flyout.FindName('Ag5hRemCol')) ($flyout.FindName('Ag5hBar')) 0.0 '#FFFFFF'
        Set-StarProgressBar ($flyout.FindName('AgWkFillCol')) ($flyout.FindName('AgWkRemCol')) ($flyout.FindName('AgWkBar')) 0.0 '#FFFFFF'
        foreach ($id in 'Ag5h','AgWk') { $flyout.FindName($id + 'Pending').Visibility = 'Collapsed' }
        $flyout.FindName('Ag5hVal').Text = '--'; $flyout.FindName('AgWkVal').Text = '--'
        $flyout.FindName('Ag5hCd').Text = '无数据'; $flyout.FindName('AgWkCd').Text = '无数据'
        $flyout.FindName('Ag3pSummaryText').Text = '--'; $flyout.FindName('Ag1hSummaryText').Text = '--'
        Set-PaceBlock ($flyout.FindName('Ag5hPace')) $null $true $nowMs
        Set-PaceBlock ($flyout.FindName('AgWkPace')) $null $true $nowMs
    }

    # --- 3. DEEPSEEK ---
    $dsDotColor = '#6B6B6B'; $pillDsText = '--'; $pillDsArcPct = 0.0; $pillDsArcCol = '#D5D5D5'; $pillDsTip = '余额 · --'
    $keyTagMap = @{ 'user_env' = '系统变量'; 'env' = '环境变量'; 'config' = '本机配置'; 'deepseek_config' = 'DS配置'; 'none' = '' }
    $dsKeyLabel = if ($ds -and $ds.keySource -and $keyTagMap[$ds.keySource]) { $keyTagMap[$ds.keySource] } else { '' }
    $flyout.FindName('DsKeySourceText').Text = if ($dsKeyLabel) { "密钥来源 · $dsKeyLabel" } else { '账户余额' }
    $dsTag = $flyout.FindName('DsStatusTag'); $dsTagTxt = $flyout.FindName('DsStatusText')
    $dsValEl = $flyout.FindName('DsBalanceVal')

    if ($ds -and $ds.status -eq 'ok' -and $ds.balances -and $ds.balances.Count -gt 0) {
        $b = $ds.balances | Where-Object { $_.currency -eq 'CNY' } | Select-Object -First 1
        if (-not $b) { $b = $ds.balances[0] }
        $sym = if ($b.currency -eq 'USD') { '$' } else { '¥' }
        $tot = [double]$b.totalBalance; $top = [double]$b.toppedUpBalance; $grt = [double]$b.grantedBalance
        $dsValEl.Text = ($sym + ('{0:0.00}' -f $tot))
        $dsValEl.Foreground = Convert-HexBrush '#FFFFFF'

        $dsIns = $ds.insights
        if ($dsIns -and (Test-FiniteNumber $dsIns.estimatedDaysLeft) -and (Test-FiniteNumber $dsIns.dailyBurn)) {
            $flyout.FindName('DsSubText').Text = ("预计 ~$($dsIns.estimatedDaysLeft) 天 · 预警 $sym{0:0}" -f $lowDs)
        } else {
            $flyout.FindName('DsSubText').Text = ("余额预警线 $sym{0:0.##}" -f $lowDs)
        }
        $dsValEl.ToolTip = $(if ($dsKeyLabel) { "来源：$dsKeyLabel" } else { $null })

        $flyout.FindName('DsBreakdown').Visibility = 'Visible'
        $hasShare = $tot -gt 0 -and $top -ge 0 -and $grt -ge 0 -and [math]::Abs($top + $grt - $tot) -lt 0.005
        foreach ($id in 'Topped','Granted') {
            $amount = if ($id -eq 'Topped') { $top } else { $grt }
            $prefix = 'Ds' + $id
            $share = if ($hasShare) { 100 * $amount / $tot } else { 0 }
            $flyout.FindName($prefix + 'Val').Text = $sym + ('{0:0.00}' -f $amount)
            $flyout.FindName($prefix + 'Share').Text = if ($hasShare) { '占总余额 {0:0.#}%' -f $share } else { '占比 —' }
            Set-StarProgressBar ($flyout.FindName($prefix + 'FillCol')) ($flyout.FindName($prefix + 'RemCol')) ($flyout.FindName($prefix + 'Bar')) $share $script:ProviderColors.Ds.Mark
        }

        $unavail = ($ds.isAvailable -eq $false)
        $isLow = $unavail -or ($tot -le $lowDs)
        $dsDotColor = if ($isLow) { '#FFFFFF' } else { '#6B6B6B' }
        if ($unavail) {
            $dsTag.Visibility = [System.Windows.Visibility]::Visible
            Set-SourcePillStyle $dsTag $dsTagTxt '不可用' 'danger'
        } elseif ($isLow) {
            $dsTag.Visibility = [System.Windows.Visibility]::Visible
            Set-SourcePillStyle $dsTag $dsTagTxt '余额偏低' 'danger'
        } else {
            $dsTag.Visibility = [System.Windows.Visibility]::Collapsed
        }

        $pillDsText = if ($tot -ge 100) { ("$sym{0:0}" -f $tot) } else { ("$sym{0:0.0}" -f $tot) }
        $pillDsArcPct = if ($lowDs -gt 0) { [math]::Max(12.0, [math]::Min(100.0, ($tot / ($lowDs * 4.0)) * 100.0)) } else { 80.0 }
        $pillDsArcCol = if ($isLow) { '#FFD094' } else { $script:ProviderColors.Ds.Mark }
        $pillDsTip = ("DeepSeek · 余额 $sym{0:0.00}" -f $tot)
    } elseif ($ds -and $ds.status -eq 'unconfigured') {
        $dsDotColor = '#555555'; $pillDsText = '未配'; $pillDsArcPct = 0.0; $pillDsArcCol = '#484848'; $pillDsTip = 'DeepSeek · 未配置 Key'
        $dsTag.Visibility = [System.Windows.Visibility]::Visible
        Set-SourcePillStyle $dsTag $dsTagTxt '未配置' 'muted'
        $dsValEl.Text = '—'; $dsValEl.Foreground = Convert-HexBrush '#888888'
        $flyout.FindName('DsSubText').Text = '在「更多操作 → 设置」中填写 API Key'
        $flyout.FindName('DsBreakdown').Visibility = [System.Windows.Visibility]::Collapsed
    } else {
        $dsDotColor = '#FFFFFF'; $pillDsText = '异常'; $pillDsArcPct = 100.0; $pillDsArcCol = '#FFFFFF'; $pillDsTip = 'DeepSeek · 查询异常'
        $dsTag.Visibility = [System.Windows.Visibility]::Visible
        Set-SourcePillStyle $dsTag $dsTagTxt $(if ($ds -and $ds.status -eq 'auth_error') { '鉴权失败' } else { '查询失败' }) 'danger'
        $dsValEl.Text = '--'; $dsValEl.Foreground = Convert-HexBrush '#888888'
        $flyout.FindName('DsSubText').Text = if ($ds -and $ds.error) { [string]$ds.error } else { '查询异常' }
        $flyout.FindName('DsBreakdown').Visibility = [System.Windows.Visibility]::Collapsed
    }

    $gColor = if ($cxDotColor -eq '#FFFFFF' -or $agDotColor -eq '#FFFFFF' -or $dsDotColor -eq '#FFFFFF') { '#FFFFFF' } else { '#6B6B6B' }
    $flyout.FindName('GlobalDot').Fill = Convert-HexBrush $gColor

    # Update Trends & Billing views cleanly
    Update-BurnDownChart $flyout $Status $nowMs
    Update-ResetTimeline $flyout $Status $nowMs $warnPct
    Update-BillingView $flyout $Status

    # --- UPDATE PILL ISLAND (desktop) ---
    if ($pill) {
        $pill.FindName('PillGlobalDot').Fill = Convert-HexBrush $gColor

        $cxPillTxt = if ($null -ne $cxMinRem) { ('{0:0}%' -f $cxMinRem) } else { '--' }
        $cxPillTone = if ($null -ne $cxMinRem) { Get-PillToneHex $cxMinRem $warnPct $script:ProviderColors.Cx.Text } else { '#A7B5CA' }
        $pill.FindName('PillCxVal').Text = $cxPillTxt
        $pill.FindName('PillCxVal').Foreground = Convert-HexBrush $cxPillTone

        $agPillTxt = if ($null -ne $agMinRem) { ('{0:0}%' -f $agMinRem) } else { '--' }
        $agPillTone = if ($null -ne $agMinRem) { Get-PillToneHex $agMinRem $warnPct $script:ProviderColors.Ag.Text } else { '#A7B5CA' }
        $pill.FindName('PillAgVal').Text = $agPillTxt
        $pill.FindName('PillAgVal').Foreground = Convert-HexBrush $agPillTone

        $pill.FindName('PillDsText').Text = $pillDsText
        $pill.FindName('PillDsText').Foreground = Convert-HexBrush $(if ($pillDsArcCol -eq $script:ProviderColors.Ds.Mark) { $script:ProviderColors.Ds.Text } elseif ($pillDsArcCol -eq '#484848') { '#A7B5CA' } else { $pillDsArcCol })
        $pDsArc = $pill.FindName('PillDsArc'); $pDsArc.Stroke = Convert-HexBrush $pillDsArcCol
        Set-ArcGaugePath $pDsArc $pillDsArcPct 13.0 13.0 10.2 -90.0 360.0
        $pill.FindName('PillDsHit').ToolTip = $pillDsTip

        foreach ($prefix in 'Cx','Ag') {
            $periods = if ($prefix -eq 'Cx') { ,$cxPeriods } else { ,$agPeriods }
            $limiting = $null
            $tips = foreach ($key in '5h','Wk') {
                $entry = $periods | Where-Object { $_.Slot -eq $key }
                $info = $pillSegs[$prefix + $key]
                Set-PillSegment $pill $prefix $key ($entry.Period + '限额') $info $warnPct ($periods.Count -eq 1) ($null -ne $entry)
                if ($entry -and $info.State -eq 'ok' -and (!$limiting -or $info.Rem -lt $limiting.Rem)) {
                    $limiting = @{ Rem=$info.Rem; Text=$entry.Compact }
                }
            }
            $pill.FindName("Pill${prefix}Hit").ToolTip = if ($tips) { $tips -join "`n" } else { '暂无可用额度' }
            $pill.FindName("Pill${prefix}Period").Text = [string]$limiting.Text
        }
        Set-PillLedSegments $pill $script:ProviderColors.Cx.Mark $script:ProviderColors.Ag.Mark $script:ProviderColors.Ds.Mark
    }
}

function Update-WpfCountdowns($flyout, $Status, [long]$nowMsOverride = 0, [switch]$Force) {
    if ($script:IsOffline -eq $true -or $script:WpfIsOffline -eq $true) { return }
    if (-not $flyout -or -not $Status) { return }
    $nowMs = if ($nowMsOverride -gt 0) { $nowMsOverride } else { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
    $key = Get-WpfBoundaryKey $Status $nowMs
    if ($key -ne $script:LastWpfBoundaryKey) {
        Update-WpfViews $flyout $script:PillWin $Status $nowMs
        return
    }
    if (-not $Force -and -not $flyout.IsVisible) { return }
    $refreshWin = {
        param([string]$cdName, [string]$paceName, $win, [bool]$showCap)
        if (-not $win) { return }
        $hasReset = Test-ValidTimestamp $win.resetsAt
        $expired = (Test-WindowExpired $win $nowMs)
        if ($hasReset) {
            $flyout.FindName($cdName).Text = if ($expired) { '已重置 · 待同步' } else { (Format-CountdownText $win.resetsAt $nowMs) + ' 后重置' }
        }
        $pEl = $flyout.FindName($paceName)
        if ($expired -or $win.quotaSource -eq 'tokens' -or -not (Test-FiniteNumber $win.remainingPercent)) {
            Set-PaceBlock $pEl $null $showCap $nowMs
        } else {
            Set-PaceBlock $pEl $win $showCap $nowMs
        }
    }
    foreach ($entry in (@(Get-QuotaPeriods $Status.codex 'Cx') + @(Get-QuotaPeriods $Status.antigravity 'Ag'))) {
        $pool = if ($entry.Prefix -eq 'Cx') { $Status.codex } else { $Status.antigravity }
        if ($pool.status -eq 'ok') {
            . $refreshWin ($entry.Id + 'Cd') ($entry.Id + 'Pace') $entry.Win ($entry.Prefix -eq 'Ag')
        }
    }
    $warnPct = if ($Status.config -and $null -ne $Status.config.codexWarnRemainingPct) { [double]$Status.config.codexWarnRemainingPct } else { 20.0 }
    if ($flyout.Tag -is [hashtable] -and $flyout.Tag.ActiveTab -eq 'trends') {
        Update-ResetTimeline $flyout $Status $nowMs $warnPct
    }
}
