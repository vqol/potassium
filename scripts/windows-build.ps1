# builds the windows app into build\windows\Potassium, with everything it needs beside it.
#   scripts\windows-build.ps1
# needs swift 6.2 for windows, from swift.org, and the visual studio parts it asks for.
param([string]$Config = "release")
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")
function Run([scriptblock]$what) { & $what; if ($LASTEXITCODE) { throw "that failed with $LASTEXITCODE" } }

if (-not (Get-Command swift -ErrorAction SilentlyContinue)) { throw "swift isn't installed. get it from https://www.swift.org/install/windows" }
$vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -property installationPath
$dumpbin = Get-ChildItem "$vs\VC\Tools\MSVC\*\bin\Hostx64\x64\dumpbin.exe" | Sort-Object FullName | Select-Object -Last 1
$rc = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\rc.exe" | Sort-Object FullName | Select-Object -Last 1
if (-not $dumpbin -or -not $rc) { throw "visual studio's c++ tools and the windows sdk are needed" }

# the icon, and what file properties shows
$version = (Get-Content VERSION -Raw).Trim()
$commas = ($version -replace '\.', ',') + ",0"
New-Item -ItemType Directory -Force build | Out-Null
$icon = (Resolve-Path Resources\windows\potassium.ico).Path -replace '\\', '\\'
@"
1 ICON "$icon"
1 VERSIONINFO
FILEVERSION $commas
PRODUCTVERSION $commas
BEGIN
  BLOCK "StringFileInfo"
  BEGIN
    BLOCK "080904B0"
    BEGIN
      VALUE "ProductName", "potassium"
      VALUE "FileDescription", "potassium"
      VALUE "ProductVersion", "$version"
      VALUE "FileVersion", "$version"
    END
  END
  BLOCK "VarFileInfo"
  BEGIN
    VALUE "Translation", 0x809, 1200
  END
END
"@ | Set-Content build\potassium.rc -Encoding ascii
Run { & $rc.FullName /nologo /fo build\potassium.res build\potassium.rc }

$res = (Resolve-Path build\potassium.res).Path
Run { swift build -c $Config --product PotassiumWindows -Xlinker $res }
$bin = (swift build -c $Config --show-bin-path).Trim()

$out = "build\windows\Potassium"
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Force $out | Out-Null
Copy-Item "$bin\PotassiumWindows.exe" "$out\Potassium.exe"

# only the parts of swift and of c++ it really uses, found by following what each one asks for
$places = @(Split-Path (Get-Command swiftCore.dll).Source) + @(Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory | Sort-Object FullName | ForEach-Object FullName)
$queue = [System.Collections.Queue]::new()
$queue.Enqueue("$out\Potassium.exe")
$seen = @{}
while ($queue.Count) {
  foreach ($line in (& $dumpbin.FullName /nologo /dependents $queue.Dequeue())) {
    if ($line -notmatch '^\s+(\S+\.dll)\s*$') { continue }
    $name = $Matches[1]
    if ($seen[$name]) { continue }
    $seen[$name] = $true
    foreach ($p in $places) {
      if (Test-Path "$p\$name") { Copy-Item "$p\$name" $out; $queue.Enqueue("$out\$name"); break }
    }
  }
}
Copy-Item LICENSE "$out\LICENSE.txt"
$size = (Get-ChildItem $out | Measure-Object Length -Sum).Sum / 1MB
"built $out, {0:n0} mb in {1} files" -f $size, (Get-ChildItem $out).Count
