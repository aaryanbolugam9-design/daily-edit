# Puts app\pulse.css and app\pulse.js into index.html, so the app stays one self-contained page. Run after editing them.
$root = Split-Path $PSScriptRoot; $p = Join-Path $root 'index.html'; $h = [IO.File]::ReadAllText($p)
foreach ($x in @(@('/*PULSE-CSS*/', '/*END-CSS*/', 'pulse.css'), @('/*PULSE-JS*/', '/*END-JS*/', 'pulse.js'))) {
  $a = $h.IndexOf($x[0]) + $x[0].Length; $b = $h.IndexOf($x[1], $a); if ($b -lt 0) { throw "marker missing: $($x[1])" }
  $h = $h.Substring(0, $a) + "`n" + [IO.File]::ReadAllText((Join-Path $PSScriptRoot $x[2])).Replace("`r`n", "`n").Trim() + "`n" + $h.Substring($b)
}
[IO.File]::WriteAllText($p, $h, (New-Object Text.UTF8Encoding $false)); "index.html: $([int]($h.Length / 1kb)) KB"