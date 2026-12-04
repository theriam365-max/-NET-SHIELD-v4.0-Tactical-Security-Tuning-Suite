# =============================================================================
#  NET-SHIELD v4.0  -  PANEL GRAFICO  (cyberpunk / hacker)
#  Se lanza con NetShield.exe o con netshield.bat. Necesita netshield.ps1 al lado.
# =============================================================================
$ErrorActionPreference = 'Stop'
$Script:AppVer = '4.0'

$Here = $PSScriptRoot
if (-not $Here) { $Here = Split-Path -Parent $MyInvocation.MyCommand.Path }
$DataDir = Join-Path $env:ProgramData 'NetShield'
if (-not (Test-Path $DataDir)) { New-Item -ItemType Directory -Path $DataDir -Force | Out-Null }

function Log-Gui([string]$m) {
    try { Add-Content -Path (Join-Path $DataDir 'gui.log') -Value ('{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m) } catch {}
}
Log-Gui '--- inicio del panel'

function Crumb([string]$m) {
    Log-Gui $m
    try { Write-Host ('  ' + $m) } catch {}
}

# Cualquier error al arrancar se muestra (ventana + consola) y se guarda en gui.log
trap {
    $msg = $_.Exception.Message
    $pos = ''
    try { $pos = [string]$_.InvocationInfo.PositionMessage } catch {}
    Log-Gui ('ERROR: ' + $msg + ' ' + $pos)
    try {
        Add-Type -AssemblyName System.Windows.Forms
        [void][System.Windows.Forms.MessageBox]::Show(('NET-SHIELD no pudo abrir el panel:' + [Environment]::NewLine + $msg + [Environment]::NewLine + [Environment]::NewLine + $pos), 'NET-SHIELD', 'OK', 'Error')
    } catch {}
    Write-Host ''
    Write-Host ('  ERROR: ' + $msg) -ForegroundColor Red
    Write-Host $pos
    exit 1
}

Crumb 'Abriendo NET-SHIELD...'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName Microsoft.VisualBasic
Crumb 'Librerias de Windows cargadas'

if (-not ('NsDpi' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class NsDpi
{
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
    [DllImport("user32.dll")] public static extern bool ReleaseCapture();
    [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);

    public static void DragWindow(IntPtr h)
    {
        ReleaseCapture();
        SendMessage(h, 0xA1, (IntPtr)2, IntPtr.Zero);
    }
}
'@
}

# ------------------------------ AJUSTES ---------------------------------------
$Script:SetFile = Join-Path $DataDir 'ajustes.json'
$Script:Cfg = @{
    tema = 'MR. ROBOT'; efectos = $true; sonido = $true; bandeja = $false
    arp = $true; miniArriba = $true; miniOpacidad = 92; bienvenida = $false
}

function Load-Cfg {
    try {
        if (Test-Path $Script:SetFile) {
            $o = Get-Content -Path $Script:SetFile -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($k in @($Script:Cfg.Keys)) {
                $v = $o.$k
                if ($null -ne $v) { $Script:Cfg[$k] = $v }
            }
        }
    } catch { Log-Gui ('ajustes: ' + $_.Exception.Message) }
}

function Save-Cfg {
    try { ConvertTo-Json -InputObject $Script:Cfg | Set-Content -Path $Script:SetFile -Encoding UTF8 } catch { Log-Gui ('guardar ajustes: ' + $_.Exception.Message) }
}
Load-Cfg

# ------------------------------ ESCALA / COLORES ------------------------------
$Script:S = 1.0
function Px([double]$v) { return [int][math]::Round($v * $Script:S) }
function Col([string]$h) { return [System.Drawing.ColorTranslator]::FromHtml($h) }

function Blend($c1, $c2, [double]$t) {
    $r = [int]($c1.R * $t + $c2.R * (1.0 - $t))
    $g = [int]($c1.G * $t + $c2.G * (1.0 - $t))
    $b = [int]($c1.B * $t + $c2.B * (1.0 - $t))
    return [System.Drawing.Color]::FromArgb($r, $g, $b)
}

function Alpha([int]$a, $c) { return [System.Drawing.Color]::FromArgb($a, $c.R, $c.G, $c.B) }

# Temas neon: Accent = color principal, Accent2 = color secundario
$Script:Themes = [ordered]@{
    'MR. ROBOT'  = @{ Accent = '#00FF41'; Accent2 = '#E4002B'; Bg = '#030504'; Panel = '#070B08'; Text = '#C8D3CC'; Dim = '#5D7064'; Bad = '#FF2E3C'; Warn = '#FFD23F' }
    'CYBERPUNK'  = @{ Accent = '#FF2A6D'; Accent2 = '#05D9E8'; Bg = '#07040D'; Panel = '#0D0715'; Text = '#E6D9F2'; Dim = '#6B5C80'; Bad = '#FF5C33'; Warn = '#F9F871' }
    'NEON AZUL'  = @{ Accent = '#00E5FF'; Accent2 = '#7C4DFF'; Bg = '#02060A'; Panel = '#050D14'; Text = '#CDE7F0'; Dim = '#52707F'; Bad = '#FF4D6D'; Warn = '#FFD166' }
    'MATRIX'     = @{ Accent = '#39FF14'; Accent2 = '#00B33C'; Bg = '#000000'; Panel = '#030803'; Text = '#B7F5B0'; Dim = '#4A7A4A'; Bad = '#FF3B30'; Warn = '#E5FF00' }
    'SYNTHWAVE'  = @{ Accent = '#B14CFF'; Accent2 = '#FF4FD8'; Bg = '#06030C'; Panel = '#0C0618'; Text = '#E3D4F7'; Dim = '#6F5C8C'; Bad = '#FF4D5E'; Warn = '#FFE066' }
    'FUEGO'      = @{ Accent = '#FF6B00'; Accent2 = '#FFD000'; Bg = '#080402'; Panel = '#100905'; Text = '#F0DCC8'; Dim = '#80654F'; Bad = '#FF2E2E'; Warn = '#FFE14D' }
    'PLATA'      = @{ Accent = '#E8EEF0'; Accent2 = '#7FD4FF'; Bg = '#050505'; Panel = '#0B0B0C'; Text = '#C9D1D3'; Dim = '#6D777A'; Bad = '#FF5560'; Warn = '#F2D43D' }
}
$Script:ThemeName = 'MR. ROBOT'

function Apply-Theme([string]$name) {
    if (-not $Script:Themes.Contains($name)) { $name = 'MR. ROBOT' }
    $t = $Script:Themes[$name]
    $Script:ThemeName = $name
    $Script:cBg      = Col $t.Bg
    $Script:cPanel   = Col $t.Panel
    $Script:cGreen   = Col $t.Accent
    $Script:cAccent2 = Col $t.Accent2
    $Script:cSilver  = Col $t.Text
    $Script:cGray    = Col $t.Dim
    $Script:cRed     = Col $t.Bad
    $Script:cWarn    = Col $t.Warn
    $Script:cGreenD  = Blend $Script:cGreen $Script:cBg 0.35
    $Script:cRedD    = Blend $Script:cRed $Script:cBg 0.35
    $Script:cDark    = Blend $Script:cGreen $Script:cBg 0.10
    $Script:cBtn     = Blend $Script:cGreen $Script:cBg 0.06
    $Script:cHover   = Blend $Script:cGreen $Script:cBg 0.28
}

# ------------------------------ RECURSOS GDI+ ---------------------------------
function New-RoundPath([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
    $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $d = $r * 2
    $p.AddArc($x, $y, $d, $d, [single]180, [single]90)
    $p.AddArc(($x + $w - $d), $y, $d, $d, [single]270, [single]90)
    $p.AddArc(($x + $w - $d), ($y + $h - $d), $d, $d, [single]0, [single]90)
    $p.AddArc($x, ($y + $h - $d), $d, $d, [single]90, [single]90)
    $p.CloseFigure()
    return $p
}

function New-Pen($color, [double]$w, [bool]$round) {
    $p = [System.Drawing.Pen]::new($color, [single]$w)
    if ($round) {
        $p.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
        $p.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    }
    return $p
}

function New-BgBitmap {
    $w = Px 1040
    $h = Px 400
    $bmp = [System.Drawing.Bitmap]::new($w, $h)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.ScaleTransform([single]$Script:S, [single]$Script:S)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $lg = [System.Drawing.Drawing2D.LinearGradientBrush]::new([System.Drawing.Rectangle]::new(0, 0, 1040, 400), (Blend $Script:cGreen $Script:cBg 0.10), $Script:cBg, [single]90)
    $g.FillRectangle($lg, 0, 0, 1040, 400)
    $lg.Dispose()
    # rejilla tenue
    $pen = [System.Drawing.Pen]::new((Alpha 16 $Script:cGreen), [single]1)
    for ($x = 0; $x -le 1040; $x += 40) { $g.DrawLine($pen, $x, 0, $x, 400) }
    for ($y = 0; $y -le 400; $y += 40) { $g.DrawLine($pen, 0, $y, 1040, $y) }
    $pen.Dispose()
    # vineta oscura en los bordes
    $path = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $path.AddRectangle([System.Drawing.Rectangle]::new(0, 0, 1040, 400))
    $pgb = [System.Drawing.Drawing2D.PathGradientBrush]::new($path)
    $pgb.CenterColor = [System.Drawing.Color]::FromArgb(0, 0, 0, 0)
    $pgb.SurroundColors = [System.Drawing.Color[]]@([System.Drawing.Color]::FromArgb(170, 0, 0, 0))
    $g.FillRectangle($pgb, 0, 0, 1040, 400)
    $pgb.Dispose()
    $path.Dispose()
    $g.Dispose()
    return $bmp
}

function New-ScanBitmap {
    $w = Px 1040
    $h = Px 400
    $bmp = [System.Drawing.Bitmap]::new($w, $h)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.ScaleTransform([single]$Script:S, [single]$Script:S)
    $pen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(38, 0, 0, 0), [single]1)
    for ($y = 0; $y -le 400; $y += 3) { $g.DrawLine($pen, 0, $y, 1040, $y) }
    $pen.Dispose()
    $g.Dispose()
    return $bmp
}

function Init-Resources {
    $Script:BgBmp = New-BgBitmap
    $Script:ScanBmp = New-ScanBitmap

    $Script:BrDial    = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(205, 0, 0, 0))
    $Script:BrGreen   = [System.Drawing.SolidBrush]::new($Script:cGreen)
    $Script:BrAcc2    = [System.Drawing.SolidBrush]::new($Script:cAccent2)
    $Script:BrSilver  = [System.Drawing.SolidBrush]::new($Script:cSilver)
    $Script:BrGray    = [System.Drawing.SolidBrush]::new($Script:cGray)
    $Script:BrBlack   = [System.Drawing.SolidBrush]::new($Script:cBg)
    $Script:BrRed     = [System.Drawing.SolidBrush]::new($Script:cRed)
    $Script:BrYellow  = [System.Drawing.SolidBrush]::new($Script:cWarn)
    $Script:BrOff     = [System.Drawing.SolidBrush]::new((Blend $Script:cGray $Script:cBg 0.25))
    $Script:BrGlowG   = [System.Drawing.SolidBrush]::new((Alpha 60 $Script:cGreen))
    $Script:BrGlowR   = [System.Drawing.SolidBrush]::new((Alpha 70 $Script:cRed))
    $Script:BrGlowTxt = [System.Drawing.SolidBrush]::new((Alpha 55 $Script:cGreen))
    $Script:BrGhostR  = [System.Drawing.SolidBrush]::new((Alpha 110 $Script:cRed))
    $Script:BrGhostC  = [System.Drawing.SolidBrush]::new((Alpha 110 $Script:cAccent2))
    $Script:BrSweep   = [System.Drawing.SolidBrush]::new((Alpha 9 $Script:cGreen))
    $Script:BrTipBg   = [System.Drawing.SolidBrush]::new((Blend $Script:cGreen $Script:cBg 0.08))

    $Script:PenBezel   = New-Pen (Alpha 170 $Script:cAccent2) 2 $false
    $Script:PenBezelIn = New-Pen (Alpha 90 $Script:cGray) 1 $false
    $Script:PenTrack   = New-Pen (Blend $Script:cGreen $Script:cBg 0.12) 9 $true
    $Script:PenArcG1   = New-Pen (Alpha 26 $Script:cGreen) 19 $true
    $Script:PenArcG2   = New-Pen (Alpha 55 $Script:cGreen) 14 $true
    $Script:PenArc     = New-Pen $Script:cGreen 8 $true
    $Script:PenArcRG1  = New-Pen (Alpha 30 $Script:cRed) 19 $true
    $Script:PenArcRG2  = New-Pen (Alpha 60 $Script:cRed) 14 $true
    $Script:PenArcRed  = New-Pen $Script:cRed 8 $true
    $Script:PenTickMaj = New-Pen $Script:cSilver 2 $false
    $Script:PenTickMin = New-Pen $Script:cGray 1 $false
    $Script:PenTickRed = New-Pen $Script:cRed 2 $false
    $Script:PenNeedleG = New-Pen (Alpha 55 $Script:cGreen) 9 $true
    $Script:PenNeedle  = New-Pen $Script:cGreen 3 $true
    $Script:PenLineG   = New-Pen $Script:cGreen 3 $false
    $Script:PenLineGG  = New-Pen (Alpha 45 $Script:cGreen) 9 $false
    $Script:PenLineS   = New-Pen (Alpha 120 $Script:cGray) 1 $false
    $Script:PenFrame   = New-Pen (Alpha 90 $Script:cGreen) 1 $false
    $Script:PenCorner  = New-Pen $Script:cGreen 2 $false
    $Script:PenMTrack  = New-Pen (Blend $Script:cGreen $Script:cBg 0.14) 6 $true
    $Script:PenMArc    = New-Pen $Script:cGreen 5 $true
    $Script:PenMArcG   = New-Pen (Alpha 50 $Script:cGreen) 11 $true
    $Script:PenMRed    = New-Pen $Script:cRed 5 $true
    $Script:PenMRedG   = New-Pen (Alpha 55 $Script:cRed) 11 $true
    $Script:PenTip     = New-Pen $Script:cGreen 1 $false

    $px = [System.Drawing.GraphicsUnit]::Pixel
    $Script:FHead  = [System.Drawing.Font]::new('Consolas', [single]36, [System.Drawing.FontStyle]::Bold, $px)
    $Script:FSub   = [System.Drawing.Font]::new('Consolas', [single]12, [System.Drawing.FontStyle]::Regular, $px)
    $Script:FRead  = [System.Drawing.Font]::new('Consolas', [single]28, [System.Drawing.FontStyle]::Bold, $px)
    $Script:FSmall = [System.Drawing.Font]::new('Consolas', [single]12, [System.Drawing.FontStyle]::Regular, $px)
    $Script:FTitle = [System.Drawing.Font]::new('Consolas', [single]13, [System.Drawing.FontStyle]::Bold, $px)
    $Script:FTick  = [System.Drawing.Font]::new('Consolas', [single]10, [System.Drawing.FontStyle]::Regular, $px)
    $Script:FTiny  = [System.Drawing.Font]::new('Consolas', [single]11, [System.Drawing.FontStyle]::Bold, $px)
    $Script:FMini  = [System.Drawing.Font]::new('Consolas', [single]15, [System.Drawing.FontStyle]::Bold, $px)
    $Script:FMiniT = [System.Drawing.Font]::new('Consolas', [single]10, [System.Drawing.FontStyle]::Bold, $px)
    $Script:FBtn   = [System.Drawing.Font]::new('Consolas', [single]9, [System.Drawing.FontStyle]::Bold)
    $Script:FTip   = [System.Drawing.Font]::new('Segoe UI', [single]9)

    $Script:SfC = [System.Drawing.StringFormat]::new()
    $Script:SfC.Alignment = [System.Drawing.StringAlignment]::Center
    $Script:SfC.LineAlignment = [System.Drawing.StringAlignment]::Center

    $Script:TCos = New-Object 'double[]' 51
    $Script:TSin = New-Object 'double[]' 51
    for ($i = 0; $i -le 50; $i++) {
        $a = (135.0 + 270.0 * $i / 50.0) * [math]::PI / 180.0
        $Script:TCos[$i] = [math]::Cos($a)
        $Script:TSin[$i] = [math]::Sin($a)
    }
    $Script:HeadCharW = 0.0
}

# --------------------------------- ESTADO -------------------------------------
$Script:Gauges = @(
    @{ Title = 'CPU';   Max = 100.0; Frac = 0.0; Disp = 0.0; Read = '0'; Sub = '% CARGA' },
    @{ Title = 'RAM';   Max = 100.0; Frac = 0.0; Disp = 0.0; Read = '0'; Sub = '% EN USO' },
    @{ Title = 'RED';   Max = 10.0;  Frac = 0.0; Disp = 0.0; Read = '0'; Sub = 'Mbps DOWN' },
    @{ Title = 'DISCO'; Max = 100.0; Frac = 0.0; Disp = 0.0; Read = '0'; Sub = '% OCUPADO' }
)
$Script:St = @{ Shield = $false; Fw = $false; Net = $false; Arp = $true; Kill = $false }
$Script:Info = ''
$Script:InfoBase = ''
$Script:Alert = ''
$Script:Tick = 0
$Script:Glitch = 0
$Script:Peak = 0.0
$Script:LastT = -1.0
$Script:LastRx = [long]0
$Script:LastTx = [long]0
$Script:RefMac = ''
$Script:RefGw = ''
$Script:ArpBeeped = ''
$Script:PaintErr = $false
$Script:EvFile = Join-Path $DataDir 'eventos.jsonl'
$Script:StopFile = Join-Path $DataDir 'stop.flag'
$Script:Feed = ''
$Script:FeedLevel = 'INFO'
$Script:FeedStamp = [datetime]::MinValue
$Script:Rand = New-Object System.Random

# ------------------------------- DIBUJO ---------------------------------------
function Draw-GlowText($g, [string]$t, $font, $brush, $glow, [double]$x, [double]$y, $sf) {
    foreach ($o in @(@(-1, 0), @(1, 0), @(0, -1), @(0, 1))) {
        $g.DrawString($t, $font, $glow, [single]($x + $o[0] * 1.6), [single]($y + $o[1] * 1.6), $sf)
    }
    $g.DrawString($t, $font, $brush, [single]$x, [single]$y, $sf)
}

function Draw-Gauge($g, [double]$cx, [double]$cy, [double]$r, $gd) {
    $frac = [math]::Min(1.0, [math]::Max(0.0, [double]$gd.Disp))

    $outer = [System.Drawing.RectangleF]::new([single]($cx - $r), [single]($cy - $r), [single](2 * $r), [single](2 * $r))
    $g.FillEllipse($Script:BrDial, $outer)
    $g.DrawEllipse($Script:PenBezel, $outer)
    $rin = $r - 7
    $g.DrawEllipse($Script:PenBezelIn, [single]($cx - $rin), [single]($cy - $rin), [single](2 * $rin), [single](2 * $rin))

    $ra = $r - 17
    $arc = [System.Drawing.RectangleF]::new([single]($cx - $ra), [single]($cy - $ra), [single](2 * $ra), [single](2 * $ra))
    $g.DrawArc($Script:PenTrack, $arc, [single]135, [single]270)
    $redAt = 0.85
    $f1 = [math]::Min($frac, $redAt)
    if (($f1 * 270.0) -gt 0.6) {
        $sw = [single](270.0 * $f1)
        $g.DrawArc($Script:PenArcG1, $arc, [single]135, $sw)
        $g.DrawArc($Script:PenArcG2, $arc, [single]135, $sw)
        $g.DrawArc($Script:PenArc, $arc, [single]135, $sw)
    }
    if ($frac -gt $redAt) {
        $st = [single](135.0 + 270.0 * $redAt)
        $sw = [single](270.0 * ($frac - $redAt))
        $g.DrawArc($Script:PenArcRG1, $arc, $st, $sw)
        $g.DrawArc($Script:PenArcRG2, $arc, $st, $sw)
        $g.DrawArc($Script:PenArcRed, $arc, $st, $sw)
    }

    $rOut = $r - 29
    for ($i = 0; $i -le 50; $i++) {
        $major = (($i % 5) -eq 0)
        $len = 6.0
        $pen = $Script:PenTickMin
        if ($major) { $len = 13.0; $pen = $Script:PenTickMaj }
        if ($i -ge 43) { $pen = $Script:PenTickRed }
        $x1 = $cx + $rOut * $Script:TCos[$i]
        $y1 = $cy + $rOut * $Script:TSin[$i]
        $x2 = $cx + ($rOut - $len) * $Script:TCos[$i]
        $y2 = $cy + ($rOut - $len) * $Script:TSin[$i]
        $g.DrawLine($pen, [single]$x1, [single]$y1, [single]$x2, [single]$y2)
    }
    $rLab = $r - 46
    for ($i = 0; $i -le 50; $i += 10) {
        $txt = [string]([math]::Round($gd.Max * $i / 50.0, 1))
        $g.DrawString($txt, $Script:FTick, $Script:BrGray, [single]($cx + $rLab * $Script:TCos[$i]), [single]($cy + $rLab * $Script:TSin[$i]), $Script:SfC)
    }

    $ang = (135.0 + 270.0 * $frac) * [math]::PI / 180.0
    $ca = [math]::Cos($ang)
    $sa = [math]::Sin($ang)
    $nx1 = [single]($cx - 14 * $ca); $ny1 = [single]($cy - 14 * $sa)
    $nx2 = [single]($cx + ($r - 31) * $ca); $ny2 = [single]($cy + ($r - 31) * $sa)
    $g.DrawLine($Script:PenNeedleG, $nx1, $ny1, $nx2, $ny2)
    $g.DrawLine($Script:PenNeedle, $nx1, $ny1, $nx2, $ny2)
    $g.FillEllipse($Script:BrAcc2, [single]($cx - 8), [single]($cy - 8), [single]16, [single]16)
    $g.FillEllipse($Script:BrBlack, [single]($cx - 3), [single]($cy - 3), [single]6, [single]6)

    Draw-GlowText $g ([string]$gd.Read) $Script:FRead $Script:BrGreen $Script:BrGlowTxt $cx ($cy + 0.50 * $r) $Script:SfC
    $g.DrawString([string]$gd.Sub, $Script:FSmall, $Script:BrSilver, [single]$cx, [single]($cy + 0.70 * $r), $Script:SfC)
    $g.DrawString([string]$gd.Title, $Script:FTitle, $Script:BrGray, [single]$cx, [single]($cy + 0.88 * $r), $Script:SfC)
}

# Reloj pequeno para el modo mini
function Draw-MiniGauge($g, [double]$cx, [double]$cy, [double]$r, $gd, [string]$label) {
    $frac = [math]::Min(1.0, [math]::Max(0.0, [double]$gd.Disp))
    $ra = $r - 6
    $arc = [System.Drawing.RectangleF]::new([single]($cx - $ra), [single]($cy - $ra), [single](2 * $ra), [single](2 * $ra))
    $g.DrawArc($Script:PenMTrack, $arc, [single]135, [single]270)
    $redAt = 0.85
    $f1 = [math]::Min($frac, $redAt)
    if (($f1 * 270.0) -gt 0.6) {
        $sw = [single](270.0 * $f1)
        $g.DrawArc($Script:PenMArcG, $arc, [single]135, $sw)
        $g.DrawArc($Script:PenMArc, $arc, [single]135, $sw)
    }
    if ($frac -gt $redAt) {
        $st = [single](135.0 + 270.0 * $redAt)
        $sw = [single](270.0 * ($frac - $redAt))
        $g.DrawArc($Script:PenMRedG, $arc, $st, $sw)
        $g.DrawArc($Script:PenMRed, $arc, $st, $sw)
    }
    $g.DrawString([string]$gd.Read, $Script:FMini, $Script:BrGreen, [single]$cx, [single]($cy - 1), $Script:SfC)
    $g.DrawString($label, $Script:FMiniT, $Script:BrGray, [single]$cx, [single]($cy + $r + 8), $Script:SfC)
}

function Draw-Led($g, [double]$x, [double]$y, [string]$label, [bool]$on, [bool]$bad) {
    if ($on) {
        $br = $Script:BrGreen
        $glow = $Script:BrGlowG
        if ($bad) { $br = $Script:BrRed; $glow = $Script:BrGlowR }
        $g.FillEllipse($glow, [single]($x - 10), [single]($y - 10), [single]20, [single]20)
        $g.FillEllipse($br, [single]($x - 5), [single]($y - 5), [single]10, [single]10)
    } else {
        $g.FillEllipse($Script:BrOff, [single]($x - 5), [single]($y - 5), [single]10, [single]10)
    }
    $g.DrawString($label, $Script:FTiny, $Script:BrSilver, [single]($x + 14), [single]($y - 8))
}

function Draw-Dash($g) {
    $g.DrawImage($Script:BgBmp, 0, 0, 1040, 400)
    $fx = [bool]$Script:Cfg.efectos

    # titulo estilo terminal con brillo y glitch ocasional
    $sf = [System.Drawing.StringFormat]::GenericTypographic
    if ($Script:HeadCharW -le 0) { $Script:HeadCharW = [double]($g.MeasureString('MMMMMMMMMM', $Script:FHead, 3000, $sf).Width / 10.0) }
    $cw = $Script:HeadCharW
    $x0 = 24.0
    $y0 = 8.0
    $g.DrawString('>', $Script:FHead, $Script:BrAcc2, [single]$x0, [single]$y0, $sf)
    $tx = $x0 + 2 * $cw
    if ($fx -and ($Script:Glitch -gt 0)) {
        $dx = $Script:Rand.Next(2, 7)
        $g.DrawString('NET-SHIELD', $Script:FHead, $Script:BrGhostR, [single]($tx - $dx), [single]$y0, $sf)
        $g.DrawString('NET-SHIELD', $Script:FHead, $Script:BrGhostC, [single]($tx + $dx), [single]($y0 + 1), $sf)
    }
    Draw-GlowText $g 'NET-SHIELD' $Script:FHead $Script:BrGreen $Script:BrGlowTxt $tx $y0 $sf
    if ((($Script:Tick % 14) -lt 8) -or (-not $fx)) {
        $g.DrawString('_', $Script:FHead, $Script:BrAcc2, [single]($tx + 10 * $cw), [single]$y0, $sf)
    }
    $g.DrawString(('[ TACTICAL SECURITY & TUNING SUITE ]   v' + $Script:AppVer + '   //   TEMA ' + $Script:ThemeName), $Script:FSub, $Script:BrGray, [single]27, [single]58, $sf)
    $g.DrawLine($Script:PenLineGG, 24, 84, 330, 84)
    $g.DrawLine($Script:PenLineG, 24, 84, 330, 84)
    $g.DrawLine($Script:PenLineS, 330, 84, 1016, 84)
    $g.FillRectangle($Script:BrAcc2, 330, 82, 6, 5)

    $st = $Script:St
    Draw-Led $g 548 34 'ESCUDO' ([bool]$st.Shield) $false
    Draw-Led $g 640 34 'FIREWALL' ([bool]$st.Fw) $false
    Draw-Led $g 732 34 'RED' ([bool]$st.Net) $false
    Draw-Led $g 824 34 'ARP-GUARD' $true (-not [bool]$st.Arp)
    Draw-Led $g 916 34 'KILL-SWITCH' ([bool]$st.Kill) $true

    for ($i = 0; $i -lt 4; $i++) {
        Draw-Gauge $g (135 + $i * 257) 218 105 $Script:Gauges[$i]
    }

    if ($Script:Alert) { $g.DrawString($Script:Alert, $Script:FTiny, $Script:BrRed, [single]24, [single]334) }
    if ($Script:Feed) {
        $fb = $Script:BrGreen
        if ($Script:FeedLevel -eq 'WARN') { $fb = $Script:BrYellow } elseif ($Script:FeedLevel -eq 'FAIL') { $fb = $Script:BrRed }
        $g.DrawString($Script:Feed, $Script:FSmall, $fb, [single]24, [single]356)
    }
    $g.DrawString($Script:Info, $Script:FSmall, $Script:BrGray, [single]24, [single]378)

    if ($fx) {
        $g.DrawImage($Script:ScanBmp, 0, 0, 1040, 400)
        $sy = [int](($Script:Tick * 4) % 470) - 40
        $g.FillRectangle($Script:BrSweep, 0, $sy, 1040, 28)
    }
    $g.DrawRectangle($Script:PenFrame, 1, 1, 1038, 398)
    $g.DrawLine($Script:PenCorner, 1, 1, 26, 1); $g.DrawLine($Script:PenCorner, 1, 1, 1, 26)
    $g.DrawLine($Script:PenCorner, 1039, 1, 1014, 1); $g.DrawLine($Script:PenCorner, 1039, 1, 1039, 26)
    $g.DrawLine($Script:PenCorner, 1, 399, 26, 399); $g.DrawLine($Script:PenCorner, 1, 399, 1, 374)
    $g.DrawLine($Script:PenCorner, 1039, 399, 1014, 399); $g.DrawLine($Script:PenCorner, 1039, 399, 1039, 374)
}

# ----------------------------- BOTONES NEON -----------------------------------
$Script:DblProp = [System.Windows.Forms.Control].GetProperty('DoubleBuffered', [System.Reflection.BindingFlags]'Instance,NonPublic')

function Set-DoubleBuffered($ctl) {
    try { $Script:DblProp.SetValue($ctl, $true, $null) } catch {}
}

function Paint-Neon($ctl, $g) {
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
    $w = [double]$ctl.ClientSize.Width
    $h = [double]$ctl.ClientSize.Height
    $g.Clear($ctl.Parent.BackColor)
    $danger = ([string]$ctl.Name -eq 'danger')
    $col = $Script:cGreen
    $col2 = $Script:cAccent2
    if ($danger) { $col = $Script:cRed; $col2 = $Script:cRed }
    $st = [string]$ctl.AccessibleDescription
    $on = [bool]$ctl.Enabled
    $hov = ($st -eq 'hover')
    $down = ($st -eq 'down')
    $nm = [string]$ctl.Name
    if ($nm.StartsWith('theme:')) {
        $tn = $nm.Substring(6)
        if ($Script:Themes.Contains($tn)) {
            $col = Col $Script:Themes[$tn].Accent
            $col2 = Col $Script:Themes[$tn].Accent2
            if ($tn -eq $Script:ThemeName) { $hov = $true }
        }
    }
    $k = [double]$Script:S
    $inset = 4.0 * $k
    $path = New-RoundPath ([single]$inset) ([single]$inset) ([single]($w - 2 * $inset)) ([single]($h - 2 * $inset)) ([single](6 * $k))
    $bg = $ctl.Parent.BackColor
    $fillT = 0.07
    if ($hov) { $fillT = 0.18 }
    if ($down) { $fillT = 0.32 }
    if (-not $on) { $col = $Script:cGray; $col2 = $Script:cGray; $fillT = 0.03 }

    if ($on) {
        $glowA = 24
        if ($hov) { $glowA = 62 }
        if ($down) { $glowA = 95 }
        for ($i = 4; $i -ge 1; $i--) {
            $a = [int]($glowA * (5 - $i) / 4.0)
            $pen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb($a, $col.R, $col.G, $col.B), [single]((2 * $i + 1) * $k))
            $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
            $g.DrawPath($pen, $path)
            $pen.Dispose()
        }
    }
    $fb = [System.Drawing.SolidBrush]::new((Blend $col $bg $fillT))
    $g.FillPath($fb, $path)
    $fb.Dispose()
    $bpen = [System.Drawing.Pen]::new($col, [single](1.6 * $k))
    $g.DrawPath($bpen, $path)
    $bpen.Dispose()

    # esquinas "tech"
    $cp = [System.Drawing.Pen]::new($col2, [single](2 * $k))
    $L = 9.0 * $k
    $o = $inset + 3.0 * $k
    $g.DrawLine($cp, [single]$o, [single]($o + $L), [single]$o, [single]$o)
    $g.DrawLine($cp, [single]$o, [single]$o, [single]($o + $L), [single]$o)
    $g.DrawLine($cp, [single]($w - $o), [single]($h - $o - $L), [single]($w - $o), [single]($h - $o))
    $g.DrawLine($cp, [single]($w - $o), [single]($h - $o), [single]($w - $o - $L), [single]($h - $o))
    $cp.Dispose()

    $tc = $Script:cSilver
    if ($hov -or $down) { $tc = Blend $col ([System.Drawing.Color]::White) 0.35 }
    if (-not $on) { $tc = $Script:cGray }
    $tb = [System.Drawing.SolidBrush]::new($tc)
    $rect = [System.Drawing.RectangleF]::new([single]0, [single]0, [single]$w, [single]$h)
    $g.DrawString([string]$ctl.Text, $Script:FBtn, $tb, $rect, $Script:SfC)
    $tb.Dispose()
    $path.Dispose()
}

function New-NeonButton([string]$text, [double]$x, [double]$y, [double]$w, [double]$h, [bool]$danger) {
    $p = New-Object System.Windows.Forms.Panel
    $p.Text = $text
    $p.Location = [System.Drawing.Point]::new((Px $x), (Px $y))
    $p.Size = [System.Drawing.Size]::new((Px $w), (Px $h))
    $p.Cursor = [System.Windows.Forms.Cursors]::Hand
    $p.BackColor = $Script:cBg
    if ($danger) { $p.Name = 'danger' } else { $p.Name = 'normal' }
    $p.AccessibleDescription = ''
    Set-DoubleBuffered $p
    $p.Add_Paint({ param($sender, $e) try { Paint-Neon $sender $e.Graphics } catch {} })
    $p.Add_MouseEnter({ param($sender, $e) $sender.AccessibleDescription = 'hover'; $sender.Invalidate(); Hint-Show $sender })
    $p.Add_MouseLeave({ param($sender, $e) $sender.AccessibleDescription = ''; $sender.Invalidate(); Hint-Clear })
    $p.Add_MouseDown({ param($sender, $e) $sender.AccessibleDescription = 'down'; $sender.Invalidate() })
    $p.Add_MouseUp({ param($sender, $e) $sender.AccessibleDescription = 'hover'; $sender.Invalidate() })
    $p.Add_EnabledChanged({ param($sender, $e) $sender.Invalidate() })
    return $p
}

# ------------------- AYUDAS EMERGENTES (tooltips + barra de pista) ------------
$Script:Hints = @{}
$Script:HintLbl = $null
$Script:Tip = $null

function Hint-Show($ctl) {
    try {
        $k = [string]$ctl.Tag
        if ($k -and $Script:Hints.ContainsKey($k) -and $Script:HintLbl) {
            $first = ([string]$Script:Hints[$k]).Split([char]"`n")[0]
            $Script:HintLbl.Text = $first
        }
    } catch {}
}
function Hint-Clear {
    try { if ($Script:HintLbl) { $Script:HintLbl.Text = 'Pasa el ratón por un botón para ver para qué sirve   -   F1 abre la ayuda' } } catch {}
}
function Set-Hint($ctl, [string]$key) {
    try {
        if ($Script:Hints.ContainsKey($key) -and $Script:Tip) { $Script:Tip.SetToolTip($ctl, [string]$Script:Hints[$key]) }
    } catch {}
}

function Init-Tip {
    $tt = New-Object System.Windows.Forms.ToolTip
    $tt.AutoPopDelay = 20000
    $tt.InitialDelay = 400
    $tt.ReshowDelay = 120
    $tt.ShowAlways = $true
    $tt.OwnerDraw = $true
    $tt.Add_Popup({
        param($sender, $e)
        try {
            $txt = $sender.GetToolTip($e.AssociatedControl)
            $sz = [System.Windows.Forms.TextRenderer]::MeasureText($txt, $Script:FTip, [System.Drawing.Size]::new((Px 340), 0), [System.Windows.Forms.TextFormatFlags]::WordBreak)
            $e.ToolTipSize = [System.Drawing.Size]::new($sz.Width + (Px 24), $sz.Height + (Px 20))
        } catch {}
    })
    $tt.Add_Draw({
        param($sender, $e)
        try {
            $e.Graphics.FillRectangle($Script:BrTipBg, $e.Bounds)
            $e.Graphics.DrawRectangle($Script:PenTip, 0, 0, ($e.Bounds.Width - 1), ($e.Bounds.Height - 1))
            $r = [System.Drawing.Rectangle]::new((Px 12), (Px 10), ($e.Bounds.Width - (Px 24)), ($e.Bounds.Height - (Px 20)))
            [System.Windows.Forms.TextRenderer]::DrawText($e.Graphics, $e.ToolTipText, $Script:FTip, $r, $Script:cSilver, [System.Windows.Forms.TextFormatFlags]::WordBreak)
        } catch {}
    })
    $Script:Tip = $tt
}
# -------------------------------- DATOS ---------------------------------------
$Script:CpuCounter = $null
function Init-Cpu {
    try {
        $Script:CpuCounter = [System.Diagnostics.PerformanceCounter]::new('Processor', '% Processor Time', '_Total')
        [void]$Script:CpuCounter.NextValue()
    } catch { $Script:CpuCounter = $null }
}

function Get-Cpu {
    if ($Script:CpuCounter) { try { return [double]$Script:CpuCounter.NextValue() } catch {} }
    try { return [double](Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average } catch { return 0.0 }
}

function Get-NetBytes {
    $rx = [long]0
    $tx = [long]0
    foreach ($n in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        try {
            if (([string]$n.OperationalStatus -eq 'Up') -and (@('Loopback', 'Tunnel') -notcontains [string]$n.NetworkInterfaceType) -and ($n.Description -notmatch 'Virtual|VMware|vEthernet|Hyper-V|Pseudo|TAP|Bluetooth')) {
                $s = $n.GetIPv4Statistics()
                $rx += [long]$s.BytesReceived
                $tx += [long]$s.BytesSent
            }
        } catch {}
    }
    return @($rx, $tx)
}

function Get-NetInfo {
    foreach ($n in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        try {
            if ([string]$n.OperationalStatus -ne 'Up') { continue }
            if (@('Loopback', 'Tunnel') -contains [string]$n.NetworkInterfaceType) { continue }
            $p = $n.GetIPProperties()
            $gw = $p.GatewayAddresses | Where-Object { [string]$_.Address.AddressFamily -eq 'InterNetwork' } | Select-Object -First 1
            if (-not $gw) { continue }
            $ip = $p.UnicastAddresses | Where-Object { [string]$_.Address.AddressFamily -eq 'InterNetwork' } | Select-Object -First 1
            if ($ip) { return [pscustomobject]@{ Name = [string]$n.Name; Ip = $ip.Address.IPAddressToString; Gw = $gw.Address.IPAddressToString } }
        } catch {}
    }
    return $null
}

function Get-GwMac([string]$gw) {
    try {
        $n = Get-NetNeighbor -IPAddress $gw -ErrorAction SilentlyContinue | Where-Object { $_.LinkLayerAddress -and ([string]$_.State -ne 'Unreachable') } | Select-Object -First 1
        if ($n) { return ([string]$n.LinkLayerAddress).ToUpper() }
    } catch {}
    return ''
}

function Update-Status {
    $Script:St.Shield = Test-Path (Join-Path $DataDir 'estado.json')
    $Script:St.Kill = Test-Path (Join-Path $DataDir 'corte.txt')
    $fwOk = $true
    foreach ($p in @('DomainProfile', 'StandardProfile', 'PublicProfile')) {
        $v = (Get-ItemProperty ('HKLM:\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\' + $p) -Name EnableFirewall -ErrorAction SilentlyContinue).EnableFirewall
        if ($v -ne 1) { $fwOk = $false }
    }
    $Script:St.Fw = $fwOk

    $ni = Get-NetInfo
    if (-not $ni) {
        $Script:St.Net = $false
        $Script:InfoBase = 'SIN CONEXION'
        return
    }
    $Script:St.Net = $true
    $Script:InfoBase = ('ADAPTADOR  {0}     IP  {1}     ROUTER  {2}' -f $ni.Name, $ni.Ip, $ni.Gw)

    # ARP-GUARD: vigila que la MAC del router no cambie (referencia guardada o la primera vista)
    try { [void][System.Net.NetworkInformation.Ping]::new().SendPingAsync($ni.Gw, 500) } catch {}
    $mac = Get-GwMac $ni.Gw
    if ($mac -and [bool]$Script:Cfg.arp) {
        if ($Script:RefGw -ne $ni.Gw) {
            $Script:RefGw = $ni.Gw
            $Script:RefMac = $mac
            $bf = Join-Path $DataDir 'referencia.json'
            if (Test-Path $bf) {
                try {
                    $hit = @(Get-Content -Path $bf -Raw -Encoding UTF8 | ConvertFrom-Json) | Where-Object { $_.Gw -eq $ni.Gw } | Select-Object -First 1
                    if ($hit -and $hit.Mac) { $Script:RefMac = ([string]$hit.Mac).ToUpper() }
                } catch {}
            }
        }
        if ($mac -eq $Script:RefMac) {
            $Script:St.Arp = $true
            $Script:Alert = ''
            $Script:ArpBeeped = ''
        } else {
            $Script:St.Arp = $false
            $Script:Alert = ('ALERTA ARP: la MAC de tu router cambio ({0} -> {1}). Abre ANTI-ESPIA.' -f $Script:RefMac, $mac)
            if ($Script:ArpBeeped -ne $mac) {
                $Script:ArpBeeped = $mac
                if ([bool]$Script:Cfg.sonido) { try { [Console]::Beep(1500, 200); [Console]::Beep(1000, 200); [Console]::Beep(1500, 200) } catch {} }
                try { Notify-Tray 'ALERTA ARP' ('La MAC de tu router cambio ({0} -> {1}). Puede ser un ataque.' -f $Script:RefMac, $mac) 'Warning' } catch {}
            }
        }
    }
}

function Sample {
    # CPU
    $cpu = [math]::Min(100.0, [math]::Max(0.0, (Get-Cpu)))
    $g0 = $Script:Gauges[0]
    $g0.Frac = $cpu / 100.0
    $g0.Read = [string][int][math]::Round($cpu)

    # RAM
    $tot = [double]$Script:Ci.TotalPhysicalMemory
    $av = [double]$Script:Ci.AvailablePhysicalMemory
    $used = $tot - $av
    $pct = 100.0 * $used / $tot
    $g1 = $Script:Gauges[1]
    $g1.Frac = $pct / 100.0
    $g1.Read = [string][int][math]::Round($pct)
    $g1.Sub = ('% - {0:N1}/{1:N0} GB' -f ($used / 1GB), ($tot / 1GB))

    # RED (Mbps de bajada; la escala se adapta sola)
    $now = $Script:Sw.Elapsed.TotalSeconds
    $b = Get-NetBytes
    $down = 0.0
    $up = 0.0
    if ($Script:LastT -ge 0) {
        $dt = $now - $Script:LastT
        if ($dt -gt 0.2) {
            $d = $b[0] - $Script:LastRx
            $u = $b[1] - $Script:LastTx
            if ($d -lt 0) { $d = 0 }
            if ($u -lt 0) { $u = 0 }
            $down = $d * 8.0 / $dt / 1000000.0
            $up = $u * 8.0 / $dt / 1000000.0
        }
    }
    $Script:LastT = $now
    $Script:LastRx = $b[0]
    $Script:LastTx = $b[1]
    $Script:Peak = [math]::Max([math]::Max($down, $up), $Script:Peak * 0.9)
    $scale = 10.0
    foreach ($sc in @(10, 25, 50, 100, 250, 500, 1000, 2500, 10000)) {
        $scale = [double]$sc
        if ($sc -ge ($Script:Peak * 1.05)) { break }
    }
    $g2 = $Script:Gauges[2]
    $g2.Max = $scale
    $g2.Frac = [math]::Min(1.0, $down / $scale)
    $g2.Read = ('{0:N1}' -f $down)
    $g2.Sub = ('Mbps DOWN   UP {0:N1}' -f $up)

    # DISCO del sistema
    $di = $Script:Drive
    $dt2 = [double]$di.TotalSize
    $fr = [double]$di.AvailableFreeSpace
    $pd = 100.0 * ($dt2 - $fr) / $dt2
    $g3 = $Script:Gauges[3]
    $g3.Frac = $pd / 100.0
    $g3.Read = [string][int][math]::Round($pd)
    $g3.Sub = ('% - {0:N0} GB libres' -f ($fr / 1GB))

    $el = (Get-Date) - $Script:Boot
    $Script:Info = ('{0}       UPTIME  {1}d {2:00}:{3:00}:{4:00}' -f $Script:InfoBase, $el.Days, $el.Hours, $el.Minutes, $el.Seconds)
}

# =============================================================================
#  VENTANAS DE WINDOWS: ejecutor de herramientas, informe y gestor de IPs
# =============================================================================
Crumb 'Compilando el motor de ventanas...'
if (-not ('NsProc' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.Globalization;
using System.Text;

public class NsProc
{
    public Process P;
    public ConcurrentQueue<string> Q = new ConcurrentQueue<string>();
    public volatile bool Done;
    public int ExitCode = -1;

    public void Start(string exe, string args)
    {
        ProcessStartInfo psi = new ProcessStartInfo(exe, args);
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        psi.RedirectStandardOutput = true;
        psi.RedirectStandardError = true;
        psi.RedirectStandardInput = true;
        Encoding enc = Encoding.GetEncoding(CultureInfo.CurrentCulture.TextInfo.OEMCodePage);
        psi.StandardOutputEncoding = enc;
        psi.StandardErrorEncoding = enc;
        P = new Process();
        P.StartInfo = psi;
        P.EnableRaisingEvents = true;
        P.OutputDataReceived += delegate(object s, DataReceivedEventArgs e) { if (e.Data != null) Q.Enqueue(e.Data); };
        P.ErrorDataReceived += delegate(object s, DataReceivedEventArgs e) { if (e.Data != null) Q.Enqueue("@@ERR|" + e.Data); };
        P.Exited += delegate(object s, EventArgs e) { Done = true; };
        P.Start();
        P.BeginOutputReadLine();
        P.BeginErrorReadLine();
    }

    public void Send(string line)
    {
        try { P.StandardInput.WriteLine(line); P.StandardInput.Flush(); } catch { }
    }

    public void KillTree()
    {
        try
        {
            ProcessStartInfo k = new ProcessStartInfo("taskkill.exe", "/T /F /PID " + P.Id);
            k.CreateNoWindow = true;
            k.UseShellExecute = false;
            Process kp = Process.Start(k);
            kp.WaitForExit(4000);
        }
        catch { }
    }

    public int Finish()
    {
        try { P.WaitForExit(); ExitCode = P.ExitCode; } catch { }
        return ExitCode;
    }
}
'@ -ReferencedAssemblies System.dll
}

$Script:PsExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

$Script:ToolTitles = @{
    shield = 'Escudo total'; radar = 'Radar de red'; kill = 'Kill-switch'; restore = 'Restaurar red'
    audit = 'Auditoria de seguridad'; lan = 'Dispositivos en tu red'; spy = 'Anti-espia'; ram = 'Optimizar RAM'
    wipe = 'Borrado seguro'; clean = 'Limpiar temporales'; debloat = 'Quitar basura de Windows'
    unbloat = 'Restaurar Windows'; adapter = 'Adaptador'; report = 'Informe'
}

function Init-ColMap {
    $Script:CRtbBg = Blend $Script:cGreen $Script:cBg 0.035
    $Script:ColMap = @{
        'Black' = $Script:cBg
        'White' = (Blend $Script:cSilver ([System.Drawing.Color]::White) 0.6)
        'Gray' = $Script:cSilver
        'DarkGray' = $Script:cGray
        'Green' = $Script:cGreen
        'DarkGreen' = $Script:cGreenD
        'Red' = $Script:cRed
        'DarkRed' = (Blend $Script:cRed $Script:cBg 0.75)
        'Yellow' = $Script:cWarn
        'Cyan' = $Script:cAccent2
        'DarkBlue' = $Script:cGreenD
    }
}

function Map-Color([string]$name, [bool]$isFg) {
    if ($name -and $Script:ColMap.ContainsKey($name)) { return $Script:ColMap[$name] }
    if ($isFg) { return $Script:cSilver }
    return $Script:CRtbBg
}

function State-Color([string]$st) {
    switch ($st) {
        'OK'    { return $Script:cGreen }
        'WARN'  { return $Script:cWarn }
        'FAIL'  { return $Script:cRed }
        'FIN'   { return $Script:cGray }
        'INICIO' { return $Script:cGray }
        default { return $Script:cSilver }
    }
}

function New-FlatButton([string]$text, [double]$x, [double]$y, [double]$w, [double]$h, [bool]$danger) {
    return (New-NeonButton $text $x $y $w $h $danger)
}

function New-DarkListView {
    $lv = New-Object System.Windows.Forms.ListView
    $lv.View = [System.Windows.Forms.View]::Details
    $lv.FullRowSelect = $true
    $lv.GridLines = $false
    $lv.HideSelection = $false
    $lv.MultiSelect = $true
    $lv.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $lv.BackColor = $Script:cPanel
    $lv.ForeColor = $Script:cSilver
    $lv.Font = [System.Drawing.Font]::new('Segoe UI', [single]9.5)
    $lv.Dock = [System.Windows.Forms.DockStyle]::Fill
    return $lv
}

function Msg-Box([string]$text, [string]$icon) {
    try { [void][System.Windows.Forms.MessageBox]::Show($text, 'NET-SHIELD', 'OK', $icon) } catch {}
}

# ------------------------------ EVENTOS (lectura) -----------------------------
function Read-EventsGui([int]$n) {
    $out = New-Object System.Collections.ArrayList
    if (Test-Path $Script:EvFile) {
        foreach ($ln in @(Get-Content -Path $Script:EvFile -Tail $n -Encoding UTF8 -ErrorAction SilentlyContinue)) {
            try { [void]$out.Add((ConvertFrom-Json (([string]$ln).TrimStart([char]0xFEFF)))) } catch {}
        }
    }
    return @($out)
}

function Update-Feed {
    try {
        if (-not (Test-Path $Script:EvFile)) { return }
        $lw = (Get-Item $Script:EvFile).LastWriteTime
        if ($lw -eq $Script:FeedStamp) { return }
        $Script:FeedStamp = $lw
        $ev = @(Read-EventsGui 40)
        for ($i = $ev.Count - 1; $i -ge 0; $i--) {
            $e = $ev[$i]
            if (@('OK', 'WARN', 'FAIL') -contains [string]$e.l) {
                $txt = ('ULTIMA ACCION  [{0}]  {1}: {2}' -f ([string]$e.t).Substring(11, 8), $e.a, $e.m)
                if ($txt.Length -gt 118) { $txt = $txt.Substring(0, 118) + '...' }
                $Script:Feed = $txt
                $Script:FeedLevel = [string]$e.l
                return
            }
        }
    } catch {}
}

# ============================ VENTANA DE EJECUCION ============================
function Rtb-Write($rtb, [string]$text, [string]$fg, [string]$bg, [bool]$nl) {
    if ($text.StartsWith("`r")) {
        $start = $rtb.Text.LastIndexOf("`n") + 1
        if ($start -lt $rtb.TextLength) {
            $rtb.Select($start, $rtb.TextLength - $start)
            $rtb.SelectedText = ''
        }
        $text = $text.Substring(1)
    }
    $rtb.SelectionStart = $rtb.TextLength
    $rtb.SelectionLength = 0
    $rtb.SelectionColor = (Map-Color $fg $true)
    $rtb.SelectionBackColor = (Map-Color $bg $false)
    $rtb.SelectedText = $text
    if ($nl) {
        $rtb.SelectionStart = $rtb.TextLength
        $rtb.SelectionLength = 0
        $rtb.SelectionBackColor = $Script:CRtbBg
        $rtb.SelectedText = "`n"
    }
    $rtb.SelectionStart = $rtb.TextLength
    $rtb.ScrollToCaret()
}

function Clear-WipeLeftovers {
    try {
        foreach ($d in [System.IO.DriveInfo]::GetDrives()) {
            if (([string]$d.DriveType -eq 'Fixed') -and $d.IsReady) {
                $p = Join-Path $d.RootDirectory.FullName 'EFSTMPWP'
                if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue }
            }
        }
    } catch {}
}

# Pregunta del proceso hijo: Si/No como cuadro de Windows, el resto como cuadro de texto
function Runner-Ask($ctx, [string]$prompt) {
    $ctx.Busy = $true
    $ans = ''
    try {
        $m = [regex]::Match($prompt, '\[(S/n|s/N)\]\s*$')
        if ($m.Success) {
            $q = $prompt.Substring(0, $m.Index).Trim()
            $def = [System.Windows.Forms.MessageBoxDefaultButton]::Button1
            if ($m.Groups[1].Value -ceq 's/N') { $def = [System.Windows.Forms.MessageBoxDefaultButton]::Button2 }
            $r = [System.Windows.Forms.MessageBox]::Show($ctx.Form, $q, 'NET-SHIELD', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question, $def)
            if ($r -eq [System.Windows.Forms.DialogResult]::Yes) { $ans = 's' } else { $ans = 'n' }
        } else {
            $ans = [Microsoft.VisualBasic.Interaction]::InputBox($prompt.Trim(), 'NET-SHIELD', '')
        }
    } finally { $ctx.Busy = $false }
    Rtb-Write $ctx.Rtb ('  > ' + $ans) 'DarkGray' '' $true
    $ctx.Proc.Send($ans)
}

function Runner-Handle($ctx, [string]$line) {
    if ($line.StartsWith('@@W|')) {
        $p = $line.Substring(4).Split([char]'|')
        if ($p.Count -lt 4) { return }
        $text = ''
        try { $text = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($p[3])) } catch {}
        $nl = ($p[2] -ne '1')
        if (-not $nl) {
            $tt = $text.Trim()
            if (($p[1] -eq 'Green') -and ($tt -eq 'OK')) { $ctx.Ok++ }
            elseif (($p[1] -eq 'Yellow') -and ($tt -eq 'WARN')) { $ctx.Warn++ }
            elseif (($p[1] -eq 'DarkRed') -and ($tt -eq 'FAIL')) { $ctx.Fail++ }
        }
        Rtb-Write $ctx.Rtb $text $p[0] $p[1] $nl
    }
    elseif ($line.StartsWith('@@CLS')) { $ctx.Rtb.Clear() }
    elseif ($line.StartsWith('@@IN|')) {
        $pr = ''
        try { $pr = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($line.Substring(5))) } catch {}
        Runner-Ask $ctx $pr
    }
    elseif ($line.StartsWith('@@ERR|')) { Rtb-Write $ctx.Rtb $line.Substring(6) 'Red' '' $true }
    elseif ($line.StartsWith('@@')) { }
    else { Rtb-Write $ctx.Rtb $line '' '' $true }
}

function Runner-Finish($ctx) {
    $ctx.Finished = $true
    $ctx.Timer.Stop()
    $ctx.Pb.Visible = $false
    $ctx.BStop.Enabled = $false
    $code = $ctx.Proc.ExitCode
    $txt = ('Terminado  -  {0} OK, {1} avisos, {2} fallos' -f $ctx.Ok, $ctx.Warn, $ctx.Fail)
    if ($ctx.Killed) { $txt = 'Detenido por ti  -  ' + $txt }
    elseif ($code -ne 0) { $txt = ('Termino con codigo {0}  -  ' -f $code) + $txt }
    $col = 'Green'
    if ($ctx.Fail -gt 0) { $col = 'Red' } elseif ($ctx.Warn -gt 0) { $col = 'Yellow' }
    $ctx.Lbl.Text = $txt
    $ctx.Lbl.ForeColor = (Map-Color $col $true)
    $ctx.Form.Text = 'NET-SHIELD  -  ' + $ctx.Title + '   [terminado]'
    Rtb-Write $ctx.Rtb '' '' '' $true
    Rtb-Write $ctx.Rtb ('=== ' + $txt + ' ===') $col '' $true
    Log-Gui ('herramienta {0}: {1}' -f $ctx.Act, $txt)
}

function Runner-Tick($ctx) {
    if ($ctx.Busy -or $ctx.InTick) { return }
    $ctx.InTick = $true
    try {
        $line = $null
        $n = 0
        while (($n -lt 300) -and $ctx.Proc.Q.TryDequeue([ref]$line)) {
            $n++
            Runner-Handle $ctx ([string]$line)
            $line = $null
        }
        if ((-not $ctx.Finished) -and $ctx.StopAt -and (-not $ctx.Proc.Done) -and ((((Get-Date) - $ctx.StopAt)).TotalSeconds -gt 3)) {
            $ctx.Proc.KillTree()
            $ctx.Killed = $true
            if ($ctx.Act -eq 'wipe') { Clear-WipeLeftovers }
        }
        if ((-not $ctx.Finished) -and $ctx.Proc.Done) {
            [void]$ctx.Proc.Finish()
            $line = $null
            while ($ctx.Proc.Q.TryDequeue([ref]$line)) { Runner-Handle $ctx ([string]$line); $line = $null }
            Runner-Finish $ctx
        }
    } catch {
        Log-Gui ('runner: ' + $_.Exception.Message)
    } finally { $ctx.InTick = $false }
}

function Open-Runner([string]$title, [string]$act, [string]$arg, [bool]$modal, $owner) {
    $eng = Join-Path $Here 'netshield.ps1'
    if (-not (Test-Path $eng)) { Msg-Box ('Falta netshield.ps1 en: ' + $Here) 'Error'; return }

    $ctx = @{ Act = $act; Title = $title; Ok = 0; Warn = 0; Fail = 0; Finished = $false; Busy = $false; InTick = $false; StopAt = $null; Killed = $false }

    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'NET-SHIELD  -  ' + $title
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterParent
    $f.ClientSize = [System.Drawing.Size]::new((Px 900), (Px 600))
    $f.MinimumSize = [System.Drawing.Size]::new((Px 640), (Px 420))
    $f.BackColor = $Script:cBg
    Set-FormBasics $f ([string]$Script:ActTopic[$act])
    $f.Tag = $ctx
    $ctx.Form = $f

    $rtb = New-Object System.Windows.Forms.RichTextBox
    $rtb.Dock = [System.Windows.Forms.DockStyle]::Fill
    $rtb.ReadOnly = $true
    $rtb.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $rtb.BackColor = $Script:CRtbBg
    $rtb.ForeColor = $Script:cSilver
    $rtb.Font = [System.Drawing.Font]::new('Consolas', [single]10)
    $rtb.WordWrap = $false
    $rtb.DetectUrls = $false
    $rtb.HideSelection = $false
    $ctx.Rtb = $rtb
    $f.Controls.Add($rtb)

    $bar = New-Object System.Windows.Forms.Panel
    $bar.Dock = [System.Windows.Forms.DockStyle]::Top
    $bar.Height = (Px 46)
    $bar.BackColor = $Script:cPanel
    $bStop = New-FlatButton 'DETENER' 12 8 110 30 $true
    $bCopy = New-FlatButton 'COPIAR' 130 8 100 30 $false
    $bSave = New-FlatButton 'GUARDAR INFORME' 238 8 150 30 $false
    $bClose = New-FlatButton 'CERRAR' 396 8 100 30 $false
    $ctx.BStop = $bStop
    $bStop.Add_Click({
        param($sender, $e)
        $c = $sender.FindForm().Tag
        if ($c.Finished) { return }
        try { New-Item -ItemType File -Path $Script:StopFile -Force | Out-Null } catch {}
        $c.StopAt = Get-Date
        $sender.Enabled = $false
        $c.Lbl.Text = 'Deteniendo...'
    })
    $bCopy.Add_Click({
        param($sender, $e)
        $c = $sender.FindForm().Tag
        try { [System.Windows.Forms.Clipboard]::SetText($c.Rtb.Text) } catch {}
    })
    $bSave.Add_Click({
        param($sender, $e)
        $c = $sender.FindForm().Tag
        $dlg = New-Object System.Windows.Forms.SaveFileDialog
        $dlg.Filter = 'Texto (*.txt)|*.txt'
        $dlg.FileName = ('NetShield-{0}-{1}.txt' -f $c.Act, (Get-Date -Format 'yyyyMMdd-HHmm'))
        $dlg.InitialDirectory = [Environment]::GetFolderPath('Desktop')
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            try { Set-Content -Path $dlg.FileName -Value $c.Rtb.Text -Encoding UTF8 } catch { Msg-Box ('No se pudo guardar: ' + $_.Exception.Message) 'Error' }
        }
    })
    $bClose.Add_Click({ param($sender, $e) $sender.FindForm().Close() })
    $bar.Controls.Add($bStop)
    $bar.Controls.Add($bCopy)
    $bar.Controls.Add($bSave)
    $bar.Controls.Add($bClose)
    $f.Controls.Add($bar)

    $ss = New-Object System.Windows.Forms.StatusStrip
    $ss.BackColor = $Script:cPanel
    $lbl = New-Object System.Windows.Forms.ToolStripStatusLabel
    $lbl.Text = 'Ejecutando...'
    $lbl.ForeColor = $Script:cSilver
    $lbl.Spring = $true
    $lbl.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $pb = New-Object System.Windows.Forms.ToolStripProgressBar
    $pb.Style = [System.Windows.Forms.ProgressBarStyle]::Marquee
    $pb.MarqueeAnimationSpeed = 30
    $pb.Width = (Px 160)
    [void]$ss.Items.Add($lbl)
    [void]$ss.Items.Add($pb)
    $f.Controls.Add($ss)
    $ctx.Lbl = $lbl
    $ctx.Pb = $pb

    $tm = New-Object System.Windows.Forms.Timer
    $tm.Interval = 100
    $tm.Tag = $ctx
    $tm.Add_Tick({ param($sender, $e) Runner-Tick $sender.Tag })
    $ctx.Timer = $tm

    $f.Add_FormClosing({
        param($sender, $e)
        $c = $sender.Tag
        if ($c -and (-not $c.Finished)) {
            $r = [System.Windows.Forms.MessageBox]::Show($sender, 'La herramienta sigue en marcha. Detenerla y cerrar la ventana?', 'NET-SHIELD', [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning)
            if ($r -ne [System.Windows.Forms.DialogResult]::Yes) { $e.Cancel = $true; return }
            $c.Proc.KillTree()
            $c.Killed = $true
            if ($c.Act -eq 'wipe') { Clear-WipeLeftovers }
        }
        try { $c.Timer.Stop() } catch {}
    })

    Remove-Item $Script:StopFile -Force -ErrorAction SilentlyContinue
    $argLine = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Run {1} -Gui' -f $eng, $act
    if ($arg) { $argLine += (' -Arg "{0}"' -f ($arg -replace '"', "'")) }
    $proc = New-Object NsProc
    $ctx.Proc = $proc
    try {
        $proc.Start($Script:PsExe, $argLine)
    } catch {
        Msg-Box ('No se pudo iniciar la herramienta: ' + $_.Exception.Message) 'Error'
        return
    }
    $tm.Start()
    Log-Gui ('herramienta iniciada: ' + $act)
    if ($modal) { [void]$f.ShowDialog($owner) } else { $f.Show($owner) }
}

# =============================== INFORME ======================================
function Html-Enc([string]$s) { return [System.Net.WebUtility]::HtmlEncode($s) }

function Fill-State($ctx) {
    $lv = $ctx.LvState
    $lv.BeginUpdate()
    $lv.Items.Clear()
    $lv.Groups.Clear()
    $groups = @{}
    foreach ($r in @($ctx.Rows)) {
        if (-not $groups.ContainsKey($r.Cat)) {
            $grp = [System.Windows.Forms.ListViewGroup]::new([string]$r.Cat, [string]$r.Cat)
            [void]$lv.Groups.Add($grp)
            $groups[$r.Cat] = $grp
        }
        $it = [System.Windows.Forms.ListViewItem]::new([string]$r.State)
        [void]$it.SubItems.Add([string]$r.Item)
        [void]$it.SubItems.Add([string]$r.Detail)
        $it.ForeColor = (State-Color ([string]$r.State))
        $it.Group = $groups[$r.Cat]
        [void]$lv.Items.Add($it)
    }
    $lv.EndUpdate()
}

function Fill-History($ctx) {
    if ($ctx.Loading) { return }
    $ev = @($ctx.Events)
    $tool = [string]$ctx.Combo.SelectedItem
    $only = [bool]$ctx.ChkProb.Checked
    $lv = $ctx.LvHist
    $lv.BeginUpdate()
    $lv.Items.Clear()
    $count = 0
    for ($i = $ev.Count - 1; $i -ge 0; $i--) {
        $e = $ev[$i]
        if ($tool -and ($tool -ne 'Todas') -and ([string]$e.a -ne $tool)) { continue }
        if ($only -and (@('WARN', 'FAIL') -notcontains [string]$e.l)) { continue }
        $it = [System.Windows.Forms.ListViewItem]::new(([string]$e.t).Replace('T', ' '))
        [void]$it.SubItems.Add([string]$e.a)
        [void]$it.SubItems.Add([string]$e.l)
        [void]$it.SubItems.Add([string]$e.m)
        $it.ForeColor = (State-Color ([string]$e.l))
        [void]$lv.Items.Add($it)
        $count++
        if ($count -ge 1500) { break }
    }
    $lv.EndUpdate()
    $ctx.HistCount = $count
}

function Report-Status($ctx) {
    $rows = @($ctx.Rows)
    $nf = @($rows | Where-Object { $_.State -eq 'FAIL' }).Count
    $nw = @($rows | Where-Object { $_.State -eq 'WARN' }).Count
    $ctx.Lbl.Text = ('Actualizado {0}   -   {1} elementos ({2} fallos, {3} avisos)   -   historial: {4} eventos' -f (Get-Date -Format 'HH:mm:ss'), $rows.Count, $nf, $nw, @($ctx.Events).Count)
}

function Report-Refresh($ctx) {
    $ctx.Events = @(Read-EventsGui 1500)
    $ctx.Loading = $true
    $sel = [string]$ctx.Combo.SelectedItem
    $ctx.Combo.Items.Clear()
    [void]$ctx.Combo.Items.Add('Todas')
    foreach ($a in @($ctx.Events | ForEach-Object { [string]$_.a } | Where-Object { $_ } | Sort-Object -Unique)) { [void]$ctx.Combo.Items.Add($a) }
    $idx = $ctx.Combo.Items.IndexOf($sel)
    if ($idx -lt 0) { $idx = 0 }
    $ctx.Combo.SelectedIndex = $idx
    $ctx.Loading = $false
    Fill-History $ctx

    if ($ctx.Proc -and (-not $ctx.Proc.Done)) { return }
    $ctx.NewRows = New-Object System.Collections.ArrayList
    $eng = Join-Path $Here 'netshield.ps1'
    $proc = New-Object NsProc
    $ctx.Proc = $proc
    try {
        $proc.Start($Script:PsExe, ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -Run report -Gui' -f $eng))
    } catch {
        $ctx.Lbl.Text = 'No se pudo leer el estado: ' + $_.Exception.Message
        return
    }
    $ctx.Pb.Visible = $true
    $ctx.Lbl.Text = 'Leyendo el estado del sistema...'
    $ctx.Timer.Start()
}

function Report-Tick($ctx) {
    if ($ctx.InTick) { return }
    $ctx.InTick = $true
    try {
        $line = $null
        while ($ctx.Proc.Q.TryDequeue([ref]$line)) {
            $l = [string]$line
            if ($l.StartsWith('@@S|')) {
                $p = $l.Substring(4).Split([char]'|')
                if ($p.Count -ge 4) {
                    $d = ''
                    try { $d = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($p[3])) } catch {}
                    [void]$ctx.NewRows.Add([pscustomobject]@{ Cat = $p[0]; Item = $p[1]; State = $p[2]; Detail = $d })
                }
            }
            $line = $null
        }
        if ($ctx.Proc.Done) {
            [void]$ctx.Proc.Finish()
            $line = $null
            while ($ctx.Proc.Q.TryDequeue([ref]$line)) {
                $l = [string]$line
                if ($l.StartsWith('@@S|')) {
                    $p = $l.Substring(4).Split([char]'|')
                    if ($p.Count -ge 4) {
                        $d = ''
                        try { $d = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($p[3])) } catch {}
                        [void]$ctx.NewRows.Add([pscustomobject]@{ Cat = $p[0]; Item = $p[1]; State = $p[2]; Detail = $d })
                    }
                }
                $line = $null
            }
            $ctx.Timer.Stop()
            $ctx.Pb.Visible = $false
            if ($ctx.NewRows.Count -gt 0) {
                $ctx.Rows = @($ctx.NewRows)
                Fill-State $ctx
                Report-Status $ctx
            } else {
                $ctx.Lbl.Text = 'No se pudo leer el estado (mira gui.log).'
            }
        }
    } catch {
        Log-Gui ('informe: ' + $_.Exception.Message)
    } finally { $ctx.InTick = $false }
}

function Export-Report($ctx) {
    $rows = @($ctx.Rows)
    $ev = @($ctx.Events)
    $nOk = @($rows | Where-Object { $_.State -eq 'OK' }).Count
    $nW = @($rows | Where-Object { $_.State -eq 'WARN' }).Count
    $nF = @($rows | Where-Object { $_.State -eq 'FAIL' }).Count
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('<!doctype html><html lang="es"><head><meta charset="utf-8"><title>Informe NET-SHIELD</title><style>')
    [void]$sb.AppendLine('body{background:#050605;color:#c9d1d3;font-family:Segoe UI,Arial,sans-serif;margin:28px}')
    [void]$sb.AppendLine('h1{color:#00f060;margin:0 0 4px 0}h2{border-bottom:2px solid #0b6b36;padding-bottom:4px;margin-top:30px}')
    [void]$sb.AppendLine('table{border-collapse:collapse;width:100%}td,th{padding:5px 10px;border-bottom:1px solid #18201b;text-align:left;font-size:13px;vertical-align:top}')
    [void]$sb.AppendLine('th{color:#6d777a}.OK{color:#00f060}.WARN{color:#f2d43d}.FAIL{color:#ff5a60}.INFO,.INICIO,.FIN{color:#c9d1d3}.sub{color:#6d777a}')
    [void]$sb.AppendLine('</style></head><body>')
    [void]$sb.AppendLine('<h1>NET-SHIELD v3.0 - Informe de estado y acciones</h1>')
    [void]$sb.AppendLine(('<div class="sub">Equipo {0} - usuario {1} - generado {2}</div>' -f (Html-Enc $env:COMPUTERNAME), (Html-Enc $env:USERNAME), (Get-Date -Format 'yyyy-MM-dd HH:mm')))
    [void]$sb.AppendLine(('<p><span class="OK">{0} correctos</span> - <span class="WARN">{1} avisos</span> - <span class="FAIL">{2} fallos</span></p>' -f $nOk, $nW, $nF))
    [void]$sb.AppendLine('<h2>Estado actual</h2><table><tr><th>Estado</th><th>Area</th><th>Elemento</th><th>Detalle</th></tr>')
    foreach ($r in $rows) {
        [void]$sb.AppendLine(('<tr class="{0}"><td>{0}</td><td>{1}</td><td>{2}</td><td>{3}</td></tr>' -f (Html-Enc ([string]$r.State)), (Html-Enc ([string]$r.Cat)), (Html-Enc ([string]$r.Item)), (Html-Enc ([string]$r.Detail))))
    }
    [void]$sb.AppendLine('</table><h2>Historial de acciones (ultimas 300)</h2><table><tr><th>Hora</th><th>Herramienta</th><th>Nivel</th><th>Detalle</th></tr>')
    $n = 0
    for ($i = $ev.Count - 1; ($i -ge 0) -and ($n -lt 300); $i--) {
        $e = $ev[$i]
        [void]$sb.AppendLine(('<tr class="{0}"><td>{1}</td><td>{2}</td><td>{0}</td><td>{3}</td></tr>' -f (Html-Enc ([string]$e.l)), (Html-Enc (([string]$e.t).Replace('T', ' '))), (Html-Enc ([string]$e.a)), (Html-Enc ([string]$e.m))))
        $n++
    }
    [void]$sb.AppendLine('</table></body></html>')
    $path = Join-Path ([Environment]::GetFolderPath('Desktop')) ('Informe-NetShield-{0}.html' -f (Get-Date -Format 'yyyyMMdd-HHmm'))
    [System.IO.File]::WriteAllText($path, $sb.ToString(), (New-Object System.Text.UTF8Encoding($true)))
    $ctx.Lbl.Text = 'Informe guardado en el Escritorio: ' + (Split-Path $path -Leaf)
    try { Start-Process -FilePath $path | Out-Null } catch {}
}

function Show-ReportPane($ctx, [string]$which) {
    if ($which -eq 'state') { $ctx.LvState.Visible = $true; $ctx.PnlHist.Visible = $false }
    else { $ctx.LvState.Visible = $false; $ctx.PnlHist.Visible = $true }
}

function Open-Report {
    $ctx = @{ Rows = @(); Events = @(); NewRows = $null; Loading = $false; InTick = $false; Proc = $null; HistCount = 0 }

    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'NET-SHIELD  -  Informe de estado y acciones'
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterParent
    $f.ClientSize = [System.Drawing.Size]::new((Px 1000), (Px 640))
    $f.MinimumSize = [System.Drawing.Size]::new((Px 760), (Px 420))
    $f.BackColor = $Script:cBg
    Set-FormBasics $f 'informe'
    $f.Tag = $ctx
    $ctx.Form = $f

    $content = New-Object System.Windows.Forms.Panel
    $content.Dock = [System.Windows.Forms.DockStyle]::Fill
    $content.BackColor = $Script:cBg

    # --- estado (agrupado por areas) ---
    $lvS = New-DarkListView
    [void]$lvS.Columns.Add('Estado', (Px 70))
    [void]$lvS.Columns.Add('Elemento', (Px 240))
    [void]$lvS.Columns.Add('Detalle', (Px 640))
    $lvS.ShowGroups = $true
    $ctx.LvState = $lvS

    # --- historial ---
    $pnlH = New-Object System.Windows.Forms.Panel
    $pnlH.Dock = [System.Windows.Forms.DockStyle]::Fill
    $pnlH.Visible = $false
    $lvH = New-DarkListView
    [void]$lvH.Columns.Add('Hora', (Px 150))
    [void]$lvH.Columns.Add('Herramienta', (Px 160))
    [void]$lvH.Columns.Add('Nivel', (Px 70))
    [void]$lvH.Columns.Add('Detalle', (Px 560))
    $ctx.LvHist = $lvH
    $flt = New-Object System.Windows.Forms.Panel
    $flt.Dock = [System.Windows.Forms.DockStyle]::Top
    $flt.Height = (Px 38)
    $flt.BackColor = $Script:cPanel
    $lb = New-Object System.Windows.Forms.Label
    $lb.Text = 'Herramienta:'
    $lb.ForeColor = $Script:cSilver
    $lb.AutoSize = $true
    $lb.Location = [System.Drawing.Point]::new((Px 12), (Px 11))
    $combo = New-Object System.Windows.Forms.ComboBox
    $combo.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
    $combo.Location = [System.Drawing.Point]::new((Px 100), (Px 7))
    $combo.Width = (Px 220)
    $chk = New-Object System.Windows.Forms.CheckBox
    $chk.Text = 'Solo avisos y fallos'
    $chk.ForeColor = $Script:cSilver
    $chk.AutoSize = $true
    $chk.Location = [System.Drawing.Point]::new((Px 340), (Px 9))
    $ctx.Combo = $combo
    $ctx.ChkProb = $chk
    $combo.Add_SelectedIndexChanged({ param($sender, $e) Fill-History ($sender.FindForm().Tag) })
    $chk.Add_CheckedChanged({ param($sender, $e) Fill-History ($sender.FindForm().Tag) })
    $flt.Controls.Add($lb)
    $flt.Controls.Add($combo)
    $flt.Controls.Add($chk)
    $pnlH.Controls.Add($lvH)
    $pnlH.Controls.Add($flt)
    $ctx.PnlHist = $pnlH

    $content.Controls.Add($lvS)
    $content.Controls.Add($pnlH)
    $f.Controls.Add($content)

    # --- barra superior ---
    $bar = New-Object System.Windows.Forms.Panel
    $bar.Dock = [System.Windows.Forms.DockStyle]::Top
    $bar.Height = (Px 46)
    $bar.BackColor = $Script:cPanel
    $b1 = New-FlatButton 'ESTADO' 12 8 100 30 $false
    $b2 = New-FlatButton 'HISTORIAL' 120 8 110 30 $false
    $b3 = New-FlatButton 'ACTUALIZAR' 248 8 110 30 $false
    $b4 = New-FlatButton 'EXPORTAR INFORME' 366 8 160 30 $false
    $b5 = New-FlatButton 'CERRAR' 534 8 100 30 $false
    $b1.Add_Click({ param($sender, $e) Show-ReportPane ($sender.FindForm().Tag) 'state' })
    $b2.Add_Click({ param($sender, $e) Show-ReportPane ($sender.FindForm().Tag) 'hist' })
    $b3.Add_Click({ param($sender, $e) Report-Refresh ($sender.FindForm().Tag) })
    $b4.Add_Click({
        param($sender, $e)
        $c = $sender.FindForm().Tag
        try { Export-Report $c } catch { Msg-Box ('No se pudo exportar: ' + $_.Exception.Message) 'Error' }
    })
    $b5.Add_Click({ param($sender, $e) $sender.FindForm().Close() })
    foreach ($b in @($b1, $b2, $b3, $b4, $b5)) { $bar.Controls.Add($b) }
    $f.Controls.Add($bar)

    $ss = New-Object System.Windows.Forms.StatusStrip
    $ss.BackColor = $Script:cPanel
    $lbl = New-Object System.Windows.Forms.ToolStripStatusLabel
    $lbl.Text = 'Cargando...'
    $lbl.ForeColor = $Script:cSilver
    $lbl.Spring = $true
    $lbl.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $pb = New-Object System.Windows.Forms.ToolStripProgressBar
    $pb.Style = [System.Windows.Forms.ProgressBarStyle]::Marquee
    $pb.MarqueeAnimationSpeed = 30
    $pb.Width = (Px 160)
    [void]$ss.Items.Add($lbl)
    [void]$ss.Items.Add($pb)
    $f.Controls.Add($ss)
    $ctx.Lbl = $lbl
    $ctx.Pb = $pb

    $tm = New-Object System.Windows.Forms.Timer
    $tm.Interval = 150
    $tm.Tag = $ctx
    $tm.Add_Tick({ param($sender, $e) Report-Tick $sender.Tag })
    $ctx.Timer = $tm
    $f.Add_FormClosing({
        param($sender, $e)
        $c = $sender.Tag
        try { $c.Timer.Stop() } catch {}
        try { if ($c.Proc -and (-not $c.Proc.Done)) { $c.Proc.KillTree() } } catch {}
    })

    $f.Add_Shown({ param($sender, $e) Report-Refresh ($sender.Tag) })
    $f.Show($Script:Form)
}

# ============================ GESTOR DE IPs BLOQUEADAS ========================
function Test-FwAllOn {
    $ok = $true
    foreach ($p in @('DomainProfile', 'StandardProfile', 'PublicProfile')) {
        $v = (Get-ItemProperty ('HKLM:\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\' + $p) -Name EnableFirewall -ErrorAction SilentlyContinue).EnableFirewall
        if ($v -ne 1) { $ok = $false }
    }
    return $ok
}

function Get-BlockedRows {
    $rows = @()
    $outMap = @{}
    foreach ($r in @(Get-NetFirewallRule -Name 'NETSHIELD_IP_OUTBOUND_*' -ErrorAction SilentlyContinue)) { $outMap[[string]$r.Description] = $r }
    foreach ($r in @(Get-NetFirewallRule -Name 'NETSHIELD_IP_INBOUND_*' -ErrorAction SilentlyContinue)) {
        $a = [string]$r.Description
        $o = $outMap[$a]
        $inOk = (([string]$r.Enabled -eq 'True') -and ([string]$r.Action -eq 'Block'))
        $outOk = [bool]($o -and ([string]$o.Enabled -eq 'True') -and ([string]$o.Action -eq 'Block'))
        $rows += [pscustomobject]@{ Addr = $a; In = $inOk; Out = $outOk }
    }
    return $rows
}

function Fill-BlockList($ctx) {
    $lv = $ctx.Lv
    $ctx.Form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    try {
        $rows = @(Get-BlockedRows)
        $fwOn = Test-FwAllOn
        $lv.BeginUpdate()
        $lv.Items.Clear()
        foreach ($r in ($rows | Sort-Object Addr)) {
            $it = [System.Windows.Forms.ListViewItem]::new([string]$r.Addr)
            $ti = 'FALTA'; if ($r.In) { $ti = 'ACTIVA' }
            $to = 'FALTA'; if ($r.Out) { $to = 'ACTIVA' }
            [void]$it.SubItems.Add($ti)
            [void]$it.SubItems.Add($to)
            $st = 'BLOQUEADA (verificada)'
            $it.ForeColor = $Script:cGreen
            if (-not ($r.In -and $r.Out)) { $st = 'INCOMPLETA: vuelve a bloquearla'; $it.ForeColor = $Script:cWarn }
            elseif (-not $fwOn) { $st = 'Regla activa, pero el FIREWALL esta apagado'; $it.ForeColor = $Script:cWarn }
            [void]$it.SubItems.Add($st)
            [void]$lv.Items.Add($it)
        }
        $lv.EndUpdate()
        $ctx.Lbl.Text = ('{0} IPs / rangos bloqueados   -   actualizado {1}' -f $rows.Count, (Get-Date -Format 'HH:mm:ss'))
    } catch {
        $ctx.Lbl.Text = 'No se pudo leer el firewall: ' + $_.Exception.Message
    } finally { $ctx.Form.Cursor = [System.Windows.Forms.Cursors]::Default }
}

function Block-Submit($c) {
    $t = $c.Txt.Text.Trim()
    if (-not $t) { $c.Lbl.Text = 'Escribe una IP (ej. 185.220.101.4) o un rango (ej. 185.220.101.0/24)'; return }
    Open-Runner 'Bloquear IP' 'blockadd' $t $true $c.Form
    $c.Txt.Text = ''
    Fill-BlockList $c
}

function Open-BlockManager {
    $ctx = @{}
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'NET-SHIELD  -  IPs bloqueadas'
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterParent
    $f.ClientSize = [System.Drawing.Size]::new((Px 860), (Px 580))
    $f.MinimumSize = [System.Drawing.Size]::new((Px 720), (Px 420))
    $f.BackColor = $Script:cBg
    Set-FormBasics $f 'bloquear'
    $f.Tag = $ctx
    $ctx.Form = $f

    $lv = New-DarkListView
    [void]$lv.Columns.Add('IP / rango', (Px 260))
    [void]$lv.Columns.Add('Entrada', (Px 90))
    [void]$lv.Columns.Add('Salida', (Px 90))
    [void]$lv.Columns.Add('Estado', (Px 330))
    $ctx.Lv = $lv
    $f.Controls.Add($lv)

    $bot = New-Object System.Windows.Forms.Panel
    $bot.Dock = [System.Windows.Forms.DockStyle]::Bottom
    $bot.Height = (Px 52)
    $bot.BackColor = $Script:cPanel
    $bDel = New-FlatButton 'DESBLOQUEAR SELECCIONADAS' 12 10 220 32 $true
    $bImp = New-FlatButton 'IMPORTAR LISTA...' 240 10 150 32 $false
    $bRef = New-FlatButton 'ACTUALIZAR' 398 10 110 32 $false
    $bRep = New-FlatButton 'VER INFORME' 516 10 120 32 $false
    $bCls = New-FlatButton 'CERRAR' 644 10 100 32 $false
    $bDel.Add_Click({
        param($sender, $e)
        $c = $sender.FindForm().Tag
        $sel = @($c.Lv.SelectedItems | ForEach-Object { [string]$_.Text })
        if ($sel.Count -eq 0) { $c.Lbl.Text = 'Selecciona antes una o varias IPs de la lista'; return }
        Open-Runner 'Desbloquear IP' 'blockdel' ($sel -join ';') $true $c.Form
        Fill-BlockList $c
    })
    $bImp.Add_Click({
        param($sender, $e)
        $c = $sender.FindForm().Tag
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Filter = 'Texto (*.txt)|*.txt|Todos los archivos (*.*)|*.*'
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            Open-Runner 'Importar lista de IPs' 'blockimport' $dlg.FileName $true $c.Form
            Fill-BlockList $c
        }
    })
    $bRef.Add_Click({ param($sender, $e) Fill-BlockList ($sender.FindForm().Tag) })
    $bRep.Add_Click({ param($sender, $e) Open-Report })
    $bCls.Add_Click({ param($sender, $e) $sender.FindForm().Close() })
    foreach ($b in @($bDel, $bImp, $bRef, $bRep, $bCls)) { $bot.Controls.Add($b) }
    $f.Controls.Add($bot)

    $top = New-Object System.Windows.Forms.Panel
    $top.Dock = [System.Windows.Forms.DockStyle]::Top
    $top.Height = (Px 96)
    $top.BackColor = $Script:cPanel
    $l1 = New-Object System.Windows.Forms.Label
    $l1.Text = 'IP o rango a bloquear  (puedes poner varias separadas por coma):'
    $l1.ForeColor = $Script:cGreen
    $l1.AutoSize = $true
    $l1.Location = [System.Drawing.Point]::new((Px 12), (Px 10))
    $txt = New-Object System.Windows.Forms.TextBox
    $txt.Location = [System.Drawing.Point]::new((Px 12), (Px 36))
    $txt.Width = (Px 560)
    $txt.Font = [System.Drawing.Font]::new('Consolas', [single]11)
    $txt.BackColor = $Script:cPanel
    $txt.ForeColor = $Script:cSilver
    $ctx.Txt = $txt
    $bAdd = New-FlatButton 'BLOQUEAR' 584 34 130 32 $true
    $bAdd.Add_Click({ param($sender, $e) Block-Submit ($sender.FindForm().Tag) })
    $txt.Add_KeyDown({
        param($sender, $e)
        if ($e.KeyCode -eq [System.Windows.Forms.Keys]::Enter) { $e.SuppressKeyPress = $true; Block-Submit ($sender.FindForm().Tag) }
    })
    $l2 = New-Object System.Windows.Forms.Label
    $l2.Text = 'Cada bloqueo se verifica y queda en el informe. Se bloquea la entrada y la salida.'
    $l2.ForeColor = $Script:cGray
    $l2.AutoSize = $true
    $l2.Location = [System.Drawing.Point]::new((Px 12), (Px 72))
    $top.Controls.Add($l1)
    $top.Controls.Add($txt)
    $top.Controls.Add($bAdd)
    $top.Controls.Add($l2)
    $f.Controls.Add($top)

    $ss = New-Object System.Windows.Forms.StatusStrip
    $ss.BackColor = $Script:cPanel
    $lbl = New-Object System.Windows.Forms.ToolStripStatusLabel
    $lbl.Text = 'Cargando...'
    $lbl.ForeColor = $Script:cSilver
    $lbl.Spring = $true
    $lbl.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    [void]$ss.Items.Add($lbl)
    $f.Controls.Add($ss)
    $ctx.Lbl = $lbl

    $f.Add_Shown({ param($sender, $e) Fill-BlockList ($sender.Tag) })
    $f.Show($Script:Form)
}

# ===================== VENTANA DE OPCIONES (anti-espia, kill-switch) ==========
function Open-ChoiceWindow([string]$title, [string]$desc, $choices, [string]$topic) {
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'NET-SHIELD  -  ' + $title
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterParent
    $f.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $f.MaximizeBox = $false
    $f.MinimizeBox = $false
    $h = 100 + (52 * @($choices).Count)
    $f.ClientSize = [System.Drawing.Size]::new((Px 540), (Px $h))
    $f.BackColor = $Script:cBg
    Set-FormBasics $f $topic

    $l = New-Object System.Windows.Forms.Label
    $l.Text = $desc
    $l.ForeColor = $Script:cSilver
    $l.BackColor = $Script:cBg
    $l.Font = [System.Drawing.Font]::new('Segoe UI', [single]9.5)
    $l.Location = [System.Drawing.Point]::new((Px 14), (Px 12))
    $l.Size = [System.Drawing.Size]::new((Px 512), (Px 64))
    $f.Controls.Add($l)

    $y = 84
    foreach ($c in @($choices)) {
        $b = New-FlatButton ([string]$c.Text) 14 $y 512 42 ([bool]$c.Danger)
        $b.Tag = ([string]$c.Act + '|' + [string]$c.Title)
        $b.Add_Click({
            param($sender, $e)
            $p = ([string]$sender.Tag).Split([char]'|')
            Open-Runner $p[1] $p[0] '' $true ($sender.FindForm())
        })
        $f.Controls.Add($b)
        $y += 52
    }
    $f.Show($Script:Form)
}

function Open-SpyWindow {
    $desc = 'Detecta los ataques ACTIVOS tipicos de alguien de tu red local: ARP spoofing, desvio de ruta, DNS y HTTPS falsos, DHCP/IPv6 falsos, proxys y accesos remotos. Quien solo ESCUCHA sin tocar la red no deja huella: contra eso sirven HTTPS, VPN y WPA2/WPA3.'
    $choices = @(
        @{ Text = 'ESCANEO COMPLETO ANTI-ESPIONAJE'; Act = 'spyscan'; Title = 'Anti-espia: escaneo completo'; Danger = $false },
        @{ Text = 'VIGILANCIA EN VIVO (alarma si alguien suplanta a tu router)'; Act = 'spywatch'; Title = 'Anti-espia: vigilancia en vivo'; Danger = $false },
        @{ Text = 'FIJAR LA MAC DE MI ROUTER (anti ARP-spoofing, hasta reiniciar)'; Act = 'spypin'; Title = 'Anti-espia: fijar MAC del router'; Danger = $false },
        @{ Text = 'QUITAR LA MAC FIJADA'; Act = 'spyunpin'; Title = 'Anti-espia: quitar MAC fijada'; Danger = $false },
        @{ Text = 'GUARDAR ESTA RED COMO DE CONFIANZA (referencia)'; Act = 'spyref'; Title = 'Anti-espia: guardar referencia'; Danger = $false }
    )
    Open-ChoiceWindow 'Anti-espia' $desc $choices 'antiespia'
}

function Open-KillWindow {
    $desc = 'Corta la conexion al instante si sospechas de un ataque, o la restablece. Despues de cada accion se muestra el estado real de los adaptadores.'
    $choices = @(
        @{ Text = 'CORTAR EL ADAPTADOR PRINCIPAL'; Act = 'killcut'; Title = 'Kill-switch: cortar principal'; Danger = $true },
        @{ Text = 'CORTAR TODOS LOS ADAPTADORES (aislamiento total)'; Act = 'killall'; Title = 'Kill-switch: aislamiento total'; Danger = $true },
        @{ Text = 'RECONECTAR TODO LO CORTADO'; Act = 'killback'; Title = 'Kill-switch: reconectar'; Danger = $false }
    )
    Open-ChoiceWindow 'Kill-switch' $desc $choices 'killswitch'
}

# =============================================================================
#  BIBLIOTECA DE AYUDA  (marcado: # titulo, ## apartado, - lista, ! aviso, > consejo)
# =============================================================================
$Script:ActTopic = @{
    shield = 'escudo'; radar = 'radar'; block = 'bloquear'; blockadd = 'bloquear'; blockdel = 'bloquear'; blockimport = 'bloquear'
    kill = 'killswitch'; killcut = 'killswitch'; killall = 'killswitch'; killback = 'killswitch'; restore = 'restaurar'
    audit = 'auditoria'; lan = 'lan'; spy = 'antiespia'; spyscan = 'antiespia'; spywatch = 'antiespia'; spypin = 'antiespia'
    spyunpin = 'antiespia'; spyref = 'antiespia'; ram = 'ram'; wipe = 'borrado'; clean = 'temporales'; debloat = 'desbloater'
    unbloat = 'desbloater'; report = 'informe'; adapter = 'primeros'; menu = 'primeros'
}

$Script:Hints = @{
    shield  = "ESCUDO TOTAL`nBlinda tu red de una vez: DNS seguras y cifradas, firewall, bloqueo de ping, aislamiento de la red local y cierre de fugas (NetBIOS, LLMNR, SMBv1). Eliges módulos o un perfil y se guarda copia para deshacerlo."
    radar   = "RADAR DE RED`nMuestra en tiempo real qué programas usan tu red: conexiones activas, puertos abiertos y UDP de juegos. Marca en rojo los que corren desde carpetas sospechosas."
    block   = "BLOQUEAR IPs`nGestor de IPs bloqueadas. Bloquea una IP o un rango (entrada y salida), verifica que la regla está activa y te deja desbloquear o importar listas."
    kill    = "KILL-SWITCH`nCorta la conexión al instante (adaptador principal o todos) y la restablece cuando quieras. Muestra el estado real de los adaptadores."
    restore = "RESTAURAR RED`nDevuelve DNS, MAC, firewall, servicios y ajustes de red a como estaban antes del Escudo total."
    audit   = "AUDITORÍA`nPuntúa la seguridad de tu red: firewall, SMBv1, LLMNR, NetBIOS, DNS, escritorio remoto, antivirus y Wi-Fi."
    lan     = "DISPOSITIVOS EN TU LAN`nEscanea tu red local y lista los equipos conectados con su IP y MAC. Sirve para detectar intrusos en tu Wi-Fi."
    spy     = "ANTI-ESPÍA`nDetecta ataques activos de alguien de tu red: ARP spoofing, desvío de ruta, DNS y HTTPS falsos, DHCP/IPv6 falsos, proxys y accesos remotos."
    ram     = "OPTIMIZAR RAM`nLibera memoria caché y compacta procesos dormidos. Útil justo antes de abrir un juego pesado."
    wipe    = "BORRADO SEGURO`nSobrescribe el espacio libre del disco para que los archivos ya borrados no se puedan recuperar. No toca tus archivos actuales. Puede tardar horas."
    clean   = "LIMPIAR TEMPORALES`nElimina archivos temporales, volcados de errores y vacía la papelera."
    debloat = "QUITAR BASURA DE WINDOWS`nDesactiva widgets, noticias y tiempo, publicidad, Bing en el buscador, Edge pesado, telemetría y Copilot/Recall. Reversible."
    unbloat = "RESTAURAR WINDOWS`nDeshace los ajustes de QUITAR BASURA DE WINDOWS y devuelve cada valor al original."
    menu    = "MENÚ CONSOLA`nAbre el menú clásico en modo texto con todas las herramientas."
    report  = "INFORME Y ESTADO`nEstado actual de todo lo que toca la suite e historial de acciones. Se puede exportar a HTML."
    exit    = "SALIR`nCierra NET-SHIELD. Los cambios ya aplicados se mantienen."
    theme   = "TEMA`nCambia el color neón de toda la interfaz. Hay 7 temas: Mr. Robot, Cyberpunk, Neón Azul, Matrix, Synthwave, Fuego y Plata."
    mini    = "MODO MINI`nPasa a un panel pequeño y flotante con mini relojes. Doble clic sobre él para volver."
    help    = "AYUDA`nBiblioteca de ayuda: cómo funciona cada herramienta, glosario, preguntas frecuentes y solución de problemas."
    settings = "AJUSTES`nTema, efectos visuales, sonido, bandeja del sistema, alarma ARP y opciones del modo mini."
}

$Script:HelpTopics = @(
    @{ Id = 'primeros'; Group = 'EMPEZAR'; Title = 'Primeros pasos'; Body = @'
# Primeros pasos
NET-SHIELD es una suite de seguridad, privacidad y rendimiento para Windows 10 y 11. Reúne en un solo panel las herramientas para blindar tu red, vigilar quién se conecta, limpiar el equipo y acelerarlo.
## Lo mínimo que debes saber
- Todo se hace desde los botones del panel. Cada herramienta se abre en su propia ventana y deja un informe de lo que ha hecho.
- Antes de cambiar nada importante, NET-SHIELD guarda tu configuración original. RESTAURAR RED lo deja todo como estaba.
- Pasa el ratón por cualquier botón para ver para qué sirve. Pulsa F1 en cualquier ventana para abrir esta ayuda.
## Por dónde empezar
- Pulsa ESCUDO TOTAL y elige el perfil BÁSICO (es el más seguro).
- Abre AUDITORÍA para ver tu puntuación de seguridad.
- Con ANTI-ESPÍA comprueba si alguien de tu red intercepta tu tráfico.
! NET-SHIELD necesita permisos de administrador. Windows te los pedirá al abrirlo.
> Consejo: guarda la red como "de confianza" (ANTI-ESPÍA) cuando estés en casa. Así te avisará si cambia la MAC de tu router.
'@
    },
    @{ Id = 'funcionamiento'; Group = 'EMPEZAR'; Title = 'Cómo funciona NET-SHIELD'; Body = @'
# Cómo funciona NET-SHIELD
El programa tiene dos piezas:
- El panel gráfico (relojes, botones y ventanas) que ves.
- El motor, un script de PowerShell que hace el trabajo real. Cada vez que pulsas un botón, el panel lanza el motor en segundo plano y muestra su salida en una ventana.
## Qué ocurre al pulsar un botón
- Se abre una ventana con la salida en directo: verde = correcto, amarillo = aviso, rojo = fallo.
- Si la herramienta necesita que decidas algo, te lo pregunta con un cuadro de Windows.
- Al terminar, la ventana se queda abierta con el resultado. Puedes copiarlo o guardarlo.
- Todo queda anotado en el historial (botón INFORME Y ESTADO).
## Privacidad
- NET-SHIELD no envía datos a ningún servidor ni tiene telemetría.
- Solo sale a Internet para consultar tu IP pública y para las pruebas de DNS y HTTPS del anti-espía.
- Solo toca configuración de Windows (firewall, DNS, servicios y registro), siempre con copia para deshacerlo.
'@
    },
    @{ Id = 'seguridad'; Group = 'EMPEZAR'; Title = 'Copias de seguridad y deshacer'; Body = @'
# Copias de seguridad y cómo deshacer todo
## Qué se guarda
- Escudo total: la configuración original de DNS, MAC, firewall, tipo de red, servicios, NetBIOS y ajustes de registro. Se guarda una sola vez (la primera) para no pisar el original.
- Quitar basura de Windows: el valor anterior de cada ajuste y el estado de los servicios.
- Opcionalmente, un punto de restauración de Windows antes de aplicar el Escudo.
## Cómo deshacerlo
- Red: botón RESTAURAR RED.
- Windows: botón RESTAURAR WINDOWS.
- IPs bloqueadas: en BLOQUEAR IPs, selecciónalas y pulsa DESBLOQUEAR.
! SMBv1 no se reactiva al restaurar: Windows moderno lo trae desactivado por seguridad.
! Los cambios de MAC y de LLMNR/mDNS pueden necesitar reiniciar el equipo para completarse.
> Si algo va mal y no puedes abrir el programa: Panel de control > Recuperación > Abrir Restaurar sistema.
'@
    },
    @{ Id = 'escudo'; Group = 'DEFENSA DE RED'; Title = 'Escudo total'; Body = @'
# Escudo total
Aplica de una vez varias medidas de protección. En la ventana de opciones eliges qué módulos quieres o usas un perfil.
## Módulos
- Limpiar cachés: vacía la caché DNS y ARP.
- DNS seguras + DNS cifrado (DoH): cambia tus servidores DNS por Cloudflare o Quad9 y, si tu Windows lo soporta, cifra las consultas.
- Firewall: activa los tres perfiles y bloquea las conexiones entrantes por defecto.
- Bloquear ping: tu equipo deja de responder a pings IPv4 e IPv6.
- Aislar la red local: marca la red como Pública y desactiva el descubrimiento de redes, compartir archivos e impresoras y los servicios SSDP, UPnP y Function Discovery.
- Cerrar fugas: desactiva NetBIOS, LLMNR, mDNS y SMBv1.
- Navegadores: apaga el descubrimiento de Chromecast en Chrome y Edge.
- MAC aleatoria: cambia la dirección MAC del adaptador y lo reinicia.
- Resetear Winsock: repara la pila de red (requiere reiniciar).
- Punto de restauración: crea un punto de restauración de Windows antes de empezar.
## Perfiles
- Básico: cachés, DNS, firewall, ping y fugas. El más seguro para empezar.
- Gaming: DNS rápida sin filtro, firewall y fugas. No bloquea el ping ni toca la red local ni UPnP, que necesitan muchos juegos.
- Privacidad: Básico más aislamiento de red y navegadores.
- Máximo: todo, incluida la MAC aleatoria.
! El aislamiento de la red local puede impedirte ver impresoras, carpetas compartidas o dispositivos de casa (Chromecast, DLNA). Usa el perfil Gaming o RESTAURAR RED si lo necesitas.
! Cambiar la MAC puede desconectarte de redes que filtran por MAC.
> Todo se puede deshacer con RESTAURAR RED.
'@
    },
    @{ Id = 'radar'; Group = 'DEFENSA DE RED'; Title = 'Radar de red'; Body = @'
# Radar de red
Muestra qué programas están usando tu red.
## Qué ves
- TCP establecidas: conexiones activas, agrupadas por programa, con sus destinos.
- TCP escuchando: puertos de tu equipo visibles desde la red.
- UDP abiertos: lo que usan juegos, voz y P2P.
- En rojo: programas que se ejecutan desde Temp, Descargas o Public. Es una pista, no un veredicto.
## Modo en vivo
Se actualiza cada 3 segundos hasta que pulses DETENER.
> Si un programa que no conoces mantiene muchas conexiones, búscalo en Internet por su nombre antes de cerrarlo.
'@
    },
    @{ Id = 'bloquear'; Group = 'DEFENSA DE RED'; Title = 'Bloquear IPs'; Body = @'
# Bloquear IPs
Añade reglas al Firewall de Windows que bloquean una IP o un rango, tanto de entrada como de salida.
## Cómo se usa
- Escribe la IP (185.220.101.4) o un rango (185.220.101.0/24). Puedes poner varias separadas por comas.
- Pulsa BLOQUEAR. La ventana de resultados comprueba que las reglas están activas (VERIFICADO).
- La lista muestra cada IP con su estado: BLOQUEADA (verificada), INCOMPLETA o firewall apagado.
- Para quitarlas, selecciónalas y pulsa DESBLOQUEAR. También puedes importar una lista desde un .txt (una IP por línea).
## Protecciones
- No deja bloquear direcciones reservadas.
- Avisa si el bloqueo incluye tu router o tu DNS, porque cortaría tu Internet.
! Las reglas solo actúan si el firewall está encendido. Si ves ese aviso, usa ESCUDO TOTAL.
'@
    },
    @{ Id = 'killswitch'; Group = 'DEFENSA DE RED'; Title = 'Kill-switch'; Body = @'
# Kill-switch
Corta la conexión al instante si sospechas de un ataque, y la restablece cuando quieras.
- Cortar el adaptador principal: apaga el Wi-Fi o el Ethernet que estés usando.
- Cortar todos: aislamiento total de los adaptadores físicos.
- Reconectar: reactiva lo que se cortó y comprueba que vuelve la conexión.
Después de cada acción se muestra el estado real de los adaptadores.
! Con la red cortada no podrás descargar ni abrir páginas. Usa RECONECTAR cuando termines.
'@
    },
    @{ Id = 'restaurar'; Group = 'DEFENSA DE RED'; Title = 'Restaurar red'; Body = @'
# Restaurar red
Devuelve la red a como estaba antes del Escudo total: DNS, MAC, firewall, tipo de red, servicios, NetBIOS, LLMNR/mDNS y ajustes de navegadores.
- Si existe la copia original, se usa esa.
- Si no existe (por ejemplo, vienes de una versión antigua), aplica los valores de fábrica de Windows.
- Te pregunta si quieres eliminar también las IPs que bloqueaste.
> Si tras el Escudo no ves impresoras o carpetas compartidas, este es el botón.
'@
    },
    @{ Id = 'auditoria'; Group = 'DEFENSA DE RED'; Title = 'Auditoría de seguridad'; Body = @'
# Auditoría de seguridad
Revisa tu equipo y te da una puntuación. No cambia nada.
## Qué comprueba
- Firewall activo en los tres perfiles y con la entrada bloqueada por defecto.
- SMBv1, LLMNR y NetBIOS desactivados.
- DNS seguras (Cloudflare o Quad9).
- Escritorio remoto (RDP) desactivado.
- Servicios SSDP/UPnP detenidos.
- Red marcada como Pública.
- Antivirus de Windows en tiempo real.
- Cifrado del Wi-Fi (avisa si es abierto o WEP).
> Un fallo no siempre es un problema: marcar la red como Pública, por ejemplo, es más seguro fuera de casa pero incómodo en casa.
'@
    },
    @{ Id = 'lan'; Group = 'DEFENSA DE RED'; Title = 'Dispositivos en tu red'; Body = @'
# Dispositivos en tu red
Escanea tu red local (los 254 equipos de tu subred) y lista los dispositivos conectados con su IP y su MAC.
- Marca cuál es tu router y cuáles usan una MAC aleatoria (móviles modernos).
- Dice si cada equipo responde al ping.
> Si ves un dispositivo que no reconoces, cambia la clave del Wi-Fi en el router.
! Algunos equipos no responden al ping pero aparecen igualmente en la tabla ARP.
'@
    },
    @{ Id = 'antiespia'; Group = 'DEFENSA DE RED'; Title = 'Anti-espía'; Body = @'
# Anti-espía
Detecta los ataques ACTIVOS típicos de alguien de tu red local.
## Comprobaciones del escaneo completo
- ARP: si otro equipo usa la MAC de tu router, o si esa MAC cambió respecto a tu referencia (ARP spoofing).
- Ruta: si tu tráfico pasa por otro equipo antes de llegar al router.
- DHCP e IPv6: si algo distinto de tu router reparte direcciones o es tu puerta de enlace IPv6 (técnica "mitm6").
- DNS: si interceptan tus consultas o te desvían dominios conocidos a IPs locales.
- HTTPS: si los certificados de varias webs son válidos y de emisores públicos normales.
- Proxy, script PAC y archivo hosts.
- Capturadores de red y programas de control remoto en tu equipo.
- Quién está conectado a tu PC ahora mismo.
## Otras opciones
- Vigilancia en vivo: alarma sonora si cambia la MAC de tu router.
- Fijar la MAC del router: protege contra ARP spoofing hasta que reinicies.
- Guardar la red como de confianza: crea la referencia para comparar en el futuro.
! Un espía que solo ESCUCHA sin tocar la red no deja huella y no se puede detectar desde aquí. Contra eso sirven HTTPS, una VPN y el cifrado WPA2/WPA3 del Wi-Fi.
! Puede haber falsos positivos: repetidores o mesh, routers con control parental o un antivirus que escanea HTTPS.
'@
    },
    @{ Id = 'ram'; Group = 'RENDIMIENTO Y PRIVACIDAD'; Title = 'Optimizar RAM'; Body = @'
# Optimizar RAM
Compacta la memoria de los procesos y vacía la caché de memoria en reposo (standby). Muestra cuánta RAM libre había antes y después.
! Windows ya gestiona la memoria por sí mismo. Esta herramienta sirve sobre todo justo antes de abrir un juego o programa pesado.
! Los programas abiertos pueden tardar un instante en recuperar lo que se les quitó.
'@
    },
    @{ Id = 'borrado'; Group = 'RENDIMIENTO Y PRIVACIDAD'; Title = 'Borrado seguro del espacio libre'; Body = @'
# Borrado seguro del espacio libre
Cuando borras un archivo, sus datos siguen en el disco hasta que otro archivo los sobrescribe, y por eso se pueden recuperar. Esta herramienta sobrescribe todo el espacio vacío con datos basura (3 pasadas) para que lo ya borrado no se pueda recuperar.
- No toca ninguno de tus archivos actuales.
- Elige el disco y confirma. Puedes pararlo con DETENER.
## Discos duros y SSD
- Disco duro (HDD): el borrado es fiable.
- SSD y NVMe: el controlador reparte las escrituras, así que sobrescribir puede dejar celdas sin tocar y gasta vida útil. Al final se hace TRIM. Para SSD lo realmente fiable es cifrar el disco con BitLocker.
! Puede tardar horas en discos grandes. Cierra programas y descargas antes: el disco se llena al 100 % de forma temporal.
> Si lo detienes, NET-SHIELD elimina los archivos temporales que deja el borrado.
'@
    },
    @{ Id = 'temporales'; Group = 'RENDIMIENTO Y PRIVACIDAD'; Title = 'Limpiar temporales'; Body = @'
# Limpiar temporales
Elimina los archivos temporales del usuario y de Windows, los volcados de errores y vacía la papelera. Muestra el espacio liberado.
- Los archivos que estén en uso se saltan solos.
'@
    },
    @{ Id = 'desbloater'; Group = 'RENDIMIENTO Y PRIVACIDAD'; Title = 'Quitar basura de Windows'; Body = @'
# Quitar basura de Windows
Desactiva funciones molestas de Windows. Eliges qué grupos aplicar.
## Grupos
- Widgets, Noticias e intereses y Tiempo en la barra de tareas.
- Edge pesado: arranque rápido, segundo plano, barra lateral, noticias y compras.
- Búsqueda de Windows: sin resultados de Bing ni "destacados".
- Publicidad, apps promocionadas y sugerencias en Inicio y pantalla de bloqueo.
- Telemetría, historial de actividad y servicios de diagnóstico.
- Copilot, Recall (análisis con IA) y el icono de Chat.
- Optimización de entrega: que Windows no suba actualizaciones a otros PC.
## Edge WebView2
NET-SHIELD NO elimina Edge WebView2. Lo usan Teams, Office, Outlook y muchos programas, y quitarlo los rompería. Solo se ajusta el navegador Edge.
! Una gran actualización de Windows puede reponer algunos ajustes: vuelve a ejecutarlo.
> Se guarda el valor original de cada ajuste. RESTAURAR WINDOWS lo deshace todo.
'@
    },
    @{ Id = 'relojes'; Group = 'EL PANEL'; Title = 'Relojes e indicadores'; Body = @'
# Relojes e indicadores
## Relojes
- CPU: carga del procesador.
- RAM: memoria en uso (y gigas usados/totales).
- RED: velocidad de bajada. La escala se adapta sola; debajo aparece la de subida.
- DISCO: ocupación del disco del sistema.
- La zona roja empieza al 85 %.
## Luces
- ESCUDO: encendida si has aplicado el Escudo total.
- FIREWALL: encendida si el firewall está activo en los tres perfiles.
- RED: hay conexión.
- ARP-GUARD: vigila la MAC de tu router. Se pone roja y suena una alarma si cambia.
- KILL-SWITCH: se pone roja si la red está cortada.
## Líneas inferiores
- La última acción realizada con su resultado, y datos del adaptador, IP, router y tiempo encendido.
'@
    },
    @{ Id = 'informe'; Group = 'EL PANEL'; Title = 'Informe y estado'; Body = @'
# Informe y estado
## Estado
Lista agrupada de todo lo que toca la suite: escudo, firewall, IPs bloqueadas (con su verificación), DNS, MAC, kill-switch, aislamiento, desbloater, anti-espía y la última vez que corrió cada herramienta.
## Historial
Todas las acciones con hora, herramienta, nivel y detalle. Puedes filtrar por herramienta o ver solo avisos y fallos.
## Exportar
EXPORTAR INFORME crea un archivo HTML en el Escritorio con el estado y el historial, listo para guardar o imprimir.
'@
    },
    @{ Id = 'temas'; Group = 'EL PANEL'; Title = 'Temas y efectos'; Body = @'
# Temas y efectos
## Temas
Hay siete temas neón: Mr. Robot, Cyberpunk, Neón Azul, Matrix, Synthwave, Fuego y Plata. Cámbialos con el botón TEMA (siguiente tema) o desde AJUSTES (elegir uno).
## Efectos
Líneas de barrido tipo monitor antiguo, rejilla, brillo y glitch ocasional del título. Si tu equipo va justo o prefieres un aspecto más limpio, desactívalos en AJUSTES.
'@
    },
    @{ Id = 'mini'; Group = 'EL PANEL'; Title = 'Modo mini y bandeja'; Body = @'
# Modo mini y bandeja del sistema
## Modo mini
Un panel pequeño y flotante con cuatro mini relojes, las luces de estado y atajos. Arrástralo con el ratón. Doble clic para volver al panel completo. Puedes dejarlo siempre encima y ajustar su transparencia en AJUSTES.
## Bandeja del sistema
NET-SHIELD tiene un icono junto al reloj de Windows. Con clic derecho: abrir el panel, modo mini, escudo, ayuda o salir. Si activas "Cerrar a la bandeja" en AJUSTES, al cerrar la ventana el programa sigue vigilando en segundo plano. La alarma ARP aparece como notificación.
'@
    },
    @{ Id = 'ajustes'; Group = 'EL PANEL'; Title = 'Ajustes'; Body = @'
# Ajustes
- Tema: color neón de la interfaz.
- Efectos visuales: barrido, glitch y rejilla.
- Sonido: pitidos de aviso y alarmas.
- Cerrar a la bandeja: la X oculta la ventana en lugar de salir.
- Alarma ARP-GUARD: vigila si cambia la MAC de tu router.
- Mini siempre encima y transparencia del modo mini.
Los ajustes se guardan en %ProgramData%\NetShield\ajustes.json.
'@
    },
    @{ Id = 'atajos'; Group = 'EL PANEL'; Title = 'Atajos de teclado'; Body = @'
# Atajos de teclado
- F1: abre la ayuda (en el tema de la ventana en la que estés).
- Enter: en el gestor de IPs bloquea la IP escrita.
- Ctrl+F: en la ayuda, enfoca el buscador.
'@
    },
    @{ Id = 'glosario'; Group = 'REFERENCIA'; Title = 'Glosario'; Body = @'
# Glosario
- ARP: protocolo que asocia direcciones IP con direcciones MAC dentro de tu red. Es fácil de engañar (ARP spoofing).
- ARP spoofing: un equipo se hace pasar por tu router para ver o alterar tu tráfico.
- DNS: la "guía telefónica" de Internet: convierte nombres (google.com) en direcciones IP.
- DoH (DNS sobre HTTPS): cifra las consultas DNS para que nadie en el camino las lea ni las cambie.
- Firewall: filtro que decide qué conexiones entran y salen de tu equipo.
- ICMP / ping: mensajes para comprobar si un equipo responde.
- LLMNR, mDNS y NetBIOS: protocolos antiguos de resolución de nombres en red local. Se pueden usar para suplantar equipos.
- MAC: dirección física única de tu tarjeta de red.
- MITM (hombre en el medio): un atacante que se coloca entre tú y tu router.
- SMBv1: versión antigua y vulnerable del protocolo de compartir archivos de Windows.
- SSDP / UPnP: protocolos que anuncian y abren puertos automáticamente en tu red.
- TLS / certificado: lo que protege las conexiones HTTPS. Un certificado no válido puede indicar que alguien intercepta.
- WPAD / PAC: forma de configurar un proxy automáticamente; puede ser abusada.
- Standby (memoria en espera): caché de memoria que Windows puede soltar al instante.
- TRIM: orden que avisa a un SSD de qué bloques ya no se usan.
'@
    },
    @{ Id = 'faq'; Group = 'REFERENCIA'; Title = 'Preguntas frecuentes'; Body = @'
# Preguntas frecuentes
## ¿Es seguro? ¿Rompe algo?
Cada cambio importante guarda antes un respaldo y se puede deshacer. Lo más probable que notes es perder la visibilidad de impresoras y carpetas compartidas tras el aislamiento de red.
## ¿Me protege de un hacker profesional?
Reduce mucho la superficie de ataque y detecta ataques activos habituales, pero ninguna herramienta ofrece seguridad total. Mantén Windows actualizado y usa contraseñas fuertes.
## ¿Por qué pide administrador?
Para cambiar firewall, DNS, servicios y registro. Sin permisos no podría hacer su trabajo.
## ¿Funciona sin Internet?
Sí, casi todo. Solo necesitan conexión la IP pública y algunas pruebas del anti-espía.
## ¿Puedo usarlo en una red que no es mía?
Solo en tus propios equipos y redes. Las herramientas están pensadas para proteger lo tuyo.
## ¿Por qué mi antivirus lo marca?
Porque cambia el firewall, la MAC o el registro, cosas que también hacen los virus. Es un falso positivo de comportamiento; añade NET-SHIELD a las excepciones si confías en él.
'@
    },
    @{ Id = 'problemas'; Group = 'REFERENCIA'; Title = 'Solución de problemas'; Body = @'
# Solución de problemas
## El panel no se abre
- Abre NetShield.exe (o netshield.bat) como administrador y acepta el aviso de Windows.
- Mira el error en %ProgramData%\NetShield\gui.log.
- Prueba el menú de consola: netshield.bat consola.
## Tras el Escudo no tengo Internet
- Pulsa RESTAURAR RED.
- Si usas una VPN, puede entrar en conflicto con las DNS: restaura y vuelve a aplicar el perfil Gaming.
## Una herramienta termina en FAIL
Lee el motivo en la ventana: suele ser un permiso, un servicio que no existe en tu versión de Windows o una política de empresa. Copia el mensaje y busca la causa.
## No veo mis impresoras o carpetas compartidas
Es efecto del aislamiento de red. Usa RESTAURAR RED o aplica el perfil Gaming.
## El antivirus bloquea el programa
Añade la carpeta de NET-SHIELD y %ProgramData%\NetShield a las exclusiones.
'@
    },
    @{ Id = 'archivos'; Group = 'REFERENCIA'; Title = 'Archivos y carpetas'; Body = @'
# Archivos y carpetas
Todo se guarda en %ProgramData%\NetShield:
- estado.json: copia original de tu red (para RESTAURAR RED).
- debloat.json: valores originales de Windows (para RESTAURAR WINDOWS).
- referencia.json: MAC de confianza de tu router.
- eventos.jsonl: historial de acciones.
- ajustes.json: tus ajustes del panel.
- netshield.log y gui.log: registros técnicos.
- corte.txt: adaptadores cortados por el kill-switch.
Las reglas del firewall creadas empiezan por NETSHIELD_.
'@
    },
    @{ Id = 'legal'; Group = 'REFERENCIA'; Title = 'Aviso legal'; Body = @'
# Aviso legal
NET-SHIELD se ofrece "tal cual", sin garantía de ningún tipo. Úsalo bajo tu responsabilidad y solo en equipos y redes de tu propiedad o con autorización expresa de su titular.
- Modifica la configuración de Windows. Aunque guarda copias para deshacerlo, haz tus propias copias de seguridad de lo importante.
- Las herramientas de detección son orientativas: no garantizan encontrar todos los ataques ni evitan los falsos positivos.
- El borrado seguro es irreversible sobre los datos ya borrados.
- Esta suite no recopila ni envía información personal.
'@
    }
)

# =============================================================================
#  ICONO, AYUDA, ACERCA DE, BIENVENIDA, AJUSTES, ESCUDO, MODO MINI, BANDEJA
# =============================================================================
$Script:AppIcon = $null
$Script:Tray = $null
$Script:MiniForm = $null
$Script:HelpForm = $null
$Script:ReallyExit = $false

function New-AppIcon {
    $bmp = [System.Drawing.Bitmap]::new(32, 32)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $pts = [System.Drawing.PointF[]]@(
        [System.Drawing.PointF]::new(16, 2), [System.Drawing.PointF]::new(29, 7), [System.Drawing.PointF]::new(29, 17),
        [System.Drawing.PointF]::new(16, 30), [System.Drawing.PointF]::new(3, 17), [System.Drawing.PointF]::new(3, 7)
    )
    $fill = [System.Drawing.SolidBrush]::new((Blend $Script:cGreen $Script:cBg 0.18))
    $g.FillPolygon($fill, $pts)
    $pen = [System.Drawing.Pen]::new($Script:cGreen, [single]2)
    $g.DrawPolygon($pen, $pts)
    $pen2 = [System.Drawing.Pen]::new($Script:cAccent2, [single]2.2)
    $g.DrawLine($pen2, 10, 16, 14, 21)
    $g.DrawLine($pen2, 14, 21, 22, 10)
    $fill.Dispose(); $pen.Dispose(); $pen2.Dispose(); $g.Dispose()
    $ic = [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
    return $ic
}

function Set-FormBasics($f, [string]$topic) {
    try { if ($Script:AppIcon) { $f.Icon = $Script:AppIcon } } catch {}
    $f.AccessibleName = $topic
    $f.KeyPreview = $true
    $f.Add_KeyDown({
        param($sender, $e)
        if ($e.KeyCode -eq [System.Windows.Forms.Keys]::F1) { Open-Help ([string]$sender.AccessibleName); $e.Handled = $true }
    })
}

function Notify-Tray([string]$title, [string]$msg, [string]$kind) {
    if (-not $Script:Tray) { return }
    $ti = [System.Windows.Forms.ToolTipIcon]::Info
    if ($kind -eq 'Warning') { $ti = [System.Windows.Forms.ToolTipIcon]::Warning }
    $Script:Tray.ShowBalloonTip(6000, $title, $msg, $ti)
}

# ------------------------------- AYUDA ----------------------------------------
$Script:HelpFonts = @{}
function Get-HelpFont([string]$kind) {
    if (-not $Script:HelpFonts.ContainsKey($kind)) {
        switch ($kind) {
            'h1'   { $f = [System.Drawing.Font]::new('Consolas', [single]17, [System.Drawing.FontStyle]::Bold) }
            'h2'   { $f = [System.Drawing.Font]::new('Segoe UI Semibold', [single]11.5) }
            default { $f = [System.Drawing.Font]::new('Segoe UI', [single]10) }
        }
        $Script:HelpFonts[$kind] = $f
    }
    return $Script:HelpFonts[$kind]
}

function Help-Write($rtb, [string]$text, [string]$kind) {
    $rtb.SelectionStart = $rtb.TextLength
    $rtb.SelectionLength = 0
    $rtb.SelectionBullet = $false
    $rtb.SelectionIndent = 0
    $color = $Script:cSilver
    $fk = 'p'
    $prefix = ''
    $suffix = "`n"
    switch ($kind) {
        'h1'   { $fk = 'h1'; $color = $Script:cGreen; $suffix = "`n`n" }
        'h2'   { $fk = 'h2'; $color = $Script:cAccent2; $text = "`n" + $text }
        'li'   { $rtb.SelectionBullet = $true }
        'warn' { $color = $Script:cWarn; $prefix = 'AVISO   ' }
        'tip'  { $color = $Script:cGreen; $prefix = 'CONSEJO   ' }
        'blank' { $suffix = "`n"; $text = '' }
    }
    $rtb.SelectionFont = (Get-HelpFont $fk)
    $rtb.SelectionColor = $color
    $rtb.SelectedText = ($prefix + $text + $suffix)
    $rtb.SelectionBullet = $false
}

function Render-Help($rtb, [string]$body) {
    $rtb.Clear()
    foreach ($ln in ($body -split "`r?`n")) {
        $t = [string]$ln
        if ($t.StartsWith('## ')) { Help-Write $rtb $t.Substring(3) 'h2' }
        elseif ($t.StartsWith('# ')) { Help-Write $rtb $t.Substring(2) 'h1' }
        elseif ($t.StartsWith('- ')) { Help-Write $rtb $t.Substring(2) 'li' }
        elseif ($t.StartsWith('! ')) { Help-Write $rtb $t.Substring(2) 'warn' }
        elseif ($t.StartsWith('> ')) { Help-Write $rtb $t.Substring(2) 'tip' }
        elseif ($t.Trim() -eq '') { Help-Write $rtb '' 'blank' }
        else { Help-Write $rtb $t 'p' }
    }
    $rtb.SelectionStart = 0
    $rtb.ScrollToCaret()
}

function Get-HelpBody([string]$id) {
    foreach ($t in $Script:HelpTopics) { if ([string]$t.Id -eq $id) { return [string]$t.Body } }
    return ''
}

function Fill-HelpTree($ctx, [string]$filter) {
    $tree = $ctx.Tree
    $tree.BeginUpdate()
    $tree.Nodes.Clear()
    $pat = ''
    if ($filter) { $pat = [regex]::Escape($filter) }
    $groups = @{}
    foreach ($t in $Script:HelpTopics) {
        if ($pat -and (-not (([string]$t.Title -match $pat) -or ([string]$t.Body -match $pat)))) { continue }
        if (-not $groups.ContainsKey([string]$t.Group)) { $groups[[string]$t.Group] = $tree.Nodes.Add([string]$t.Group) }
        $n = $groups[[string]$t.Group].Nodes.Add([string]$t.Title)
        $n.Tag = [string]$t.Id
    }
    $tree.ExpandAll()
    $tree.EndUpdate()
}

function Select-HelpTopic($ctx, [string]$id) {
    if (-not $id) { $id = 'primeros' }
    foreach ($root in $ctx.Tree.Nodes) {
        foreach ($n in $root.Nodes) {
            if ([string]$n.Tag -eq $id) { $ctx.Tree.SelectedNode = $n; $n.EnsureVisible(); return }
        }
    }
    foreach ($root in $ctx.Tree.Nodes) {
        if ($root.Nodes.Count -gt 0) { $ctx.Tree.SelectedNode = $root.Nodes[0]; return }
    }
}

function Open-Help([string]$topic) {
    if ($Script:HelpForm -and (-not $Script:HelpForm.IsDisposed)) {
        $Script:HelpForm.Activate()
        Select-HelpTopic $Script:HelpForm.Tag $topic
        return
    }
    $ctx = @{}
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'NET-SHIELD  -  Biblioteca de ayuda'
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $f.ClientSize = [System.Drawing.Size]::new((Px 980), (Px 640))
    $f.MinimumSize = [System.Drawing.Size]::new((Px 720), (Px 420))
    $f.BackColor = $Script:cBg
    $f.Tag = $ctx
    $ctx.Form = $f
    try { if ($Script:AppIcon) { $f.Icon = $Script:AppIcon } } catch {}

    $rtb = New-Object System.Windows.Forms.RichTextBox
    $rtb.Dock = [System.Windows.Forms.DockStyle]::Fill
    $rtb.ReadOnly = $true
    $rtb.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $rtb.BackColor = $Script:CRtbBg
    $rtb.ForeColor = $Script:cSilver
    $rtb.DetectUrls = $false
    $rtb.HideSelection = $false
    $rtb.Margin = [System.Windows.Forms.Padding]::new(12)
    $ctx.Rtb = $rtb
    $f.Controls.Add($rtb)

    $left = New-Object System.Windows.Forms.Panel
    $left.Dock = [System.Windows.Forms.DockStyle]::Left
    $left.Width = (Px 300)
    $left.BackColor = $Script:cPanel
    $tree = New-Object System.Windows.Forms.TreeView
    $tree.Dock = [System.Windows.Forms.DockStyle]::Fill
    $tree.BackColor = $Script:cPanel
    $tree.ForeColor = $Script:cSilver
    $tree.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $tree.Font = [System.Drawing.Font]::new('Segoe UI', [single]10)
    $tree.HideSelection = $false
    $tree.ShowLines = $false
    $tree.FullRowSelect = $true
    $tree.ItemHeight = (Px 24)
    $ctx.Tree = $tree
    $search = New-Object System.Windows.Forms.TextBox
    $search.Dock = [System.Windows.Forms.DockStyle]::Top
    $search.Font = [System.Drawing.Font]::new('Consolas', [single]11)
    $search.BackColor = $Script:CRtbBg
    $search.ForeColor = $Script:cGreen
    $search.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $ctx.Search = $search
    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = 'BUSCAR EN LA AYUDA'
    $lbl.ForeColor = $Script:cGray
    $lbl.BackColor = $Script:cPanel
    $lbl.Dock = [System.Windows.Forms.DockStyle]::Top
    $lbl.Height = (Px 22)
    $lbl.Padding = [System.Windows.Forms.Padding]::new((Px 8), (Px 4), 0, 0)
    $lbl.Font = [System.Drawing.Font]::new('Consolas', [single]8.5, [System.Drawing.FontStyle]::Bold)
    $left.Controls.Add($tree)
    $left.Controls.Add($search)
    $left.Controls.Add($lbl)
    $f.Controls.Add($left)

    $bar = New-Object System.Windows.Forms.Panel
    $bar.Dock = [System.Windows.Forms.DockStyle]::Bottom
    $bar.Height = (Px 48)
    $bar.BackColor = $Script:cPanel
    $b1 = New-NeonButton 'ACERCA DE' 12 7 120 34 $false
    $b2 = New-NeonButton 'AVISO LEGAL' 140 7 120 34 $false
    $b3 = New-NeonButton 'CERRAR' 268 7 100 34 $false
    $b1.Add_Click({ param($sender, $e) Open-About })
    $b2.Add_Click({ param($sender, $e) Select-HelpTopic ($sender.FindForm().Tag) 'legal' })
    $b3.Add_Click({ param($sender, $e) $sender.FindForm().Close() })
    $bar.Controls.Add($b1); $bar.Controls.Add($b2); $bar.Controls.Add($b3)
    $f.Controls.Add($bar)

    $tree.Add_AfterSelect({
        param($sender, $e)
        $c = $sender.FindForm().Tag
        $id = [string]$e.Node.Tag
        if ($id) { Render-Help $c.Rtb (Get-HelpBody $id) }
    })
    $search.Add_TextChanged({
        param($sender, $e)
        $c = $sender.FindForm().Tag
        Fill-HelpTree $c $sender.Text
        if ($c.Tree.Nodes.Count -gt 0) { Select-HelpTopic $c '' }
    })
    $f.KeyPreview = $true
    $f.Add_KeyDown({
        param($sender, $e)
        if ($e.Control -and ($e.KeyCode -eq [System.Windows.Forms.Keys]::F)) { $sender.Tag.Search.Focus(); $e.Handled = $true }
    })
    $f.Add_FormClosed({ $Script:HelpForm = $null })

    Fill-HelpTree $ctx ''
    Select-HelpTopic $ctx $topic
    $Script:HelpForm = $f
    $f.Show()
}

function Open-About {
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'Acerca de NET-SHIELD'
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterParent
    $f.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $f.MaximizeBox = $false
    $f.MinimizeBox = $false
    $f.ClientSize = [System.Drawing.Size]::new((Px 520), (Px 330))
    $f.BackColor = $Script:cBg
    try { if ($Script:AppIcon) { $f.Icon = $Script:AppIcon } } catch {}
    $rtb = New-Object System.Windows.Forms.RichTextBox
    $rtb.Location = [System.Drawing.Point]::new((Px 14), (Px 14))
    $rtb.Size = [System.Drawing.Size]::new((Px 492), (Px 250))
    $rtb.ReadOnly = $true
    $rtb.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $rtb.BackColor = $Script:CRtbBg
    $f.Controls.Add($rtb)
    $os = ''
    try { $os = [string](Get-CimInstance Win32_OperatingSystem).Caption } catch {}
    $txt = "# NET-SHIELD v$($Script:AppVer)`nSuite de seguridad, privacidad y rendimiento para Windows.`n`n- Escudo de red, radar, bloqueo de IPs y kill-switch`n- Detector anti-espía, auditoría e informes`n- Optimización de RAM, borrado seguro y limpieza`n- Panel con relojes, temas neón y modo mini`n`n! Úsalo solo en equipos y redes de tu propiedad. Se ofrece sin garantía.`n`n- Sistema: $os`n- PowerShell: $($PSVersionTable.PSVersion)`n- Carpeta de datos: $DataDir"
    Render-Help $rtb $txt
    $b = New-NeonButton 'CERRAR' 210 276 100 34 $false
    $b.Add_Click({ param($sender, $e) $sender.FindForm().Close() })
    $f.Controls.Add($b)
    [void]$f.ShowDialog()
}

function Show-Welcome {
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'Bienvenido a NET-SHIELD'
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $f.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $f.MaximizeBox = $false
    $f.MinimizeBox = $false
    $f.ClientSize = [System.Drawing.Size]::new((Px 640), (Px 520))
    $f.BackColor = $Script:cBg
    try { if ($Script:AppIcon) { $f.Icon = $Script:AppIcon } } catch {}
    $rtb = New-Object System.Windows.Forms.RichTextBox
    $rtb.Location = [System.Drawing.Point]::new((Px 14), (Px 14))
    $rtb.Size = [System.Drawing.Size]::new((Px 612), (Px 410))
    $rtb.ReadOnly = $true
    $rtb.BorderStyle = [System.Windows.Forms.BorderStyle]::None
    $rtb.BackColor = $Script:CRtbBg
    $f.Controls.Add($rtb)
    Render-Help $rtb ((Get-HelpBody 'primeros') + "`n" + (Get-HelpBody 'legal'))
    $chk = New-Object System.Windows.Forms.CheckBox
    $chk.Text = 'No volver a mostrar esta pantalla'
    $chk.ForeColor = $Script:cSilver
    $chk.BackColor = $Script:cBg
    $chk.AutoSize = $true
    $chk.Checked = $true
    $chk.Location = [System.Drawing.Point]::new((Px 16), (Px 436))
    $f.Controls.Add($chk)
    $b1 = New-NeonButton 'ENTENDIDO, EMPEZAR' 330 468 170 40 $false
    $b2 = New-NeonButton 'ABRIR AYUDA' 508 468 120 40 $false
    $b1.Add_Click({ param($sender, $e) $sender.FindForm().Close() })
    $b2.Add_Click({ param($sender, $e) Open-Help 'primeros' })
    $f.Controls.Add($b1)
    $f.Controls.Add($b2)
    [void]$f.ShowDialog()
    if ($chk.Checked) { $Script:Cfg.bienvenida = $true; Save-Cfg }
}

# ------------------------------- AJUSTES --------------------------------------
function Apply-ThemeLive([string]$name) {
    Apply-Theme $name
    Init-Resources
    Init-ColMap
    $Script:Cfg.tema = $name
    Save-Cfg
    try {
        $Script:Form.BackColor = $Script:cBg
        $Script:PnlDash.BackColor = $Script:cBg
        $Script:PnlBtn.BackColor = $Script:cBg
        foreach ($c in $Script:PnlBtn.Controls) {
            try { $c.BackColor = $Script:cBg; $c.Invalidate() } catch {}
        }
        foreach ($c in $Script:PnlDash.Controls) {
            try { $c.BackColor = $Script:cBg; $c.Invalidate() } catch {}
        }
        foreach ($l in @($Script:SecLbl1, $Script:SecLbl2)) { if ($l) { $l.ForeColor = $Script:cGreen; $l.BackColor = $Script:cBg } }
        if ($Script:HintLbl) { $Script:HintLbl.ForeColor = $Script:cGray; $Script:HintLbl.BackColor = $Script:cBg }
        $Script:PnlDash.Invalidate()
        if ($Script:MiniForm -and (-not $Script:MiniForm.IsDisposed)) { $Script:MiniForm.BackColor = $Script:cBg; $Script:MiniForm.Invalidate() }
    } catch { Log-Gui ('tema: ' + $_.Exception.Message) }
}

function Restyle-Controls($container) {
    foreach ($c in $container.Controls) {
        try {
            if (($c -is [System.Windows.Forms.Label]) -or ($c -is [System.Windows.Forms.CheckBox]) -or ($c -is [System.Windows.Forms.TrackBar])) {
                $c.BackColor = $Script:cBg
                if ([string]$c.Tag -eq 'accent') { $c.ForeColor = $Script:cGreen } else { $c.ForeColor = $Script:cSilver }
            } elseif ($c -is [System.Windows.Forms.Panel]) {
                $c.BackColor = $Script:cBg
                $c.Invalidate()
            }
        } catch {}
    }
    $container.BackColor = $Script:cBg
}

function Next-Theme {
    $names = @($Script:Themes.Keys)
    $i = [array]::IndexOf($names, $Script:ThemeName)
    $i = ($i + 1) % $names.Count
    Apply-ThemeLive ([string]$names[$i])
}

function Open-Settings {
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'NET-SHIELD  -  Ajustes'
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterParent
    $f.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $f.MaximizeBox = $false
    $f.MinimizeBox = $false
    $f.ClientSize = [System.Drawing.Size]::new((Px 620), (Px 470))
    $f.BackColor = $Script:cBg
    Set-FormBasics $f 'ajustes'

    $l1 = New-Object System.Windows.Forms.Label
    $l1.Text = 'TEMA DE COLOR'
    $l1.ForeColor = $Script:cGreen
    $l1.BackColor = $Script:cBg
    $l1.Font = [System.Drawing.Font]::new('Consolas', [single]10, [System.Drawing.FontStyle]::Bold)
    $l1.AutoSize = $true
    $l1.Tag = 'accent'
    $l1.Location = [System.Drawing.Point]::new((Px 16), (Px 12))
    $f.Controls.Add($l1)
    $i = 0
    foreach ($name in @($Script:Themes.Keys)) {
        $col = $i % 4
        $row = [math]::Floor($i / 4)
        $b = New-NeonButton $name (16 + $col * 148) (38 + $row * 52) 140 44 $false
        $b.Name = 'theme:' + $name
        $b.Tag = $name
        $b.Add_Click({ param($sender, $e) Apply-ThemeLive ([string]$sender.Tag); Restyle-Controls ($sender.FindForm()) })
        $f.Controls.Add($b)
        $i++
    }

    $mk = {
        param($text, $y, $checked, $key)
        $c = New-Object System.Windows.Forms.CheckBox
        $c.Text = $text
        $c.ForeColor = $Script:cSilver
        $c.BackColor = $Script:cBg
        $c.AutoSize = $true
        $c.Checked = [bool]$checked
        $c.Tag = $key
        $c.Location = [System.Drawing.Point]::new((Px 20), (Px $y))
        $c.Add_CheckedChanged({
            param($sender, $e)
            $Script:Cfg[[string]$sender.Tag] = [bool]$sender.Checked
            Save-Cfg
            try { $Script:PnlDash.Invalidate() } catch {}
        })
        return $c
    }
    $f.Controls.Add((& $mk 'Efectos visuales (barrido, rejilla y glitch del título)' 160 $Script:Cfg.efectos 'efectos'))
    $f.Controls.Add((& $mk 'Sonido (pitidos de aviso y alarmas)' 190 $Script:Cfg.sonido 'sonido'))
    $f.Controls.Add((& $mk 'Cerrar a la bandeja del sistema (la X no sale del programa)' 220 $Script:Cfg.bandeja 'bandeja'))
    $f.Controls.Add((& $mk 'Alarma ARP-GUARD (vigila la MAC de tu router)' 250 $Script:Cfg.arp 'arp'))
    $f.Controls.Add((& $mk 'Modo mini siempre encima de las demás ventanas' 280 $Script:Cfg.miniArriba 'miniArriba'))

    $l2 = New-Object System.Windows.Forms.Label
    $l2.Text = 'Transparencia del modo mini'
    $l2.ForeColor = $Script:cSilver
    $l2.BackColor = $Script:cBg
    $l2.AutoSize = $true
    $l2.Location = [System.Drawing.Point]::new((Px 20), (Px 318))
    $f.Controls.Add($l2)
    $tb = New-Object System.Windows.Forms.TrackBar
    $tb.Minimum = 40
    $tb.Maximum = 100
    $tb.TickFrequency = 10
    $tb.Value = [int][math]::Min(100, [math]::Max(40, [int]$Script:Cfg.miniOpacidad))
    $tb.Location = [System.Drawing.Point]::new((Px 20), (Px 340))
    $tb.Size = [System.Drawing.Size]::new((Px 400), (Px 45))
    $tb.BackColor = $Script:cBg
    $tb.Add_ValueChanged({
        param($sender, $e)
        $Script:Cfg.miniOpacidad = [int]$sender.Value
        Save-Cfg
        try { if ($Script:MiniForm -and (-not $Script:MiniForm.IsDisposed)) { $Script:MiniForm.Opacity = ([double]$sender.Value / 100.0) } } catch {}
    })
    $f.Controls.Add($tb)

    $bh = New-NeonButton 'AYUDA' 16 410 110 40 $false
    $bc = New-NeonButton 'CERRAR' 494 410 110 40 $false
    $bh.Add_Click({ param($sender, $e) Open-Help 'ajustes' })
    $bc.Add_Click({ param($sender, $e) $sender.FindForm().Close() })
    $f.Controls.Add($bh)
    $f.Controls.Add($bc)
    [void]$f.ShowDialog($Script:Form)
}

# ----------------------- ESCUDO TOTAL: OPCIONES Y PERFILES --------------------
function Open-ShieldWindow {
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'NET-SHIELD  -  Escudo total'
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterParent
    $f.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $f.MaximizeBox = $false
    $f.MinimizeBox = $false
    $f.ClientSize = [System.Drawing.Size]::new((Px 600), (Px 560))
    $f.BackColor = $Script:cBg
    Set-FormBasics $f 'escudo'
    $ctx = @{ Chk = @{} }
    $f.Tag = $ctx

    $l = New-Object System.Windows.Forms.Label
    $l.Text = 'Elige un perfil o marca los módulos que quieras aplicar. Se guarda copia de tu configuración para deshacerlo con RESTAURAR RED.'
    $l.ForeColor = $Script:cSilver
    $l.BackColor = $Script:cBg
    $l.Location = [System.Drawing.Point]::new((Px 16), (Px 12))
    $l.Size = [System.Drawing.Size]::new((Px 568), (Px 40))
    $f.Controls.Add($l)

    $p1 = New-NeonButton 'BÁSICO' 16 58 134 40 $false
    $p2 = New-NeonButton 'GAMING' 158 58 134 40 $false
    $p3 = New-NeonButton 'PRIVACIDAD' 300 58 134 40 $false
    $p4 = New-NeonButton 'MÁXIMO' 442 58 142 40 $true
    $p1.Tag = 'basico'; $p2.Tag = 'gaming'; $p3.Tag = 'privacidad'; $p4.Tag = 'maximo'
    $handler = { param($sender, $e) Set-ShieldPreset ($sender.FindForm().Tag) ([string]$sender.Tag) }
    foreach ($p in @($p1, $p2, $p3, $p4)) { $p.Add_Click($handler); $f.Controls.Add($p) }

    $items = @(
        @('caches', 'Limpiar cachés DNS y ARP'),
        @('dns', 'DNS seguras + DNS cifrado (DoH)'),
        @('fw', 'Firewall activo con la entrada bloqueada'),
        @('ping', 'Bloquear el ping entrante (IPv4 e IPv6)'),
        @('disc', 'Aislar la red local (descubrimiento, compartir, UPnP/SSDP)'),
        @('leaks', 'Cerrar fugas: NetBIOS, LLMNR, mDNS y SMBv1'),
        @('nav', 'Chrome y Edge sin descubrimiento de Chromecast'),
        @('mac', 'MAC aleatoria (reinicia el adaptador)'),
        @('winsock', 'Resetear Winsock / TCP-IP (requiere reiniciar)'),
        @('rp', 'Crear punto de restauración de Windows antes')
    )
    $y = 112
    foreach ($it in $items) {
        $c = New-Object System.Windows.Forms.CheckBox
        $c.Text = [string]$it[1]
        $c.ForeColor = $Script:cSilver
        $c.BackColor = $Script:cBg
        $c.AutoSize = $true
        $c.Location = [System.Drawing.Point]::new((Px 24), (Px $y))
        $f.Controls.Add($c)
        $ctx.Chk[[string]$it[0]] = $c
        $y += 30
    }
    $cb = New-Object System.Windows.Forms.ComboBox
    $cb.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
    $cb.Location = [System.Drawing.Point]::new((Px 24), (Px ($y + 6)))
    $cb.Width = (Px 380)
    foreach ($d in $Script:ShieldDns) { [void]$cb.Items.Add($d) }
    $cb.SelectedIndex = 0
    $ctx.Dns = $cb
    $f.Controls.Add($cb)
    $ld = New-Object System.Windows.Forms.Label
    $ld.Text = 'Servidor DNS a usar'
    $ld.ForeColor = $Script:cGray
    $ld.BackColor = $Script:cBg
    $ld.AutoSize = $true
    $ld.Location = [System.Drawing.Point]::new((Px 420), (Px ($y + 10)))
    $f.Controls.Add($ld)

    Set-ShieldPreset $ctx 'basico'

    $ba = New-NeonButton 'APLICAR ESCUDO' 330 506 170 40 $true
    $bh = New-NeonButton 'AYUDA' 16 506 100 40 $false
    $bc = New-NeonButton 'CANCELAR' 508 506 84 40 $false
    $ba.Add_Click({
        param($sender, $e)
        $fm = $sender.FindForm()
        $arg = Get-ShieldArg $fm.Tag
        $fm.Close()
        Open-Runner 'Escudo total' 'shield' $arg $false $Script:Form
    })
    $bh.Add_Click({ param($sender, $e) Open-Help 'escudo' })
    $bc.Add_Click({ param($sender, $e) $sender.FindForm().Close() })
    $f.Controls.Add($ba); $f.Controls.Add($bh); $f.Controls.Add($bc)
    [void]$f.ShowDialog($Script:Form)
}

$Script:ShieldDns = @('1) Cloudflare Anti-Malware (1.1.1.2)', '2) Cloudflare Familia (malware + adultos)', '3) Quad9 (bloquea malware)', '4) Cloudflare 1.1.1.1 (rápida, sin filtro)', '0) No cambiar las DNS')

function Set-ShieldPreset($ctx, [string]$name) {
    $on = @{
        basico     = @('caches', 'dns', 'fw', 'ping', 'leaks', 'rp')
        gaming     = @('caches', 'dns', 'fw', 'leaks', 'rp')
        privacidad = @('caches', 'dns', 'fw', 'ping', 'leaks', 'disc', 'nav', 'rp')
        maximo     = @('caches', 'dns', 'fw', 'ping', 'leaks', 'disc', 'nav', 'mac', 'rp')
    }
    $set = @($on[$name])
    foreach ($k in @($ctx.Chk.Keys)) { $ctx.Chk[$k].Checked = ($set -contains $k) }
    if ($name -eq 'gaming') { $ctx.Dns.SelectedIndex = 3 } else { $ctx.Dns.SelectedIndex = 0 }
}

function Get-ShieldArg($ctx) {
    $parts = New-Object System.Collections.ArrayList
    foreach ($k in @('caches', 'fw', 'ping', 'disc', 'leaks', 'nav', 'mac', 'winsock', 'rp')) {
        $v = 0
        if ($ctx.Chk[$k].Checked) { $v = 1 }
        [void]$parts.Add(('{0}={1}' -f $k, $v))
    }
    $dns = 0
    if ($ctx.Chk['dns'].Checked) {
        $sel = [string]$ctx.Dns.SelectedItem
        if ($sel.Length -gt 0) { $dns = [int]$sel.Substring(0, 1) }
    }
    [void]$parts.Add('dns=' + $dns)
    return ($parts -join ';')
}

# ------------------------------- MODO MINI ------------------------------------
function Restore-Main {
    try { if ($Script:MiniForm -and (-not $Script:MiniForm.IsDisposed)) { $Script:MiniForm.Hide() } } catch {}
    try {
        $Script:Form.Show()
        if ($Script:Form.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) { $Script:Form.WindowState = [System.Windows.Forms.FormWindowState]::Normal }
        $Script:Form.Activate()
    } catch {}
}

function Draw-Mini($g) {
    $g.Clear($Script:cBg)
    $g.FillRectangle($Script:BrSweep, 0, 0, 440, 176)
    $pen = New-Pen (Alpha 120 $Script:cGreen) 1 $false
    $g.DrawRectangle($pen, 1, 1, 437, 173)
    $g.DrawLine($Script:PenCorner, 1, 1, 22, 1); $g.DrawLine($Script:PenCorner, 1, 1, 1, 22)
    $g.DrawLine($Script:PenCorner, 439, 175, 418, 175); $g.DrawLine($Script:PenCorner, 439, 175, 439, 154)
    $pen.Dispose()
    $g.DrawString('> NET-SHIELD_', $Script:FTitle, $Script:BrGreen, [single]12, [single]8)
    $st = $Script:St
    Draw-Led $g 262 17 'ESC' ([bool]$st.Shield) $false
    Draw-Led $g 312 17 'FW' ([bool]$st.Fw) $false
    Draw-Led $g 354 17 'ARP' $true (-not [bool]$st.Arp)
    Draw-Led $g 400 17 'KS' ([bool]$st.Kill) $true
    $labels = @('CPU', 'RAM', 'RED', 'DISCO')
    for ($i = 0; $i -lt 4; $i++) {
        Draw-MiniGauge $g (56 + $i * 110) 70 34 $Script:Gauges[$i] $labels[$i]
    }
}

function Open-Mini {
    if ($Script:MiniForm -and (-not $Script:MiniForm.IsDisposed)) {
        $Script:MiniForm.Show()
        $Script:Form.Hide()
        return
    }
    $f = New-Object System.Windows.Forms.Form
    $f.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
    $f.ShowInTaskbar = $false
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
    $f.TopMost = [bool]$Script:Cfg.miniArriba
    $f.Opacity = ([double][int]$Script:Cfg.miniOpacidad / 100.0)
    $f.BackColor = $Script:cBg
    $f.ClientSize = [System.Drawing.Size]::new((Px 440), (Px 176))
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $f.Location = [System.Drawing.Point]::new(($wa.Right - $f.Width - 20), ($wa.Bottom - $f.Height - 20))
    Set-DoubleBuffered $f
    $f.Add_Paint({
        param($sender, $e)
        try {
            $g = $e.Graphics
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
            $g.ScaleTransform([single]$Script:S, [single]$Script:S)
            Draw-Mini $g
        } catch {}
    })
    $f.Add_MouseDown({
        param($sender, $e)
        if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { try { [NsDpi]::DragWindow($sender.Handle) } catch {} }
    })
    $f.Add_DoubleClick({ param($sender, $e) Restore-Main })

    $y = 128
    $b1 = New-NeonButton 'PANEL' 12 $y 100 34 $false
    $b2 = New-NeonButton 'ESCUDO' 120 $y 100 34 $false
    $b3 = New-NeonButton 'KILL' 228 $y 100 34 $true
    $b4 = New-NeonButton 'TEMA' 336 $y 92 34 $false
    $b1.Tag = 'panel'; $b2.Tag = 'shield'; $b3.Tag = 'kill'; $b4.Tag = 'theme'
    $mh = { param($sender, $e)
        switch ([string]$sender.Tag) {
            'panel' { Restore-Main }
            'theme' { Next-Theme }
            default { Restore-Main; Start-Tool ([string]$sender.Tag) }
        }
    }
    foreach ($b in @($b1, $b2, $b3, $b4)) { $b.Add_Click($mh); $f.Controls.Add($b) }

    $Script:MiniForm = $f
    $f.Show()
    $Script:Form.Hide()
}

# ------------------------------- BANDEJA --------------------------------------
function Exit-App {
    $Script:ReallyExit = $true
    try { if ($Script:Tray) { $Script:Tray.Visible = $false; $Script:Tray.Dispose() } } catch {}
    try { if ($Script:MiniForm -and (-not $Script:MiniForm.IsDisposed)) { $Script:MiniForm.Close() } } catch {}
    try { $Script:Form.Close() } catch {}
}

function Init-Tray {
    $ni = New-Object System.Windows.Forms.NotifyIcon
    $ni.Icon = $Script:AppIcon
    $ni.Text = 'NET-SHIELD'
    $ni.Visible = $true
    $menu = New-Object System.Windows.Forms.ContextMenuStrip
    $i1 = $menu.Items.Add('Abrir panel')
    $i2 = $menu.Items.Add('Modo mini')
    $i3 = $menu.Items.Add('Escudo total...')
    $i4 = $menu.Items.Add('Ayuda')
    [void]$menu.Items.Add('-')
    $i5 = $menu.Items.Add('Salir de NET-SHIELD')
    $i1.Add_Click({ Restore-Main })
    $i2.Add_Click({ Open-Mini })
    $i3.Add_Click({ Restore-Main; Start-Tool 'shield' })
    $i4.Add_Click({ Open-Help 'primeros' })
    $i5.Add_Click({ Exit-App })
    $ni.ContextMenuStrip = $menu
    $ni.Add_DoubleClick({ Restore-Main })
    $Script:Tray = $ni
}

# =============================================================================
#  VENTANA PRINCIPAL
# =============================================================================
function Start-Tool([string]$act) {
    switch ($act) {
        'exit'     { Exit-App }
        'shield'   { Open-ShieldWindow }
        'block'    { Open-BlockManager }
        'report'   { Open-Report }
        'spy'      { Open-SpyWindow }
        'kill'     { Open-KillWindow }
        'help'     { Open-Help '' }
        'settings' { Open-Settings }
        'theme'    { Next-Theme }
        'mini'     { Open-Mini }
        'menu'     {
            $eng = Join-Path $Here 'netshield.ps1'
            Start-Process -FilePath 'powershell.exe' -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -Run menu' -f $eng) | Out-Null
        }
        default {
            $title = $act
            if ($Script:ToolTitles.ContainsKey($act)) { $title = [string]$Script:ToolTitles[$act] }
            Open-Runner $title $act '' $false $Script:Form
        }
    }
}

$Script:SecLbl1 = $null
$Script:SecLbl2 = $null

function New-Section([string]$text, [double]$y) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text
    $l.ForeColor = $Script:cGreen
    $l.BackColor = $Script:cBg
    $l.Font = [System.Drawing.Font]::new('Consolas', [single]9.5, [System.Drawing.FontStyle]::Bold)
    $l.AutoSize = $true
    $l.Location = [System.Drawing.Point]::new((Px 27), (Px $y))
    $Script:PnlBtn.Controls.Add($l)
    return $l
}

function New-NsButton([string]$text, [string]$action, [int]$col, [int]$row, [bool]$danger) {
    $w = 116; $h = 58; $gap = 8; $x0 = 27
    $y = 34
    if ($row -eq 1) { $y = 134 }
    $b = New-NeonButton $text ($x0 + $col * ($w + $gap)) $y $w $h $danger
    $b.Tag = $action
    $b.Add_Click({ param($sender, $e) Start-Tool ([string]$sender.Tag) })
    Set-Hint $b $action
    $Script:PnlBtn.Controls.Add($b)
}

function New-TopButton([string]$text, [string]$action, [double]$x) {
    $b = New-NeonButton $text $x 4 78 26 $false
    $b.Tag = $action
    $b.Add_Click({ param($sender, $e) Start-Tool ([string]$sender.Tag) })
    Set-Hint $b $action
    $Script:PnlBtn.Controls.Add($b)
}

try {
    $wid = [Security.Principal.WindowsIdentity]::GetCurrent()
    $isAdmin = (New-Object Security.Principal.WindowsPrincipal($wid)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) {
        Msg-Box 'NET-SHIELD necesita permisos de administrador. Ábrelo con NetShield.exe o netshield.bat.' 'Error'
        exit 1
    }

    # Nitidez en pantallas con escala (125 %, 150 %...) y control de errores de la interfaz
    try { [void][NsDpi]::SetProcessDPIAware() } catch {}
    [System.Windows.Forms.Application]::EnableVisualStyles()
    try {
        [System.Windows.Forms.Application]::SetUnhandledExceptionMode([System.Windows.Forms.UnhandledExceptionMode]::CatchException)
        [System.Windows.Forms.Application]::add_ThreadException([System.Threading.ThreadExceptionEventHandler]{ param($s, $e) Log-Gui ('excepcion de la interfaz: ' + $e.Exception.Message) })
    } catch {}
    $gtmp = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
    $Script:S = [double]($gtmp.DpiX / 96.0)
    $gtmp.Dispose()
    if ($Script:S -lt 1.0) { $Script:S = 1.0 }

    Crumb 'Preparando gráficos y tema...'
    Apply-Theme ([string]$Script:Cfg.tema)
    Init-Resources
    Init-ColMap
    Init-Cpu
    Init-Tip
    $Script:AppIcon = New-AppIcon
    $Script:Ci = New-Object Microsoft.VisualBasic.Devices.ComputerInfo
    $Script:Sw = [System.Diagnostics.Stopwatch]::StartNew()
    $Script:Drive = New-Object System.IO.DriveInfo($env:SystemDrive)
    $Script:Boot = (Get-Date)
    try { $Script:Boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime } catch {}

    Crumb 'Leyendo el estado del sistema...'
    Update-Status
    Sample
    Update-Feed
    Crumb 'Creando la ventana...'

    $Script:Form = New-Object System.Windows.Forms.Form
    $f = $Script:Form
    $f.Text = 'NET-SHIELD v' + $Script:AppVer + '   //   TACTICAL SECURITY & TUNING SUITE'
    $f.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $f.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedSingle
    $f.MaximizeBox = $false
    $f.BackColor = $Script:cBg
    $f.ClientSize = [System.Drawing.Size]::new((Px 1040), (Px 640))
    Set-FormBasics $f 'primeros'
    Set-DoubleBuffered $f

    $Script:PnlDash = New-Object System.Windows.Forms.Panel
    $Script:PnlDash.Location = [System.Drawing.Point]::new(0, 0)
    $Script:PnlDash.Size = [System.Drawing.Size]::new((Px 1040), (Px 400))
    $Script:PnlDash.BackColor = $Script:cBg
    Set-DoubleBuffered $Script:PnlDash
    $Script:PnlDash.Add_Paint({
        param($sender, $e)
        try {
            $g = $e.Graphics
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
            $g.ScaleTransform([single]$Script:S, [single]$Script:S)
            Draw-Dash $g
        } catch {
            if (-not $Script:PaintErr) { $Script:PaintErr = $true; Log-Gui ('paint: ' + $_.Exception.Message) }
        }
    })
    $f.Controls.Add($Script:PnlDash)

    $Script:PnlBtn = New-Object System.Windows.Forms.Panel
    $Script:PnlBtn.Location = [System.Drawing.Point]::new(0, (Px 400))
    $Script:PnlBtn.Size = [System.Drawing.Size]::new((Px 1040), (Px 240))
    $Script:PnlBtn.BackColor = $Script:cBg
    $f.Controls.Add($Script:PnlBtn)

    $Script:SecLbl1 = New-Section '> DEFENSA DE RED' 9
    New-NsButton "ESCUDO`nTOTAL" 'shield' 0 0 $false
    New-NsButton "RADAR`nDE RED" 'radar' 1 0 $false
    New-NsButton "BLOQUEAR`nIPs" 'block' 2 0 $false
    New-NsButton "KILL`nSWITCH" 'kill' 3 0 $true
    New-NsButton "RESTAURAR`nRED" 'restore' 4 0 $false
    New-NsButton "AUDITORÍA`nSEGURIDAD" 'audit' 5 0 $false
    New-NsButton "DISPOSITIVOS`nEN TU LAN" 'lan' 6 0 $false
    New-NsButton "ANTI`nESPÍA" 'spy' 7 0 $false

    $Script:SecLbl2 = New-Section '> RENDIMIENTO // PRIVACIDAD // SISTEMA' 112
    New-NsButton "OPTIMIZAR`nRAM" 'ram' 0 1 $false
    New-NsButton "BORRADO`nSEGURO" 'wipe' 1 1 $true
    New-NsButton "LIMPIAR`nTEMPORALES" 'clean' 2 1 $false
    New-NsButton "QUITAR`nBASURA WIN" 'debloat' 3 1 $false
    New-NsButton "RESTAURAR`nWINDOWS" 'unbloat' 4 1 $false
    New-NsButton "MENÚ`nCONSOLA" 'menu' 5 1 $false
    New-NsButton "INFORME`nY ESTADO" 'report' 6 1 $false
    New-NsButton "SALIR" 'exit' 7 1 $false

    New-TopButton 'TEMA' 'theme' 677
    New-TopButton 'MINI' 'mini' 763
    New-TopButton 'AYUDA' 'help' 849
    New-TopButton 'AJUSTES' 'settings' 935

    $hint = New-Object System.Windows.Forms.Label
    $hint.ForeColor = $Script:cGray
    $hint.BackColor = $Script:cBg
    $hint.Font = [System.Drawing.Font]::new('Consolas', [single]9.5)
    $hint.AutoSize = $false
    $hint.Location = [System.Drawing.Point]::new((Px 27), (Px 206))
    $hint.Size = [System.Drawing.Size]::new((Px 986), (Px 22))
    $Script:HintLbl = $hint
    $Script:PnlBtn.Controls.Add($hint)
    Hint-Clear

    Init-Tray

    # temporizador: anima las agujas y toma datos cada ~1 s
    $Script:Timer = New-Object System.Windows.Forms.Timer
    $Script:Timer.Interval = 80
    $Script:Timer.Add_Tick({
        try {
            $Script:Tick++
            if ($Script:Tick -le 12) {
                foreach ($gd in $Script:Gauges) { $gd.Frac = 1.0 }
            } elseif (($Script:Tick % 12) -eq 1) {
                Sample
                if (($Script:Tick % 96) -eq 1) { Update-Status }
            }
            if (($Script:Tick % 24) -eq 5) { Update-Feed }
            if ($Script:Glitch -gt 0) { $Script:Glitch-- }
            elseif ([bool]$Script:Cfg.efectos -and (($Script:Tick % 70) -eq 0) -and ($Script:Rand.Next(0, 3) -eq 0)) { $Script:Glitch = 4 }
            foreach ($gd in $Script:Gauges) { $gd.Disp = [double]$gd.Disp + (([double]$gd.Frac - [double]$gd.Disp) * 0.22) }
            if ($Script:Form.Visible) { $Script:PnlDash.Invalidate() }
            if ($Script:MiniForm -and $Script:MiniForm.Visible) { $Script:MiniForm.Invalidate() }
        } catch { Log-Gui ('tick: ' + $_.Exception.Message) }
    })

    $f.Add_FormClosing({
        param($sender, $e)
        if ([bool]$Script:Cfg.bandeja -and (-not $Script:ReallyExit) -and ($e.CloseReason -eq [System.Windows.Forms.CloseReason]::UserClosing)) {
            $e.Cancel = $true
            $sender.Hide()
            Notify-Tray 'NET-SHIELD' 'Sigue vigilando desde la bandeja del sistema.' 'Info'
            return
        }
        try { $Script:Timer.Stop() } catch {}
        try { if ($Script:Tray) { $Script:Tray.Visible = $false; $Script:Tray.Dispose() } } catch {}
        try { if ($Script:MiniForm -and (-not $Script:MiniForm.IsDisposed)) { $Script:MiniForm.Close() } } catch {}
    })
    $f.Add_Shown({
        try { [void][NsDpi]::ShowWindow([NsDpi]::GetConsoleWindow(), 0) } catch {}
        if (-not [bool]$Script:Cfg.bienvenida) {
            try { Show-Welcome } catch { Log-Gui ('bienvenida: ' + $_.Exception.Message) }
        }
    })

    $Script:Timer.Start()
    Log-Gui 'GUI iniciada'
    [System.Windows.Forms.Application]::Run($f)
    Log-Gui 'GUI cerrada'
} catch {
    Log-Gui ('FATAL: ' + $_.Exception.ToString())
    Msg-Box ('NET-SHIELD no pudo abrir el panel gráfico:' + [Environment]::NewLine + $_.Exception.Message + [Environment]::NewLine + [Environment]::NewLine + 'Detalle en: ' + (Join-Path $DataDir 'gui.log')) 'Error'
    exit 1
}
