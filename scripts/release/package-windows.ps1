# Zips a Flutter Windows release build with the Visual C++ runtime, then unpacks the zip and
# starts the app to prove the package works.
# Usage: package-windows.ps1 -AppDir <dir> -ZipPath <file.zip>
param([Parameter(Mandatory)][string]$AppDir, [Parameter(Mandatory)][string]$ZipPath)
$ErrorActionPreference = 'Stop'
$build = Join-Path $AppDir 'build/windows/x64/runner/Release'
$exe = @(Get-ChildItem $build -Filter *.exe)
if ($exe.Count -ne 1) { throw "expected one .exe in $build, found $($exe.Count)" }

$work = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())
$folder = Join-Path $work 'Family ToDo'
New-Item -ItemType Directory $folder | Out-Null
Copy-Item "$build/*" $folder -Recurse

# A clean Windows PC may not have these, and the app does not start without them.
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products * -property installationPath
$crt = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory | Sort-Object FullName | Select-Object -Last 1
if (-not $crt) { throw "Visual C++ runtime not found under $vs" }
$runtime = 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll'
foreach ($dll in $runtime) { Copy-Item (Join-Path $crt.FullName $dll) $folder }

New-Item -ItemType Directory (Split-Path $ZipPath) -Force | Out-Null
Compress-Archive -Path $folder -DestinationPath $ZipPath -Force

$check = Join-Path $work 'check'
Expand-Archive $ZipPath $check
# The build machine has its own copy of the runtime, so starting the app does not prove these are there.
foreach ($dll in $runtime) { if (-not (Test-Path (Join-Path $check "Family ToDo/$dll"))) { throw "$dll is missing from the zip" } }
$app = Start-Process (Join-Path $check "Family ToDo/$($exe[0].Name)") -PassThru
if ($app.WaitForExit(10000)) { throw "the packaged app exited within 10 seconds, code $($app.ExitCode)" }
Stop-Process $app -Force
Write-Host "packaged $ZipPath ($([math]::Round((Get-Item $ZipPath).Length / 1MB, 1)) MB); the app starts from the zip"
