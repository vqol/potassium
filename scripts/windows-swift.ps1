# puts swift on one of github's windows machines
$ErrorActionPreference = "Stop"
$version = "6.2.3"
$exe = "$env:RUNNER_TEMP\swift.exe"
curl.exe -fsSL --retry 3 -o $exe "https://download.swift.org/swift-$version-release/windows10/swift-$version-RELEASE/swift-$version-RELEASE-windows10.exe"
if ($LASTEXITCODE) { throw "couldn't download swift" }
$s = Get-AuthenticodeSignature $exe
if ($s.Status -ne "Valid") { throw "swift's installer isn't signed properly: $($s.Status)" }
$p = Start-Process $exe -ArgumentList "/quiet", "/norestart" -Wait -PassThru
if ($p.ExitCode -notin 0, 3010) { throw "swift's installer said $($p.ExitCode)" }
# the installer changes these for new logins, and this one's already going
foreach ($where in "Machine", "User") {
  foreach ($e in [Environment]::GetEnvironmentVariables($where).GetEnumerator()) {
    if ($e.Key -eq "Path") { $e.Value -split ";" | Where-Object { $_ -match "Swift" } | ForEach-Object { $_ >> $env:GITHUB_PATH } }
    elseif ($e.Key -eq "SDKROOT") { "SDKROOT=$($e.Value)" >> $env:GITHUB_ENV }
  }
}
