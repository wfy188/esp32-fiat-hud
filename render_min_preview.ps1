Add-Type -AssemblyName System.Drawing

$OutDir = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\ui_preview"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$BLACK   = [System.Drawing.Color]::Black
$WHITE   = [System.Drawing.Color]::White
$GREY    = [System.Drawing.Color]::FromArgb(255, 0x8A, 0x8A, 0x8A)
$GREY2   = [System.Drawing.Color]::FromArgb(255, 0x5A, 0x5A, 0x5A)
$YELLOW  = [System.Drawing.Color]::FromArgb(255, 0xFF, 0xE0, 0x00)
$RED     = [System.Drawing.Color]::FromArgb(255, 0xE0, 0x2B, 0x2B)

function New-Font([string]$n, [int]$px, [bool]$bold) {
    $st = if ($bold) { [System.Drawing.FontStyle]::Bold } else { [System.Drawing.FontStyle]::Regular }
    New-Object System.Drawing.Font($n, $px, $st, [System.Drawing.GraphicsUnit]::Pixel)
}

function Add-Base($g) {
    $g.Clear([System.Drawing.Color]::FromArgb(255, 0x16, 0x16, 0x16))
    $b = New-Object System.Drawing.SolidBrush($BLACK)
    $g.FillEllipse($b, 0, 0, 359, 359)
    $p = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(50, 0x44, 0x44, 0x44), 1)
    $g.DrawEllipse($p, 0, 0, 359, 359)
}

function Add-Limit($g, [int]$val, [int]$cx, [int]$cy) {
    # 限速：红圈白底黑字
    $r = 25
    $br = New-Object System.Drawing.SolidBrush($WHITE)
    $g.FillEllipse($br, ($cx - $r), ($cy - $r), ($r * 2), ($r * 2))
    $pr = New-Object System.Drawing.Pen($RED, 5)
    $g.DrawEllipse($pr, ($cx - $r), ($cy - $r), ($r * 2 - 1), ($r * 2 - 1))
    $f = New-Font "Microsoft YaHei" 24 $true
    $b = New-Object System.Drawing.SolidBrush($BLACK)
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $g.DrawString("$val", $f, $b, (New-Object System.Drawing.RectangleF ($cx - $r), ($cy - $r), ($r * 2), ($r * 2)), $sf)
}

# ============ 导航页（极简） ============
function New-NavMin([int]$kind, [string]$road, [string]$dist, [string]$unit, [int]$limit) {
    $bmp = New-Object System.Drawing.Bitmap 360, 360
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias
    Add-Base $g

    # 路名（小、灰）
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $fRoad = New-Font "Microsoft YaHei" 15 $false
    $bRoad = New-Object System.Drawing.SolidBrush($GREY)
    $g.DrawString($road, $fRoad, $bRoad, (New-Object System.Drawing.RectangleF 20, 40, 320, 20), $sf)

    # 大箭头：容器 150x150，中心(175,140)
    $pen = New-Object System.Drawing.Pen($WHITE, 18)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $ox = 105; $oy = 65   # 容器左上
    switch ($kind) {
        0 {
            $g.DrawLine($pen, ($ox + 70), ($oy + 125), ($ox + 70), ($oy + 20))
            $g.DrawLine($pen, ($ox + 70), ($oy + 20), ($ox + 42), ($oy + 55))
            $g.DrawLine($pen, ($ox + 70), ($oy + 20), ($ox + 98), ($oy + 55))
        }
        1 {
            $g.DrawLine($pen, ($ox + 75), ($oy + 125), ($ox + 75), ($oy + 62))
            $g.DrawLine($pen, ($ox + 75), ($oy + 62), ($ox + 32), ($oy + 62))
            $g.DrawLine($pen, ($ox + 32), ($oy + 62), ($ox + 58), ($oy + 34))
            $g.DrawLine($pen, ($ox + 32), ($oy + 62), ($ox + 58), ($oy + 90))
        }
        2 {
            $g.DrawLine($pen, ($ox + 70), ($oy + 125), ($ox + 70), ($oy + 62))
            $g.DrawLine($pen, ($ox + 70), ($oy + 62), ($ox + 113), ($oy + 62))
            $g.DrawLine($pen, ($ox + 113), ($oy + 62), ($ox + 87), ($oy + 34))
            $g.DrawLine($pen, ($ox + 113), ($oy + 62), ($ox + 87), ($oy + 90))
        }
        3 {
            $g.DrawLine($pen, ($ox + 95), ($oy + 125), ($ox + 95), ($oy + 50))
            $g.DrawLine($pen, ($ox + 95), ($oy + 50), ($ox + 42), ($oy + 50))
            $g.DrawLine($pen, ($ox + 42), ($oy + 50), ($ox + 42), ($oy + 100))
            $g.DrawLine($pen, ($ox + 42), ($oy + 100), ($ox + 24), ($oy + 78))
            $g.DrawLine($pen, ($ox + 42), ($oy + 100), ($ox + 60), ($oy + 78))
        }
    }

    # 距离：超大数字 + 小单位
    $fNum = New-Font "Microsoft YaHei" 76 $true
    $bNum = New-Object System.Drawing.SolidBrush($WHITE)
    $sz = $g.MeasureString($dist, $fNum)
    $nx = 180 - $sz.Width / 2
    $g.DrawString($dist, $fNum, $bNum, $nx, 218)

    $fU = New-Font "Microsoft YaHei" 20 $false
    $bU = New-Object System.Drawing.SolidBrush($GREY)
    $g.DrawString($unit, $fU, $bU, ($nx + $sz.Width - 4), (218 + $sz.Height - 26))

    Add-Limit $g $limit 282 78
    $g.Dispose()
    return $bmp
}

