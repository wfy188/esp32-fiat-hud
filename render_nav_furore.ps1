Add-Type -AssemblyName System.Drawing
$WHITE = [System.Drawing.Color]::White
$GREY = [System.Drawing.Color]::FromArgb(255, 0x9A, 0x9A, 0x9A)
$BUS = [System.Drawing.Color]::FromArgb(255, 0x1E, 0x7B, 0xFF)
$LIMITRED = [System.Drawing.Color]::FromArgb(255, 0xEB, 0x2D, 0x37)

$pfc = New-Object System.Drawing.Text.PrivateFontCollection
$pfc.AddFontFile("C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\fonts\Furore.otf")
$FAM = $pfc.Families[0]

function Add-Base($g) {
    $g.Clear([System.Drawing.Color]::Black)
    $p = New-Object System.Drawing.Pen($BUS, 7)
    $g.DrawEllipse($p, 12, 12, 335, 335)
}

function New-NavF([int]$kind, [string]$road, [string]$dist, [string]$unit, [string]$limit, [string]$file) {
    $bmp = New-Object System.Drawing.Bitmap (360 * 2), (360 * 2)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $g.ScaleTransform(2, 2)
    Add-Base $g

    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center

    # 路名
    $fRoad = New-Object System.Drawing.Font "Microsoft YaHei", 15, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $bRoad = New-Object System.Drawing.SolidBrush($GREY)
    $g.DrawString($road, $fRoad, $bRoad, (New-Object System.Drawing.RectangleF 20, 30, 320, 20), $sf)

    # 箭头
    $pen = New-Object System.Drawing.Pen($WHITE, 18)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $ox = 105; $oy = 50
    switch ($kind) {
        0 {
            $g.DrawLine($pen, ($ox + 70), ($oy + 125), ($ox + 70), ($oy + 20))
            $g.DrawLine($pen, ($ox + 70), ($oy + 20), ($ox + 42), ($oy + 55))
            $g.DrawLine($pen, ($ox + 70), ($oy + 20), ($ox + 98), ($oy + 55))
        }
        2 {
            $g.DrawLine($pen, ($ox + 70), ($oy + 125), ($ox + 70), ($oy + 62))
            $g.DrawLine($pen, ($ox + 70), ($oy + 62), ($ox + 113), ($oy + 62))
            $g.DrawLine($pen, ($ox + 113), ($oy + 62), ($ox + 87), ($oy + 34))
            $g.DrawLine($pen, ($ox + 113), ($oy + 62), ($ox + 87), ($oy + 90))
        }
    }

    # 距离数字 Furore 100
    $fNum = New-Object System.Drawing.Font $FAM, 78, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $bNum = New-Object System.Drawing.SolidBrush($WHITE)
    $sz = $g.MeasureString($dist, $fNum)
    $nx = 180 - $sz.Width / 2
    $g.DrawString($dist, $fNum, $bNum, $nx, 202)

    # 单位
    $fU = New-Object System.Drawing.Font $FAM, 22, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $bU = New-Object System.Drawing.SolidBrush($GREY)
    $g.DrawString($unit, $fU, $bU, (New-Object System.Drawing.PointF 155, 298))

    # 限速：红圈白字
    $cx = 274; $cy = 86; $r = 24
    $pr = New-Object System.Drawing.Pen($LIMITRED, 4)
    $g.DrawEllipse($pr, ($cx - $r), ($cy - $r), ($r * 2), ($r * 2))
    $fLim = New-Object System.Drawing.Font $FAM, 22, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $sfC = New-Object System.Drawing.StringFormat
    $sfC.Alignment = [System.Drawing.StringAlignment]::Center
    $sfC.LineAlignment = [System.Drawing.StringAlignment]::Center
    $g.DrawString($limit, $fLim, (New-Object System.Drawing.SolidBrush($WHITE)), (New-Object System.Drawing.RectangleF ($cx - $r), ($cy - $r), ($r * 2), ($r * 2)), $sfC)

    $small = New-Object System.Drawing.Bitmap 360, 360
    $g2 = [System.Drawing.Graphics]::FromImage($small)
    $g2.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g2.DrawImage($bmp, 0, 0, 360, 360)
    $small.Save($file, [System.Drawing.Imaging.ImageFormat]::Png)
    "OK $file"
}

$outDir = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\ui_preview"
New-NavF 2 "镜潭路" "350" "M" "60" "$outDir\nav_furore_right.png"
New-NavF 0 "中岳路" "1.2" "KM" "80" "$outDir\nav_furore_straight.png"



