#!/usr/bin/env bash
# Blocks commands that would bypass the PR flow or leak secrets. Exit 2 = block and tell Claude why.
input="$(cat)"
cmd="$(printf '%s' "$input" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("tool_input",{}).get("command",""))' 2>/dev/null)"
block() { echo "Blocked by project hook: $1" >&2; exit 2; }
case "$cmd" in
  *"git push"*" main"*|*"git push"*":main"*) block "push to main is not allowed; open a PR with /ship." ;;
  *"git push"*"--force"*|*"git push -f"*) block "force push is not allowed." ;;
  *"gh pr merge"*|*"pulls/"*"/merge"*|*"/merges"*) block "only the repo owner merges PRs." ;;
  *"gh api"*"/protection"*|*"gh api"*"/rulesets"*) block "branch protection and rulesets are owner-only settings." ;;
  *"gh api"*"-X PATCH repos/"*/*" "*|*"gh api"*"--method PATCH repos/"*/*" "*)
    [[ "$cmd" == *"/issues/"* || "$cmd" == *"/pulls/"* ]] || block "repository settings are owner-only." ;;
  *"--no-verify"*) block "do not skip git hooks." ;;
esac
branch="$(git -C "${CLAUDE_PROJECT_DIR:-.}" branch --show-current 2>/dev/null)"
if [[ "$branch" == "main" && "$cmd" == *"git commit"* ]]; then
  block "you are on main; create a branch first (<type>/<issue>-<slug>, e.g. chore/17-x), or use the pinned claude/* branch in cloud sessions."
fi
exit 0
