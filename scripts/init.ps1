# One-time setup after cloning (Windows PowerShell).
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..')
$missing = 0
function Check($cmd, $label, $hint) {
  if (Get-Command $cmd -ErrorAction SilentlyContinue) { Write-Host "  OK  $label" -ForegroundColor Green }
  else { Write-Host "  !   $label missing: $hint" -ForegroundColor Yellow; $script:missing = 1 }
}
Write-Host "Family ToDo: checking prerequisites"
Check git    'git'          'winget install Git.Git'
Check gh     'GitHub CLI'   'winget install GitHub.cli'
Check node   'Node.js'      "winget install OpenJS.NodeJS.LTS (version $(Get-Content .nvmrc))"
Check claude 'Claude Code'  'https://code.claude.com/docs/en/setup'
Check python 'Python (used by hooks)' 'winget install Python.Python.3.12'
Write-Host "  Note: Claude Code hooks are bash scripts; on Windows Claude Code runs them with Git Bash."

if (Get-Command gh -ErrorAction SilentlyContinue) {
  gh auth status *> $null
  if ($LASTEXITCODE -ne 0) { gh auth login }
}
git config pull.ff only
git config push.autoSetupRemote true
git update-index --chmod=+x scripts/*.sh .claude/hooks/*.sh 2>$null
if (Test-Path package-lock.json) { npm ci }

Write-Host @"

Next steps
  1. Pick or open an issue: gh issue list
  2. Start Claude Code in this folder: claude
  3. In Claude:  /feature <issue#>   (or /fix <issue#>)
  4. When done:  /review-local  then  /ship
"@
exit $missing
