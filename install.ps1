# installs potassium on windows, or updates it if you already have it.
#
#   irm https://raw.githubusercontent.com/vqol/potassium/main/install.ps1 | iex
#
# what it does, in order:
#   1. finds the newest release with a windows build in it, and downloads that
#   2. checks it against the checksum published beside it
#   3. puts it in your own programs folder, adds it to the start menu and opens it
#
# it never asks to be an administrator, and nothing outside your own account changes.
& {
  $ErrorActionPreference = "Stop"
  $ProgressPreference = "SilentlyContinue"          # powershell 5 downloads far slower with the bar
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  $repo = "vqol/potassium"
  $home_ = Join-Path $env:LOCALAPPDATA "Programs\Potassium"

  if (-not [Environment]::Is64BitOperatingSystem -or [Environment]::OSVersion.Version.Build -lt 17763) { Write-Host "potassium needs 64 bit windows 10 (1809) or later."; return }

  # its files can stay locked for a moment after it's stopped
  function Move-Slowly($from, $to) { for ($n = 0; ; $n++) { try { Move-Item $from $to; return } catch { if ($n -ge 10) { throw }; Start-Sleep -Milliseconds 300 } } }

  Write-Host "looking for the newest version"
  $found = $null
  foreach ($r in (Invoke-RestMethod "https://api.github.com/repos/$repo/releases?per_page=20" -UseBasicParsing)) {
    if ($r.draft -or $r.prerelease) { continue }
    $zip = $r.assets | Where-Object { $_.name -like "Potassium-*-windows.zip" } | Select-Object -First 1
    $sum = $r.assets | Where-Object { $zip -and $_.name -eq "$($zip.name).sha256" } | Select-Object -First 1
    if ($zip -and $sum) { $found = $r; break }
  }
  if (-not $found) { Write-Host "there's no windows build out yet. keep an eye on https://github.com/$repo/releases"; return }

  # beside where it's going, because a folder can't be moved from one drive to another
  $work = Join-Path $env:LOCALAPPDATA ("Programs\potassium-" + [guid]::NewGuid())
  New-Item -ItemType Directory -Force $work | Out-Null
  try {
    Write-Host "downloading $($found.tag_name)"
    Invoke-WebRequest $zip.browser_download_url -OutFile "$work\p.zip" -UseBasicParsing
    Invoke-WebRequest $sum.browser_download_url -OutFile "$work\p.sha256" -UseBasicParsing
    $want = ((Get-Content "$work\p.sha256" -Raw).Trim() -split "\s+")[0]
    if ((Get-FileHash "$work\p.zip" -Algorithm SHA256).Hash -ne $want) { throw "the download doesn't match its checksum, so nothing was installed." }
    Expand-Archive "$work\p.zip" "$work\new"
    if (-not (Test-Path "$work\new\Potassium\Potassium.exe")) { throw "the download isn't what was expected, so nothing was installed." }

    # only the copy that's being replaced
    Get-Process Potassium -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq "$home_\Potassium.exe" } | ForEach-Object { $_ | Stop-Process -Force; $_.WaitForExit(5000) | Out-Null }
    # the old one is kept until the new one is in place
    if (Test-Path $home_) { Move-Slowly $home_ "$work\old" }
    try { Move-Item "$work\new\Potassium" $home_ } catch { if (Test-Path "$work\old") { Move-Item "$work\old" $home_ }; throw }

    $link = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath("Programs")) "Potassium.lnk"))
    $link.TargetPath = "$home_\Potassium.exe"
    $link.WorkingDirectory = $home_
    $link.Save()
    Start-Process "$home_\Potassium.exe"
    Write-Host "done. press alt space."
  } finally { Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue }
}
