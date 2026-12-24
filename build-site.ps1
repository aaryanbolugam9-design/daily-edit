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

# safety check: never replace the live site with a broken or nearly empty edition
# (if this fails, publishing is skipped and readers keep the last good edition until the next run)
$deskNames = @($ed.news.PSObject.Properties.Name)
$stories = 0; $filled = 0
foreach ($d in $deskNames) { $n = @($ed.news.$d).Count; $stories += $n; if ($n -ge 3) { $filled++ } }
if (-not $ed.updated -or $stories -lt 60 -or $filled -lt [Math]::Ceiling($deskNames.Count * 0.6)) {
  throw "Edition looks broken ($stories stories, $filled of $($deskNames.Count) sections filled); keeping the last good site."
}

# the page, with today's edition built in so it shows at once on a phone
$tpl = [IO.File]::ReadAllText((Join-Path $Root 'index.html'))
# version of the app's design and code: open copies compare it and reload themselves when it changes
$md5 = [Security.Cryptography.MD5]::Create()
$build = -join ($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes($tpl)) | Select-Object -First 6 | ForEach-Object { $_.ToString('x2') })
$tpl = $tpl.Replace("const BUILD='dev';", "const BUILD='$build';")
$page = $tpl.Replace('</head>', "<script id=""edition"" type=""application/json"">$($edText.Replace('</', '<\/'))</script>`n</head>")
[IO.File]::WriteAllText((Join-Path $site 'index.html'), $page, $utf8)
[IO.File]::WriteAllText((Join-Path $site 'edition.json'), $edText, $utf8)
foreach ($f in 'pulse.json', 'sources.json', 'alerts.json') { $p = Join-Path $data $f; if (Test-Path $p) { Copy-Item $p $site -Force } }   # The Pulse
[IO.File]::WriteAllText((Join-Path $site 'status.json'), (@{ running = $false; finishedAt = $ed.updated; build = $build } | ConvertTo-Json -Compress), $utf8)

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
