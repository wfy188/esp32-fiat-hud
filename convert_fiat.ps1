Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Drawing.Imaging

$srcPath = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\assets\fiat_raw.png"
$SZ = 288
$outPrev = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\assets\fiat_preview.png"
$outC    = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\esp32_hud_v3\fiat_logo.cpp"

$src = [System.Drawing.Image]::FromFile($srcPath)
$small = New-Object System.Drawing.Bitmap $SZ, $SZ, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$g = [System.Drawing.Graphics]::FromImage($small)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.DrawImage($src, 0, 0, $SZ, $SZ)
$g.Dispose()

$rect = New-Object System.Drawing.Rectangle 0, 0, $SZ, $SZ
$bd = $small.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$stride = $bd.Stride
$buf = New-Object byte[] ($stride * $SZ)
[System.Runtime.InteropServices.Marshal]::Copy($bd.Scan0, $buf, 0, $buf.Length)
$small.UnlockBits($bd)

$alpha = New-Object byte[] ($SZ * $SZ)
$cx = ($SZ - 1) / 2.0
$cy = ($SZ - 1) / 2.0
$rOuter = 0.405 * $SZ        # 徽章外径 760/920 ≈ 0.826

for ($y = 0; $y -lt $SZ; $y++) {
    for ($x = 0; $x -lt $SZ; $x++) {
        $i = $y * $stride + $x * 3
        $b = $buf[$i]; $gg = $buf[$i + 1]; $r = $buf[$i + 2]     # BGR 顺序
        $L = 0.299 * $r + 0.587 * $gg + 0.114 * $b
        $dx = $x - $cx; $dy = $y - $cy
        $d = [Math]::Sqrt($dx * $dx + $dy * $dy)
        $a = 0
        if ($d -lt $rOuter) {
            if ($L -gt 195) { $a = 255 }
        }
        $alpha[$y * $SZ + $x] = [byte]$a
    }
}

# 预览：黑底白图
$prev = New-Object System.Drawing.Bitmap $SZ, $SZ, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$pb = $prev.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::WriteOnly, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$pstride = $pb.Stride
$pdata = New-Object byte[] ($pstride * $SZ)
for ($y = 0; $y -lt $SZ; $y++) {
    for ($x = 0; $x -lt $SZ; $x++) {
        $a = $alpha[$y * $SZ + $x]
        $j = $y * $pstride + $x * 3
        $pdata[$j] = $a; $pdata[$j + 1] = $a; $pdata[$j + 2] = $a
    }
}
[System.Runtime.InteropServices.Marshal]::Copy($pdata, 0, $pb.Scan0, $pdata.Length)
$prev.UnlockBits($pb)
$prev.Save($outPrev, [System.Drawing.Imaging.ImageFormat]::Png)

# 生成 C 数组
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine("/* Furore 项目自带：Fiat 开机标志 288x288，8bit alpha，白色 recolor */")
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
[void]$sb.AppendLine("  { LV_IMG_CF_ALPHA_8BIT, 0, 0, $SZ, $SZ },")
[void]$sb.AppendLine("  $SZ * $SZ,")
[void]$sb.AppendLine("  fiat_logo_map,")
[void]$sb.AppendLine("};")

Set-Content -Path $outC -Value $sb.ToString() -Encoding UTF8
"preview: $outPrev"
"c file: $outC  $((Get-Item $outC).Length) bytes"
