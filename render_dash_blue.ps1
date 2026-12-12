Add-Type -AssemblyName System.Drawing
$S = 2                     # 2 倍超采样
$D = 360 * $S
$out = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\ui_preview\dash_blue_预览.png"

function New-Canvas {
  $bmp = New-Object System.Drawing.Bitmap $D, $D
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
  $g.Clear([System.Drawing.Color]::Black)
  return @{bmp = $bmp; g = $g}
}

$fmt = New-Object System.Drawing.StringFormat
$fmt.Alignment = [System.Drawing.StringAlignment]::Center
$fmt.LineAlignment = [System.Drawing.StringAlignment]::Center

function Draw-Dash([int]$v, [string]$limit, [string]$stat, [string]$file) {
  $c = New-Canvas
  $g = $c.g

  # 整圈红环
  $penRing = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(30, 123, 255)), (7 * $S)
  $m = 12 * $S
  $rect = New-Object System.Drawing.Rectangle $m, $m, ($D - 2 * $m), ($D - 2 * $m)
  $g.DrawEllipse($penRing, $rect)

  # 巨大白色数字（Bahnschrift）
  $fam = New-Object System.Drawing.FontFamily "Bahnschrift"
  $fontBig = New-Object System.Drawing.Font $fam, (122 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
  $rectNum = New-Object System.Drawing.RectangleF 0, (112 * $S), $D, (140 * $S)
  $g.DrawString("$v", $fontBig, [System.Drawing.Brushes]::White, $rectNum, $fmt)

  # km/h
  $fontSm = New-Object System.Drawing.Font "Bahnschrift", (15 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
  $brushGray = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(138, 138, 138))
  $rectUnit = New-Object System.Drawing.RectangleF 0, (250 * $S), $D, (20 * $S)
  $g.DrawString("km/h", $fontSm, $brushGray, $rectUnit, $fmt)

  # 统计行
  $fontStat = New-Object System.Drawing.Font "Microsoft YaHei", (13 * $S), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
  $brushDim = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(106, 106, 106))
  $rectStat = New-Object System.Drawing.RectangleF 0, (285 * $S), $D, (20 * $S)
  $g.DrawString($stat, $fontStat, $brushDim, $rectStat, $fmt)

  # 限速圈（右上）
  $cx = 268 * $S; $cy = 92 * $S; $r = 26 * $S
  $brushWhite = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::White)
  $g.FillEllipse($brushWhite, ($cx - $r), ($cy - $r), (2 * $r), (2 * $r))
  $penRed = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(30, 123, 255)), (3.5 * $S)
  $g.DrawEllipse($penRed, ($cx - $r), ($cy - $r), (2 * $r), (2 * $r))
  $fontLim = New-Object System.Drawing.Font $fam, (22 * $S), ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
  $rectLim = New-Object System.Drawing.RectangleF ($cx - $r), ($cy - $r), (2 * $r), (2 * $r)
  $g.DrawString($limit, $fontLim, [System.Drawing.Brushes]::Black, $rectLim, $fmt)

  $big = New-Object System.Drawing.Bitmap $D, $D
  $g2 = [System.Drawing.Graphics]::FromImage($big)
  $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g2.DrawImage($c.bmp, 0, 0, $D, $D)
  $small = New-Object System.Drawing.Bitmap 360, 360
  $g3 = [System.Drawing.Graphics]::FromImage($small)
  $g3.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
  $g3.DrawImage($big, 0, 0, 360, 360)
  $small.Save($file, [System.Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $c.bmp.Dispose(); $g2.Dispose(); $g3.Dispose(); $big.Dispose(); $small.Dispose()
}

Draw-Dash 96 "60" "最高 132 · 均 78 · 12.4km" $out
"OK: $out"


