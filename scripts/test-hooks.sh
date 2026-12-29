#!/usr/bin/env bash
# Tests for .claude/hooks/guard-bash.sh and format.sh. CI runs it on Windows (Git Bash) in the `hooks`
# job, on macOS in macos.yml after a merge that changes the hooks, and on Linux through scripts/validate-harness.sh in the `harness` job.
set -uo pipefail
cd "$(dirname "$0")/.."
guard="$PWD/.claude/hooks/guard-bash.sh"
fail=0
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

# A throwaway repo, so results don't depend on the branch this checkout is on.
repo="$tmp/repo"
git init -q "$repo" && git -C "$repo" symbolic-ref HEAD refs/heads/feat/0-test
export CLAUDE_PROJECT_DIR="$repo"

json() { local c="${1//\\/\\\\}"; c="${c//\"/\\\"}"; printf '{"tool_name":"Bash","tool_input":{"command":"%s"}}' "$c"; }
# run <want: block|allow> <reason substring or ""> <command> -- uses $PATH as set by caller
check() {
  local want="$1" reason="$2" cmd="$3" err got
  err="$(json "$cmd" | bash "$guard" 2>&1 >/dev/null)"; got=$?
  if [[ "$want" == block ]]; then
    [[ $got -eq 2 && "$err" == *"$reason"* ]] || { echo "FAIL (want block '$reason', exit $got, '$err'): $cmd"; fail=1; }
  else
    [[ $got -eq 0 ]] || { echo "FAIL (want allow, exit $got, '$err'): $cmd"; fail=1; }
  fi
}
check block "push to main" "git push origin main"
check block "push to main" "git push origin HEAD:main"
check block "push to main" "git push origin HEAD:refs/heads/main"
check block "push to main" "git push origin 'main'"
check block "push to main" "git -C . push origin \"main\""
check block "push to main" "git push origin +main"
check block "force push"   "git push --force origin feat/1-x"
check block "force push"   "git push --force-with-lease"
check block "force push"   "git push -f"
check block "force push"   "git push origin +feat/1-x"
check block "owner merges" "gh pr merge 3 --squash"
check block "owner merges" "gh api -X PUT repos/o/r/pulls/3/merge"
check block "owner-only settings" "gh api -X PUT repos/o/r/branches/main/protection"
check block "repository settings are owner-only" "gh api -X PATCH repos/o/r -f private=true"
check allow "" "gh api -X PATCH repos/o/r/pulls/3 -f title=x"
check block "skip git hooks" "git commit --no-verify -m x"
check allow "" "git status"
check allow "" "git push -u origin feat/4-windows"
check allow "" "git push origin main-notes"
check allow "" "scripts/check.sh"

# Windows line endings in the command must not hide a push to main.
err="$(printf '{"tool_input":{"command":"git push origin main\\r\\n"}}' | bash "$guard" 2>&1)"
[[ "$err" == *"push to main"* ]] || { echo "FAIL: CRLF command not blocked: $err"; fail=1; }

# On main, commits and pushes are blocked.
git -C "$repo" symbolic-ref HEAD refs/heads/main
check block "you are on main" "git commit -m x"
check block "you are on main" "git push -u origin HEAD"
git -C "$repo" symbolic-ref HEAD refs/heads/feat/0-test

# Malformed input fails closed.
err="$(printf 'not json' | bash "$guard" 2>&1)"
[[ "$err" == *"could not parse"* ]] || { echo "FAIL: malformed input not blocked: $err"; fail=1; }

# Parser fallback: shadow python3/python/py with broken stubs, like the Microsoft Store aliases.
fake="$tmp/fake"; mkdir -p "$fake"
stub() { printf '#!/bin/sh\nexit 9009\n' > "$fake/$1"; chmod +x "$fake/$1"; }
stub python3
PATH="$fake:$PATH" check block "push to main" "git push origin main"
if command -v node >/dev/null; then
  stub python; stub py
  PATH="$fake:$PATH" check block "push to main" "git push origin main"   # node only
  PATH="$fake:$PATH" check allow "" "git status"
  stub node
  PATH="$fake:$PATH" check block "could not parse" "git status"          # no parser: fail closed
else
  echo "(node not found: skipped node fallback tests)"
fi

# format.sh formats Dart files only, and never blocks, also without Dart.
if command -v node >/dev/null; then
  format="$PWD/.claude/hooks/format.sh"
  dartbin="$tmp/dartbin"; mkdir "$dartbin"
  printf '#!/usr/bin/env bash\necho "$*" >> "%s"\nexit 1\n' "$tmp/dart-calls" > "$dartbin/dart"; chmod +x "$dartbin/dart"
  touch "$repo/a b.dart" "$repo/notes.md" "$tmp/dart-calls"
  edit() { printf '{"tool_input":{"file_path":"%s"}}' "$1" | PATH="$dartbin:$PATH" bash "$format" || { echo "FAIL: format.sh blocked after editing $1"; fail=1; }; }
  edit "$repo/notes.md"; edit "$repo/gone.dart"
  [[ ! -s "$tmp/dart-calls" ]] || { echo "FAIL: format.sh formatted something other than an existing Dart file"; fail=1; }
  edit "$repo/a b.dart"
  [[ "$(cat "$tmp/dart-calls")" == "format $repo/a b.dart" ]] || { echo "FAIL: format.sh did not format a Dart file"; fail=1; }
  rm "$dartbin/dart"; edit "$repo/a b.dart" # without Dart, unless this computer has its own
else
  echo "(node not found: skipped format.sh tests)"
fi

[[ $fail -eq 0 ]] && echo "hooks OK"
exit $fail
