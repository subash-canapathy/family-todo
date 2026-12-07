#!/usr/bin/env bash
# Blocks commands that would bypass the PR flow or leak secrets. Exit 2 = block and tell Claude why.
input="$(cat)"
block() { echo "Blocked by project hook: $1" >&2; exit 2; }

# Read tool_input.command with whichever JSON parser exists. On Windows, `python3` is often
# missing or the Microsoft Store stub, so fall back to `python`, `py -3` and `node`.
json_cmd() {
  local py='import sys,json; print(json.load(sys.stdin).get("tool_input",{}).get("command",""))'
  local js='let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{try{console.log((JSON.parse(s).tool_input||{}).command||"")}catch{process.exit(1)}})'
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

# Normalise for matching: drop quotes, so `git push origin 'main'` looks like `git push origin main`.
n="${cmd//[\"\']/}"
ws='[[:space:]]'
# Any `git ... push ...` (also `git -C dir push`), across `;`, `&&` and newlines.
if [[ "$n" =~ git($ws+-[^[:space:]]+($ws+[^-[:space:]][^[:space:]]*)?)*$ws+push($ws|$) ]]; then
  push="${n#*push}"
  [[ " $push " =~ [[:space:]:+](refs/heads/)?main([[:space:]]|$) ]] && block "push to main is not allowed; open a PR with /ship."
  [[ " $push " =~ $ws(--force[^[:space:]]*|-[a-zA-Z]*f[a-zA-Z]*|\+[^[:space:]]+)$ws ]] && block "force push is not allowed."
  branch="$(git -C "${CLAUDE_PROJECT_DIR:-.}" branch --show-current 2>/dev/null)"
  [[ "$branch" == "main" ]] && block "you are on main; create a branch first (<type>/<issue>-<slug>, e.g. chore/17-x), or use the pinned claude/* branch in cloud sessions."
fi
case "$n" in
  *"gh pr merge"*|*"pulls/"*"/merge"*|*"/merges"*) block "only the repo owner merges PRs." ;;
  *"gh api"*"/protection"*|*"gh api"*"/rulesets"*) block "branch protection and rulesets are owner-only settings." ;;
  *"gh api"*"-X PATCH repos/"*/*" "*|*"gh api"*"--method PATCH repos/"*/*" "*)
    [[ "$n" == *"/issues/"* || "$n" == *"/pulls/"* ]] || block "repository settings are owner-only." ;;
  *"--no-verify"*) block "do not skip git hooks." ;;
esac
branch="$(git -C "${CLAUDE_PROJECT_DIR:-.}" branch --show-current 2>/dev/null)"
if [[ "$branch" == "main" && "$n" == *"git commit"* ]]; then
  block "you are on main; create a branch first (<type>/<issue>-<slug>, e.g. chore/17-x), or use the pinned claude/* branch in cloud sessions."
fi
exit 0
