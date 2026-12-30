# tries install.ps1 with the app that's just been built, without needing a release. for github's machines: it really installs it.
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")
if (-not $env:GITHUB_ACTIONS) { throw "this installs and removes potassium for real, so it's only for github's machines" }
$from = Join-Path (Get-Location) "build\pack"
New-Item -ItemType Directory -Force $from | Out-Null
$global:pack = "$from\Potassium-9.9.9-windows.zip"
Compress-Archive build\windows\Potassium $global:pack -Force
$global:sum = (Get-FileHash $global:pack -Algorithm SHA256).Hash.ToLower()

# these stand in for the internet
function global:Invoke-RestMethod { @(
  [pscustomobject]@{ draft = $false; prerelease = $false; tag_name = "v10.0.0"; assets = @([pscustomobject]@{ name = "Potassium-10.0.0.zip"; browser_download_url = "x" }) },
  [pscustomobject]@{ draft = $false; prerelease = $false; tag_name = "v9.9.9"; assets = @("Potassium-9.9.9-windows.zip", "Potassium-9.9.9-windows.zip.sha256" | ForEach-Object { [pscustomobject]@{ name = $_; browser_download_url = $_ } }) }) }
function global:Invoke-WebRequest($Uri, $OutFile, [switch]$UseBasicParsing) { if ($Uri -like "*.sha256") { "$global:sum  Potassium-9.9.9-windows.zip" | Set-Content $OutFile } else { Copy-Item $global:pack $OutFile } }

$at = "$env:LOCALAPPDATA\Programs\Potassium"
function Try-It { Get-Content install.ps1 -Raw | Invoke-Expression }
function Check($what, $ok) { if (-not $ok) { throw "FAILED $what" }; "ok     $what" }
function Running { @(Get-Process Potassium -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq "$at\Potassium.exe" }) }

Try-It; Start-Sleep 3
Check "it installs and opens" ((Running).Count -eq 1)
Check "it's in the start menu" (Test-Path ([Environment]::GetFolderPath("Programs") + "\Potassium.lnk"))
$first = (Running)[0].Id
"old" | Set-Content "$at\left-over.txt"
Try-It; Start-Sleep 3
Check "it updates while it's running" ((Running).Count -eq 1 -and (Running)[0].Id -ne $first -and -not (Test-Path "$at\left-over.txt"))
$global:sum = "0" * 64
$said = ""; try { Try-It } catch { $said = "$_" }
Check "a bad download is refused, and the old one stays" ($said -like "*checksum*" -and (Running).Count -eq 1)
Check "nothing is left behind" (-not (Get-ChildItem "$env:LOCALAPPDATA\Programs\potassium-*"))
Running | Stop-Process -Force
