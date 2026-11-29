# Native Windows WPF UI for AI Quota Monitor (Obsidian Smoked-Glass 2-Column Bento)

function Convert-HexBrush([string]$hex) {
    $conv = New-Object System.Windows.Media.BrushConverter
    return $conv.ConvertFromString($hex)
}

function New-GradientBrush([string]$startHex, [string]$endHex) {
    $c1 = [System.Windows.Media.ColorConverter]::ConvertFromString($startHex)
    $c2 = [System.Windows.Media.ColorConverter]::ConvertFromString($endHex)
    return (New-Object System.Windows.Media.LinearGradientBrush($c1, $c2, 0.0))
}

function Format-CompactTokens([double]$n) {
    if ($n -ge 1e9) { return ('{0:0.00}B' -f ($n / 1e9)) }
    if ($n -ge 1e6) { return ('{0:0.00}M' -f ($n / 1e6)) }
    if ($n -ge 1e3) { return ('{0:0.0}K' -f ($n / 1e3)) }
    return ([math]::Round($n)).ToString()
}

function Test-ValidTimestamp($msObj) {
    if ($null -eq $msObj) { return $false }
    if (-not ($msObj -is [int] -or $msObj -is [long] -or $msObj -is [double] -or $msObj -is [decimal])) { return $false }
    return ([double]$msObj -gt 86400000.0)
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

function Format-CountdownText($msObj) {
    if (-not (Test-ValidTimestamp $msObj)) { return '' }
    $ms = [long][double]$msObj
    $nowMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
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

function Format-EtaDuration($msObj) {
    if (-not (Test-ValidTimestamp $msObj)) { return '' }
    $nowMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $sec = [math]::Max(0, [long][math]::Floor(([double]$msObj - $nowMs) / 1000.0))
    if ($sec -lt 60) { return '不足1m' }
    $d = [math]::Floor($sec / 86400)
    $h = [math]::Floor(($sec % 86400) / 3600)
    $m = [math]::Floor(($sec % 3600) / 60)
    if ($d -gt 0) { return "${d}天${h}h" }
    if ($h -gt 0) { return "${h}h ${m}m" }
    return "${m}m"
}

function Set-PaceBlock($tb, $pacing, [bool]$showPoolCap) {
    if (-not $tb) { return }
    if (-not $pacing -or -not $pacing.status -or $pacing.status -eq 'idle') {
        $tb.Text = ''
        $tb.Visibility = [System.Windows.Visibility]::Collapsed
        return
    }
    $parts = @()
    $colorHex = '#647084'
    if ($pacing.status -eq 'exhausted') {
        $parts += '本周期已耗尽'
        $colorHex = '#FB7185'
    } elseif ($pacing.willExhaustBeforeReset -and (Test-ValidTimestamp $pacing.etaMs)) {
        $parts += ('预计 ' + (Format-EtaDuration $pacing.etaMs) + ' 耗尽')
        $colorHex = if ($pacing.status -eq 'danger') { '#FB7185' } else { '#FBBF24' }
    } elseif ($null -ne $pacing.burnRatePctPerHour) {
        $parts += ('{0:0.0}%/h · 可撑到重置' -f [double]$pacing.burnRatePctPerHour)
    }
    if ($showPoolCap -and $null -ne $pacing.estimatedCapUsd) {
        $cap = [double]$pacing.estimatedCapUsd
        $fmt = if ($cap -ge 100) { '{0:0}' } else { '{0:0.0}' }
        $parts += ('≈$' + ($fmt -f $cap) + '池')
    }
    if ($parts.Count -eq 0) {
        $tb.Text = ''
        $tb.Visibility = [System.Windows.Visibility]::Collapsed
        return
    }
    $tb.Text = ($parts -join ' · ')
    $tb.Foreground = Convert-HexBrush $colorHex
    $tb.Visibility = [System.Windows.Visibility]::Visible
}

function Format-PastAge($msObj) {
    if (-not (Test-ValidTimestamp $msObj)) { return '' }
    $nowMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $min = [math]::Max(0, [math]::Floor(($nowMs - [double]$msObj) / 60000.0))
    if ($min -lt 1) { return '刚刚' }
    if ($min -lt 60) { return "${min}m前" }
    $h = [math]::Floor($min / 60)
    if ($h -lt 24) { return "${h}h前" }
    return ([math]::Floor($h / 24)).ToString() + 'd前'
}

function Get-SeverityPair([double]$remPct, [double]$warnPct) {
    if ($remPct -le 10) { return @('#FB7185', '#EF4444') }
    if ($remPct -le $warnPct) { return @('#FBBF24', '#F59E0B') }
    return @('#34D399', '#10B981')
}

function Get-SeverityHex([double]$remPct, [double]$warnPct) {
    if ($remPct -le 10) { return '#EF4444' }
    if ($remPct -le $warnPct) { return '#F59E0B' }
    return '#22C55E'
}

function Set-ProgressBarWidth($barEl, [double]$pct, [string]$startHex, [string]$endHex) {
    if (-not $barEl) { return }
    $clamped = [math]::Max(0.0, [math]::Min(100.0, $pct))
    $track = $barEl.Parent
    $trackWidth = if ($track -and $track.ActualWidth -gt 20) { $track.ActualWidth } else { 158.0 }
    $barEl.Width = [math]::Round($trackWidth * ($clamped / 100.0), 1)
    if (-not $endHex) { $endHex = $startHex }
    $barEl.Background = New-GradientBrush $startHex $endHex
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
            try {
                if ($g.DpiX -gt 0) { $sx = 96.0 / $g.DpiX }
                if ($g.DpiY -gt 0) { $sy = 96.0 / $g.DpiY }
            } finally {
                $g.Dispose()
            }
        }
    } catch { }
    $wa = $screen.WorkingArea
    return New-Object System.Windows.Rect(($wa.Left * $sx), ($wa.Top * $sy), ($wa.Width * $sx), ($wa.Height * $sy))
}

function Get-WorkAreaForPoint([double]$x, [double]$y, $visual) {
    $best = $null
    foreach ($scr in [System.Windows.Forms.Screen]::AllScreens) {
        $r = Get-DpiWorkAreaForScreen $scr $visual
        if ($x -ge $r.Left -and $x -le $r.Right -and $y -ge $r.Top -and $y -le $r.Bottom) {
            return $r
        }
        if ($scr.Primary) { $best = $r }
    }
    if ($best) { return $best }
    return [System.Windows.SystemParameters]::WorkArea
}

function Get-AllDpiWorkAreas($visual) {
    $areas = @()
    foreach ($scr in [System.Windows.Forms.Screen]::AllScreens) {
        $areas += (Get-DpiWorkAreaForScreen $scr $visual)
    }
    if ($areas.Count -eq 0) {
        $areas += [System.Windows.SystemParameters]::WorkArea
    }
    return $areas
}

