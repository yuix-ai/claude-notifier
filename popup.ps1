# Claude Notifier - the popup window (WPF). Launched detached by notify.ps1.
# Phone-style card that slides in at the screen corner, plays a sound,
# stacks with other popups, and focuses the Claude window when clicked.
param([Parameter(Mandatory = $true)][string]$Payload)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
trap {
    Add-Content -Path (Join-Path $root 'notifier.log') -Encoding UTF8 -Value ("{0}  POPUP ERROR line {1}: {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $_.InvocationInfo.ScriptLineNumber, $_.Exception.Message)
    break
}
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

. (Join-Path $root 'common.ps1')
$cfg = Get-NotifierConfig $root
$txt = Get-NotifierText $root $cfg
$p = Get-Content $Payload -Raw -Encoding UTF8 | ConvertFrom-Json
Remove-Item $Payload -Force -ErrorAction SilentlyContinue
$type = [string]$p.type
$tcfg = $cfg.$type

# ---------- theme ----------
$themeFile = Join-Path $root ("themes\{0}.json" -f $cfg.theme)
if (-not (Test-Path $themeFile)) { $themeFile = Join-Path $root 'themes\yui-gold.json' }
$th = Get-Content $themeFile -Raw -Encoding UTF8 | ConvertFrom-Json
$tt = $th.$type    # per-type accent / label / icon

function Get-Opt($obj, [string]$name, $default) { if ($obj -and $null -ne $obj.$name -and "$($obj.$name)" -ne '') { $obj.$name } else { $default } }
$bc = New-Object System.Windows.Media.BrushConverter
function New-Brush([string]$hex) { $bc.ConvertFromString($hex) }

$width = [double](Get-Opt $th 'width' 380)
$radius = [double](Get-Opt $th 'cornerRadius' 16)
$accent = [string](Get-Opt $tt 'accent' '#FFD700')
$font = [string](Get-Opt $th 'fontFamily' 'Segoe UI')
$titleFont = [string](Get-Opt $th 'titleFontFamily' $font)

# ---------- stacking slot (released automatically when this process exits) ----------
$slotDir = Join-Path $env:TEMP 'claude-notifier\slots'
New-Item -ItemType Directory -Force -Path $slotDir | Out-Null
$slot = 0; $slotHandle = $null
for ($i = 0; $i -lt 8; $i++) {
    try {
        $slotHandle = New-Object System.IO.FileStream((Join-Path $slotDir "slot$i"), 'OpenOrCreate', 'ReadWrite', 'None', 4096, 'DeleteOnClose')
        $slot = $i; break
    } catch { $slotHandle = $null }
}

# ---------- window ----------
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" ShowActivated="False" ResizeMode="NoResize"
        SizeToContent="Height" Cursor="Hand">
  <Grid Margin="14">
    <Border x:Name="Card" ClipToBounds="False">
      <Border.Effect><DropShadowEffect x:Name="Shadow" BlurRadius="22" ShadowDepth="4" Direction="270" Opacity="0.45"/></Border.Effect>
      <Grid>
        <Grid.RowDefinitions><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/>
        </Grid.ColumnDefinitions>
        <Border x:Name="Strip" Grid.RowSpan="2" Width="5"/>
        <Grid x:Name="IconBox" Grid.Column="1" Margin="18,18,14,0" VerticalAlignment="Top">
          <Ellipse x:Name="IconBg" Width="38" Height="38"/>
          <Image x:Name="IconImg" Width="38" Height="38" Visibility="Collapsed"/>
          <TextBlock x:Name="IconTxt" HorizontalAlignment="Center" VerticalAlignment="Center" FontSize="17" FontWeight="SemiBold"/>
        </Grid>
        <StackPanel x:Name="TextCol" Grid.Column="2" Margin="0,16,4,16">
          <DockPanel LastChildFill="True">
            <TextBlock x:Name="Time" DockPanel.Dock="Right" FontSize="11" Margin="8,0,0,0"/>
            <TextBlock x:Name="Label" FontSize="10.5" FontWeight="SemiBold" TextTrimming="CharacterEllipsis"/>
          </DockPanel>
          <TextBlock x:Name="Title" FontSize="15" FontWeight="SemiBold" Margin="0,4,0,2" TextTrimming="CharacterEllipsis"/>
          <TextBlock x:Name="Body" FontSize="12.5" TextWrapping="Wrap" MaxHeight="54" TextTrimming="CharacterEllipsis"/>
          <UniformGrid x:Name="Actions" Rows="1" HorizontalAlignment="Left" Margin="0,12,0,0"/>
        </StackPanel>
        <Grid x:Name="CloseBtn" Grid.Column="3" Width="26" Height="26" Margin="0,12,12,0" VerticalAlignment="Top" Cursor="Hand" Background="#01000000" ToolTip="Close">
          <Path x:Name="CloseIcon" Data="M0,0 L9,9 M9,0 L0,9" StrokeThickness="1.4" HorizontalAlignment="Center" VerticalAlignment="Center" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>
        </Grid>
        <Border x:Name="BarTrack" Grid.Row="1" Grid.Column="1" Grid.ColumnSpan="3" Height="3" Margin="14,0,14,10" CornerRadius="1.5">
          <Border x:Name="Bar" HorizontalAlignment="Stretch" CornerRadius="1.5" RenderTransformOrigin="0,0.5">
            <Border.RenderTransform><ScaleTransform x:Name="BarScale" ScaleX="1"/></Border.RenderTransform>
          </Border>
        </Border>
      </Grid>
    </Border>
  </Grid>
</Window>
'@
$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$n = @{}
foreach ($name in 'Card', 'Shadow', 'Strip', 'IconBg', 'IconImg', 'IconTxt', 'Time', 'Label', 'Title', 'Body', 'Actions', 'CloseBtn', 'CloseIcon', 'TextCol', 'BarTrack', 'Bar', 'BarScale') { $n[$name] = $win.FindName($name) }

$win.Width = $width + 28
$n.Card.CornerRadius = New-Object System.Windows.CornerRadius($radius)
$n.Card.Background = New-Brush (Get-Opt $th 'background' '#F0141414')
$n.Card.BorderBrush = New-Brush (Get-Opt $th 'borderColor' '#33FFFFFF')
$n.Card.BorderThickness = New-Object System.Windows.Thickness([double](Get-Opt $th 'borderThickness' 1))
$n.Shadow.Opacity = [double](Get-Opt $th 'shadowOpacity' 0.45)
$n.Strip.Background = New-Brush $accent
$n.Strip.CornerRadius = New-Object System.Windows.CornerRadius($radius, 0, 0, $radius)
if ((Get-Opt $th 'showStrip' $true) -eq $false) { $n.Strip.Width = 0 }

$n.IconBg.Fill = New-Brush (Get-Opt $tt 'iconBackground' $accent)
# Neon options: border takes the accent colour, icon and title get a soft glow.
if ((Get-Opt $th 'borderFromAccent' $false) -eq $true) {
    $bcol = [System.Windows.Media.ColorConverter]::ConvertFromString($accent)
    $bcol.A = [byte](Get-Opt $th 'borderAccentAlpha' 170)
    $n.Card.BorderBrush = New-Object System.Windows.Media.SolidColorBrush($bcol)
}
if ((Get-Opt $th 'glow' $false) -eq $true) {
    $gcol = [System.Windows.Media.ColorConverter]::ConvertFromString($accent)
    foreach ($el in @($n.IconBg, $n.Label)) {
        $fx = New-Object System.Windows.Media.Effects.DropShadowEffect
        $fx.Color = $gcol; $fx.ShadowDepth = 0; $fx.BlurRadius = [double](Get-Opt $th 'glowRadius' 16); $fx.Opacity = 0.9
        $el.Effect = $fx
    }
}
$n.IconTxt.Foreground = New-Brush (Get-Opt $tt 'iconColor' '#111111')
$n.IconTxt.Text = [string](Get-Opt $tt 'icon' '!')
$iconImage = [string](Get-Opt $tt 'iconImage' '')
if ($iconImage) {
    $ip = if ([IO.Path]::IsPathRooted($iconImage)) { $iconImage } else { Join-Path $root "icons\$iconImage" }
    if (Test-Path $ip) {
        $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
        $bmp.BeginInit(); $bmp.UriSource = New-Object Uri($ip); $bmp.CacheOption = 'OnLoad'; $bmp.EndInit()
        $n.IconImg.Source = $bmp; $n.IconImg.Visibility = 'Visible'; $n.IconTxt.Visibility = 'Collapsed'
        $n.IconImg.Clip = New-Object System.Windows.Media.EllipseGeometry((New-Object System.Windows.Point(21, 21)), 21, 21)
    }
}

$ff = New-Object System.Windows.Media.FontFamily($font)
foreach ($k in 'Time', 'Label', 'Body') { $n[$k].FontFamily = $ff }
$n.Title.FontFamily = New-Object System.Windows.Media.FontFamily($titleFont)
$n.Label.Foreground = New-Brush $accent
$n.Title.Foreground = New-Brush (Get-Opt $th 'titleColor' '#FFFFFF')
$n.Body.Foreground = New-Brush (Get-Opt $th 'textColor' '#D0D0D0')
$n.Time.Foreground = New-Brush (Get-Opt $th 'subtleColor' '#8A8A8A')
$n.CloseIcon.Stroke = New-Brush (Get-Opt $th 'subtleColor' '#8A8A8A')
$n.BarTrack.Background = New-Brush (Get-Opt $th 'barTrackColor' '#22FFFFFF')
$n.Bar.Background = New-Brush $accent

# ---------- glass mode: real blur of whatever is behind the card (Windows acrylic) ----------
$glass = ((Get-Opt $th 'blurBehind' $false) -eq $true)
if ($glass) {
    Add-Type -Namespace CN -Name Glass -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)] public struct AccentPolicy { public int AccentState; public int AccentFlags; public uint GradientColor; public int AnimationId; }
