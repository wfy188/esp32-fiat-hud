Add-Type -AssemblyName System.Drawing

$OutDir = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\ui_preview"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# ---- 固件里用的颜色 ----
$C_ROAD  = [System.Drawing.Color]::White
$C_DIST  = [System.Drawing.Color]::FromArgb(255, 0x4F, 0xC3, 0xF7)
$C_UNIT  = [System.Drawing.Color]::FromArgb(255, 0x81, 0xD4, 0xFA)
$C_LIMIT = [System.Drawing.Color]::FromArgb(255, 0xFF, 0x52, 0x52)
$C_SPEED = [System.Drawing.Color]::FromArgb(255, 0xB0, 0xBE, 0xC5)
$C_ARROW = [System.Drawing.Color]::White

function New-Font([string]$name, [int]$px) {
    New-Object System.Drawing.Font($name, $px, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
}

# ---- 箭头线段表：与固件 build_arrow() 完全一致（容器坐标 120x120，全局偏移 +120,+62）----
function Get-Segments([int]$kind) {
    $seg = @()
    switch ($kind) {
        0 {  # 直行
            $seg += ,@(60,105,60,15)
            $seg += ,@(60,15,41,42)
            $seg += ,@(60,15,79,42)
        }
        1 {  # 左转
            $seg += ,@(60,105,60,55)
            $seg += ,@(60,55,22,55)
            $seg += ,@(22,55,44,33)
            $seg += ,@(22,55,44,77)
        }
        2 {  # 右转
            $seg += ,@(60,105,60,55)
            $seg += ,@(60,55,98,55)
            $seg += ,@(98,55,76,33)
            $seg += ,@(98,55,76,77)
        }
        3 {  # 掉头
            $seg += ,@(85,105,85,40)
            $seg += ,@(85,40,35,40)
            $seg += ,@(35,40,35,90)
            $seg += ,@(35,90,20,72)
            $seg += ,@(35,90,50,72)
        }
    }
    return $seg
}

function New-Hud([int]$kind, [string]$road, [string]$dist, [string]$unit, [int]$limit, [int]$speed) {
    $bmp = New-Object System.Drawing.Bitmap 360, 360
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias

    # 圆外：外壳深灰；圆内：黑
    $g.Clear([System.Drawing.Color]::FromArgb(255, 0x1A, 0x1A, 0x1A))
    $brushBg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::Black)
    $g.FillEllipse($brushBg, 0, 0, 359, 359)

    # 屏幕边界微光
    $penEdge = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(60, 0x55, 0x55, 0x55), 1)
    $g.DrawEllipse($penEdge, 0, 0, 359, 359)

    # ---- 路名：top 34，宽 260 居中，16px ----
    $fRoad = New-Font "Microsoft YaHei" 16
    $bRoad = New-Object System.Drawing.SolidBrush($C_ROAD)
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $rectRoad = New-Object System.Drawing.RectangleF 50, 36, 260, 22
    $g.DrawString($road, $fRoad, $bRoad, $rectRoad, $sf)

    # ---- 箭头：容器 left=120 top=62 ----
    $penArrow = New-Object System.Drawing.Pen($C_ARROW, 10)
    $penArrow.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $penArrow.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $penArrow.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    foreach ($s in (Get-Segments $kind)) {
        $g.DrawLine($penArrow, ($s[0] + 120), ($s[1] + 62), ($s[2] + 120), ($s[3] + 62))
    }

    # ---- 距离：数字 40px 居中 top 196；单位 16px ----
    $fNumB = New-Object System.Drawing.Font("Microsoft YaHei", 40, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $bNum = New-Object System.Drawing.SolidBrush($C_DIST)
    # 先量数字宽度，好在同一行摆单位
    $szNum = $g.MeasureString($dist, $fNumB)
    $numX = 180 - ($szNum.Width / 2)
    $g.DrawString($dist, $fNumB, $bNum, $numX, 196)

    $fUnit = New-Font "Microsoft YaHei" 16
    $bUnit = New-Object System.Drawing.SolidBrush($C_UNIT)
    $g.DrawString($unit, $fUnit, $bUnit, ($numX + $szNum.Width - 2), (196 + $szNum.Height - 22))

    # ---- 限速：左下，40 / -42 ----
    $fSmall = New-Font "Microsoft YaHei" 20
    $bLimit = New-Object System.Drawing.SolidBrush($C_LIMIT)
    $penLimit = New-Object System.Drawing.Pen($C_LIMIT, 2)
    $limX = 40; $limY = 360 - 42 - 30
    $g.DrawEllipse($penLimit, $limX, $limY, 38, 38)
    $rectLim = New-Object System.Drawing.RectangleF ($limX), ($limY + 7), 38, 26
    $g.DrawString("$limit", $fSmall, $bLimit, $rectLim, $sf)

    # ---- 车速：右下 -42 ----
    $bSpeed = New-Object System.Drawing.SolidBrush($C_SPEED)
    $spW = $g.MeasureString("$speed", $fSmall)
    $g.DrawString("$speed", $fSmall, $bSpeed, (320 - $spW.Width), (360 - 42 - 26))

    $g.Dispose()
    return $bmp
}

# ---- 四张样例 ----
$cases = @(
    @{k = 0; n = "直行"; road = "中岳路";   d = "350"; u = "米"; l = 60; s = 42 },
    @{k = 1; n = "左转"; road = "河北路";   d = "120"; u = "米"; l = 40; s = 35 },
    @{k = 2; n = "右转"; road = "镜潭路";   d = "1.2"; u = "公里"; l = 80; s = 58 },
    @{k = 3; n = "掉头"; road = "十天高速"; d = "25";  u = "米"; l = 100; s = 12 }
)

$imgs = @()
foreach ($c in $cases) {
    $bmp = New-Hud $c.k $c.road $c.d $c.u $c.l $c.s
    $path = Join-Path $OutDir ("hud_0" + $c.k + "_" + $c.n + ".png")
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $imgs += ,@($bmp, $c.n)
    Write-Output "saved $path"
}

# ---- 拼一张 2×2 对照图（每格 360 + 40 标注区）----
$cell = 360; $pad = 34; $gap = 10
$W = $cell * 2 + $gap * 3
$H = ($cell + $pad) * 2 + $gap * 3
$m = New-Object System.Drawing.Bitmap $W, $H
$gm = [System.Drawing.Graphics]::FromImage($m)
$gm.Clear([System.Drawing.Color]::FromArgb(255, 0x0D, 0x0D, 0x0D))
$gm.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$gm.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias

$idx = 0
foreach ($pair in $imgs) {
    $col = $idx % 2
    $row = [math]::Floor($idx / 2)
    $x = $gap + $col * ($cell + $gap)
    $y = $gap + $row * ($cell + $pad + $gap)
    $gm.DrawImage($pair[0], $x, $y, $cell, $cell)
    $fLab = New-Font "Microsoft YaHei" 18
    $bLab = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 0x88, 0x88, 0x88))
    $rectLab = New-Object System.Drawing.RectangleF $x, ($y + $cell + 2), $cell, 26
    $sf2 = New-Object System.Drawing.StringFormat
    $sf2.Alignment = [System.Drawing.StringAlignment]::Center
    $gm.DrawString($pair[1], $fLab, $bLab, $rectLab, $sf2)
    $idx++
}
$gm.Dispose()
$mPath = Join-Path $OutDir "hud_all_四种状态.png"
$m.Save($mPath, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Output "saved $mPath"
