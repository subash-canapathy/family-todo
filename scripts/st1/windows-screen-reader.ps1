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

Add-Type -CompilerOptions '-nowarn:CS1701' -ReferencedAssemblies Accessibility, System.Collections, System.Runtime.InteropServices, System.Threading.Thread -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using Accessibility;
public static class St1 {
  [StructLayout(LayoutKind.Sequential)] struct Input { public int Type; public KeyInput Key; public long Padding; }
  [StructLayout(LayoutKind.Sequential)] struct KeyInput { public ushort Vk; public ushort Scan; public uint Flags; public uint Time; public IntPtr Extra; }
  [DllImport("user32.dll", SetLastError = true)] static extern uint SendInput(uint count, Input[] inputs, int size);
  [DllImport("user32.dll")] static extern uint MapVirtualKey(uint code, uint type);
  [DllImport("user32.dll")] static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string cls, string title);
  [DllImport("oleacc.dll")] static extern int AccessibleObjectFromWindow(IntPtr window, uint id, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out object result);
  [DllImport("oleacc.dll")] static extern int AccessibleChildren(IAccessible parent, int start, int count, [Out] object[] children, out int found);
  [DllImport("oleacc.dll", CharSet = CharSet.Unicode)] static extern uint GetRoleText(uint role, StringBuilder text, uint size);

  static void Key(ushort vk, bool up) {
    // Arrows, Home and End share their scan codes with the number pad unless marked as extended.
    uint flags = (up ? 2u : 0u) | (vk >= 0x21 && vk <= 0x2E ? 1u : 0u);
    var input = new Input { Type = 1, Key = new KeyInput { Vk = vk, Scan = (ushort)MapVirtualKey(vk, 0), Flags = flags } };
    if (SendInput(1, new[] { input }, Marshal.SizeOf<Input>()) != 1) throw new Exception("SendInput failed: " + Marshal.GetLastWin32Error());
    Thread.Sleep(30);
  }
  // Presses the keys together, as a person does: down in order, up in reverse.
  public static void Press(ushort[] keys) {
    foreach (var key in keys) Key(key, false);
    Array.Reverse(keys);
    foreach (var key in keys) Key(key, true);
  }

  public static List<string> Tree(IntPtr window) {
    var view = FindWindowEx(window, IntPtr.Zero, null, "FLUTTERVIEW");
    var iid = typeof(IAccessible).GUID;
    object root;
    Marshal.ThrowExceptionForHR(AccessibleObjectFromWindow(view, 0xFFFFFFFC, ref iid, out root));
    var lines = new List<string>();
    Walk((IAccessible)root, 0, lines);
    return lines;
  }
  static void Walk(IAccessible node, int depth, List<string> lines) {
    var role = new StringBuilder(80);
    GetRoleText(Convert.ToUInt32(node.get_accRole(0)), role, 80);
    var state = Convert.ToInt32(node.get_accState(0));
    lines.Add(new string(' ', depth * 2) + role + " \"" + node.get_accName(0) + "\""
      + (string.IsNullOrEmpty(node.get_accValue(0)) ? "" : " value=\"" + node.get_accValue(0).Replace("\n", "\\n") + "\"")
      + ((state & 0x10) != 0 ? " checked" : "") + ((state & 0x2) != 0 ? " selected" : "") + ((state & 0x4) != 0 ? " focused" : ""));
    var children = new object[node.accChildCount];
    int found;
    if (children.Length == 0) return;
    AccessibleChildren(node, 0, children.Length, children, out found);
    for (var i = 0; i < found; i++) if (children[i] is IAccessible) Walk((IAccessible)children[i], depth + 1, lines);
  }
}
'@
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

# 'Ctrl+Shift+Right' or, for typing, one key after the other: 'C a n d l e s'.
$vk = @{ Ctrl = 0x11; Shift = 0x10; Tab = 9; Enter = 13; Esc = 27; Space = 32; End = 0x23; Home = 0x24; Left = 0x25; Up = 0x26; Right = 0x27; Down = 0x28; F6 = 0x75 }
function Send-Keys([string]$keys) {
  foreach ($chord in $keys -split ' ') {
    $codes = foreach ($key in $chord -split '\+') { if ($vk.ContainsKey($key)) { $vk[$key] } else { [int][char]$key.ToUpper() } }
    [St1]::Press([uint16[]]@($codes))
  }
}

