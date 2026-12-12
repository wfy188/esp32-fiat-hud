Add-Type -AssemblyName System.Drawing
$S = 2
$D = 360 * $S
$WHITE = [System.Drawing.Color]::White
$GREY  = [System.Drawing.Color]::FromArgb(255, 0x9A, 0x9A, 0x9A)
$BLUE  = [System.Drawing.Color]::FromArgb(255, 0x1E, 0x7B, 0xFF)
$RED   = [System.Drawing.Color]::FromArgb(255, 0xE8, 0x25, 0x2C)
$GREEN = [System.Drawing.Color]::FromArgb(255, 0x2E, 0xCC, 0x71)
$fontFile = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\fonts\Furore.otf"

$pfc = New-Object System.Drawing.Text.PrivateFontCollection
$pfc.AddFontFile($fontFile)
$fam = $pfc.Families[0]

function New-Canvas {
    $bmp = New-Object System.Drawing.Bitmap $D, $D
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $g.Clear([System.Drawing.Color]::Black)
    $penRing = New-Object System.Drawing.Pen $BLUE, (7 * $S)
    $m = 12 * $S
    $g.DrawEllipse($penRing, (New-Object System.Drawing.Rectangle $m, $m, ($D - 2 * $m), ($D - 2 * $m)))
    return $bmp
}
function Save-Bmp($bmp, $file) {
    $small = New-Object System.Drawing.Bitmap 360, 360
    $g2 = [System.Drawing.Graphics]::FromImage($small)
    $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g2.DrawImage($bmp, 0, 0, 360, 360)
    $small.Save($file, [System.Drawing.Imaging.ImageFormat]::Png)
    "OK $file"
}


$outDir = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\ui_preview"

# ============ 码表 ============
function New-Dash([System.Drawing.Color]$numColor, [string]$music, [string]$file) {
$bmp = New-Canvas
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
$fmt = New-Object System.Drawing.StringFormat
$fmt.Alignment = [System.Drawing.StringAlignment]::Center
$fmt.LineAlignment = [System.Drawing.StringAlignment]::Center

# 数字：垂直居中（中心 y=175）
$fontBig = New-Object System.Drawing.Font $fam, (155 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
$rectNum = New-Object System.Drawing.RectangleF 0, (105 * $S), $D, (140 * $S)
$g.DrawString("96", $fontBig, (New-Object System.Drawing.SolidBrush $numColor), $rectNum, $fmt)

# 顶部时钟
$fontClock = New-Object System.Drawing.Font $fam, (34 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
$g.DrawString("08:35", $fontClock, (New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 0x8A, 0x8A, 0x8A))), (New-Object System.Drawing.RectangleF 0, (52 * $S), $D, (44 * $S)), $fmt)

$fontSm = New-Object System.Drawing.Font $fam, (15 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
$brushGray = New-Object System.Drawing.SolidBrush $GREY
$g.DrawString("KM/H", $fontSm, $brushGray, (New-Object System.Drawing.RectangleF 0, (240 * $S), $D, (16 * $S)), $fmt)

$fontStat = New-Object System.Drawing.Font "SimHei", (18 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
$brushDim = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 0x9A, 0x9A, 0x9A))
$g.DrawString("最高132  均78  12.4km", $fontStat, $brushDim, (New-Object System.Drawing.RectangleF 0, (260 * $S), $D, (18 * $S)), $fmt)

if ($music) {
    $fontMusic = New-Object System.Drawing.Font "Microsoft YaHei", (13 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString($music, $fontMusic, (New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 0x8A, 0x8A, 0x8A))), (New-Object System.Drawing.RectangleF (82 * $S), (296 * $S), (196 * $S), (18 * $S)), $fmt)
}
Save-Bmp $bmp $file
}

New-Dash $WHITE "夜空中最亮的星 - 逃跑计划" "$outDir\v4_dash.png"
New-Dash ([System.Drawing.Color]::FromArgb(255, 0xE8, 0x25, 0x2C)) "夜空中最亮的星 - 逃跑计划" "$outDir\v4_dash_over.png"

