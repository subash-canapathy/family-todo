# CI only: runs the system checks of lib/probe on the unpackaged Windows build (docs/evals/probe-free-builds.md, PR-1 and PR-4).
# It goes away with lib/probe. Usage: windows.ps1 -App <Family ToDo.exe>
param([Parameter(Mandatory)][string]$App)
$ErrorActionPreference = 'Stop'
$failed = 0
function Result([string]$id, [bool]$ok, [string]$what) {
  Write-Host "$(if ($ok) { 'PASS' } else { 'FAIL' }) $id $what"
  if (-not $ok) { $script:failed++ }
}
function Start-Check([string]$check) {
  $log = Join-Path ([IO.Path]::GetTempPath()) "$check-$(New-Guid).txt"
  $process = Start-Process $App "--probe=$check" -PassThru -RedirectStandardOutput $log
  $process.Handle | Out-Null # without this, PowerShell loses the exit code
  @{ Process = $process; Log = $log }
}
function Get-Said($run) { (Get-Content $run.Log -Raw -Encoding utf8) ?? '' }
function Wait-Until([int]$seconds, [scriptblock]$condition) {
  $end = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $end) { if (& $condition) { return $true }; Start-Sleep -Milliseconds 300 }
  return $false
}
function Complete-Check($run, [int]$seconds) {
  if (-not $run.Process.WaitForExit($seconds * 1000)) { $run.Process.Kill(); Write-Host 'stopped after the time limit' }
  $said = Get-Said $run
  Write-Host $said
  $said
}

Write-Host (Get-CimInstance Win32_OperatingSystem).Caption
$saved = [regex]::Match((Complete-Check (Start-Check 'save') 60), 'made-up-\d+').Value
$read = [regex]::Match((Complete-Check (Start-Check 'read') 60), 'made-up-\d+').Value
Result 'PR-1' ($saved -and $saved -eq $read) "secret after a restart: saved '$saved', read '$read'"

$run = Start-Check 'notify'
if (-not (Wait-Until 60 { (Get-Said $run) -match 'close the window now' })) { Write-Host 'the check did not start' }
Wait-Until 10 { $run.Process.Refresh(); $run.Process.MainWindowHandle -ne 0 } | Out-Null
$asked = $run.Process.CloseMainWindow()
Write-Host "asked the window to close: $asked"
Start-Sleep 5
$run.Process.Refresh()
$hidden = $asked -and -not $run.Process.HasExited -and $run.Process.MainWindowHandle -eq 0
Result 'PR-4' $hidden 'the app runs on without a window'
$said = Complete-Check $run 60
$late = [regex]::Match($said, 'due, (\d+) ms late, window closed: true').Groups[1].Value
Result 'PR-4' ($late -and [int]$late -lt 60000) "the app was still running, $late ms late, when the notification was due"

# RM9: the app has no installer, so the package itself must register the notification's sender.
$sender = Get-ItemProperty 'HKCU:/Software/Classes/AppUserModelId/SubashCanapathy.FamilyToDo.Probe' -ErrorAction SilentlyContinue
$server = Get-ItemProperty "HKCU:/Software/Classes/CLSID/$($sender.CustomActivator)/LocalServer32" -ErrorAction SilentlyContinue
Write-Host "registered: name '$($sender.DisplayName)', activator '$($sender.CustomActivator)', started by '$($server.'(default)')'"
Result 'PR-4' ($sender.DisplayName -eq 'Family ToDo' -and "$($server.'(default)')" -like "*$App*") 'the sender is registered with Windows'

# What Windows itself keeps in Notification Center. The package never reports a failure, so only this proves it.
$python = Join-Path ([IO.Path]::GetTempPath()) 'toasts.py'
@'
import os, pathlib, shutil, sqlite3, tempfile
source = pathlib.Path(os.environ['LOCALAPPDATA'], 'Microsoft/Windows/Notifications')
copy = pathlib.Path(tempfile.mkdtemp())
for file in source.glob('wpndatabase.db*'):
    shutil.copy(file, copy)
rows = sqlite3.connect(copy / 'wpndatabase.db').execute(
    'select h.PrimaryId, n.Payload from Notification n join NotificationHandler h on n.HandlerId = h.RecordId')
for app, payload in rows:
    if 'FamilyToDo' in app:
        print(app, payload.decode('utf-8', 'replace') if isinstance(payload, bytes) else payload)
'@ | Set-Content $python
Wait-Until 15 { $script:kept = (python $python | Out-String).Trim(); $script:kept } | Out-Null
Write-Host "Windows keeps: $kept"
Result 'PR-4' ($kept -match 'buy oat milk') 'Windows took the notification'
exit $failed