[StructLayout(LayoutKind.Sequential)] public struct WinCompAttrData { public int Attribute; public System.IntPtr Data; public int SizeOfData; }
[DllImport("user32.dll")] public static extern int SetWindowCompositionAttribute(System.IntPtr hwnd, ref WinCompAttrData data);
[DllImport("gdi32.dll")] public static extern System.IntPtr CreateRoundRectRgn(int x1, int y1, int x2, int y2, int cx, int cy);
[DllImport("user32.dll")] public static extern int SetWindowRgn(System.IntPtr hWnd, System.IntPtr hRgn, bool redraw);
[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(System.IntPtr hwnd, int attr, ref int val, int size);
public static void Enable(System.IntPtr hwnd, int state, uint abgr) {
    AccentPolicy a = new AccentPolicy(); a.AccentState = state; a.AccentFlags = 2; a.GradientColor = abgr;
    int size = Marshal.SizeOf(a); System.IntPtr p = Marshal.AllocHGlobal(size); Marshal.StructureToPtr(a, p, false);
    WinCompAttrData d = new WinCompAttrData(); d.Attribute = 19; d.Data = p; d.SizeOfData = size;
    SetWindowCompositionAttribute(hwnd, ref d); Marshal.FreeHGlobal(p);
}
'@ -ErrorAction SilentlyContinue
    # Card must fill the window exactly so the blur lines up with the rounded corners.
    $win.Content.Margin = New-Object System.Windows.Thickness(0)
    $n.Card.Effect = $null
    $win.Width = $width
}
function Set-GlassRegion {
    if (-not $glass) { return }
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    $src = [System.Windows.PresentationSource]::FromVisual($win)
    $sx = $src.CompositionTarget.TransformToDevice.M11; $sy = $src.CompositionTarget.TransformToDevice.M22
    $w = [int][Math]::Ceiling($win.ActualWidth * $sx) + 1; $h = [int][Math]::Ceiling($win.ActualHeight * $sy) + 1
    $d = [int]($radius * 2 * $sx)
    [void][CN.Glass]::SetWindowRgn($hwnd, [CN.Glass]::CreateRoundRectRgn(0, 0, $w, $h, $d, $d), $true)
    # tint "#AARRGGBB" -> ABGR uint for the accent
    $tint = [string](Get-Opt $th 'blurTint' '#30101018')
    $c = [System.Windows.Media.ColorConverter]::ConvertFromString($tint)
    $abgr = ([uint32]$c.A -shl 24) -bor ([uint32]$c.B -shl 16) -bor ([uint32]$c.G -shl 8) -bor [uint32]$c.R
    [CN.Glass]::Enable($hwnd, [int](Get-Opt $th 'accentState' 4), [uint32]$abgr)
    $round = 2; [void][CN.Glass]::DwmSetWindowAttribute($hwnd, 33, [ref]$round, 4)   # Windows 11: round corners
}

