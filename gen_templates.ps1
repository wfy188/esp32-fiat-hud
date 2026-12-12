Add-Type -AssemblyName System.Drawing
$dst = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\samples_core"
$tplDir = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\templates"
New-Item -ItemType Directory -Force -Path $tplDir | Out-Null

$files = Get-ChildItem $dst -Filter "a*.png" | Sort-Object Name

foreach ($f in $files) {
    $bmp = New-Object System.Drawing.Bitmap $f.FullName
    $w = $bmp.Width; $h = $bmp.Height
    $minx = $w; $maxx = -1; $miny = $h; $maxy = -1
    for ($y = 0; $y -lt $h; $y++) {
        for ($x = 0; $x -lt $w; $x++) {
            $c = $bmp.GetPixel($x, $y)
            if ($c.R -gt 200 -and $c.G -gt 200 -and $c.B -gt 200) {
                if ($x -lt $minx) { $minx = $x }
                if ($x -gt $maxx) { $maxx = $x }
                if ($y -lt $miny) { $miny = $y }
                if ($y -gt $maxy) { $maxy = $y }
            }
        }
    }
    $bw = $maxx - $minx + 1
    $bh = $maxy - $miny + 1
    $r = $bw / $bh

    # 顶部 25% 区域白像素的 x 质心相对位置（0=最左,1=最右）
    $topLimit = $miny + [int]($bh * 0.25)
    $sumX = 0; $nTop = 0
    for ($y = $miny; $y -le $topLimit; $y++) {
        for ($x = $minx; $x -le $maxx; $x++) {
            $c = $bmp.GetPixel($x, $y)
            if ($c.R -gt 200 -and $c.G -gt 200 -and $c.B -gt 200) { $sumX += $x; $nTop++ }
        }
    }
    $topCx = if ($nTop -gt 0) { (($sumX / $nTop) - $minx) / [double]$bw } else { -1 }

    # 生成 48x48 归一化白色 mask 模板
    $tpl = New-Object System.Drawing.Bitmap 48, 48
    for ($ty = 0; $ty -lt 48; $ty++) {
        for ($tx = 0; $tx -lt 48; $tx++) {
            $sx = $minx + [int]($tx * $bw / 48)
            $sy = $miny + [int]($ty * $bh / 48)
            $c = $bmp.GetPixel($sx, $sy)
            if ($c.R -gt 200 -and $c.G -gt 200 -and $c.B -gt 200) {
                $tpl.SetPixel($tx, $ty, [System.Drawing.Color]::Black)
            } else {
                $tpl.SetPixel($tx, $ty, [System.Drawing.Color]::White)
            }
        }
    }
    $tplPath = Join-Path $tplDir ($f.BaseName + "_mask.png")
    $tpl.Save($tplPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $tpl.Dispose()
    $bmp.Dispose()

    Write-Output ("{0}: {1}x{2} r={3:N2} topCx={4:N2}  ({5})" -f $f.BaseName, $bw, $bh, $r, $topCx, $tplPath)
}
