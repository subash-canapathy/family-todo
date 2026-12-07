#!/usr/bin/env bash
# Tests for .claude/hooks/guard-bash.sh. Runs on Linux, macOS and Windows (Git Bash); CI runs it on all three.
set -uo pipefail
cd "$(dirname "$0")/.."
guard=.claude/hooks/guard-bash.sh
fail=0
input() { printf '{"tool_name":"Bash","tool_input":{"command":"%s"}}' "$1"; }
expect() { # expect <block|allow> <command> [label]
  local want="$1" cmd="$2" label="${3:-$2}" got
  input "$cmd" | bash "$guard" >/dev/null 2>&1; got=$?
  if [[ "$want" == block && $got -ne 2 ]] || [[ "$want" == allow && $got -ne 0 ]]; then
    echo "FAIL ($want, exit $got): $label"; fail=1
  fi
}
expect block "git push origin main"
expect block "git push origin HEAD:main"
expect block "git push --force origin feat/1-x"
expect block "git push -f"
expect block "gh pr merge 3 --squash"
expect block "git commit --no-verify -m x"
expect allow "git status"
expect allow "git push -u origin feat/4-windows"
expect allow "scripts/check.sh"

# Windows line endings in the command must not hide a push to main.
printf '{"tool_input":{"command":"git push origin main\\r\\n"}}' | bash "$guard" >/dev/null 2>&1
[[ $? -eq 2 ]] || { echo "FAIL: CRLF command not blocked"; fail=1; }

# Malformed input must fail closed.
printf 'not json' | bash "$guard" >/dev/null 2>&1
[[ $? -eq 2 ]] || { echo "FAIL: malformed input not blocked"; fail=1; }

# Without python3 (common on Windows), the guard must fall back to another parser, not fail open.
# Build a PATH of shims for the tools the guard needs, leaving python3 out.
shims="$(mktemp -d)"; trap 'rm -rf "$shims"' EXIT
for t in cat git node python py bash; do
  p="$(command -v "$t" 2>/dev/null)" && ln -s "$p" "$shims/$t" 2>/dev/null
done
if command -v node >/dev/null; then
  input "git push origin main" | PATH="$shims" "$(command -v bash)" "$guard" >/dev/null 2>&1
  [[ $? -eq 2 ]] || { echo "FAIL: push to main not blocked without python3"; fail=1; }
  rm -f "$shims/python" "$shims/py"
  input "git push origin main" | PATH="$shims" "$(command -v bash)" "$guard" >/dev/null 2>&1
  [[ $? -eq 2 ]] || { echo "FAIL: push to main not blocked with node only"; fail=1; }
  rm -f "$shims/node"
  input "git status" | PATH="$shims" "$(command -v bash)" "$guard" >/dev/null 2>&1
  [[ $? -eq 2 ]] || { echo "FAIL: guard did not fail closed with no JSON parser"; fail=1; }
else
  echo "(node not found: skipped parser fallback tests)"
fi

[[ $fail -eq 0 ]] && echo "hooks OK"
exit $fail