$labelText = if ($p.label) { [string]$p.label } else { [string](Get-Opt $tt 'label' $type.ToUpper()) }
if ($txt.close) { $n.CloseBtn.ToolTip = [string]$txt.close }
$n.Label.Text = ("{0}   {1}   {2}" -f $labelText, [char]0x00B7, $p.project)
$n.Time.Text = [string]$p.time
$n.Title.Text = [string]$p.title
$n.Body.Text = [string]$p.body
$n.Card.ToolTip = [string]$p.body

# Fixed card size: every popup (input or done) gets the same shape; body stays on one line.
$cardHeight = [double](Get-Opt $th 'cardHeight' 0)
if ($cardHeight -gt 0) {
    $n.Card.Height = $cardHeight
    $n.Body.TextWrapping = 'NoWrap'
    $n.Body.MaxHeight = [double]::PositiveInfinity
}

# ---------- sound ----------
function Resolve-Sound([string]$type) {
    $s = [string](Get-Opt $cfg.$type 'sound' 'auto')
    if ($s -eq 'none') { return $null }
    $dir = Join-Path $root "sounds\$type"
    if ($s -ne 'auto') {
        $f = if ([IO.Path]::IsPathRooted($s)) { $s } else { Join-Path $dir $s }
        if (Test-Path $f) { return $f }
    }
    $f = Get-ChildItem -Path $dir -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -match '^\.(wav|mp3|m4a|wma|aac)$' } | Sort-Object Name | Select-Object -First 1
    if ($f) { return $f.FullName }
    $fallback = [string](Get-Opt $cfg.$type 'fallbackSound' '')
    if ($fallback -and (Test-Path $fallback)) { return $fallback }
    return $null
}
$player = $null
$soundPath = Resolve-Sound $type
if ($soundPath) {
    $player = New-Object System.Windows.Media.MediaPlayer
    $player.Open((New-Object Uri($soundPath)))
    $player.Volume = [double](Get-Opt $cfg 'volume' 0.8)
}
function Play-Sound { if ($player) { $player.Stop(); $player.Position = [TimeSpan]::Zero; $player.Play() } }