# ============ 码表页（极简） ============
function New-DashMin([int]$v, [int]$vmax, [int]$vavg, [double]$odo, [int]$limit) {
    $bmp = New-Object System.Drawing.Bitmap 360, 360
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias
    Add-Base $g

    # 外圈：底槽深灰细弧 + 黄色进度弧（270°）
    $arcRect = New-Object System.Drawing.Rectangle 13, 13, 333, 333
    $penBg = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 0x2A, 0x2A, 0x2A), 5)
    $g.DrawArc($penBg, $arcRect, 135, 270)
    $sw = 270 * $v / 180
    if ($sw -gt 0) {
        $penFg = New-Object System.Drawing.Pen($YELLOW, 5)
        $g.DrawArc($penFg, $arcRect, 135, $sw)
    }

    # 中央车速
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Center
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
    $fV = New-Font "Microsoft YaHei" 88 $true
    $bV = New-Object System.Drawing.SolidBrush($WHITE)
    $g.DrawString("$v", $fV, $bV, (New-Object System.Drawing.RectangleF 0, 105, 360, 100), $sf)

    $fU = New-Font "Microsoft YaHei" 17 $false
    $bU = New-Object System.Drawing.SolidBrush($GREY)
    $g.DrawString("km/h", $fU, $bU, (New-Object System.Drawing.RectangleF 0, 208, 360, 20), $sf)

    # 底部一行极简统计
    $fSt = New-Font "Microsoft YaHei" 15 $false
    $bSt = New-Object System.Drawing.SolidBrush($GREY2)
    $stat = "最高 $vmax · 均 $vavg · " + $odo.ToString("0.0") + "km"
    $g.DrawString($stat, $fSt, $bSt, (New-Object System.Drawing.RectangleF 0, 282, 360, 20), $sf)

    Add-Limit $g $limit 268 92
    $g.Dispose()
    return $bmp
}

# ---- 输出单图 ----
$n1 = New-NavMin 2 "镜潭路" "350" "米" 60
$n1.Save((Join-Path $OutDir "min_nav_right.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$n2 = New-NavMin 0 "中岳路" "1.2" "公里" 80
$n2.Save((Join-Path $OutDir "min_nav_straight.png"), [System.Drawing.Imaging.ImageFormat]::Png)
$d1 = New-DashMin 83 102 45 6.8 80
$d1.Save((Join-Path $OutDir "min_dash.png"), [System.Drawing.Imaging.ImageFormat]::Png)

# ---- 拼图 4 格 ----
$m = New-Object System.Drawing.Bitmap 800, 800
$gm = [System.Drawing.Graphics]::FromImage($m)
$gm.Clear([System.Drawing.Color]::FromArgb(255, 0x0A, 0x0A, 0x0A))
$gm.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$sf2 = New-Object System.Drawing.StringFormat
$sf2.Alignment = [System.Drawing.StringAlignment]::Center
$fLab = New-Font "Microsoft YaHei" 17 $false
$bLab = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 0x9A, 0x9A, 0x9A))

$items = @(
    @{img = $n1; x = 20;  y = 20;  t = "导航 · 右转" },
    @{img = $n2; x = 410; y = 20;  t = "导航 · 直行" },
    @{img = $d1; x = 20;  y = 410; t = "码表" }
)
foreach ($it in $items) {
    $gm.DrawImage($it.img, $it.x, $it.y, 360, 360)
    $gm.DrawString($it.t, $fLab, $bLab, (New-Object System.Drawing.RectangleF $it.x, ($it.y + 366), 360, 24), $sf2)
}

# 空格放说明
$fTip = New-Font "Microsoft YaHei" 15 $false
$bTip = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 0x70, 0x70, 0x70))
$gm.DrawString("360 圆屏 · 极简版", $fTip, $bTip, (New-Object System.Drawing.RectangleF 410, 540, 360, 100), $sf2)

$gm.Dispose()
$mp = Join-Path $OutDir "min_全部.png"
$m.Save($mp, [System.Drawing.Imaging.ImageFormat]::Png)
Write-Output "saved $mp"
