# One-time setup after cloning (Windows PowerShell).
# Claude Code runs this repo's hooks (.claude/hooks/*.sh) with Git Bash, and scripts/check.sh is
# bash too, so Git for Windows is required. This script checks for it and runs the harness tests.
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..')
$missing = 0
function Ok($label)            { Write-Host "  OK  $label" -ForegroundColor Green }
function Warn($label, $hint)   { Write-Host "  !   $label missing: $hint" -ForegroundColor Yellow; $script:missing = 1 }
function Check($cmd, $label, $hint) {
  if (Get-Command $cmd -ErrorAction SilentlyContinue) { Ok $label } else { Warn $label $hint }
}
# A command that exists AND runs: the Microsoft Store 'python3'/'python' aliases exist but do nothing.
function Runs($exe, [string[]]$argv) {
  if (-not (Get-Command $exe -ErrorAction SilentlyContinue)) { return $false }
  & $exe @argv *> $null
  return ($LASTEXITCODE -eq 0)
}

Write-Host "Family ToDo: checking prerequisites"
Check git    'git'          'winget install Git.Git'
Check gh     'GitHub CLI'   'winget install GitHub.cli'
Check node   'Node.js'      "winget install OpenJS.NodeJS.LTS (version $(Get-Content .nvmrc))"
Check claude 'Claude Code'  'https://code.claude.com/docs/en/setup'

# Git Bash: where Claude Code looks for it, then next to git.exe.
$bash = $null
if ($env:CLAUDE_CODE_GIT_BASH_PATH -and (Test-Path $env:CLAUDE_CODE_GIT_BASH_PATH)) { $bash = $env:CLAUDE_CODE_GIT_BASH_PATH }
elseif (Get-Command git -ErrorAction SilentlyContinue) {
  $gitDir = Split-Path (Split-Path (Get-Command git).Source)   # ...\Git\cmd\git.exe -> ...\Git
  $candidate = Join-Path $gitDir 'bin\bash.exe'
  if (Test-Path $candidate) { $bash = $candidate }
}
if ($bash) {
  Ok "Git Bash ($bash)"
  $default = Join-Path $env:ProgramFiles 'Git\bin\bash.exe'
  if (($bash -ne $default) -and -not $env:CLAUDE_CODE_GIT_BASH_PATH) {
    Write-Host "      Git Bash is not in the default place. If Claude Code can't find it, run:" -ForegroundColor Yellow
    Write-Host "      setx CLAUDE_CODE_GIT_BASH_PATH `"$bash`"" -ForegroundColor Yellow
  }
} else {
  Warn 'Git Bash (runs the Claude Code hooks)' 'install Git for Windows: winget install Git.Git'
}

# Python runs scripts/check-gates.sh and validate-harness.sh; the hooks fall back to node without it.
if ((Runs 'python' @('-c', 'import sys; sys.exit(sys.version_info < (3, 8))')) -or
    (Runs 'py' @('-3', '-c', 'import sys'))) { Ok 'Python 3 (used by scripts/check.sh)' }
else { Warn 'Python 3 (used by scripts/check.sh)' 'winget install Python.Python.3.12 (the Microsoft Store alias does not count)' }

if (Get-Command gh -ErrorAction SilentlyContinue) {
  gh auth status *> $null
  if ($LASTEXITCODE -ne 0) { gh auth login }
}
git config pull.ff only
git config push.autoSetupRemote true
if (Test-Path package-lock.json) { npm ci }

if ($bash) {
  & $bash scripts/test-hooks.sh
  if ($LASTEXITCODE -eq 0) { Ok 'Claude Code hooks work in Git Bash' }
  else { Warn 'Working hooks' 'scripts/test-hooks.sh failed; see the output above' }
}

Write-Host @"

Next steps
  1. Pick or open an issue: gh issue list
  2. Start Claude Code in this folder: claude
  3. In Claude, for the current gate in docs/gates.md:
       planning gates:       /gate-work <issue#>
       implementation gate:  /feature <issue#>   (or /fix <issue#>)
  4. When done:  /review-local  then  /ship
  The PR gets CI + a Claude review; the owner approves and merges.
"@
exit $missing