# ---------- position + animation ----------
$wa = [System.Windows.SystemParameters]::WorkArea
$pos = [string](Get-Opt $th 'position' 'bottom-right')
$slotHeight = [double](Get-Opt $th 'slotHeight' 128)
$script:finalLeft = 0
$script:closing = $false
$ease = New-Object System.Windows.Media.Animation.CubicEase
$ease.EasingMode = 'EaseOut'

function Start-Anim($target, $prop, [double]$from, [double]$to, [int]$ms, $done) {
    $a = New-Object System.Windows.Media.Animation.DoubleAnimation($from, $to, (New-Object System.Windows.Duration([TimeSpan]::FromMilliseconds($ms))))
    $a.EasingFunction = $ease
    if ($done) { $a.add_Completed($done) }
    $target.BeginAnimation($prop, $a)
}

# Slide direction: "top" = drops down from the top edge like a phone banner, "right" = slides in from the side.
$slideFrom = [string](Get-Opt $th 'slideFrom' $(if ($pos -eq 'top-center') { 'top' } else { 'right' }))
$script:axisProp = if ($slideFrom -eq 'top') { [System.Windows.Window]::TopProperty } else { [System.Windows.Window]::LeftProperty }
$script:offValue = 0; $script:finalValue = 0
$bounce = New-Object System.Windows.Media.Animation.BackEase
$bounce.EasingMode = 'EaseOut'; $bounce.Amplitude = 0.35

