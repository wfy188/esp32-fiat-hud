Add-Type -AssemblyName System.Drawing
$S = 2
$D = 360 * $S
$ttf = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\fonts\dsdigital\DS-DIGIB.TTF"
$out = $args[0]
$num = $args[1]
$numPx = [int]$args[2]

$pfc = New-Object System.Drawing.Text.PrivateFontCollection
$pfc.AddFontFile($ttf)
$fam = $pfc.Families[0]

$bmp = New-Object System.Drawing.Bitmap $D, $D
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
$g.Clear([System.Drawing.Color]::Black)

# 蓝环
$penRing = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(30, 123, 255)), (7 * $S)
$m = 12 * $S
$rect = New-Object System.Drawing.Rectangle $m, $m, ($D - 2 * $m), ($D - 2 * $m)
$g.DrawEllipse($penRing, $rect)

$fmt = New-Object System.Drawing.StringFormat
$fmt.Alignment = [System.Drawing.StringAlignment]::Center
$fmt.LineAlignment = [System.Drawing.StringAlignment]::Center

# 数码管数字
$fontBig = New-Object System.Drawing.Font $fam, ($numPx * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
$rectNum = New-Object System.Drawing.RectangleF 0, (150 * $S), $D, (110 * $S)
$g.DrawString($num, $fontBig, [System.Drawing.Brushes]::White, $rectNum, $fmt)

# km/h
$fontSm = New-Object System.Drawing.Font $fam, (16 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
$brushGray = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(138, 138, 138))
$rectUnit = New-Object System.Drawing.RectangleF 0, (262 * $S), $D, (20 * $S)
$g.DrawString("KM/H", $fontSm, $brushGray, $rectUnit, $fmt)

# 统计行
$fontStat = New-Object System.Drawing.Font "Microsoft YaHei", (13 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
$brushDim = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(106, 106, 106))
$rectStat = New-Object System.Drawing.RectangleF 0, (292 * $S), $D, (20 * $S)
$g.DrawString("最高 132 · 均 78 · 12.4km", $fontStat, $brushDim, $rectStat, $fmt)

# 限速圈
$cx = 268 * $S; $cy = 92 * $S; $r = 26 * $S
$brushWhite = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::White)
$g.FillEllipse($brushWhite, ($cx - $r), ($cy - $r), (2 * $r), (2 * $r))
$penRed = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(232, 32, 42)), (3.5 * $S)
$g.DrawEllipse($penRed, ($cx - $r), ($cy - $r), (2 * $r), (2 * $r))
$fontLim = New-Object System.Drawing.Font "Bahnschrift", (22 * $S), ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$rectLim = New-Object System.Drawing.RectangleF ($cx - $r), ($cy - $r), (2 * $r), (2 * $r)
$g.DrawString("60", $fontLim, [System.Drawing.Brushes]::Black, $rectLim, $fmt)

$small = New-Object System.Drawing.Bitmap 360, 360
$g2 = [System.Drawing.Graphics]::FromImage($small)
$g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g2.DrawImage($bmp, 0, 0, 360, 360)
$small.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)
"OK $out family=$($fam.Name)"
