#!/usr/bin/env bash
# Sanity checks for the factory harness itself: required files exist and config parses.
set -euo pipefail
cd "$(dirname "$0")/.."
fail=0
source scripts/lib/python.sh
for f in CLAUDE.md .claude/settings.json .github/CODEOWNERS .github/pull_request_template.md \
         .github/workflows/ci.yml .github/workflows/claude-review.yml .github/workflows/codeql.yml \
         .github/workflows/pr-title.yml .github/SECURITY.md scripts/init.sh scripts/check.sh \
         scripts/check-gates.sh scripts/test-gates.sh scripts/test-hooks.sh scripts/test-mock-data.sh docs/gates.md PLAN.md; do
  [[ -f "$f" ]] || { echo "missing: $f"; fail=1; }
done
"${PY[@]}" -c 'import json,sys; json.load(open(".claude/settings.json"))' || { echo "invalid JSON: .claude/settings.json"; fail=1; }
for s in .claude/skills/*/SKILL.md .claude/agents/*.md; do
  head -1 "$s" | grep -q '^---$' || { echo "missing frontmatter: $s"; fail=1; }
  grep -q '^description:' "$s" || { echo "missing description: $s"; fail=1; }
done
for s in scripts/*.sh .claude/hooks/*.sh; do
  [[ -x "$s" ]] || { echo "not executable: $s"; fail=1; }
  bash -n "$s" || fail=1
done
# Every action is pinned to a full commit SHA, or a docker image to a sha256 digest
# (Dependabot keeps the pins current). Local ./ actions are exempt.
unpinned_actions() {
  local line ref bad=0
  while IFS= read -r line; do
    ref="${line#*uses:}"; ref="${ref%%#*}"; ref="$(echo "$ref" | tr -d " \"'{}")"
    [[ "$ref" == ./* || "$ref" =~ @[0-9a-f]{40}$ || "$ref" =~ ^docker://.+@sha256:[0-9a-f]{64}$ ]] \
      || { echo "action not pinned to a commit SHA: $line"; bad=1; }
  done < <(grep -HnE 'uses:' "$@" /dev/null | grep -vE ':[0-9]+:[[:space:]]*#')
  return $bad
}
shopt -s nullglob
unpinned_actions .github/workflows/*.yml .github/workflows/*.yaml || fail=1
# Pin check smoke test: an unpinned ref must be rejected.
tmp="$(mktemp)"; printf '    steps:\n      - uses: actions/checkout@v6\n' >"$tmp"
unpinned_actions "$tmp" >/dev/null && { echo "pin check accepted an unpinned action"; fail=1; }
rm -f "$tmp"
scripts/test-gates.sh >/dev/null || { scripts/test-gates.sh; fail=1; }
scripts/test-mock-gate.sh >/dev/null || { scripts/test-mock-gate.sh; fail=1; }
scripts/test-hooks.sh >/dev/null || { scripts/test-hooks.sh; fail=1; }
scripts/test-release.sh >/dev/null || { scripts/test-release.sh; fail=1; }
scripts/test-check-app.sh >/dev/null || { scripts/test-check-app.sh; fail=1; }
[[ $fail -eq 0 ]] && echo "harness OK"
exit $fail
