Add-Type -AssemblyName System.Drawing

$OutDir = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\ui_preview"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

function New-Font([string]$name, [int]$px, [bool]$bold) {
    $st = if ($bold) { [System.Drawing.FontStyle]::Bold } else { [System.Drawing.FontStyle]::Regular }
    New-Object System.Drawing.Font($name, $px, $st, [System.Drawing.GraphicsUnit]::Pixel)
}

function New-Dash([int]$v, [int]$vmax, [int]$vavg, [double]$odo, [string]$ip) {
    $bmp = New-Object System.Drawing.Bitmap 360, 360
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias

    $g.Clear([System.Drawing.Color]::FromArgb(255, 0x1A, 0x1A, 0x1A))
    $bgB = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::Black)
    $g.FillEllipse($bgB, 0, 0, 359, 359)
    $penEdge = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(60, 0x55, 0x55, 0x55), 1)
    $g.DrawEllipse($penEdge, 0, 0, 359, 359)

    # 弧形表盘 330x330 居中，线宽 8，270° 扫过（135° 起）
    $arcRect = New-Object System.Drawing.Rectangle 15, 15, 329, 329
    $penBg = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 0x26, 0x32, 0x38), 8)
    $g.DrawArc($penBg, $arcRect, 135, 270)

    $sweep = (270 * $v / 180)
    $penFg = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 0x4F, 0xC3, 0xF7), 8)
    if ($sweep -gt 0) { $g.DrawArc($penFg, $arcRect, 135, $sweep) }

    # 中间大数字
    $fV = New-Font "Microsoft YaHei" 44 $true
    $bV = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $g.DrawString("$v", $fV, $bV, (New-Object System.Drawing.RectangleF 0, 120, 360, 70), $sf)

    # km/h
    $fU = New-Font "Microsoft YaHei" 14 $false
    $bU = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 0x78, 0x90, 0x9C))
    $g.DrawString("km/h", $fU, $bU, (New-Object System.Drawing.RectangleF 0, 190, 360, 20), $sf)

    # 统计行
    $fSt = New-Font "Microsoft YaHei" 16 $false
    $bSt = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 0xB0, 0xBE, 0xC5))
    $stat = "最高 $vmax   平均 $vavg   里程 " + $odo.ToString("0.0")
    $g.DrawString($stat, $fSt, $bSt, (New-Object System.Drawing.RectangleF 0, 280, 360, 24), $sf)

    # IP
    $fIp = New-Font "Microsoft YaHei" 13 $false
    $bIp = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 0x54, 0x6E, 0x7A))
    $g.DrawString($ip, $fIp, $bIp, (New-Object System.Drawing.RectangleF 0, 314, 360, 18), $sf)

    $g.Dispose()
    return $bmp
}

$cases = @(
    @{v = 88; vmax = 102; vavg = 45; odo = 6.8; ip = "192.168.43.112" },
    @{v = 132; vmax = 145; vavg = 62; odo = 128.4; ip = "192.168.43.112" }
)

$i = 0
foreach ($c in $cases) {
    $b = New-Dash $c.v $c.vmax $c.vavg $c.odo $c.ip
    $p = Join-Path $OutDir ("dash_0" + $i + ".png")
    $b.Save($p, [System.Drawing.Imaging.ImageFormat]::Png)
    Write-Output "saved $p"
    $i++
}

# 两张并排
$m = New-Object System.Drawing.Bitmap 760, 400
$gm = [System.Drawing.Graphics]::FromImage($m)
$gm.Clear([System.Drawing.Color]::FromArgb(255, 0x0D, 0x0D, 0x0D))
$gm.DrawImage((New-Dash 88 102 45 6.8 "192.168.43.112"), 18, 20, 360, 360)
$gm.DrawImage((New-Dash 132 145 62 128.4 "192.168.43.112"), 382, 20, 360, 360)
$fLab = New-Font "Microsoft YaHei" 16 $false
$bLab = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 0x88, 0x88, 0x88))
$sf2 = New-Object System.Drawing.StringFormat
$sf2.Alignment = [System.Drawing.StringAlignment]::Center
$gm.DrawString("市区 80 上下", $fLab, $bLab, (New-Object System.Drawing.RectangleF 18, 372, 360, 24), $sf2)
$gm.DrawString("高速 120 左右", $fLab, $bLab, (New-Object System.Drawing.RectangleF 382, 372, 360, 24), $sf2)
$gm.Dispose()
$mp = Join-Path $OutDir "dash_两例.png"
$m.Save($mp, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Output "saved $mp"
