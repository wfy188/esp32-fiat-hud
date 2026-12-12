# 导航页加时钟/歌名的布点试验稿（仅预览，不动固件）
Add-Type -AssemblyName System.Drawing
$S = 2
$D = 360 * $S
$WHITE = [System.Drawing.Color]::White
$GREY  = [System.Drawing.Color]::FromArgb(255, 0x9A, 0x9A, 0x9A)
$BLUE  = [System.Drawing.Color]::FromArgb(255, 0x1E, 0x7B, 0xFF)
$RED   = [System.Drawing.Color]::FromArgb(255, 0xE8, 0x25, 0x2C)
$GREEN = [System.Drawing.Color]::FromArgb(255, 0x2E, 0xCC, 0x71)

$pfc = New-Object System.Drawing.Text.PrivateFontCollection
$pfc.AddFontFile("C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\fonts\Furore.otf")
$fam = $pfc.Families[0]

$outDir = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\ui_preview"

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

function New-Mock([bool]$clock, [bool]$song, [string]$file) {
    $bmp = New-Canvas
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $fmt = New-Object System.Drawing.StringFormat
    $fmt.Alignment = [System.Drawing.StringAlignment]::Center
    $fmt.LineAlignment = [System.Drawing.StringAlignment]::Center

    # 路名
    $fRoad = New-Object System.Drawing.Font "Microsoft YaHei", (15 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString("镜潭路", $fRoad, (New-Object System.Drawing.SolidBrush $GREY), (New-Object System.Drawing.RectangleF 0, (24 * $S), $D, (20 * $S)), $fmt)

    # 右转箭头
    $pen = New-Object System.Drawing.Pen $WHITE, (20 * $S)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $ox = 90 * $S; $oy = 46 * $S
    $pt = { param($x, $y) New-Object System.Drawing.PointF ($ox + $x * $S), ($oy + $y * $S) }
    $g.DrawLine($pen, (& $pt 90 156), (& $pt 90 77))
    $g.DrawLine($pen, (& $pt 90 77),  (& $pt 144 77))
    $g.DrawLine($pen, (& $pt 144 77), (& $pt 110 41))
    $g.DrawLine($pen, (& $pt 144 77), (& $pt 110 113))

    # 车速（左）
    $fSpd = New-Object System.Drawing.Font $fam, (34 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString("96", $fSpd, [System.Drawing.Brushes]::White, (New-Object System.Drawing.RectangleF (14 * $S), (112 * $S), (120 * $S), (44 * $S)), $fmt)

    # 红绿灯（右）
    $dotSz = 36 * $S; $dotCx = 278 * $S; $dotCy = 94 * $S
    $g.FillEllipse((New-Object System.Drawing.SolidBrush $RED), ($dotCx - $dotSz/2), ($dotCy - $dotSz/2), $dotSz, $dotSz)
    $fTl = New-Object System.Drawing.Font "Arial", (30 * $S), ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString("12", $fTl, [System.Drawing.Brushes]::White, (New-Object System.Drawing.RectangleF (238 * $S), (116 * $S), (80 * $S), (36 * $S)), $fmt)

    # 距离 + 单位
    $fNum = New-Object System.Drawing.Font $fam, (62 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString("350", $fNum, [System.Drawing.Brushes]::White, (New-Object System.Drawing.RectangleF 0, (208 * $S), $D, (80 * $S)), $fmt)
    $fU = New-Object System.Drawing.Font $fam, (18 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString("M", $fU, (New-Object System.Drawing.SolidBrush $GREY), (New-Object System.Drawing.RectangleF 0, (278 * $S), $D, (20 * $S)), $fmt)

    # 时钟：左上角，26px
    if ($clock) {
        $fC = New-Object System.Drawing.Font $fam, (24 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
        $fmtR = New-Object System.Drawing.StringFormat
        $fmtR.Alignment = [System.Drawing.StringAlignment]::Far
        $fmtR.LineAlignment = [System.Drawing.StringAlignment]::Center
        $g.DrawString("08:35", $fC, (New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 0x8A, 0x8A, 0x8A))), (New-Object System.Drawing.RectangleF (2 * $S), (154 * $S), (98 * $S), (28 * $S)), $fmtR)
    }

    # 歌名：底部一行，14px
    if ($song) {
        $fM = New-Object System.Drawing.Font "Microsoft YaHei", (13 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
        $g.DrawString("夜空中最亮的星 - 逃跑计划", $fM, (New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 0x9A, 0x9A, 0x9A))), (New-Object System.Drawing.RectangleF (64 * $S), (302 * $S), (232 * $S), (20 * $S)), $fmt)
    }

    Save-Bmp $bmp $file
}

New-Mock $true  $false "$outDir\v5_nav_clock_left.png"
New-Mock $true  $true  "$outDir\v5_nav_clock_left_song.png"
New-Mock $false $true  "$outDir\v5_nav_song.png"