$missing = @()
function Step([string]$what, [string]$keys, [string[]]$expect = @(), [int]$wait = 1500) {
  $from = (Read-Speech 0).Lines - 1
  if ($keys) { Send-Keys $keys }
  Start-Sleep -Milliseconds $wait
  $said = (Read-Speech $from).Said
  Write-Report "$what [$keys]"
  foreach ($line in $said) { Write-Report "    said: $line" }
  if (-not $said) { Write-Report '    said nothing' }
  foreach ($word in $expect) {
    if (($said -join "`n") -notlike "*$word*") { Write-Report "    MISSING: $word"; $script:missing += "$what`: $word" }
  }
}

# The note or the plain field as Windows is told, to see what a key did when NVDA is silent.
function Write-Value([string]$name) {
  [St1]::Tree($process.MainWindowHandle) | Where-Object { $_ -like "*`"$name`"*" } | ForEach-Object { Write-Report "    now: $($_.Trim())" }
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
  [St1]::Tree($process.MainWindowHandle) | ForEach-Object { Write-Report "  $_" }

  Write-Report "`nWhat NVDA says"
  Step 'To the lists' 'F6' 'Lists', 'open tasks'
  Step 'To the tasks' 'F6' 'Groceries', 'Print or save as PDF'
  Step 'To the first checkbox' 'Tab' 'Oat milk', 'not checked'
  Step 'Tick it' 'Space' 'checked'
  Step 'Untick it' 'Space' 'not checked'
  Step 'To the row' 'Tab' 'Oat milk, not completed'
  Step 'To the star' 'Tab' 'Important', 'not checked'
  Step 'Star it' 'Space' 'checked'
  Step 'To the details' 'F6' 'Task details', 'Order it'
  Step 'To the next step' 'Tab' 'Pick it up'
  Step 'To Bold' 'Tab' 'Bold', 'not checked'
  Step 'Bold on' 'Space' 'Bold on', 'checked'
  Step 'Bold off' 'Space' 'Bold off', 'not checked'
  Step 'To Italic' 'Tab' 'Italic'
  Step 'To Underline' 'Tab' 'Underline'
  Step 'To Numbered list' 'Tab' 'Numbered list'
  Step 'To the note' 'Tab' 'Note', 'No nuts'

  # The same keys in the note and in Flutter's own text field, to tell our mistakes from Flutter's.
  foreach ($field in 'Note', 'Plain text') {
    Write-Report "`nMoving and typing in: $field"
    if ($field -eq 'Plain text') { Step 'To the plain field' 'Tab' 'Plain text' }
    Step 'To the start' 'Ctrl+Home'
    Step 'Next letter' 'Right'
    Step 'Next word' 'Ctrl+Right'
    Step 'Select a word' 'Ctrl+Shift+Right'
    if ($field -eq 'Note') {
      Step 'Bold by keyboard' 'Ctrl+B' 'Bold on'
      Step 'Italic by keyboard' 'Ctrl+I' 'Italic on'
      Step 'Underline by keyboard' 'Ctrl+U' 'Underline on'
      Step 'Numbered list by keyboard' 'Ctrl+Shift+O' 'Numbered list on'
      Step 'Numbered list off' 'Ctrl+Shift+O' 'Numbered list off'
    }
    Step 'To the end' 'Ctrl+End'
    if ($field -eq 'Note') { Step 'New line' 'Enter' }
    Step 'Type' 'M i l k'
    Write-Value $field
    Step 'Letter back' 'Left'
    Step 'Line up' 'Up'
    Step 'Line down' 'Down'
    Step 'Type in the middle' 'Home x'
    Write-Value $field
  }

  Write-Report "`nPrinting"
  Step 'To the lists' 'F6' 'Lists'
  Step 'To the tasks' 'F6' 'Print or save as PDF'
  Step 'Open the print window' 'Enter' @() 8000
  Step 'Close it' 'Esc' @() 3000
}
finally {
  if ($process -and -not $process.HasExited) { Stop-Process $process -Force }
  Stop-Process $nvda -Force -ErrorAction SilentlyContinue
}
if ($missing) { throw "NVDA did not say: $($missing -join '; ')" }