function Get-WorkAreaForRect([double]$left, [double]$top, [double]$w, [double]$h, $visual) {
    $areas = @(Get-AllDpiWorkAreas $visual)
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

function New-FlyoutWindow {
    [xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="AI Quota Monitor"
        Width="416" SizeToContent="Height"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ShowInTaskbar="False" ResizeMode="NoResize" Topmost="True">
  <Window.Resources>
    <Style x:Key="GhostBtn" TargetType="Button">
      <Setter Property="Width" Value="26"/>
      <Setter Property="Height" Value="26"/>
      <Setter Property="Background" Value="Transparent"/>
      <Setter Property="Foreground" Value="#8892A4"/>
      <Setter Property="BorderBrush" Value="Transparent"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="#1E2230"/>
                <Setter TargetName="Bd" Property="BorderBrush" Value="#2D3347"/>
                <Setter Property="Foreground" Value="#F8FAFC"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="CardBorder" TargetType="Border">
      <Setter Property="Background" Value="#13151C"/>
      <Setter Property="BorderBrush" Value="#222633"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="12"/>
      <Setter Property="Margin" Value="0,8,0,0"/>
      <Setter Property="ClipToBounds" Value="True"/>
    </Style>
    <Style x:Key="TileBorder" TargetType="Border">
      <Setter Property="Background" Value="#0E1016"/>
      <Setter Property="BorderBrush" Value="#1D202C"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="9"/>
      <Setter Property="Padding" Value="10,8"/>
    </Style>
    <Style x:Key="SoftPill" TargetType="Border">
      <Setter Property="Background" Value="#1A1E29"/>
      <Setter Property="BorderBrush" Value="#272C3D"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="8"/>
      <Setter Property="Padding" Value="6,1.5"/>
      <Setter Property="Margin" Value="4,0,0,0"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>
  </Window.Resources>

  <Border Margin="12" CornerRadius="16" BorderThickness="1" Padding="13,11,13,13">
    <Border.Background>
      <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
        <GradientStop Color="#F814161D" Offset="0"/>
        <GradientStop Color="#FA0A0B0F" Offset="1"/>
      </LinearGradientBrush>
    </Border.Background>
    <Border.BorderBrush>
      <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
        <GradientStop Color="#444A5E" Offset="0"/>
        <GradientStop Color="#1B1E28" Offset="1"/>
      </LinearGradientBrush>
    </Border.BorderBrush>
    <Border.Effect>
      <DropShadowEffect BlurRadius="26" ShadowDepth="6" Color="#000000" Opacity="0.68"/>
    </Border.Effect>

    <StackPanel>
      <Grid x:Name="HeaderBar" Background="Transparent" Cursor="SizeAll" Margin="1,0,1,1">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="Auto"/>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="Auto"/>
        </Grid.ColumnDefinitions>
        <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
          <Viewbox Width="18" Height="18" Margin="0,0,7,0" VerticalAlignment="Center">
            <Canvas Width="32" Height="32">
              <Path Data="M 8.0,7.7 A 11.5,11.5 0 0 1 24.0,7.7" Stroke="#34D399" StrokeThickness="3.2" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
              <Path Data="M 27.2,13.2 A 11.5,11.5 0 0 1 19.2,27.1" Stroke="#38BDF8" StrokeThickness="3.2" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
              <Path Data="M 12.8,27.1 A 11.5,11.5 0 0 1 4.8,13.2" Stroke="#A78BFA" StrokeThickness="3.2" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
              <Path x:Name="GlobalDot" Data="M 16,8.2 C 16,13.4 18.6,16 23.8,16 C 18.6,16 16,18.6 16,23.8 C 16,18.6 13.4,16 8.2,16 C 13.4,16 16,13.4 16,8.2 Z" Fill="#34D399"/>
            </Canvas>
          </Viewbox>
          <TextBlock Text="AI Quota" FontFamily="Segoe UI Semibold" FontSize="13.5" Foreground="#F8FAFC" VerticalAlignment="Center"/>
          <TextBlock x:Name="UpdatedText" Text="同步中" FontFamily="Segoe UI" FontSize="11" Foreground="#647084" Margin="8,1,0,0" VerticalAlignment="Center"/>
        </StackPanel>
        <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
          <Button x:Name="BtnRefresh" Style="{StaticResource GhostBtn}" ToolTip="刷新全部 (含 Antigravity 官方额度)">
            <Path Data="M17.65,6.35A7.958,7.958 0 0,0 12,4A8,8 0 0,0 4,12A8,8 0 0,0 12,20C15.73,20 18.84,17.45 19.73,14H17.65C16.83,16.33 14.61,18 12,18A6,6 0 0,1 6,12A6,6 0 0,1 12,6C13.66,6 15.14,6.69 16.22,7.78L13,11H20V4L17.65,6.35Z"
                  Fill="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" Width="12" Height="12" Stretch="Uniform"/>
          </Button>
          <Button x:Name="BtnPill" Style="{StaticResource GhostBtn}" Margin="3,0,0,0" ToolTip="切换桌面迷你悬浮胶囊">
            <Path Data="M17,7H7A5,5 0 0,0 2,12A5,5 0 0,0 7,17H17A5,5 0 0,0 22,12A5,5 0 0,0 17,7M17,15H7A3,3 0 0,1 4,12A3,3 0 0,1 7,9H17A3,3 0 0,1 20,12A3,3 0 0,1 17,15Z"
                  Fill="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" Width="13" Height="13" Stretch="Uniform"/>
          </Button>
          <Button x:Name="BtnPin" Style="{StaticResource GhostBtn}" Margin="3,0,0,0" ToolTip="切换窗口置顶">
            <Path Data="M16,12V4H17V2H7V4H8V12L6,14V16H11.2V22H12.8V16H18V14L16,12Z"
                  Fill="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" Width="11" Height="12" Stretch="Uniform"/>
          </Button>
          <Button x:Name="BtnSettings" Style="{StaticResource GhostBtn}" Margin="3,0,0,0" ToolTip="设置与校准">
            <Path Data="M12,15.5A3.5,3.5 0 0,1 8.5,12A3.5,3.5 0 0,1 12,8.5A3.5,3.5 0 0,1 15.5,12A3.5,3.5 0 0,1 12,15.5M19.43,12.97C19.47,12.65 19.5,12.33 19.5,12C19.5,11.67 19.47,11.34 19.43,11L21.54,9.37C21.73,9.22 21.78,8.95 21.66,8.73L19.66,5.27C19.54,5.05 19.27,4.96 19.05,5.05L16.56,6.05C16.04,5.66 15.5,5.32 14.87,5.07L14.5,2.42C14.46,2.18 14.25,2 14,2H10C9.75,2 9.54,2.18 9.5,2.42L9.13,5.07C8.5,5.32 7.96,5.66 7.44,6.05L4.95,5.05C4.73,4.96 4.46,5.05 4.34,5.27L2.34,8.73C2.21,8.95 2.27,9.22 2.46,9.37L4.57,11C4.53,11.34 4.5,11.67 4.5,12C4.5,12.33 4.53,12.65 4.57,12.97L2.46,14.63C2.27,14.78 2.21,15.05 2.34,15.27L4.34,18.73C4.46,18.95 4.73,19.03 4.95,18.95L7.44,17.94C7.96,18.34 8.5,18.68 9.13,18.93L9.5,21.58C9.54,21.82 9.75,22 10,22H14C14.25,22 14.46,21.82 14.5,21.58L14.87,18.93C15.5,18.67 16.04,18.34 16.56,17.94L19.05,18.95C19.27,19.03 19.54,18.95 19.66,18.73L21.66,15.27C21.78,15.05 21.73,14.78 21.54,14.63L19.43,12.97Z"
                  Fill="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" Width="12" Height="12" Stretch="Uniform"/>
          </Button>
          <Button x:Name="BtnClose" Style="{StaticResource GhostBtn}" Margin="3,0,0,0" ToolTip="收起到托盘 (Esc)">
            <Path Data="M19,6.41L17.59,5L12,10.59L6.41,5L5,6.41L10.59,12L5,17.59L6.41,19L12,13.41L17.59,19L19,17.59L13.41,12L19,6.41Z"
                  Fill="{Binding Foreground, RelativeSource={RelativeSource AncestorType=Button}}" Width="10" Height="10" Stretch="Uniform"/>
          </Button>
        </StackPanel>
      </Grid>

      <!-- CODEX CARD -->
      <Border Style="{StaticResource CardBorder}">
        <StackPanel>
          <Rectangle Height="1.5">
            <Rectangle.Fill>
              <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                <GradientStop Color="#34D399" Offset="0"/>
                <GradientStop Color="#0D9488" Offset="0.65"/>
                <GradientStop Color="#0013151C" Offset="1"/>
              </LinearGradientBrush>
            </Rectangle.Fill>
          </Rectangle>
          <StackPanel Margin="11,8,11,10">
            <Grid Margin="0,0,0,8">
              <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                <Border Width="22" Height="22" CornerRadius="6" Background="#122A22" BorderBrush="#1C4638" BorderThickness="1" Margin="0,0,7,0">
                  <Path Data="M 22.2819,9.8211 a 5.9847,5.9847 0 0 0 -0.5157,-4.9108 6.0462,6.0462 0 0 0 -6.5098,-2.9 A 6.0651,6.0651 0 0 0 4.9807,4.1818 a 5.9847,5.9847 0 0 0 -3.9977,2.9 6.0462,6.0462 0 0 0 0.7427,7.0966 5.98,5.98 0 0 0 0.511,4.9107 6.051,6.051 0 0 0 6.5146,2.9001 A 5.9847,5.9847 0 0 0 13.2599,24 a 6.0557,6.0557 0 0 0 5.7718,-4.2058 5.9894,5.9894 0 0 0 3.9977,-2.9001 6.0557,6.0557 0 0 0 -0.7475,-7.0729 z m -9.022,12.6081 a 4.4755,4.4755 0 0 1 -2.8764,-1.0408 l 0.1419,-0.0804 4.7783,-2.7582 a 0.7948,0.7948 0 0 0 0.3927,-0.6813 v -6.7369 l 2.02,1.1686 a 0.071,0.071 0 0 1 0.038,0.052 v 5.5826 a 4.504,4.504 0 0 1 -4.4945,4.4944 z m -9.6607,-4.1254 a 4.4708,4.4708 0 0 1 -0.5346,-3.0137 l 0.142,0.0852 4.783,2.7582 a 0.7712,0.7712 0 0 0 0.7806,0 l 5.8428,-3.3685 v 2.3324 a 0.0804,0.0804 0 0 1 -0.0332,0.0615 L 9.74,19.9502 a 4.4992,4.4992 0 0 1 -6.1408,-1.6464 z M 2.3408,7.8956 a 4.485,4.485 0 0 1 2.3655,-1.9728 V 11.6 a 0.7664,0.7664 0 0 0 0.3879,0.6765 l 5.8144,3.3543 -2.0201,1.1685 a 0.0757,0.0757 0 0 1 -0.071,0 l -4.8303,-2.7865 A 4.504,4.504 0 0 1 2.3408,7.872 z m 16.5963,3.8558 L 13.1038,8.364 15.1192,7.2 a 0.0757,0.0757 0 0 1 0.071,0 l 4.8303,2.7913 a 4.4944,4.4944 0 0 1 -0.6765,8.1042 v -5.6772 a 0.79,0.79 0 0 0 -0.407,-0.667 z m 2.0107,-3.0231 l -0.142,-0.0852 -4.7735,-2.7818 a 0.7759,0.7759 0 0 0 -0.7854,0 L 9.409,9.2297 V 6.8974 a 0.0662,0.0662 0 0 1 0.0284,-0.0615 l 4.8303,-2.7866 a 4.4992,4.4992 0 0 1 6.6802,4.66 z M 8.3065,12.863 l -2.02,-1.1638 a 0.0804,0.0804 0 0 1 -0.038,-0.0567 V 6.0742 a 4.4992,4.4992 0 0 1 7.3757,-3.4537 l -0.142,0.0805 L 8.704,5.459 a 0.7948,0.7948 0 0 0 -0.3927,0.6813 z m 1.0976,-2.3654 l 2.602,-1.4998 2.6069,1.4998 v 2.9994 l -2.5974,1.4997 -2.6067,-1.4997 z"
                        Fill="#34D399" Width="13.5" Height="13.5" Stretch="Uniform"/>
                </Border>
                <TextBlock Text="ChatGPT" FontFamily="Segoe UI Semibold" FontSize="13" Foreground="#F8FAFC" VerticalAlignment="Center"/>
                <TextBlock x:Name="CxAge" Text="" FontSize="10.5" Foreground="#647084" Margin="7,1,0,0" VerticalAlignment="Center"/>
              </StackPanel>
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                <Border x:Name="CxSourceTag" Style="{StaticResource SoftPill}" Background="#102921" BorderBrush="#1A493A">
                  <TextBlock x:Name="CxSourceText" Text="官方精确" FontSize="10" FontWeight="SemiBold" Foreground="#34D399"/>
                </Border>
                <Border Style="{StaticResource SoftPill}">
                  <TextBlock x:Name="CxPlanText" Text="PLUS" FontSize="10" FontWeight="SemiBold" Foreground="#94A3B8"/>
                </Border>
              </StackPanel>
            </Grid>

            <Grid>
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="8"/>
                <ColumnDefinition Width="*"/>
              </Grid.ColumnDefinitions>
              <Border Grid.Column="0" Style="{StaticResource TileBorder}">
                <StackPanel>
                  <Grid Margin="0,0,0,4">
                    <TextBlock Text="5 小时" FontSize="11" Foreground="#8892A4" VerticalAlignment="Center"/>
                    <TextBlock x:Name="Cx5hCd" Text="" FontSize="10.5" FontWeight="SemiBold" Foreground="#CBD5E1" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                  </Grid>
                  <StackPanel Orientation="Horizontal" Margin="0,0,0,6">
                    <TextBlock x:Name="Cx5hVal" Text="--" FontFamily="Segoe UI Semibold" FontSize="20" Foreground="#F8FAFC" VerticalAlignment="Bottom"/>
                    <TextBlock x:Name="Cx5hUnit" Text="剩余" FontSize="10.5" Foreground="#647084" Margin="4,0,0,3" VerticalAlignment="Bottom"/>
                  </StackPanel>
                  <Border Height="4.5" CornerRadius="2.25" Background="#1D2230" Margin="0,0,0,5" ClipToBounds="True">
                    <Border x:Name="Cx5hBar" HorizontalAlignment="Left" Height="4.5" CornerRadius="2.25" Width="0" Background="#34D399"/>
                  </Border>
                  <TextBlock x:Name="Cx5hReset" Text="重置 --" FontSize="10.5" Foreground="#7C8598" TextTrimming="CharacterEllipsis"/>
                  <TextBlock x:Name="Cx5hPace" Text="" FontSize="10" Foreground="#647084" Margin="0,2,0,0" TextTrimming="CharacterEllipsis" Visibility="Collapsed"/>
                </StackPanel>
              </Border>
              <Border Grid.Column="2" Style="{StaticResource TileBorder}">
                <StackPanel>
                  <Grid Margin="0,0,0,4">
                    <TextBlock Text="每周" FontSize="11" Foreground="#8892A4" VerticalAlignment="Center"/>
                    <TextBlock x:Name="CxWkCd" Text="" FontSize="10.5" FontWeight="SemiBold" Foreground="#CBD5E1" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                  </Grid>
                  <StackPanel Orientation="Horizontal" Margin="0,0,0,6">
                    <TextBlock x:Name="CxWkVal" Text="--" FontFamily="Segoe UI Semibold" FontSize="20" Foreground="#F8FAFC" VerticalAlignment="Bottom"/>
                    <TextBlock x:Name="CxWkUnit" Text="剩余" FontSize="10.5" Foreground="#647084" Margin="4,0,0,3" VerticalAlignment="Bottom"/>
                  </StackPanel>
                  <Border Height="4.5" CornerRadius="2.25" Background="#1D2230" Margin="0,0,0,5" ClipToBounds="True">
                    <Border x:Name="CxWkBar" HorizontalAlignment="Left" Height="4.5" CornerRadius="2.25" Width="0" Background="#34D399"/>
                  </Border>
                  <TextBlock x:Name="CxWkReset" Text="重置 --" FontSize="10.5" Foreground="#7C8598" TextTrimming="CharacterEllipsis"/>
                  <TextBlock x:Name="CxWkPace" Text="" FontSize="10" Foreground="#647084" Margin="0,2,0,0" TextTrimming="CharacterEllipsis" Visibility="Collapsed"/>
                </StackPanel>
              </Border>
            </Grid>
          </StackPanel>
        </StackPanel>
      </Border>

      <!-- ANTIGRAVITY CARD -->
      <Border Style="{StaticResource CardBorder}">
        <StackPanel>
          <Rectangle Height="1.5">
            <Rectangle.Fill>
              <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                <GradientStop Color="#38BDF8" Offset="0"/>
                <GradientStop Color="#818CF8" Offset="0.65"/>
                <GradientStop Color="#0013151C" Offset="1"/>
              </LinearGradientBrush>
            </Rectangle.Fill>
          </Rectangle>
          <StackPanel Margin="11,8,11,10">
            <Grid Margin="0,0,0,8">
              <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                <Border Width="22" Height="22" CornerRadius="6" Background="#102235" BorderBrush="#1E3F60" BorderThickness="1" Margin="0,0,7,0">
                  <Path Data="M 19.94,20.59 C 21.03,21.41 22.67,20.86 21.17,19.36 C 16.67,15 17.62,3 12.03,3 C 6.44,3 7.39,15 2.89,19.36 C 1.25,21 3.03,21.41 4.12,20.59 C 8.35,17.73 8.07,12.68 12.03,12.68 C 15.99,12.68 15.71,17.73 19.94,20.59 Z"
                        Width="13.5" Height="13.5" Stretch="Uniform">
                    <Path.Fill>
                      <LinearGradientBrush StartPoint="0,0.8" EndPoint="1,0.2">
                        <GradientStop Color="#EA4335" Offset="0"/>
                        <GradientStop Color="#FBBC05" Offset="0.32"/>
                        <GradientStop Color="#34A853" Offset="0.62"/>
                        <GradientStop Color="#4285F4" Offset="1"/>
                      </LinearGradientBrush>
                    </Path.Fill>
                  </Path>
                </Border>
                <TextBlock Text="Antigravity" FontFamily="Segoe UI Semibold" FontSize="13" Foreground="#F8FAFC" VerticalAlignment="Center"/>
                <TextBlock x:Name="AgAge" Text="" FontSize="10.5" Foreground="#647084" Margin="7,1,0,0" VerticalAlignment="Center"/>
              </StackPanel>
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                <Border x:Name="AgSourceTag" Style="{StaticResource SoftPill}" Background="#0E2538" BorderBrush="#1A466B">
                  <TextBlock x:Name="AgSourceText" Text="官方精确" FontSize="10" FontWeight="SemiBold" Foreground="#38BDF8"/>
                </Border>
                <Border Style="{StaticResource SoftPill}">
                  <TextBlock x:Name="AgPlanText" Text="AI Pro" FontSize="10" FontWeight="SemiBold" Foreground="#94A3B8"/>
                </Border>
              </StackPanel>
            </Grid>

            <Grid>
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="8"/>
                <ColumnDefinition Width="*"/>
              </Grid.ColumnDefinitions>
              <Border Grid.Column="0" Style="{StaticResource TileBorder}">
                <StackPanel>
                  <Grid Margin="0,0,0,4">
                    <TextBlock x:Name="Ag5hLabel" Text="5 小时" FontSize="11" Foreground="#8892A4" VerticalAlignment="Center"/>
                    <TextBlock x:Name="Ag5hCd" Text="" FontSize="10.5" FontWeight="SemiBold" Foreground="#CBD5E1" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                  </Grid>
                  <StackPanel Orientation="Horizontal" Margin="0,0,0,6">
                    <TextBlock x:Name="Ag5hVal" Text="--" FontFamily="Segoe UI Semibold" FontSize="20" Foreground="#F8FAFC" VerticalAlignment="Bottom"/>
                    <TextBlock x:Name="Ag5hUnit" Text="剩余" FontSize="10.5" Foreground="#647084" Margin="4,0,0,3" VerticalAlignment="Bottom"/>
                  </StackPanel>
                  <Border Height="4.5" CornerRadius="2.25" Background="#1D2230" Margin="0,0,0,5" ClipToBounds="True">
                    <Border x:Name="Ag5hBar" HorizontalAlignment="Left" Height="4.5" CornerRadius="2.25" Width="0" Background="#38BDF8"/>
                  </Border>
                  <TextBlock x:Name="Ag5hReset" Text="重置 --" FontSize="10.5" Foreground="#7C8598" TextTrimming="CharacterEllipsis"/>
                  <TextBlock x:Name="Ag5hPace" Text="" FontSize="10" Foreground="#647084" Margin="0,2,0,0" TextTrimming="CharacterEllipsis" Visibility="Collapsed"/>
                </StackPanel>
              </Border>
              <Border Grid.Column="2" Style="{StaticResource TileBorder}">
                <StackPanel>
                  <Grid Margin="0,0,0,4">
                    <TextBlock x:Name="AgWkLabel" Text="每周" FontSize="11" Foreground="#8892A4" VerticalAlignment="Center"/>
                    <TextBlock x:Name="AgWkCd" Text="" FontSize="10.5" FontWeight="SemiBold" Foreground="#CBD5E1" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                  </Grid>
                  <StackPanel Orientation="Horizontal" Margin="0,0,0,6">
                    <TextBlock x:Name="AgWkVal" Text="--" FontFamily="Segoe UI Semibold" FontSize="20" Foreground="#F8FAFC" VerticalAlignment="Bottom"/>
                    <TextBlock x:Name="AgWkUnit" Text="剩余" FontSize="10.5" Foreground="#647084" Margin="4,0,0,3" VerticalAlignment="Bottom"/>
                  </StackPanel>
                  <Border Height="4.5" CornerRadius="2.25" Background="#1D2230" Margin="0,0,0,5" ClipToBounds="True">
                    <Border x:Name="AgWkBar" HorizontalAlignment="Left" Height="4.5" CornerRadius="2.25" Width="0" Background="#38BDF8"/>
                  </Border>
                  <TextBlock x:Name="AgWkReset" Text="重置 --" FontSize="10.5" Foreground="#7C8598" TextTrimming="CharacterEllipsis"/>
                  <TextBlock x:Name="AgWkPace" Text="" FontSize="10" Foreground="#647084" Margin="0,2,0,0" TextTrimming="CharacterEllipsis" Visibility="Collapsed"/>
                </StackPanel>
              </Border>
            </Grid>

            <Border Background="#0E1016" BorderBrush="#1B1E29" BorderThickness="1" CornerRadius="7" Padding="8,4.5" Margin="0,7,0,0">
              <TextBlock x:Name="AgFootLine" Text="" FontSize="10.5" Foreground="#7C8598" TextTrimming="CharacterEllipsis"/>
            </Border>
          </StackPanel>
        </StackPanel>
      </Border>

      <!-- DEEPSEEK WALLET CARD -->
      <Border Style="{StaticResource CardBorder}">
        <StackPanel>
          <Rectangle Height="1.5">
            <Rectangle.Fill>
              <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                <GradientStop Color="#A78BFA" Offset="0"/>
                <GradientStop Color="#6366F1" Offset="0.65"/>
                <GradientStop Color="#0013151C" Offset="1"/>
              </LinearGradientBrush>
            </Rectangle.Fill>
          </Rectangle>
          <StackPanel Margin="11,8,11,10">
            <Grid Margin="0,0,0,6">
              <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                <Border Width="22" Height="22" CornerRadius="6" Background="#161D3A" BorderBrush="#2C3C78" BorderThickness="1" Margin="0,0,7,0">
                  <Path Data="M48.8354 10.0479C48.3232 9.79199 48.1025 10.2798 47.8032 10.5278C47.7007 10.6079 47.6143 10.7119 47.5273 10.8076C46.7793 11.624 45.9048 12.1597 44.7622 12.0957C43.0923 12 41.666 12.5356 40.4058 13.8398C40.1377 12.2319 39.2476 11.272 37.8926 10.6558C37.1836 10.3359 36.4668 10.0156 35.9702 9.31982C35.6235 8.82373 35.5293 8.27197 35.356 7.72754C35.2456 7.3999 35.1353 7.06396 34.7651 7.00781C34.3633 6.94385 34.2056 7.2876 34.0479 7.57568C33.418 8.75195 33.1733 10.0479 33.1973 11.3599C33.2524 14.312 34.4736 16.6641 36.8999 18.3359C37.1758 18.5278 37.2466 18.7197 37.1597 19C36.9946 19.5757 36.7974 20.1357 36.624 20.7119C36.5137 21.0801 36.3486 21.1597 35.9624 21C34.6309 20.4321 33.481 19.5918 32.4644 18.5757C30.7393 16.8721 29.1792 14.9917 27.2334 13.52C26.7764 13.1758 26.3193 12.856 25.8467 12.5518C23.8618 10.584 26.1069 8.96777 26.627 8.77588C27.1704 8.57568 26.8159 7.8877 25.0591 7.896C23.3022 7.90381 21.6953 8.50391 19.647 9.30371C19.3477 9.42383 19.0322 9.51172 18.7095 9.58398C16.8501 9.22363 14.9199 9.14355 13.0645 9.40771C10.7412 9.73975 8.77344 10.7476 7.15039 12.4316C4.85156 14.8159 3.25977 17.6562 2.61816 20.9521C1.93555 24.4482 2.37891 27.8 3.87109 31.0483C5.43164 34.4082 7.74707 37.1763 10.8223 39.3521C13.9121 41.5356 17.3828 42.7119 21.2344 42.8799C23.5918 42.9839 25.9648 42.6641 28.3223 41.9277C29.7461 41.4878 31.1074 40.896 32.417 40.1519C33.3242 39.6396 34.2236 39.7598 35.123 40.1919C36.2109 40.7119 37.3145 41.208 38.4102 41.7197C39.4668 42.208 40.3574 42.0156 41.0762 41.1357C41.7637 40.2876 42.459 39.4316 43.1465 38.5757C43.5244 38.1035 43.4614 37.6719 43.1074 37.2397C42.4277 36.4077 41.748 35.5679 41.0527 34.7358C40.6426 34.2397 40.6826 33.8398 41.0928 33.4556C42.8105 31.8555 44.1797 29.9839 45.1953 27.8477C46.6016 24.8955 47.168 21.7275 46.9043 18.4556C46.8574 17.896 46.8027 17.3359 46.748 16.7837C46.668 15.8955 46.9795 15.3516 47.7812 15.0078C48.5195 14.6875 49.2578 14.3594 49.9961 14.0317C50.2285 13.9277 50.1582 13.5679 49.9961 13.4399C48.7188 12.4399 48.2461 11.2397 48.8354 10.0479Z"
                        Width="15" Height="15" Stretch="Uniform">
                    <Path.Fill>
                      <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
                        <GradientStop Color="#60A5FA" Offset="0"/>
                        <GradientStop Color="#4D6BFE" Offset="0.65"/>
                        <GradientStop Color="#818CF8" Offset="1"/>
                      </LinearGradientBrush>
                    </Path.Fill>
                  </Path>
                </Border>
                <TextBlock Text="DeepSeek" FontFamily="Segoe UI Semibold" FontSize="13" Foreground="#F8FAFC" VerticalAlignment="Center"/>
                <TextBlock x:Name="DsKeySourceText" Text="" FontSize="10.5" Foreground="#647084" Margin="7,1,0,0" VerticalAlignment="Center"/>
              </StackPanel>
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                <Border x:Name="DsStatusTag" Style="{StaticResource SoftPill}" Background="#102921" BorderBrush="#1A493A">
                  <TextBlock x:Name="DsStatusText" Text="可用" FontSize="10" FontWeight="SemiBold" Foreground="#34D399"/>
                </Border>
                <Border Style="{StaticResource SoftPill}">
                  <TextBlock x:Name="DsCurrencyText" Text="CNY" FontSize="10" FontWeight="SemiBold" Foreground="#94A3B8"/>
                </Border>
              </StackPanel>
            </Grid>

            <Grid>
              <TextBlock x:Name="DsBalanceVal" Text="--" FontFamily="Segoe UI Semibold" FontSize="22" Foreground="#F8FAFC" VerticalAlignment="Center"/>
              <TextBlock x:Name="DsSubText" Text="" FontSize="11" Foreground="#8892A4" HorizontalAlignment="Right" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
            </Grid>
          </StackPanel>
        </StackPanel>
      </Border>
    </StackPanel>
  </Border>
</Window>
'@
    $reader = New-Object System.Xml.XmlNodeReader $xaml
    return ([Windows.Markup.XamlReader]::Load($reader))
}

function New-PillWindow {
    [xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="AI Quota Pill"
        SizeToContent="WidthAndHeight"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ShowInTaskbar="False" ShowActivated="False" ResizeMode="NoResize" Topmost="True"
        SnapsToDevicePixels="True" UseLayoutRounding="True"
        TextOptions.TextFormattingMode="Ideal" TextOptions.TextRenderingMode="ClearType">
  <Grid x:Name="PillRoot" Background="#01000000" Cursor="Hand">
    <Border x:Name="PillCard" Margin="8" BorderThickness="1" CornerRadius="14" Padding="14,7.5">
      <Border.Background>
        <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
          <GradientStop Color="#F2171B26" Offset="0"/>
          <GradientStop Color="#F60B0D13" Offset="1"/>
        </LinearGradientBrush>
      </Border.Background>
      <Border.BorderBrush>
        <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
          <GradientStop Color="#4C546E" Offset="0"/>
          <GradientStop Color="#222736" Offset="1"/>
        </LinearGradientBrush>
      </Border.BorderBrush>
      <Border.Effect>
        <DropShadowEffect BlurRadius="16" ShadowDepth="3" Color="#000000" Opacity="0.58"/>
      </Border.Effect>
      <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
        <!-- Bay 1: GPT -->
        <Grid MinWidth="96">
          <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="2"/>
            <RowDefinition Height="Auto"/>
          </Grid.RowDefinitions>
          <Grid Grid.Row="0">
            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
              <Ellipse x:Name="PillCxDot" Width="6.5" Height="6.5" Fill="#34D399" Margin="0,0,5,0" VerticalAlignment="Center"/>
              <TextBlock Text="GPT" FontFamily="Segoe UI Semibold" FontSize="10.5" Foreground="#94A3B8" VerticalAlignment="Center"/>
            </StackPanel>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="8,0,0,0">
              <TextBlock Text="5h" FontFamily="Segoe UI" FontSize="9.5" Foreground="#64748B" VerticalAlignment="Center" Margin="0,1,3,0"/>
              <TextBlock x:Name="PillCx5hVal" Text="--" FontFamily="Segoe UI Semibold" FontSize="11" Foreground="#F8FAFC" VerticalAlignment="Center"/>
            </StackPanel>
          </Grid>
          <Grid Grid.Row="2">
            <Border Width="34" Height="3.5" CornerRadius="1.75" Background="#1D2230" HorizontalAlignment="Left" VerticalAlignment="Center">
              <Border x:Name="PillCxBar" Width="0" Height="3.5" CornerRadius="1.75" Background="#34D399" HorizontalAlignment="Left"/>
            </Border>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="8,0,0,0">
              <TextBlock Text="周" FontFamily="Microsoft YaHei UI" FontSize="9.5" Foreground="#64748B" VerticalAlignment="Center" Margin="0,0.5,3,0"/>
              <TextBlock x:Name="PillCxWkVal" Text="--" FontFamily="Segoe UI Semibold" FontSize="11" Foreground="#F8FAFC" VerticalAlignment="Center"/>
            </StackPanel>
          </Grid>
        </Grid>

        <Rectangle Width="1" Height="26" Fill="#272D3D" Margin="12,0" VerticalAlignment="Center"/>

        <!-- Bay 2: AGY -->
        <Grid MinWidth="96">
          <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="2"/>
            <RowDefinition Height="Auto"/>
          </Grid.RowDefinitions>
          <Grid Grid.Row="0">
            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
              <Ellipse x:Name="PillAgDot" Width="6.5" Height="6.5" Fill="#38BDF8" Margin="0,0,5,0" VerticalAlignment="Center"/>
              <TextBlock Text="AGY" FontFamily="Segoe UI Semibold" FontSize="10.5" Foreground="#94A3B8" VerticalAlignment="Center"/>
            </StackPanel>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="8,0,0,0">
              <TextBlock Text="5h" FontFamily="Segoe UI" FontSize="9.5" Foreground="#64748B" VerticalAlignment="Center" Margin="0,1,3,0"/>
              <TextBlock x:Name="PillAg5hVal" Text="--" FontFamily="Segoe UI Semibold" FontSize="11" Foreground="#F8FAFC" VerticalAlignment="Center"/>
            </StackPanel>
          </Grid>
          <Grid Grid.Row="2">
            <Border Width="34" Height="3.5" CornerRadius="1.75" Background="#1D2230" HorizontalAlignment="Left" VerticalAlignment="Center">
              <Border x:Name="PillAgBar" Width="0" Height="3.5" CornerRadius="1.75" Background="#38BDF8" HorizontalAlignment="Left"/>
            </Border>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="8,0,0,0">
              <TextBlock Text="周" FontFamily="Microsoft YaHei UI" FontSize="9.5" Foreground="#64748B" VerticalAlignment="Center" Margin="0,0.5,3,0"/>
              <TextBlock x:Name="PillAgWkVal" Text="--" FontFamily="Segoe UI Semibold" FontSize="11" Foreground="#F8FAFC" VerticalAlignment="Center"/>
            </StackPanel>
          </Grid>
        </Grid>

        <Rectangle Width="1" Height="26" Fill="#272D3D" Margin="12,0" VerticalAlignment="Center"/>

        <!-- Bay 3: DS -->
        <Grid MinWidth="54">
          <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="2"/>
            <RowDefinition Height="Auto"/>
          </Grid.RowDefinitions>
          <StackPanel Grid.Row="0" Orientation="Horizontal" VerticalAlignment="Center">
            <Ellipse x:Name="PillDsDot" Width="6.5" Height="6.5" Fill="#A78BFA" Margin="0,0,5,0" VerticalAlignment="Center"/>
            <TextBlock Text="DS" FontFamily="Segoe UI Semibold" FontSize="10.5" Foreground="#94A3B8" VerticalAlignment="Center"/>
          </StackPanel>
          <TextBlock Grid.Row="2" x:Name="PillDsText" Text="--" FontFamily="Segoe UI Semibold" FontSize="11.5" Foreground="#F8FAFC" VerticalAlignment="Center"/>
        </Grid>
      </StackPanel>
    </Border>
    <Border x:Name="PillEdgeHit" Visibility="Collapsed" Background="#01000000" Width="96" Height="10" HorizontalAlignment="Left" VerticalAlignment="Top">
      <Border x:Name="PillEdgeGlow" Width="72" Height="4.5" CornerRadius="2.25" Background="#34D399" HorizontalAlignment="Center" VerticalAlignment="Top" Margin="0,1,0,0">
        <Border.Effect>
          <DropShadowEffect x:Name="PillEdgeShadow" BlurRadius="8" ShadowDepth="0" Color="#34D399" Opacity="0.72"/>
        </Border.Effect>
      </Border>
    </Border>
  </Grid>
</Window>
'@
    $reader = New-Object System.Xml.XmlNodeReader $xaml
    return ([Windows.Markup.XamlReader]::Load($reader))
}

function Show-SettingsDialog($Status, [string]$BaseUrl, [string]$StartupShortcutPath, [bool]$ServerVerified, [scriptblock]$OnSaved) {
    if (-not $ServerVerified) {
        [System.Windows.MessageBox]::Show("本地服务身份未确认，已禁用凭据设置提交。", 'AI Quota Monitor') | Out-Null
        return
    }
    $script:SettingsOpen = $true
    [xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="AI Quota Monitor 设置"
        Width="404" SizeToContent="Height"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        WindowStartupLocation="CenterScreen" ShowInTaskbar="False" ResizeMode="NoResize" Topmost="True">
  <Window.Resources>
    <Style TargetType="TextBlock">
      <Setter Property="Foreground" Value="#CBD5E1"/>
      <Setter Property="FontSize" Value="11.5"/>
    </Style>
    <Style TargetType="TextBox">
      <Setter Property="Height" Value="29"/>
      <Setter Property="Background" Value="#0D0F15"/>
      <Setter Property="Foreground" Value="#F8FAFC"/>
      <Setter Property="BorderBrush" Value="#262B3B"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="7,4"/>
      <Setter Property="FontSize" Value="12"/>
    </Style>
    <Style TargetType="PasswordBox">
      <Setter Property="Height" Value="29"/>
      <Setter Property="Background" Value="#0D0F15"/>
      <Setter Property="Foreground" Value="#F8FAFC"/>
      <Setter Property="BorderBrush" Value="#262B3B"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="7,4"/>
      <Setter Property="FontSize" Value="12"/>
    </Style>
  </Window.Resources>
  <Border Margin="12" CornerRadius="16" BorderThickness="1" Padding="15">
    <Border.Background>
      <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
        <GradientStop Color="#FA151820" Offset="0"/>
        <GradientStop Color="#FC0B0C10" Offset="1"/>
      </LinearGradientBrush>
    </Border.Background>
    <Border.BorderBrush>
      <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
        <GradientStop Color="#444A5E" Offset="0"/>
        <GradientStop Color="#1F2330" Offset="1"/>
      </LinearGradientBrush>
    </Border.BorderBrush>
    <Border.Effect>
      <DropShadowEffect BlurRadius="26" ShadowDepth="6" Color="#000000" Opacity="0.72"/>
    </Border.Effect>
    <StackPanel>
      <Grid Margin="0,0,0,11">
        <TextBlock Text="监控设置与校准" FontFamily="Segoe UI Semibold" FontSize="14" Foreground="#F8FAFC"/>
        <Button x:Name="SetClose" Content="✕" Width="24" Height="24" HorizontalAlignment="Right" Background="#171A24" Foreground="#94A3B8" BorderBrush="#282E40" Cursor="Hand"/>
      </Grid>

      <TextBlock Text="DeepSeek API" FontWeight="SemiBold" Foreground="#A78BFA" Margin="0,2,0,4"/>
      <TextBlock x:Name="SetDsHint" Text="Key 来源: --" FontSize="10.5" Foreground="#647084" Margin="0,0,0,4"/>
      <PasswordBox x:Name="SetDsKey" Margin="0,0,0,7" ToolTip="留空表示自动继承系统环境变量或保持原 Key"/>
      <Grid Margin="0,0,0,9">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="10"/>
          <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>
        <StackPanel Grid.Column="0">
          <TextBlock Text="低余额预警" Margin="0,0,0,3"/>
          <TextBox x:Name="SetDsLow"/>
        </StackPanel>
        <StackPanel Grid.Column="2">
          <TextBlock Text="ChatGPT 低额度预警 (%)" Margin="0,0,0,3"/>
          <TextBox x:Name="SetCxWarn"/>
        </StackPanel>
      </Grid>

      <TextBlock Text="Antigravity 官方同步与备选上限" FontWeight="SemiBold" Foreground="#38BDF8" Margin="0,4,0,4"/>
      <Grid Margin="0,0,0,7">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="10"/>
          <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>
        <StackPanel Grid.Column="0">
          <TextBlock Text="5h 备选上限 ($)" Margin="0,0,0,3"/>
          <TextBox x:Name="SetAg5hCap"/>
        </StackPanel>
        <StackPanel Grid.Column="2">
          <TextBlock Text="周备选上限 ($)" Margin="0,0,0,3"/>
          <TextBox x:Name="SetAgWkCap"/>
        </StackPanel>
      </Grid>
      <CheckBox x:Name="SetAgMerge" Content="合并跨设备归档 (dataDir)" Foreground="#CBD5E1" Margin="0,2,0,4"/>
      <TextBox x:Name="SetAgDir" Margin="0,0,0,9" ToolTip="跨设备归档 JSON 目录"/>

      <CheckBox x:Name="SetAutoStart" Content="Windows 开机自动启动（静默进托盘）" Foreground="#CBD5E1" Margin="0,2,0,13"/>

      <Grid>
        <Button x:Name="SetOpenWeb" Content="浏览器打开网页版" HorizontalAlignment="Left" Padding="9,5" Background="#171A24" Foreground="#94A3B8" BorderBrush="#282E40" Cursor="Hand"/>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
          <Button x:Name="SetCancel" Content="取消" Padding="12,5" Margin="0,0,6,0" Background="#171A24" Foreground="#CBD5E1" BorderBrush="#282E40" Cursor="Hand"/>
          <Button x:Name="SetSave" Content="保存并刷新" Padding="12,5" Background="#0EA5E9" Foreground="#FFFFFF" BorderThickness="0" FontWeight="SemiBold" Cursor="Hand"/>
        </StackPanel>
      </Grid>
    </StackPanel>
  </Border>
</Window>
'@
    $reader = New-Object System.Xml.XmlNodeReader $xaml
    $dlg = [Windows.Markup.XamlReader]::Load($reader)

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
    $dlg.FindName('SetDsLow').Text = [string]$cfg.deepseekLowBalance
    $dlg.FindName('SetCxWarn').Text = [string]$cfg.codexWarnRemainingPct
    $dlg.FindName('SetAg5hCap').Text = [string]$agCfg.fiveHourCapUsd
    $dlg.FindName('SetAgWkCap').Text = [string]$agCfg.weeklyCapUsd
    $dlg.FindName('SetAgMerge').IsChecked = [bool]$agCfg.mergeCrossDevice
    $dlg.FindName('SetAgDir').Text = [string]$agCfg.dataDir
    $dlg.FindName('SetAutoStart').IsChecked = Test-Path -LiteralPath $StartupShortcutPath -PathType Leaf

    $closeAction = { $dlg.Close() }
    $dlg.FindName('SetClose').add_Click($closeAction)
    $dlg.FindName('SetCancel').add_Click($closeAction)
    $dlg.FindName('SetOpenWeb').add_Click({ Start-Process $BaseUrl })
    $dlg.FindName('SetSave').add_Click({
        $dsLow = 0.0; $cxWarn = 0.0; $ag5Cap = 0.0; $agWCap = 0.0
        if (-not [double]::TryParse($dlg.FindName('SetDsLow').Text, [ref]$dsLow) -or $dsLow -lt 0 -or
            -not [double]::TryParse($dlg.FindName('SetCxWarn').Text, [ref]$cxWarn) -or $cxWarn -lt 0 -or $cxWarn -gt 100 -or
            -not [double]::TryParse($dlg.FindName('SetAg5hCap').Text, [ref]$ag5Cap) -or $ag5Cap -lt 0 -or
            -not [double]::TryParse($dlg.FindName('SetAgWkCap').Text, [ref]$agWCap) -or $agWCap -lt 0) {
            [System.Windows.MessageBox]::Show('请输入有效的非负数值（ChatGPT 阈值为 0~100）。', 'AI Quota Monitor') | Out-Null
            return
        }
        $payload = @{
            deepseekLowBalance = $dsLow
            codexWarnRemainingPct = $cxWarn
            antigravity = @{
                fiveHourCapUsd = $ag5Cap
                weeklyCapUsd = $agWCap
                mergeCrossDevice = [bool]$dlg.FindName('SetAgMerge').IsChecked
                dataDir = $dlg.FindName('SetAgDir').Text.Trim()
            }
        }
        $newKey = $dlg.FindName('SetDsKey').Password.Trim()
        if ($newKey) { $payload.deepseekApiKey = $newKey }

        $saveBtn = $dlg.FindName('SetSave')
        $saveBtn.IsEnabled = $false
        $saveBtn.Content = '保存中...'
        try {
            $bodyJson = $payload | ConvertTo-Json -Depth 5
            $content = New-Object System.Net.Http.StringContent($bodyJson, [System.Text.Encoding]::UTF8, 'application/json')
            try {
                $task = $script:HttpClient.PostAsync("$BaseUrl/api/config", $content)
                while (-not $task.IsCompleted) {
                    [System.Windows.Forms.Application]::DoEvents()
                    Start-Sleep -Milliseconds 30
                }
                $resp = $task.GetAwaiter().GetResult()
                try {
                    if (-not $resp.IsSuccessStatusCode) {
                        throw "HTTP $([int]$resp.StatusCode)"
                    }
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
            & $OnSaved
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
    return @(342.0, 65.0)
}

function Get-PillDockEdge($pill, [double]$Threshold = 18.0, $ScreenWorkArea = $null) {
    if (-not $pill) { return 'none' }
    $sz = Get-PillSize $pill
    $pw = $sz[0]; $ph = $sz[1]
    $wa = if ($ScreenWorkArea) { $ScreenWorkArea } else { Get-WorkAreaForRect $pill.Left $pill.Top $pw $ph $pill }
    $candidates = @(@(
        [pscustomobject]@{ Edge = 'top';   Dist = [math]::Max(0.0, $pill.Top - $wa.Top);          Order = 0 }
        [pscustomobject]@{ Edge = 'right'; Dist = [math]::Max(0.0, $wa.Right - ($pill.Left + $pw)); Order = 1 }
        [pscustomobject]@{ Edge = 'left';  Dist = [math]::Max(0.0, $pill.Left - $wa.Left);        Order = 2 }
    ) | Where-Object { $_.Dist -le $Threshold } | Sort-Object Dist, Order)
    if ($candidates.Count -gt 0) { return $candidates[0].Edge }
    return 'none'
}

function Set-PillEdgeGlowColor($pill, [string]$HexColor) {
    if (-not $pill -or -not $HexColor) { return }
    $glow = $pill.FindName('PillEdgeGlow')
    if ($glow) { $glow.Background = Convert-HexBrush $HexColor }
    $shadow = $pill.FindName('PillEdgeShadow')
    if ($shadow) {
        try { $shadow.Color = [System.Windows.Media.ColorConverter]::ConvertFromString($HexColor) } catch { }
    }
}

function Set-PillVisualState($pill, [string]$Edge, [bool]$Collapsed, [double]$AnchorCoord = [double]::NaN, $ScreenWorkArea = $null) {
    if (-not $pill) { return }
    if ($Edge -notin @('top', 'left', 'right', 'none')) { $Edge = 'none' }
    $card = $pill.FindName('PillCard')
    $hit  = $pill.FindName('PillEdgeHit')
    $glow = $pill.FindName('PillEdgeGlow')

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
        $card.Visibility = [System.Windows.Visibility]::Collapsed
        $hit.Visibility  = [System.Windows.Visibility]::Visible
        if ($Edge -eq 'top') {
            $hit.Width = 96; $hit.Height = 10
            $glow.Width = 72; $glow.Height = 4.5
            $glow.HorizontalAlignment = 'Center'; $glow.VerticalAlignment = 'Top'
            $glow.Margin = New-Object System.Windows.Thickness(0, 1, 0, 0)
        } elseif ($Edge -eq 'left') {
            $hit.Width = 10; $hit.Height = 56
            $glow.Width = 4.5; $glow.Height = 44
            $glow.HorizontalAlignment = 'Left'; $glow.VerticalAlignment = 'Center'
            $glow.Margin = New-Object System.Windows.Thickness(1, 0, 0, 0)
        } else {
            $hit.Width = 10; $hit.Height = 56
            $glow.Width = 4.5; $glow.Height = 44
            $glow.HorizontalAlignment = 'Right'; $glow.VerticalAlignment = 'Center'
            $glow.Margin = New-Object System.Windows.Thickness(0, 0, 1, 0)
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
            if ($wa.Height -gt 80) { $a = [math]::Max($wa.Top + 36, [math]::Min($wa.Bottom - 36, $a)) }
            $pill.Top = [math]::Max($wa.Top + 4, [math]::Min($wa.Bottom - $hh - 4, $a - $hh / 2.0))
            $pill.Left = if ($Edge -eq 'left') { $wa.Left } else { $wa.Right - $hw }
        }
    } else {
        $hit.Visibility  = [System.Windows.Visibility]::Collapsed
        $card.Visibility = [System.Windows.Visibility]::Visible
        $pill.UpdateLayout()
        $pw = if ($pill.ActualWidth -gt 40) { [double]$pill.ActualWidth } else { 342.0 }
        $ph = if ($pill.ActualHeight -gt 16) { [double]$pill.ActualHeight } else { 57.0 }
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
    $flyout.UpdateLayout()
    $w = if ($flyout.ActualWidth -gt 100) { $flyout.ActualWidth } else { $flyout.Width }
    $h = if ($flyout.ActualHeight -gt 100) { $flyout.ActualHeight } else { 440 }
    if ($pill -and $pill.IsVisible) {
        $sz = Get-PillSize $pill
        $pw = $sz[0]; $ph = $sz[1]
        $wa = Get-WorkAreaForRect $pill.Left $pill.Top $pw $ph $pill
        $fitsRight = ($pill.Left + $pw + 6 + $w) -le ($wa.Right - 10)
        $fitsLeft  = ($pill.Left - $w - 6) -ge ($wa.Left + 10)
        if ($pill.Left -le $wa.Left + 24 -and $fitsRight) {
            $left = $pill.Left + $pw + 6
            $top = $pill.Top
        } elseif (($wa.Right - ($pill.Left + $pw)) -le 24 -and $fitsLeft) {
            $left = $pill.Left - $w - 6
            $top = $pill.Top
        } else {
            $left = $pill.Left + ($pw - $w) / 2.0
            $top = $pill.Top - $h - 4
            if ($top -lt $wa.Top + 10) { $top = $pill.Top + $ph + 4 }
        }
        $flyout.Left = [math]::Max($wa.Left + 10, [math]::Min($wa.Right - $w - 10, $left))
        $flyout.Top  = [math]::Max($wa.Top + 10,  [math]::Min($wa.Bottom - $h - 10, $top))
    } else {
        $wa = Get-DpiWorkAreaForScreen ([System.Windows.Forms.Screen]::PrimaryScreen) $flyout
        $flyout.Left = [math]::Max($wa.Left + 10, $wa.Right - $w - 10)
        $flyout.Top = [math]::Max($wa.Top + 10, $wa.Bottom - $h - 10)
    }
}

function Set-PillMetric($tb, [string]$Text, $Pct, [double]$WarnPct) {
    if (-not $tb) { return }
    $tb.Text = $Text
    if ($null -eq $Pct) {
        $tb.Foreground = Convert-HexBrush '#94A3B8'
        $tb.FontWeight = [System.Windows.FontWeights]::SemiBold
    } elseif ([double]$Pct -le 10.0) {
        $tb.Foreground = Convert-HexBrush '#FB7185'
        $tb.FontWeight = [System.Windows.FontWeights]::Bold
    } elseif ([double]$Pct -le $WarnPct) {
        $tb.Foreground = Convert-HexBrush '#FBBF24'
        $tb.FontWeight = [System.Windows.FontWeights]::Bold
    } else {
        $tb.Foreground = Convert-HexBrush '#F8FAFC'
        $tb.FontWeight = [System.Windows.FontWeights]::SemiBold
    }
}

function Set-PillMiniBar($bar, $Pct, [string]$HexColor) {
    if (-not $bar) { return }
    if ($null -eq $Pct) {
        $bar.Width = 0
        return
    }
    $clamped = [math]::Max(0.0, [math]::Min(100.0, [double]$Pct))
    $w = if ($clamped -le 0.0) { 0.0 } else { [math]::Max(3.0, [math]::Min(34.0, 34.0 * ($clamped / 100.0))) }
    $bar.Width = $w
    $bar.Background = Convert-HexBrush $HexColor
}

function Update-WpfOffline($flyout, $pill) {
    if (-not $flyout) { return }
    $flyout.FindName('GlobalDot').Fill = Convert-HexBrush '#EF4444'
    $flyout.FindName('UpdatedText').Text = '服务离线'
    $flyout.FindName('CxSourceTag').Visibility = [System.Windows.Visibility]::Visible
    $flyout.FindName('CxSourceText').Text = '离线'
    $flyout.FindName('AgSourceTag').Visibility = [System.Windows.Visibility]::Visible
    $flyout.FindName('AgSourceText').Text = '离线'
    $flyout.FindName('DsStatusText').Text = '离线'
    if ($pill) {
        $pill.FindName('PillCxDot').Fill = Convert-HexBrush '#EF4444'
        $pill.FindName('PillAgDot').Fill = Convert-HexBrush '#EF4444'
        $pill.FindName('PillDsDot').Fill = Convert-HexBrush '#EF4444'
        Set-PillMetric ($pill.FindName('PillCx5hVal')) '--' $null 20.0
        Set-PillMetric ($pill.FindName('PillCxWkVal')) '--' $null 20.0
        Set-PillMetric ($pill.FindName('PillAg5hVal')) '--' $null 20.0
        Set-PillMetric ($pill.FindName('PillAgWkVal')) '--' $null 20.0
        Set-PillMiniBar ($pill.FindName('PillCxBar')) $null '#EF4444'
        Set-PillMiniBar ($pill.FindName('PillAgBar')) $null '#EF4444'
        $dsTb = $pill.FindName('PillDsText')
        $dsTb.Text = '离线'
        $dsTb.Foreground = Convert-HexBrush '#FB7185'
        Set-PillEdgeGlowColor $pill '#EF4444'
    }
}

function Update-WpfViews($flyout, $pill, $Status) {
    if (-not $Status) { return }
    $cfg = $Status.config
    $warnPct = if ($null -ne $cfg.codexWarnRemainingPct) { [double]$cfg.codexWarnRemainingPct } else { 20.0 }
    $lowDs = if ($null -ne $cfg.deepseekLowBalance) { [double]$cfg.deepseekLowBalance } else { 10.0 }

    try {
        $updDt = [DateTimeOffset]::Parse($Status.updatedAt).LocalDateTime
        $flyout.FindName('UpdatedText').Text = $updDt.ToString('HH:mm:ss')
    } catch {
        $flyout.FindName('UpdatedText').Text = ''
    }

    $pinBtn = $flyout.FindName('BtnPin')
    if ($script:FlyoutPinned) {
        $pinBtn.Background = Convert-HexBrush '#102A3C'
        $pinBtn.BorderBrush = Convert-HexBrush '#38BDF8'
        $pinBtn.Foreground = Convert-HexBrush '#38BDF8'
    } else {
        $pinBtn.Background = Convert-HexBrush 'Transparent'
        $pinBtn.BorderBrush = Convert-HexBrush 'Transparent'
        $pinBtn.Foreground = Convert-HexBrush '#8892A4'
    }

    # --- 1. CODEX ---
    $cx = $Status.codex
    $cxDotColor = '#34D399'
    $cx5Rem = $null
    $cxWkRem = $null
    $cxMinBar = $null
    if ($cx -and $cx.status -eq 'ok') {
        $cxLive = ($cx.source -eq 'live')
        $cxAnyExpired = (($cx.primary -and $cx.primary.isExpired) -or ($cx.secondary -and $cx.secondary.isExpired))
        $cxTag = $flyout.FindName('CxSourceTag')
        $cxTagText = $flyout.FindName('CxSourceText')
        if ($cxLive) {
            $cxTag.Visibility = [System.Windows.Visibility]::Collapsed
        } elseif ($cxAnyExpired) {
            $cxTag.Visibility = [System.Windows.Visibility]::Visible
            $cxTagText.Text = '本地日志'
            $cxTagText.Foreground = Convert-HexBrush '#FBBF24'
            $cxTag.Background = Convert-HexBrush '#2B2110'
            $cxTag.BorderBrush = Convert-HexBrush '#594119'
        } else {
            $cxTag.Visibility = [System.Windows.Visibility]::Visible
            $cxTagText.Text = '本地日志'
            $cxTagText.Foreground = Convert-HexBrush '#94A3B8'
            $cxTag.Background = Convert-HexBrush '#1A1E29'
            $cxTag.BorderBrush = Convert-HexBrush '#272C3D'
        }
        $flyout.FindName('CxPlanText').Text = if ($cx.planType) { $cx.planType.ToUpper() } else { 'PLUS' }
        $flyout.FindName('CxAge').Text = Format-PastAge $cx.snapshotAt

        $nowMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
        $cxMins = @()
        $windows = @(
            @{ Key = '5h'; Obj = $cx.primary;   Val = 'Cx5hVal'; Unit = 'Cx5hUnit'; Bar = 'Cx5hBar'; Reset = 'Cx5hReset'; Cd = 'Cx5hCd'; Pace = 'Cx5hPace' }
            @{ Key = 'wk'; Obj = $cx.secondary; Val = 'CxWkVal'; Unit = 'CxWkUnit'; Bar = 'CxWkBar'; Reset = 'CxWkReset'; Cd = 'CxWkCd'; Pace = 'CxWkPace' }
        )
        foreach ($w in $windows) {
            $obj = $w.Obj
            if ($null -eq $obj -or $null -eq $obj.remainingPercent) {
                $flyout.FindName($w.Val).Text = '--'
                $flyout.FindName($w.Unit).Text = ''
                Set-ProgressBarWidth ($flyout.FindName($w.Bar)) 0 '#64748B' '#64748B'
                $flyout.FindName($w.Reset).Text = '无数据'
                $flyout.FindName($w.Cd).Text = ''
                Set-PaceBlock ($flyout.FindName($w.Pace)) $null $false
                continue
            }
            $hasReset = Test-ValidTimestamp $obj.resetsAt
            $expired = $hasReset -and ($nowMs -ge [double]$obj.resetsAt)
            $rem = if ($expired) { 100.0 } else { [double]$obj.remainingPercent }
            $cxMins += $rem
            if ($w.Key -eq '5h') { $cx5Rem = $rem } else { $cxWkRem = $rem }
            $pair = Get-SeverityPair $rem $warnPct
            $flyout.FindName($w.Val).Text = ('{0:0}%' -f $rem)
            $flyout.FindName($w.Unit).Text = '剩余'
            Set-ProgressBarWidth ($flyout.FindName($w.Bar)) $rem $pair[0] $pair[1]
            $flyout.FindName($w.Reset).Text = if ($expired) { '已重置 · 待同步' } elseif ($hasReset) { '重置 ' + (Format-ResetStamp $obj.resetsAt) } else { '重置未知' }
            $flyout.FindName($w.Cd).Text = if ($expired -or -not $hasReset) { '' } else { Format-CountdownText $obj.resetsAt }
            Set-PaceBlock ($flyout.FindName($w.Pace)) $(if ($expired) { $null } else { $obj.pacing }) $false
        }
        if ($cxMins.Count -gt 0) {
            $cxMinBar = ($cxMins | Measure-Object -Minimum).Minimum
            $cxDotColor = Get-SeverityHex $cxMinBar $warnPct
        } else {
            $cxDotColor = '#64748B'
        }
    } else {
        $cxDotColor = if ($cx -and $cx.status -eq 'error') { '#EF4444' } else { '#64748B' }
        $flyout.FindName('CxSourceTag').Visibility = [System.Windows.Visibility]::Visible
        $flyout.FindName('CxSourceText').Text = if ($cx -and $cx.status -eq 'error') { '读取失败' } else { '无日志' }
        $flyout.FindName('CxPlanText').Text = 'PLUS'
        $flyout.FindName('CxAge').Text = ''
        $flyout.FindName('Cx5hVal').Text = '--'; $flyout.FindName('Cx5hUnit').Text = ''
        $flyout.FindName('CxWkVal').Text = '--'; $flyout.FindName('CxWkUnit').Text = ''
        Set-ProgressBarWidth ($flyout.FindName('Cx5hBar')) 0 '#64748B' '#64748B'
        Set-ProgressBarWidth ($flyout.FindName('CxWkBar')) 0 '#64748B' '#64748B'
        $flyout.FindName('Cx5hReset').Text = '无数据'; $flyout.FindName('Cx5hCd').Text = ''
        $flyout.FindName('CxWkReset').Text = '无数据'; $flyout.FindName('CxWkCd').Text = ''
        Set-PaceBlock ($flyout.FindName('Cx5hPace')) $null $false
        Set-PaceBlock ($flyout.FindName('CxWkPace')) $null $false
    }
    $pill.FindName('PillCxDot').Fill = Convert-HexBrush $cxDotColor
    Set-PillMetric ($pill.FindName('PillCx5hVal')) $(if ($null -ne $cx5Rem) { '{0:0}%' -f $cx5Rem } else { '--' }) $cx5Rem $warnPct
    Set-PillMetric ($pill.FindName('PillCxWkVal')) $(if ($null -ne $cxWkRem) { '{0:0}%' -f $cxWkRem } else { '--' }) $cxWkRem $warnPct
    $cxBarColor = if ($cxDotColor -eq '#EF4444') { '#FB7185' } elseif ($cxDotColor -eq '#F59E0B') { '#FBBF24' } else { '#34D399' }
    Set-PillMiniBar ($pill.FindName('PillCxBar')) $cxMinBar $cxBarColor

    # --- 2. ANTIGRAVITY ---
    $ag = $Status.antigravity
    $agDotColor = '#38BDF8'
    $ag5Text = '--'; $ag5Rem = $null
    $agWkText = '--'; $agWkRem = $null
    $agMinBar = $null
    if ($ag -and $ag.status -eq 'ok') {
        $fh = $ag.fiveHour
        $wk = $ag.weekly
        $isOfficial = ($fh.quotaSource -eq 'official' -or $wk.quotaSource -eq 'official')
        $agTag = $flyout.FindName('AgSourceTag')
        if ($isOfficial) {
            $agTag.Visibility = [System.Windows.Visibility]::Collapsed
        } else {
            $agTag.Visibility = [System.Windows.Visibility]::Visible
            if ($ag.officialStale) {
                $flyout.FindName('AgSourceText').Text = '官方待刷新'
            } elseif ($fh.quotaSource -eq 'cap') {
                $flyout.FindName('AgSourceText').Text = '参考上限'
            } else {
                $flyout.FindName('AgSourceText').Text = '本地还原'
            }
        }
        $agTier = if ($ag.planTier) { ($ag.planTier -replace '^Google\s+(?:AI\s+)?', '').Trim().ToUpper() } else { '' }
        $flyout.FindName('AgPlanText').Text = if ($agTier) { $agTier } else { 'PRO' }
        $flyout.FindName('AgAge').Text = if (Test-ValidTimestamp $ag.officialSnapshotAt) { Format-PastAge $ag.officialSnapshotAt } else { '' }

        $agMins = @()
        if ($null -ne $fh.remainingPercent) {
            $pair5 = Get-SeverityPair ([double]$fh.remainingPercent) $warnPct
            $ag5Rem = [double]$fh.remainingPercent
            $ag5Text = ('{0:0}%' -f $ag5Rem)
            $agMins += $ag5Rem
            $flyout.FindName('Ag5hVal').Text = ('{0:0}%' -f $ag5Rem)
            $flyout.FindName('Ag5hUnit').Text = '剩余'
            Set-ProgressBarWidth ($flyout.FindName('Ag5hBar')) $ag5Rem $pair5[0] $pair5[1]
            $flyout.FindName('Ag5hReset').Text = if (Test-ValidTimestamp $fh.resetsAt) { '重置 ' + (Format-ResetStamp $fh.resetsAt) } else { '满额待机' }
            $flyout.FindName('Ag5hCd').Text = if (Test-ValidTimestamp $fh.resetsAt) { Format-CountdownText $fh.resetsAt } else { '' }
            Set-PaceBlock ($flyout.FindName('Ag5hPace')) $fh.pacing $true
        } else {
            $ag5Text = Format-CompactTokens ([double]$fh.netTokens)
            $flyout.FindName('Ag5hVal').Text = $ag5Text
            $flyout.FindName('Ag5hUnit').Text = '净Token'
            $nowMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
            $elapsed = if ($fh.isActive -and (Test-ValidTimestamp $fh.windowStart) -and (Test-ValidTimestamp $fh.resetsAt)) { (($nowMs - $fh.windowStart) / ($fh.resetsAt - $fh.windowStart)) * 100.0 } else { 0.0 }
            Set-ProgressBarWidth ($flyout.FindName('Ag5hBar')) $elapsed '#38BDF8' '#818CF8'
            $flyout.FindName('Ag5hReset').Text = if ($fh.isActive -and (Test-ValidTimestamp $fh.resetsAt)) { '推算 ' + (Format-ResetStamp $fh.resetsAt) } else { '已重置' }
            $flyout.FindName('Ag5hCd').Text = if ($fh.isActive -and (Test-ValidTimestamp $fh.resetsAt)) { Format-CountdownText $fh.resetsAt } else { '' }
            Set-PaceBlock ($flyout.FindName('Ag5hPace')) $null $false
        }

        if ($null -ne $wk.remainingPercent) {
            $pairW = Get-SeverityPair ([double]$wk.remainingPercent) $warnPct
            $agWkRem = [double]$wk.remainingPercent
            $agWkText = ('{0:0}%' -f $agWkRem)
            $agMins += $agWkRem
            $flyout.FindName('AgWkVal').Text = ('{0:0}%' -f $agWkRem)
            $flyout.FindName('AgWkUnit').Text = '剩余'
            Set-ProgressBarWidth ($flyout.FindName('AgWkBar')) $agWkRem $pairW[0] $pairW[1]
            $flyout.FindName('AgWkReset').Text = if (Test-ValidTimestamp $wk.resetsAt) { '重置 ' + (Format-ResetStamp $wk.resetsAt) } else { '自然周' }
            $flyout.FindName('AgWkCd').Text = if (Test-ValidTimestamp $wk.resetsAt) { Format-CountdownText $wk.resetsAt } else { '' }
            Set-PaceBlock ($flyout.FindName('AgWkPace')) $wk.pacing $true
        } else {
            $agWkText = Format-CompactTokens ([double]$wk.netTokens)
            $flyout.FindName('AgWkVal').Text = $agWkText
            $flyout.FindName('AgWkUnit').Text = '净Token'
            $nowMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
            $elapsedW = if ((Test-ValidTimestamp $wk.windowStart) -and (Test-ValidTimestamp $wk.resetsAt)) { (($nowMs - $wk.windowStart) / ($wk.resetsAt - $wk.windowStart)) * 100.0 } else { 0.0 }
            Set-ProgressBarWidth ($flyout.FindName('AgWkBar')) $elapsedW '#38BDF8' '#818CF8'
            $flyout.FindName('AgWkReset').Text = '周一 ' + (Format-ResetStamp $wk.resetsAt)
            $flyout.FindName('AgWkCd').Text = Format-CountdownText $wk.resetsAt
            Set-PaceBlock ($flyout.FindName('AgWkPace')) $null $false
        }

        $footParts = @()
        $footTipParts = @()
        if ($ag.thirdParty -and $ag.thirdParty.fiveHour -and $null -ne $ag.thirdParty.fiveHour.remainingPercent -and -not $ag.thirdParty.fiveHour.isExpired) {
            $footParts += ('3P 5h {0:0}%' -f [double]$ag.thirdParty.fiveHour.remainingPercent)
        }
        if ($ag.thirdParty -and $ag.thirdParty.weekly -and $null -ne $ag.thirdParty.weekly.remainingPercent -and -not $ag.thirdParty.weekly.isExpired) {
            $tp = $ag.thirdParty.weekly
            $footParts += ('3P周 {0:0}%' -f [double]$tp.remainingPercent)
            if (Test-ValidTimestamp $tp.resetsAt) { $footTipParts += ('3P周重置: ' + (Format-ResetStamp $tp.resetsAt)) }
        }
        if ($ag.last1h -and [double]$ag.last1h.netTokens -gt 0) {
            $footParts += ('近1h ' + (Format-CompactTokens ([double]$ag.last1h.netTokens)))
        }
        $footParts += ("$($ag.machines.Count)设备 5h:" + (Format-CompactTokens ([double]$fh.netTokens)) + "/周:" + (Format-CompactTokens ([double]$wk.netTokens)))
        if ($ag.archiveError) { $footParts += '跨设备暂不可读' }
        $footEl = $flyout.FindName('AgFootLine')
        $footEl.Text = ($footParts -join ' · ')
        $footEl.ToolTip = if ($footTipParts.Count -gt 0) { ($footTipParts -join ' · ') + "`n" + $footEl.Text } else { $footEl.Text }

        if ($agMins.Count -gt 0) {
            $agMinBar = ($agMins | Measure-Object -Minimum).Minimum
            $agDotColor = Get-SeverityHex $agMinBar $warnPct
        }
    } else {
        $agDotColor = if ($ag -and $ag.status -eq 'error') { '#EF4444' } else { '#64748B' }
        $flyout.FindName('AgSourceTag').Visibility = [System.Windows.Visibility]::Visible
        $flyout.FindName('AgSourceText').Text = if ($ag -and $ag.status -eq 'error') { '读取失败' } else { '无数据' }
        $flyout.FindName('AgPlanText').Text = 'PRO'
        $flyout.FindName('Ag5hVal').Text = '--'; $flyout.FindName('Ag5hUnit').Text = ''
        $flyout.FindName('AgWkVal').Text = '--'; $flyout.FindName('AgWkUnit').Text = ''
        Set-ProgressBarWidth ($flyout.FindName('Ag5hBar')) 0 '#64748B' '#64748B'
        Set-ProgressBarWidth ($flyout.FindName('AgWkBar')) 0 '#64748B' '#64748B'
        Set-PaceBlock ($flyout.FindName('Ag5hPace')) $null $false
        Set-PaceBlock ($flyout.FindName('AgWkPace')) $null $false
        $flyout.FindName('AgFootLine').Text = if ($ag.error) { $ag.error } else { '暂无记录' }
    }
    $pill.FindName('PillAgDot').Fill = Convert-HexBrush $agDotColor
    Set-PillMetric ($pill.FindName('PillAg5hVal')) $ag5Text $ag5Rem $warnPct
    Set-PillMetric ($pill.FindName('PillAgWkVal')) $agWkText $agWkRem $warnPct
    $agBarColor = if ($agDotColor -eq '#EF4444') { '#FB7185' } elseif ($agDotColor -eq '#F59E0B') { '#FBBF24' } else { '#34D399' }
    Set-PillMiniBar ($pill.FindName('PillAgBar')) $agMinBar $agBarColor

    # --- 3. DEEPSEEK ---
    $ds = $Status.deepseek
    $dsDotColor = '#A78BFA'
    $pillDsDotColor = '#A78BFA'
    $pillDsText = '--'
    $pillDsFg = '#94A3B8'
    $keyTagMap = @{ 'user_env' = '系统变量'; 'env' = '环境变量'; 'config' = '本机配置'; 'deepseek_config' = 'DS配置'; 'none' = '' }
    $flyout.FindName('DsKeySourceText').Text = if ($ds.keySource -and $keyTagMap[$ds.keySource]) { $keyTagMap[$ds.keySource] } else { '' }

    if ($ds -and $ds.status -eq 'ok' -and $ds.balances -and $ds.balances.Count -gt 0) {
        $b = $ds.balances | Where-Object { $_.currency -eq 'CNY' } | Select-Object -First 1
        if (-not $b) { $b = $ds.balances[0] }
        $sym = if ($b.currency -eq 'USD') { '$' } else { '¥' }
        $tot = [double]$b.totalBalance
        $flyout.FindName('DsCurrencyText').Text = $b.currency
        $flyout.FindName('DsBalanceVal').Text = ($sym + ('{0:0.00}' -f $tot))
        $flyout.FindName('DsSubText').Text = ("充值 $sym{0:0.00}  ·  赠送 $sym{1:0.00}" -f [double]$b.toppedUpBalance, [double]$b.grantedBalance)
        $isLow = (-not $ds.isAvailable) -or ($tot -le $lowDs)
        $dsDotColor = if ($isLow) { '#EF4444' } else { '#34D399' }
        $pillDsDotColor = if ($isLow) { '#EF4444' } else { '#A78BFA' }
        $flyout.FindName('DsStatusText').Text = if (-not $ds.isAvailable) { '余额不足' } elseif ($isLow) { '偏低' } else { '可用' }
        $flyout.FindName('DsStatusText').Foreground = Convert-HexBrush $(if ($isLow) { '#FB7185' } else { '#34D399' })
        $flyout.FindName('DsStatusTag').Background = Convert-HexBrush $(if ($isLow) { '#31151B' } else { '#102921' })
        $flyout.FindName('DsStatusTag').BorderBrush = Convert-HexBrush $(if ($isLow) { '#6B1D2B' } else { '#1A493A' })
        $pillDsText = ("$sym{0:0.00}" -f $tot)
        $pillDsFg = if ($isLow) { '#FB7185' } else { '#F8FAFC' }
    } elseif ($ds -and $ds.status -eq 'unconfigured') {
        $dsDotColor = '#64748B'
        $pillDsDotColor = '#64748B'
        $flyout.FindName('DsStatusText').Text = '未配置'
        $flyout.FindName('DsBalanceVal').Text = '未配置 Key'
        $flyout.FindName('DsSubText').Text = '点右上角设置填入或配置环境变量'
        $pillDsText = '未配'
        $pillDsFg = '#94A3B8'
    } else {
        $dsDotColor = '#EF4444'
        $pillDsDotColor = '#EF4444'
        $flyout.FindName('DsStatusText').Text = '异常'
        $flyout.FindName('DsBalanceVal').Text = '--'
        $flyout.FindName('DsSubText').Text = if ($ds.error) { $ds.error } else { '请求失败' }
        $pillDsText = '异常'
        $pillDsFg = '#FB7185'
    }
    $pill.FindName('PillDsDot').Fill = Convert-HexBrush $pillDsDotColor
    $pillDsTb = $pill.FindName('PillDsText')
    $pillDsTb.Text = $pillDsText
    $pillDsTb.Foreground = Convert-HexBrush $pillDsFg

    $gColor = '#34D399'
    if ($cxDotColor -eq '#EF4444' -or $agDotColor -eq '#EF4444' -or $dsDotColor -eq '#EF4444') { $gColor = '#EF4444' }
    elseif ($cxDotColor -eq '#F59E0B' -or $agDotColor -eq '#F59E0B' -or $dsDotColor -eq '#F59E0B') { $gColor = '#F59E0B' }
    $flyout.FindName('GlobalDot').Fill = Convert-HexBrush $gColor
    Set-PillEdgeGlowColor $pill $gColor
}

function Update-WpfCountdowns($flyout, $Status) {
    if (-not $flyout -or -not $flyout.IsVisible -or -not $Status) { return }
    $nowMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $refreshWin = {
        param([string]$cdName, [string]$paceName, $win, [bool]$showCap)
        if (-not $win) { return }
        $hasReset = Test-ValidTimestamp $win.resetsAt
        $expired = $hasReset -and ($nowMs -ge [double]$win.resetsAt)
        if ($hasReset) {
            $flyout.FindName($cdName).Text = if ($expired) { '' } else { Format-CountdownText $win.resetsAt }
        }
        Set-PaceBlock ($flyout.FindName($paceName)) $(if ($expired) { $null } else { $win.pacing }) $showCap
    }
    if ($Status.codex -and $Status.codex.status -eq 'ok') {
        . $refreshWin 'Cx5hCd' 'Cx5hPace' $Status.codex.primary $false
        . $refreshWin 'CxWkCd' 'CxWkPace' $Status.codex.secondary $false
    }
    if ($Status.antigravity -and $Status.antigravity.status -eq 'ok') {
        . $refreshWin 'Ag5hCd' 'Ag5hPace' $Status.antigravity.fiveHour $true
        . $refreshWin 'AgWkCd' 'AgWkPace' $Status.antigravity.weekly $true
    }
}
