Add-Type -AssemblyName System.Drawing
$dir = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\samples"
$files = Get-ChildItem $dir -Filter "a*.png" | Sort-Object Name

foreach ($f in $files) {
    $bmp = New-Object System.Drawing.Bitmap $f.FullName
    $w = $bmp.Width
    $h = $bmp.Height
    $minx = $w
    $maxx = -1
    $miny = $h
    $maxy = -1
    $cnt = 0
    $leftN = 0
    $rightN = 0

    for ($y = 0; $y -lt $h; $y += 2) {
        for ($x = 0; $x -lt $w; $x += 2) {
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
    Write-Output ("{0}: w={1} h={2} ratio={3:N2} px={4} X={5}-{6} Y={7}-{8}" -f $f.BaseName, $bw, $bh, ($bw / $bh), $cnt, $minx, $maxx, $miny, $maxy)
}
