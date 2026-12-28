# ST1 evidence, CI only: runs the Windows build with the NVDA screen reader, presses keys, and writes down
# what Windows is told about the screen and every word NVDA says. Fails when an expected word is missing.
# It goes away with lib/st1. A pass by hand is still needed (docs/evals/st1-test-app.md).
# Usage: windows-screen-reader.ps1 -App <Family ToDo.exe> -Out <folder>
param([Parameter(Mandatory)][string]$App, [Parameter(Mandatory)][string]$Out)
$ErrorActionPreference = 'Stop'
$version = '2026.3.3'
$sha256 = '30825468ff67afa161c7be0ba28560faa5a93a16a99f7e374a0f966612aeeb8e' # nvaccess.org/post/nvda-2026-3-3
New-Item -ItemType Directory $Out -Force | Out-Null
$Out = (Resolve-Path $Out).Path
$work = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())
New-Item -ItemType Directory $work | Out-Null

$installer = Join-Path $work 'nvda.exe'
Invoke-WebRequest "https://download.nvaccess.org/releases/$version/nvda_$version.exe" -OutFile $installer
if ((Get-FileHash $installer -Algorithm SHA256).Hash -ne $sha256) { throw 'the NVDA download is not the expected file' }
$portable = Join-Path $work 'nvda'
Start-Process $installer "--create-portable-silent --portable-path=`"$portable`"" -Wait
New-Item -ItemType Directory "$portable/userConfig" -Force | Out-Null
@'
[general]
    showWelcomeDialogAtStartup = False
    saveConfigurationOnExit = False
[update]
    autoCheck = False
    askedAllowUsageStats = True
[speech]
    synth = silence
'@ | Set-Content "$portable/userConfig/nvda.ini"

Add-Type -AssemblyName System.Windows.Forms, UIAutomationClient, UIAutomationTypes
$log = Join-Path $Out 'nvda.log'
$report = Join-Path $Out 'report.txt'
"NVDA $version, $((Get-CimInstance Win32_OperatingSystem).Caption)" | Tee-Object $report
function Write-Report([string]$text) { $text | Tee-Object $report -Append | Out-Host }

function Read-Speech([int]$from) {
  # NVDA still has the file open.
  $stream = [IO.File]::Open($log, 'Open', 'Read', 'ReadWrite')
  $text = [IO.StreamReader]::new($stream, [Text.Encoding]::UTF8).ReadToEnd()
  $stream.Close()
  $lines = $text -split "`r?`n"
  $said = $lines | Select-Object -Skip $from | Where-Object { $_ -match '^Speaking (.*)' } | ForEach-Object {
    # Strings only, without NVDA's own commands such as LangChangeCommand.
    ([regex]::Matches($_, "(?<![\w])(?:'((?:[^'\\]|\\.)*)'|`"((?:[^`"\\]|\\.)*)`")") | ForEach-Object { $_.Groups[1].Value + $_.Groups[2].Value }) -join ' | '
  }
  @{ Lines = $lines.Count; Said = @($said) }
}

$missing = @()
function Step([string]$what, [string]$keys, [string[]]$expect = @(), [int]$wait = 1500) {
  $from = (Read-Speech 0).Lines - 1
  if ($keys) { [System.Windows.Forms.SendKeys]::SendWait($keys) }
  Start-Sleep -Milliseconds $wait
  $said = (Read-Speech $from).Said
  Write-Report "$what [$keys]"
  foreach ($line in $said) { Write-Report "    said: $line" }
  if (-not $said) { Write-Report '    said nothing' }
  foreach ($word in $expect) {
    if (($said -join "`n") -notlike "*$word*") { Write-Report "    MISSING: $word"; $script:missing += "$what`: $word" }
  }
}

function Write-Tree($element, [int]$depth) {
  $now = $element.Current
  $state = ''
  $pattern = $null
  if ($element.TryGetCurrentPattern([Windows.Automation.TogglePattern]::Pattern, [ref]$pattern)) { $state += " toggle=$($pattern.Current.ToggleState)" }
  if ($element.TryGetCurrentPattern([Windows.Automation.ValuePattern]::Pattern, [ref]$pattern)) { $state += " value='$($pattern.Current.Value)'" }
  Write-Report ('{0}{1} ({2}) "{3}" heading={4}{5}' -f ('  ' * $depth), $now.ControlType.ProgrammaticName, $now.LocalizedControlType, $now.Name, $now.HeadingLevel, $state)
  $walker = [Windows.Automation.TreeWalker]::RawViewWalker
  for ($child = $walker.GetFirstChild($element); $child; $child = $walker.GetNextSibling($child)) { Write-Tree $child ($depth + 1) }
}

$nvda = Start-Process "$portable/nvda.exe" "--log-level=12 --log-file=`"$log`" --disable-addons" -PassThru
$process = $null
try {
  for ($i = 0; $i -lt 60 -and -not ((Test-Path $log) -and (Read-Speech 0).Said); $i++) { Start-Sleep 1 }
  if (-not (Test-Path $log)) { throw 'NVDA did not start' }
  $process = Start-Process $App -PassThru
  for ($i = 0; $i -lt 30 -and -not $process.MainWindowHandle; $i++) { Start-Sleep 1; $process.Refresh() }
  [void](New-Object -ComObject WScript.Shell).AppActivate($process.Id)
  Step 'The app starts' '' @() 6000

  Write-Report "`nWhat Windows is told"
  Write-Tree ([Windows.Automation.AutomationElement]::FromHandle($process.MainWindowHandle)) 0

  Write-Report "`nWhat NVDA says"
  Step 'To the lists' '{F6}' 'Lists', 'open tasks'
  Step 'To the tasks' '{F6}' 'Groceries', 'Print or save as PDF'
  Step 'To the first checkbox' '{TAB}' 'Oat milk', 'not checked'
  Step 'Tick it' ' ' 'checked'
  Step 'Untick it' ' ' 'not checked'
  Step 'To the row' '{TAB}' 'Oat milk, not completed'
  Step 'To the star' '{TAB}' 'Important'
  Step 'Star it' ' ' 'pressed'
  Step 'To the details' '{F6}' 'Task details', 'Order it'
  Step 'To the next step' '{TAB}' 'Pick it up'
  Step 'To Bold' '{TAB}' 'Bold', 'not pressed'
  Step 'Bold on' ' ' 'Bold on'
  Step 'Bold off' ' ' 'Bold off'
  Step 'To Italic' '{TAB}' 'Italic'
  Step 'To Underline' '{TAB}' 'Underline'
  Step 'To Numbered list' '{TAB}' 'Numbered list'
  Step 'To the note' '{TAB}' 'Note', 'No nuts'
  Step 'To the start' '^{HOME}'
  Step 'Next letter' '{RIGHT}' 'o'
  Step 'Next word' '^{RIGHT}' 'nuts'
  Step 'Select a word' '^+{RIGHT}' 'selected'
  Step 'Bold by keyboard' '^b' 'Bold on'
  Step 'Italic by keyboard' '^i' 'Italic on'
  Step 'Underline by keyboard' '^u' 'Underline on'
  Step 'Numbered list by keyboard' '^+o' 'Numbered list on'
  Step 'To the end' '^{END}'
  Step 'New line' '{ENTER}'
  Step 'Type' 'Candles '
  Step 'Line up' '{UP}' 'No nuts'
  Step 'Line down' '{DOWN}' 'Candles'
  Step 'Numbered list off' '^+o' 'Numbered list off'
  Step 'Leave the note' '{TAB}'

  Write-Report "`nPrinting"
  Step 'To the lists' '{F6}'
  Step 'To the tasks' '{F6}'
  Step 'Open the print window' '{ENTER}' @() 8000
  Step 'Close it' '{ESC}' @() 3000
}
finally {
  if ($process -and -not $process.HasExited) { Stop-Process $process -Force }
  Stop-Process $nvda -Force -ErrorAction SilentlyContinue
}
if ($missing) { throw "NVDA did not say: $($missing -join '; ')" }
