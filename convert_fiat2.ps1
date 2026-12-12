Add-Type -AssemblyName System.Drawing

$srcPath = "C:\Users\Administrator\AppData\Local\Doubao\User Data\ClipboardTemp\6b2e41b8-0f7d-4b32-99f9-96b9561fe302.png"
$outPrev = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\assets\fiat_preview.png"
$outC    = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\esp32_hud_v3\fiat_logo.cpp"

$src = [System.Drawing.Image]::FromFile($srcPath)
$W0 = $src.Width; $H0 = $src.Height

# 1) 找字的实际边界（非黑像素）
$r0 = New-Object System.Drawing.Rectangle 0, 0, $W0, $H0
$bd0 = $src.LockBits($r0, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$st0 = $bd0.Stride
$buf0 = New-Object byte[] ($st0 * $H0)
[System.Runtime.InteropServices.Marshal]::Copy($bd0.Scan0, $buf0, 0, $buf0.Length)
$src.UnlockBits($bd0)

$minx = $W0; $maxx = -1; $miny = $H0; $maxy = -1
for ($y = 0; $y -lt $H0; $y++) {
    for ($x = 0; $x -lt $W0; $x++) {
        $i = $y * $st0 + $x * 3
        $L = 0.299 * $buf0[$i + 2] + 0.587 * $buf0[$i + 1] + 0.114 * $buf0[$i]
        if ($L -gt 40) {
            if ($x -lt $minx) { $minx = $x }
            if ($x -gt $maxx) { $maxx = $x }
            if ($y -lt $miny) { $miny = $y }
            if ($y -gt $maxy) { $maxy = $y }
        }
    }
}
$cw = $maxx - $minx + 1
$ch = $maxy - $miny + 1
"原图 ${W0}x${H0}  字框 ${cw}x${ch} @($minx,$miny)"

# 2) 裁剪并缩放到目标宽度
$TW = 270
$TH = [int][Math]::Round($ch * $TW / $cw)
"输出: ${TW}x${TH}"

$small = New-Object System.Drawing.Bitmap $TW, $TH, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$g = [System.Drawing.Graphics]::FromImage($small)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.Clear([System.Drawing.Color]::Black)
$dest = New-Object System.Drawing.Rectangle 0, 0, $TW, $TH
$srcR = New-Object System.Drawing.Rectangle $minx, $miny, $cw, $ch
$g.DrawImage($src, $dest, $srcR, [System.Drawing.GraphicsUnit]::Pixel)
$g.Dispose()

$rect = New-Object System.Drawing.Rectangle 0, 0, $TW, $TH
$bd = $small.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$stride = $bd.Stride
$buf = New-Object byte[] ($stride * $TH)
[System.Runtime.InteropServices.Marshal]::Copy($bd.Scan0, $buf, 0, $buf.Length)
$small.UnlockBits($bd)

$alpha = New-Object byte[] ($TW * $TH)
for ($y = 0; $y -lt $TH; $y++) {
    for ($x = 0; $x -lt $TW; $x++) {
        $i = $y * $stride + $x * 3
        $L = 0.299 * $buf[$i + 2] + 0.587 * $buf[$i + 1] + 0.114 * $buf[$i]
        $v = [int](($L - 10) * 255 / 245)
        if ($v -lt 0) { $v = 0 }
        if ($v -gt 255) { $v = 255 }
        $alpha[$y * $TW + $x] = [byte]$v
    }
}

# 3) 预览：360 圆屏模拟（2 倍）
$prev = New-Object System.Drawing.Bitmap 720, 720, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$pg = [System.Drawing.Graphics]::FromImage($prev)
$pg.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$pg.Clear([System.Drawing.Color]::Black)
$penRing = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(60, 60, 60)), 2
$pg.DrawEllipse($penRing, 12, 12, 696, 696)
$pg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$mask = New-Object System.Drawing.Bitmap $TW, $TH, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$mrect = New-Object System.Drawing.Rectangle 0, 0, $TW, $TH
$mb = $mask.LockBits($mrect, [System.Drawing.Imaging.ImageLockMode]::WriteOnly, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$mstride = $mb.Stride
$mdata = New-Object byte[] ($mstride * $TH)
for ($y = 0; $y -lt $TH; $y++) {
    for ($x = 0; $x -lt $TW; $x++) {
        $a = $alpha[$y * $TW + $x]
        $j = $y * $mstride + $x * 3
        $mdata[$j] = $a; $mdata[$j + 1] = $a; $mdata[$j + 2] = $a
    }
}
[System.Runtime.InteropServices.Marshal]::Copy($mdata, 0, $mb.Scan0, $mdata.Length)
$mask.UnlockBits($mb)
$pg.DrawImage($mask, (720 - $TW * 2) / 2, (720 - $TH * 2) / 2, $TW * 2, $TH * 2)
$pg.Dispose()
$prev.Save($outPrev, [System.Drawing.Imaging.ImageFormat]::Png)

# 4) C 数组
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine("/* 开屏标志：Fiat 白色字标 ${TW}x${TH}，8bit alpha，白色 recolor */")
[void]$sb.AppendLine("#include <lvgl.h>")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("static const uint8_t fiat_logo_map[] = {")
$line = New-Object System.Text.StringBuilder
for ($k = 0; $k -lt $alpha.Length; $k++) {
    if ($k % 16 -eq 0) {
        if ($line.Length -gt 0) { [void]$sb.AppendLine($line.ToString()); [void]$line.Clear() }
        [void]$line.Append("  ")
    }
    [void]$line.Append(("0x{0:X2}," -f $alpha[$k]))
}
if ($line.Length -gt 0) { [void]$sb.AppendLine($line.ToString()) }
[void]$sb.AppendLine("};")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("extern const lv_img_dsc_t fiat_logo;")
[void]$sb.AppendLine("const lv_img_dsc_t fiat_logo = {")
[void]$sb.AppendLine("  { LV_IMG_CF_ALPHA_8BIT, 0, 0, $TW, $TH },")
[void]$sb.AppendLine("  $TW * $TH,")
[void]$sb.AppendLine("  fiat_logo_map,")
[void]$sb.AppendLine("};")
Set-Content -Path $outC -Value $sb.ToString() -Encoding UTF8
"c file: $((Get-Item $outC).Length) bytes"
