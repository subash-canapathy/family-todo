#!/usr/bin/env bash
# Tests the path rules in scripts/check-gates.sh against a throwaway repo.
# Run by scripts/validate-harness.sh.
set -uo pipefail
cd "$(dirname "$0")/.."
root="$PWD"; fail=0
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
git init -q . && git symbolic-ref HEAD refs/heads/main
git config user.name test && git config user.email test@example.com && git config commit.gpgsign false
mkdir -p docs && cp -r "$root/scripts" scripts

# set_gates <functionality> <architecture> <design> <implementation>
set_gates() {
  { echo "<!-- gates:begin -->"
    printf '| functionality | %s |\n| architecture | %s |\n| design | %s |\n| implementation | %s |\n' "$@"
    echo "<!-- gates:end -->"; } > docs/gates.md
  git add -A && git commit -qm base --allow-empty
}
# check <allow|block> <path>: may a branch that adds <path> pass at the current gates?
check() {
  local want="$1" path="$2" got=allow
  git checkout -q -b try && mkdir -p "$(dirname "$path")" && echo x > "$path" && git add -A && git commit -qm try
  scripts/check-gates.sh main >/dev/null 2>&1 || got=block
  git checkout -q main && git branch -qD try
  [[ "$got" == "$want" ]] || { echo "FAIL (want $want, got $got): $path"; fail=1; }
}

set_gates in-progress not-started not-started not-started
check allow workledger-reports/dashboard.html
check block workledger-reportsx/a.html

set_gates approved approved in-progress not-started
check allow docs/design/tasks.md
check block design/README.md
check block lib/main.dart

set_gates approved approved approved not-started
check allow docs/design/tasks.md
check allow docs/architecture/sync-design.md
check allow spikes/1-x/README.md
check allow design/README.md
check block lib/main.dart
check block pubspec.yaml
check block designs/app.dart

set_gates approved approved approved approved
check allow lib/main.dart

[[ $fail -eq 0 ]] && echo "gate rules OK"
exit $fail
