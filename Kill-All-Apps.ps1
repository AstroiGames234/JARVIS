$ErrorActionPreference = 'SilentlyContinue'
$protected = @(
  'explorer', 'jarvis', 'node', 'powershell', 'pwsh', 'cmd', 'conhost',
  'dwm', 'winlogon', 'csrss', 'services', 'lsass', 'svchost', 'fontdrvhost',
  'sihost', 'taskhostw', 'ctfmon', 'runtimebroker', 'startmenuexperiencehost',
  'shellexperiencehost', 'searchhost', 'applicationframehost', 'textinputhost',
  'securityhealthsystray', 'securityhealthservice', 'audiodg', 'idle', 'system'
)
$sessionId = (Get-Process -Id $PID).SessionId
$targets = @()
foreach ($process in Get-Process) {
  if ($process.SessionId -ne $sessionId -or $process.MainWindowHandle -eq 0) { continue }
  if ($protected -contains $process.ProcessName.ToLowerInvariant()) { continue }
  if ($process.MainWindowTitle -match 'J\.A\.R\.V\.I\.S\.|127\.0\.0\.1:48123') { continue }
  $targets += $process
}

$closed = @{}
$failed = 0
foreach ($process in $targets) {
  try { if ($process.CloseMainWindow()) { $closed[$process.Id] = $true } } catch { }
}
Start-Sleep -Seconds 2
foreach ($process in $targets) {
  try {
    $process.Refresh()
    if (-not $process.HasExited) {
      Stop-Process -Id $process.Id -Force -ErrorAction Stop
      $closed[$process.Id] = $true
    }
  } catch {
    try { $stillRunning = Get-Process -Id $process.Id -ErrorAction Stop; if ($stillRunning) { $failed++ } } catch { }
  }
}
[pscustomobject]@{ requested = $closed.Count; failed = $failed; targeted = $targets.Count } | ConvertTo-Json -Compress