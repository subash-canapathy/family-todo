#!/usr/bin/env bash
# Blocks commands that would bypass the PR flow or leak secrets. Exit 2 = block and tell Claude why.
# Runs for the Bash and PowerShell tools. Fails closed: if the input can't be parsed, the call is blocked.
input="$(cat)"
block() { echo "Blocked by project hook: $1" >&2; exit 2; }

# Read tool_input.command with whichever JSON parser exists. On Windows, `python3` is often
# missing or the Microsoft Store stub, so fall back to `python`, `py -3` and `node`.
json_cmd() {
  local py='import sys,json; print(json.load(sys.stdin).get("tool_input",{}).get("command",""))'
  local js='let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{console.log((JSON.parse(s).tool_input||{}).command||"")})'
  local out
  for p in "python3 -c" "python -c" "py -3 -c"; do
    # shellcheck disable=SC2086
    out="$(printf '%s' "$input" | $p "$py" 2>/dev/null)" && { printf '%s' "$out"; return 0; }
  done
  out="$(printf '%s' "$input" | node -e "$js" 2>/dev/null)" && { printf '%s' "$out"; return 0; }
  return 1
}
cmd="$(json_cmd)" || block "could not parse hook input (no working python3, python, py or node on PATH). Run scripts/init.sh or scripts/init.ps1."
cmd="${cmd//$'\r'/}"

case "$cmd" in
  *"git push"*" main"*|*"git push"*":main"*) block "push to main is not allowed; open a PR with /ship." ;;
  *"git push"*"--force"*|*"git push -f"*) block "force push is not allowed." ;;
  *"gh pr merge"*) block "only the repo owner merges PRs." ;;
  *"--no-verify"*) block "do not skip git hooks." ;;
esac
branch="$(git -C "${CLAUDE_PROJECT_DIR:-.}" branch --show-current 2>/dev/null)"
if [[ "$branch" == "main" && ( "$cmd" == *"git commit"* || "$cmd" == *"git push"* ) ]]; then
  block "you are on main; create a branch first (see CLAUDE.md, Branches and commits)."
fi
exit 0
