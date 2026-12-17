# Builds the website version of The Daily Edit into .\site (used by GitHub Pages)
param([string]$Root = $PSScriptRoot)
$ErrorActionPreference = 'Stop'
$data = Join-Path $Root 'data'
$site = Join-Path $Root 'site'
New-Item -ItemType Directory -Force (Join-Path $site 'archive') | Out-Null
$utf8 = New-Object Text.UTF8Encoding $false

$edPath = Join-Path $data 'edition.json'
if (-not (Test-Path $edPath)) { throw 'No edition was gathered.' }
$edText = [IO.File]::ReadAllText($edPath)
$ed = $edText | ConvertFrom-Json

# the page, with today's edition built in so it shows at once on a phone
$tpl = [IO.File]::ReadAllText((Join-Path $Root 'index.html'))
$page = $tpl.Replace('</head>', "<script id=""edition"" type=""application/json"">$($edText.Replace('</', '<\/'))</script>`n</head>")
[IO.File]::WriteAllText((Join-Path $site 'index.html'), $page, $utf8)
[IO.File]::WriteAllText((Join-Path $site 'edition.json'), $edText, $utf8)
[IO.File]::WriteAllText((Join-Path $site 'status.json'), (@{ running = $false; finishedAt = $ed.updated } | ConvertTo-Json -Compress), $utf8)

# daily brief archive
$days = @()
foreach ($f in Get-ChildItem (Join-Path $data 'archive') -Filter '*.json' -ErrorAction SilentlyContinue) {
  if ($f.BaseName -match '^\d{4}-\d{2}-\d{2}$') { Copy-Item $f.FullName (Join-Path $site 'archive') -Force; $days += $f.BaseName }
}
$days = @($days | Sort-Object -Descending)
[IO.File]::WriteAllText((Join-Path $site 'archive\index.json'), (ConvertTo-Json -Compress -InputObject $days), $utf8)
[IO.File]::WriteAllText((Join-Path $site '.nojekyll'), '', $utf8)
# installable phone app: manifest, offline helper and icons
foreach ($f in 'manifest.webmanifest', 'sw.js', 'icon-192.png', 'icon-512.png') {
  $p = Join-Path $Root $f; if (Test-Path $p) { Copy-Item $p $site -Force }
}
"Site built: $($days.Count) archived days, edition from $($ed.updated)"