function Write-PopupLog([string]$m) {
    if ($cfg.debug) { Add-Content -Path (Join-Path $root 'notifier.log') -Encoding UTF8 -Value ("{0}  popup[{1}] {2}" -f (Get-Date -Format 'HH:mm:ss.fff'), $PID, $m) }
}
$win.Dispatcher.add_UnhandledException({
    param($s, $e)
    Add-Content -Path (Join-Path $root 'notifier.log') -Encoding UTF8 -Value ("{0}  POPUP UI ERROR: {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $e.Exception.Message)
    $e.Handled = $true
})

function Close-Popup {
    Write-PopupLog ("close requested from line {0}" -f (Get-PSCallStack)[1].ScriptLineNumber)
    if ($script:closing) { return }
    $script:closing = $true
    if ($script:repeatTimer) { $script:repeatTimer.Stop() }
    if ($script:hideTimer) { $script:hideTimer.Stop() }
    $cur = if ($slideFrom -eq 'top') { $win.Top } else { $win.Left }
    Start-Anim $win ([System.Windows.Window]::OpacityProperty) $win.Opacity 0 240 $null
    Start-Anim $win $script:axisProp $cur $script:offValue 280 { $win.Close() }
}

$win.Opacity = 0
$win.Left = $wa.Right + 10
$win.Top = $wa.Top - 400
$win.add_Loaded({
    try { Set-GlassRegion } catch {}
    $h = $win.ActualHeight
    $edgeGap = if ($glass) { 16 } else { 4 }
    if ($cardHeight -gt 0) { $slotHeight = $cardHeight + [double](Get-Opt $th 'stackGap' 10) }
    switch ($pos) {
        'top-center' { $left = $wa.Left + ($wa.Width - $win.ActualWidth) / 2; $top = $wa.Top + $edgeGap + 4 + $slot * $slotHeight }
        'top-right'  { $left = $wa.Right - $win.ActualWidth - $edgeGap + 4; $top = $wa.Top + $edgeGap + 4 + $slot * $slotHeight }
        default      { $left = $wa.Right - $win.ActualWidth - $edgeGap + 4; $top = $wa.Bottom - $h - $edgeGap + 4 - $slot * $slotHeight }
    }
    $script:finalLeft = $left
    if ($slideFrom -eq 'top') {
        $win.Left = $left
        $script:offValue = $wa.Top - $h - 10; $script:finalValue = $top
    } else {
        $win.Top = $top
        $script:offValue = $wa.Right + 10; $script:finalValue = $left
    }
    $a = New-Object System.Windows.Media.Animation.DoubleAnimation($script:offValue, $script:finalValue, (New-Object System.Windows.Duration([TimeSpan]::FromMilliseconds(480))))
    $a.EasingFunction = $bounce
    $win.BeginAnimation($script:axisProp, $a)
    Start-Anim $win ([System.Windows.Window]::OpacityProperty) 0 1 300 $null
    Play-Sound

    $autoHide = [double](Get-Opt $tcfg 'autoHideSeconds' 0)
    if ($autoHide -gt 0) {
        $bar = New-Object System.Windows.Media.Animation.DoubleAnimation(1, 0, (New-Object System.Windows.Duration([TimeSpan]::FromSeconds($autoHide))))
        $n.BarScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $bar)
        $script:hideTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:hideTimer.Interval = [TimeSpan]::FromSeconds($autoHide)
        $script:hideTimer.add_Tick({ Close-Popup })
        $script:hideTimer.Start()
    } else {
        $n.BarTrack.Visibility = 'Collapsed'
    }

    # "Needs input" keeps nagging: repeat sound + pulse until Yui clicks it.
    $repeat = [double](Get-Opt $tcfg 'repeatSeconds' 0)
    $maxRepeats = [int](Get-Opt $tcfg 'maxRepeats' 0)
    if ($repeat -gt 0 -and $maxRepeats -gt 0) {
        $script:repeats = 0
        $script:repeatTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:repeatTimer.Interval = [TimeSpan]::FromSeconds($repeat)
        $script:repeatTimer.add_Tick({
            $script:repeats++
            Play-Sound
            $nudge = if ($slideFrom -eq 'top') { 14 } else { -18 }
            $b = New-Object System.Windows.Media.Animation.DoubleAnimation(($script:finalValue + $nudge), $script:finalValue, (New-Object System.Windows.Duration([TimeSpan]::FromMilliseconds(450))))
            $b.EasingFunction = $bounce
            $win.BeginAnimation($script:axisProp, $b)
            if ($script:repeats -ge $maxRepeats) { $script:repeatTimer.Stop() }
        })
        $script:repeatTimer.Start()
    }
    if ((Get-Opt $tcfg 'pulse' $false) -eq $true) {
        $pulse = New-Object System.Windows.Media.Animation.DoubleAnimation(1, 0.25, (New-Object System.Windows.Duration([TimeSpan]::FromMilliseconds(700))))
        $pulse.AutoReverse = $true
        $pulse.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
        $n.Strip.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $pulse)
    }
})

