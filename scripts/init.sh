#!/usr/bin/env bash
# One-time setup after cloning (macOS / Linux / WSL / Git Bash).
set -uo pipefail
cd "$(dirname "$0")/.."
ok()   { printf '  \033[32m✓\033[0m %s\n' "$1"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$1"; missing=1; }
missing=0
echo "Family ToDo: checking prerequisites"
command -v git >/dev/null && ok "git" || warn "git is missing: https://git-scm.com/downloads"
command -v gh  >/dev/null && ok "GitHub CLI" || warn "GitHub CLI is missing: https://cli.github.com"
command -v node >/dev/null && ok "node $(node -v)" || warn "Node.js is missing: install the version in .nvmrc ($(cat .nvmrc))"
command -v claude >/dev/null && ok "Claude Code" || warn "Claude Code is missing: https://code.claude.com/docs/en/setup"
(source scripts/lib/python.sh 2>/dev/null) && ok "python 3 (used by scripts/check.sh)" || warn "python 3 is missing (scripts/check.sh needs it)"

if command -v gh >/dev/null; then
  gh auth status >/dev/null 2>&1 && ok "signed in to GitHub" || { echo "Signing in to GitHub…"; gh auth login; }
fi

chmod +x scripts/*.sh .claude/hooks/*.sh 2>/dev/null
git config pull.ff only
git config push.autoSetupRemote true
ok "git configured (fast-forward pulls, auto upstream)"

if flutter_found="$(scripts/check-flutter.sh 2>&1)"; then
  ok "$flutter_found"
  echo "Fetching the app's packages…"
  flutter pub get --enforce-lockfile >/dev/null && ok "app packages" || warn "the app's packages could not be fetched: run flutter pub get --enforce-lockfile"
  echo "    To build for Android, macOS or Windows you need more tools: flutter doctor lists what is missing."
else
  warn "$flutter_found"
fi

scripts/validate-harness.sh >/dev/null && ok "harness valid, hooks work" || warn "harness validation failed: run scripts/validate-harness.sh"

cat <<'MSG'

Next steps
  1. Pick or open an issue: gh issue list
  2. Start Claude Code in this folder: claude
  3. In Claude, for the current gate in docs/gates.md:
       planning gates:       /gate-work <issue#>
       implementation gate:  /feature <issue#>   (or /fix <issue#>)
  4. When done:  /review-local  then  /ship
  The PR gets CI + a Claude review; the owner merges once the checks are green.
MSG
exit $missing
