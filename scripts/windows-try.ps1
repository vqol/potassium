# tries the built app the way a person would: opens it, presses the keys, and looks at the screen.
#   scripts\windows-try.ps1
# pictures go in build\try. it types into whatever's in front, so leave the keyboard alone while it runs.
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")
$exe = (Resolve-Path build\windows\Potassium\Potassium.exe).Path
$out = Join-Path (Get-Location) "build\try"
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Force $out | Out-Null

# without swift around, so a missing dll shows up here and not on someone else's pc
$path = $env:PATH
$env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
$p = Start-Process $exe -ArgumentList "--try", "`"$out`"" -PassThru
if (-not $p.WaitForExit(120000)) { $p.Kill(); throw "it never finished" }
Get-Content "$out\try.txt" -Encoding utf8 -ErrorAction SilentlyContinue
if ($p.ExitCode) { throw "--try said $($p.ExitCode)" }

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @"
using System; using System.Text; using System.Runtime.InteropServices;
public static class Pw {
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
  public static void Press(params byte[] k) { foreach (var x in k) keybd_event(x, 0, 0, UIntPtr.Zero); System.Threading.Thread.Sleep(40); Array.Reverse(k); foreach (var x in k) keybd_event(x, 0, 2, UIntPtr.Zero); }
}
"@
function Shot($name) {
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $i = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  $g = [System.Drawing.Graphics]::FromImage($i)
  $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
  $i.Save("$out\$name.png"); $g.Dispose(); $i.Dispose()
}
$script:bad = 0
function Check($what, $ok) { if ($ok) { "ok     $what" } else { "FAILED $what"; $script:bad++ } }
function Open { [Pw]::IsWindowVisible([Pw]::FindWindow("potassium.panel", "potassium")) }

$app = Start-Process $exe -PassThru
try {
  Start-Sleep 4
  $h = [Pw]::FindWindow("potassium.panel", "potassium")
  Check "it opens by itself the first time" (Open)
  Check "it has the keyboard" ([Pw]::GetForegroundWindow() -eq $h)
  Shot "real-home"
  [System.Windows.Forms.SendKeys]::SendWait("20 min nap"); Start-Sleep 1
  Shot "real-typed"
  [System.Windows.Forms.SendKeys]::SendWait("{ENTER}"); Start-Sleep -Milliseconds 700
  Check "return closes it" (-not (Open))
  Shot "real-message"
  [Pw]::Press(0x12, 0x20); Start-Sleep 1
  Check "alt space opens it" (Open)
  Shot "real-timer"
  [Pw]::Press(0x12, 0x20); Start-Sleep 1
  Check "alt space again closes it" (-not (Open))
  $again = Start-Process $exe -PassThru
  Check "a second copy leaves" ($again.WaitForExit(5000))
  Start-Sleep 1
  Check "and opens the first" (Open)
  [System.Windows.Forms.SendKeys]::SendWait("{ESC}"); Start-Sleep 1
  Check "escape closes it" (-not (Open))
  $app.Refresh(); $a = $app.TotalProcessorTime.TotalMilliseconds; Start-Sleep 10; $app.Refresh(); $b = $app.TotalProcessorTime.TotalMilliseconds
  "       {0:n0} ms of cpu in 10 idle seconds, {1:n0} mb of memory" -f ($b - $a), ($app.PrivateMemorySize64 / 1MB)
  Check "it's idle when it's closed" (($b - $a) -lt 200)
  Check "it's still running" (-not $app.HasExited)

  Get-Process notepad -ErrorAction SilentlyContinue | ForEach-Object { throw "close notepad first, this opens its own" }
  [Pw]::Press(0x12, 0x20); Start-Sleep 1
  [System.Windows.Forms.SendKeys]::SendWait("notepad"); Start-Sleep 1
  [System.Windows.Forms.SendKeys]::SendWait("{ENTER}"); Start-Sleep 4
  $pad = Get-Process notepad -ErrorAction SilentlyContinue | Select-Object -First 1
  Check "it opens notepad" ($null -ne $pad)
  if ($pad) {
    Check "and notepad has the keyboard" ([Pw]::GetForegroundWindow() -eq $pad.MainWindowHandle)
    [Pw]::Press(0x12, 0x20); Start-Sleep 1
    [System.Windows.Forms.SendKeys]::SendWait(":tada"); Start-Sleep 1
    Shot "real-emoji"
    [Pw]::Press(0x0D); Start-Sleep 1           # sendkeys holds back everyone else's keys while it works
    Shot "real-paste"
    Check "it's on the clipboard" ((Get-Clipboard -Raw) -eq [char]::ConvertFromUtf32(0x1F389))
    Set-Clipboard "nothing"
    [System.Windows.Forms.SendKeys]::SendWait("^(a)"); Start-Sleep -Milliseconds 300; [System.Windows.Forms.SendKeys]::SendWait("^(c)"); Start-Sleep 1
    Check "it pastes into the app you were in" ((Get-Clipboard -Raw) -eq [char]::ConvertFromUtf32(0x1F389))
    [Pw]::Press(0x12, 0x20); Start-Sleep 1
    [System.Windows.Forms.SendKeys]::SendWait("switch windows"); Start-Sleep 1
    [System.Windows.Forms.SendKeys]::SendWait("{ENTER}"); Start-Sleep 1
    Shot "real-windows"
    [System.Windows.Forms.SendKeys]::SendWait("{ESC}"); Start-Sleep -Milliseconds 300; [System.Windows.Forms.SendKeys]::SendWait("{ESC}"); Start-Sleep 1
    $pad | Stop-Process -Force
  }
  [Pw]::Press(0x12, 0x20); Start-Sleep 1
  [System.Windows.Forms.SendKeys]::SendWait("2 second timer"); Start-Sleep -Milliseconds 500
  [System.Windows.Forms.SendKeys]::SendWait("{ENTER}"); Start-Sleep 4
  Shot "real-done"
  [Pw]::Press(0x12, 0x20); Start-Sleep 1
  [System.Windows.Forms.SendKeys]::SendWait("50 usd to gbp"); Start-Sleep 5
  Shot "real-money"
  Check "it gets currency rates" (Test-Path "$env:APPDATA\Potassium\rates.json")
  [System.Windows.Forms.SendKeys]::SendWait("^(a)"); Start-Sleep -Milliseconds 300
  [System.Windows.Forms.SendKeys]::SendWait("quit potassium"); Start-Sleep 1
  [System.Windows.Forms.SendKeys]::SendWait("{ENTER}")
  Check "quit quits" ($app.WaitForExit(5000))
} finally { if (-not $app.HasExited) { $app.Kill() }; $env:PATH = $path }
if ($script:bad) { throw "$script:bad things didn't work" }