# ---------- interaction ----------
function Focus-Claude {
    Add-Type -Namespace CN -Name Win -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetForegroundWindow(System.IntPtr h); [DllImport("user32.dll")] public static extern bool ShowWindowAsync(System.IntPtr h, int c); [DllImport("user32.dll")] public static extern bool IsIconic(System.IntPtr h);' -ErrorAction SilentlyContinue
    $names = @($cfg.focusProcessNames)
    $proc = Get-Process -Name $names -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
    if ($proc) {
        $h = $proc.MainWindowHandle
        if ([CN.Win]::IsIconic($h)) { [void][CN.Win]::ShowWindowAsync($h, 9) }
        [void][CN.Win]::SetForegroundWindow($h)
    }
}
# Open the exact Claude desktop session that fired this popup.
# The desktop app keeps one JSON per session that maps the CLI session id (what the hook gets)
# to its own local_<id>, which the claude://claude.ai/epitaxy/<id> link opens.
function Open-Session {
    $sid = [string]$p.session
    $local = $null
    if ($sid -and $sid -ne 'manual') {
        $base = Join-Path $env:APPDATA 'Claude\claude-code-sessions'
        $files = Get-ChildItem $base -Recurse -Filter 'local_*.json' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending
        foreach ($f in $files) {
            if (Select-String -LiteralPath $f.FullName -SimpleMatch $sid -Quiet) { $local = $f.BaseName; break }
        }
    }
    Write-PopupLog "open-session cli=$sid local=$local"
    if ($local) {
        Start-Process "claude://claude.ai/epitaxy/$local"
        Start-Sleep -Milliseconds 400
    }
    Focus-Claude
}
function Open-Folder {
    $dir = [string]$p.cwd
    if ($dir -and (Test-Path -LiteralPath $dir)) { Start-Process explorer.exe -ArgumentList "`"$dir`"" }
}
function Invoke-PopupAction([string]$action) {
    switch ($action) {
        'open-session' { try { Open-Session } catch { Write-PopupLog "open-session failed: $($_.Exception.Message)" } }
        'focus-claude' { try { Focus-Claude } catch {} }
        'open-folder'  { try { Open-Folder } catch {} }
        default { }
    }
    if ($action -ne 'none') { Close-Popup }
}

# Action buttons (phone-style). Configured per type in config.json -> buttons.
$btnList = @($tcfg.buttons)
if ($btnList.Count -eq 0 -or -not $btnList[0]) { $n.Actions.Visibility = 'Collapsed' }
$bi = 0
foreach ($btn in $btnList) {
    if (-not $btn) { continue }
    $primary = ($bi -eq 0)
    $b = New-Object System.Windows.Controls.Border
    $b.CornerRadius = New-Object System.Windows.CornerRadius([double](Get-Opt $th 'buttonRadius' 14))
    $b.Width = [double](Get-Opt $th 'buttonWidth' 108)
    $b.Height = [double](Get-Opt $th 'buttonHeight' 28)
    $b.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
    $b.Cursor = [System.Windows.Input.Cursors]::Hand
    $b.BorderThickness = New-Object System.Windows.Thickness(1)
    $tb = New-Object System.Windows.Controls.TextBlock
    $tb.Text = if ($btn.text -and $txt.buttons.($btn.text)) { [string]$txt.buttons.($btn.text) } else { [string]$btn.label }; $tb.FontSize = 12; $tb.FontWeight = 'SemiBold'; $tb.FontFamily = $ff
    $tb.HorizontalAlignment = 'Center'; $tb.VerticalAlignment = 'Center'
    if ($primary) {
        $b.Background = New-Brush $accent
        $b.BorderBrush = New-Brush $accent
        $tb.Foreground = New-Brush (Get-Opt $tt 'buttonTextColor' (Get-Opt $tt 'iconColor' '#111111'))
    } else {
        $b.Background = New-Brush (Get-Opt $th 'secondaryButtonBackground' '#14FFFFFF')
        $b.BorderBrush = New-Brush (Get-Opt $th 'secondaryButtonBorder' '#33FFFFFF')
        $tb.Foreground = New-Brush (Get-Opt $th 'titleColor' '#FFFFFF')
    }
    $b.Child = $tb
    $b.Tag = [string]$btn.action
    $b.add_MouseEnter({ param($s, $e) $s.Opacity = 0.8 })
    $b.add_MouseLeave({ param($s, $e) $s.Opacity = 1 })
    $b.add_MouseLeftButtonUp({ param($s, $e) $e.Handled = $true; Invoke-PopupAction ([string]$s.Tag) })
    [void]$n.Actions.Children.Add($b)
    $bi++
}

$n.CloseBtn.add_MouseLeftButtonUp({ param($s, $e) $e.Handled = $true; Close-Popup })
$n.Card.add_MouseLeftButtonUp({ Invoke-PopupAction ([string](Get-Opt $cfg 'cardClick' 'none')) })
$n.Card.add_MouseRightButtonUp({ Close-Popup })
$n.Card.add_MouseEnter({ if ($script:hideTimer) { $script:hideTimer.Stop(); $n.BarScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $null); $n.BarScale.ScaleX = 1 } })
$n.Card.add_MouseLeave({ if ($script:hideTimer -and -not $script:closing) { $script:hideTimer.Interval = [TimeSpan]::FromSeconds(3); $script:hideTimer.Start(); $b = New-Object System.Windows.Media.Animation.DoubleAnimation(1, 0, (New-Object System.Windows.Duration([TimeSpan]::FromSeconds(3)))); $n.BarScale.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $b) } })

# Safety net: never leave a popup open forever.
$maxMin = [double](Get-Opt $cfg 'maxPopupMinutes' 0)
if ($maxMin -gt 0) {
    $life = New-Object System.Windows.Threading.DispatcherTimer
    $life.Interval = [TimeSpan]::FromMinutes($maxMin)
    $life.add_Tick({ Close-Popup })
    $life.Start()
}

[void]$win.ShowDialog()
if ($player) { $player.Close() }
if ($slotHandle) { $slotHandle.Dispose() }