# ============ 导航 ============
function New-Nav([int]$kind, [string]$road, [string]$dist, [string]$unit, [int]$tl, [int]$tc, [int]$tot, [string]$spd, [bool]$over, [bool]$dotOff, [string]$file) {
    $bmp = New-Canvas
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $fmt = New-Object System.Drawing.StringFormat
    $fmt.Alignment = [System.Drawing.StringAlignment]::Center
    $fmt.LineAlignment = [System.Drawing.StringAlignment]::Center

    # 路名 y=26
    $fRoad = New-Object System.Drawing.Font "Microsoft YaHei", (15 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString($road, $fRoad, (New-Object System.Drawing.SolidBrush $GREY), (New-Object System.Drawing.RectangleF 0, (24 * $S), $D, (20 * $S)), $fmt)

    # 箭头：容器 180x180 @ (90,46)，线宽 20
    $pen = New-Object System.Drawing.Pen $WHITE, (20 * $S)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $ox = 90 * $S; $oy = 46 * $S
    $pt = {
        param($x, $y)
        New-Object System.Drawing.PointF ($ox + $x * $S), ($oy + $y * $S)
    }
    switch ($kind) {
        0 {
            $g.DrawLine($pen, (& $pt 90 156), (& $pt 90 22))
            $g.DrawLine($pen, (& $pt 90 22),  (& $pt 53 67))
            $g.DrawLine($pen, (& $pt 90 22),  (& $pt 127 67))
        }
        2 {
            $g.DrawLine($pen, (& $pt 90 156), (& $pt 90 77))
            $g.DrawLine($pen, (& $pt 90 77),  (& $pt 144 77))
            $g.DrawLine($pen, (& $pt 144 77), (& $pt 110 41))
            $g.DrawLine($pen, (& $pt 144 77), (& $pt 110 113))
        }
    }

    # 车速：右对齐，右边界 x=112（三位数往左长）
    $fmtR = New-Object System.Drawing.StringFormat
    $fmtR.Alignment = [System.Drawing.StringAlignment]::Far
    $fmtR.LineAlignment = [System.Drawing.StringAlignment]::Center
    $fSpd = New-Object System.Drawing.Font $fam, (34 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $spdCol = if ($over) { [System.Drawing.Color]::FromArgb(255, 0xE8, 0x25, 0x2C) } else { $WHITE }
    $g.DrawString("$spd", $fSpd, (New-Object System.Drawing.SolidBrush $spdCol), (New-Object System.Drawing.RectangleF (-8 * $S), (112 * $S), (120 * $S), (24 * $S)), $fmtR)
    # 时钟：贴在车速右下角，右对齐 x=112，y=138
    $fNvClock = New-Object System.Drawing.Font $fam, (24 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString("08:35", $fNvClock, (New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 0x8A, 0x8A, 0x8A))), (New-Object System.Drawing.RectangleF (-6 * $S), (143 * $S), (124 * $S), (18 * $S)), $fmtR)
    # 距离 Furore 62 @ y=208
    $fNum = New-Object System.Drawing.Font $fam, (62 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $rectNum = New-Object System.Drawing.RectangleF 0, (208 * $S), $D, (80 * $S)
    $g.DrawString($dist, $fNum, [System.Drawing.Brushes]::White, $rectNum, $fmt)

    # 单位：数字正下方居中
    $fU = New-Object System.Drawing.Font $fam, (18 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString($unit, $fU, (New-Object System.Drawing.SolidBrush $GREY), (New-Object System.Drawing.RectangleF 0, (274 * $S), $D, (20 * $S)), $fmt)

    # 红绿灯：固定圆点 + 秒数（中心与左侧车速同一水平线 y=133）
    if ($tl -gt 0) {
        $col = if ($tc -eq 1) { $RED } else { $GREEN }
        $sz = 36 * $S
        $dotCx = 278 * $S; $dotCy = 94 * $S
        $dotRect = New-Object System.Drawing.RectangleF ($dotCx - $sz/2), ($dotCy - $sz/2), $sz, $sz
        if (-not $dotOff) { $g.FillEllipse((New-Object System.Drawing.SolidBrush $col), $dotRect) }
        $fTl = New-Object System.Drawing.Font "Arial", (30 * $S), ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
        $g.DrawString("$tl", $fTl, [System.Drawing.Brushes]::White, (New-Object System.Drawing.RectangleF ($dotCx - 40 * $S), (116 * $S), (80 * $S), (36 * $S)), $fmt)
    }

    # 歌名：底部 y=302，宽 196，与码表页一致
    if ($true) {
        $fMusic = New-Object System.Drawing.Font "Microsoft YaHei", (13 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
        $g.DrawString("夜空中最亮的星 - 逃跑计划", $fMusic, (New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 0x8A, 0x8A, 0x8A))), (New-Object System.Drawing.RectangleF (82 * $S), (302 * $S), (196 * $S), (18 * $S)), $fmt)
    }

        Save-Bmp $bmp $file
}

New-Nav 2 "镜潭路" "350" "M"  12 1 12 96 $false $false "$outDir\v4_nav_right.png"
New-Nav 0 "中岳路" "1.2" "KM" 18 2 20 108 $true $false "$outDir\v4_nav_over.png"
New-Nav 0 "中岳路" "1.2" "KM" 3 1 12 96 $false $false "$outDir\v4_nav_blink.png"
New-Nav 0 "中岳路" "1.2" "KM" 3 1 12 96 $false $true  "$outDir\v4_nav_blink_off.png"
New-Nav 0 "中岳路" "1.2" "KM" 18 2 20 96 $false $false "$outDir\v4_nav_straight.png"
