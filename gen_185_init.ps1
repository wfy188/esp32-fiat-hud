$src = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\references\waveshare_ST77916.c"
$out = "C:\Users\Administrator\Doubao\chats\2026-12-03\new-chat\esp32_hud\esp32_hud_v3\st77916_185_init.h"

$lines = Get-Content $src
$start = $false
$rows = @()
foreach ($l in $lines) {
  if ($l -match 'vendor_specific_init_new\[\]\s*=') { $start = $true; continue }
  if ($start) {
    if ($l -match '^\s*\};') { break }
    # {0xXX, (uint8_t []){0xAA, 0xBB}, N, D},
    if ($l -match '^\s*\{0x([0-9A-Fa-f]{2}),\s*(?:\(uint8_t\s*\[\]\)\{([^}]*)\})?,\s*(\d+),\s*(\d+)') {
      $cmd = $matches[1]
      $paramsRaw = $matches[2]
      $delay = [int]$matches[4]
      $params = @()
      if ($paramsRaw) {
        foreach ($p in ($paramsRaw -split ',')) {
          $p = $p.Trim()
          if ($p -match '0x([0-9A-Fa-f]{2})') { $params += $matches[1] }
        }
      }
      $rows += [pscustomobject]@{ cmd = $cmd; params = $params; delay = $delay }
    }
  }
}

$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine("/* ST77916 1.85in 360x360 vendor init -- 转自微雪官方 ESP-IDF 例程")
[void]$sb.AppendLine("   waveshareteam/ESP32-S3-Touch-LCD-1.85  main/LCD_Driver/ST77916.c */")
[void]$sb.AppendLine("#ifndef ST77916_185_INIT_H")
[void]$sb.AppendLine("#define ST77916_185_INIT_H")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("static const uint8_t st77916_185_init_operations[] = {")
[void]$sb.AppendLine("    BEGIN_WRITE,")

$open = $true
foreach ($r in $rows) {
  $c = "0x" + $r.cmd.ToUpper()
  $n = $r.params.Count
  if ($n -eq 0) {
    [void]$sb.AppendLine("    WRITE_COMMAND_8, $c,")
  } elseif ($n -eq 1) {
    [void]$sb.AppendLine("    WRITE_C8_D8, $c, 0x" + $r.params[0].ToUpper() + ",")
  } elseif ($n -eq 2) {
    [void]$sb.AppendLine("    WRITE_C8_D16, $c, 0x" + $r.params[0].ToUpper() + ", 0x" + $r.params[1].ToUpper() + ",")
  } else {
    [void]$sb.AppendLine("    WRITE_COMMAND_8, $c,")
    [void]$sb.AppendLine("    WRITE_BYTES, $n, 0x" + ($r.params | ForEach-Object { $_.ToUpper() } | Join-String -Separator ", 0x") + ",")
  }
  if ($r.delay -gt 0) {
    [void]$sb.AppendLine("    END_WRITE,")
    [void]$sb.AppendLine("    DELAY, $($r.delay),")
    [void]$sb.AppendLine("    BEGIN_WRITE,")
  }
}
[void]$sb.AppendLine("    END_WRITE")
[void]$sb.AppendLine("};")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("#endif")

Set-Content -Path $out -Value $sb.ToString() -Encoding UTF8
"rows=$($rows.Count)  -> $out"

