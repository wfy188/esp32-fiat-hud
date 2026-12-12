Add-Type -AssemblyName System.Drawing
$src = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\samples"
$dst = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\samples_core"
New-Item -ItemType Directory -Force -Path $dst | Out-Null

$rect = New-Object System.Drawing.Rectangle 60, 85, 140, 135
$files = Get-ChildItem $src -Filter "a*.png" | Sort-Object Name

foreach ($f in $files) {
    $img = [System.Drawing.Image]::FromFile($f.FullName)
    $bmp = New-Object System.Drawing.Bitmap 140, 135
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.DrawImage($img, (New-Object System.Drawing.Rectangle 0, 0, 140, 135), $rect, [System.Drawing.GraphicsUnit]::Pixel)
    $g.Dispose()
    $img.Dispose()
    $out = Join-Path $dst ($f.BaseName + ".png")
    $bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)

    $minx = 140; $maxx = -1; $miny = 135; $maxy = -1; $cnt = 0; $leftN = 0; $rightN = 0
    for ($y = 0; $y -lt 135; $y++) {
        for ($x = 0; $x -lt 140; $x++) {
            $c = $bmp.GetPixel($x, $y)
            if ($c.R -gt 200 -and $c.G -gt 200 -and $c.B -gt 200) {
                $cnt++
                if ($x -lt $minx) { $minx = $x }
                if ($x -gt $maxx) { $maxx = $x }
                if ($y -lt $miny) { $miny = $y }
                if ($y -gt $maxy) { $maxy = $y }
            }
        }
    }
    $bmp.Dispose()

    if ($cnt -eq 0) {
        Write-Output ("{0}: EMPTY" -f $f.BaseName)
        continue
    }
    $bw = $maxx - $minx + 1
    $bh = $maxy - $miny + 1
    Write-Output ("{0}: w={1} h={2} r={3:N2} px={4} X={5}-{6} Y={7}-{8}" -f $f.BaseName, $bw, $bh, ($bw / $bh), $cnt, $minx, $maxx, $miny, $maxy)
}
