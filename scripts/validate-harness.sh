#!/usr/bin/env bash
# Sanity checks for the factory harness itself: required files exist and config parses.
set -euo pipefail
cd "$(dirname "$0")/.."
fail=0
PY=python3; python3 -c "" 2>/dev/null || PY=python   # Windows: python3 may be the Store stub
for f in CLAUDE.md .claude/settings.json .github/CODEOWNERS .github/pull_request_template.md \
         .github/workflows/ci.yml .github/workflows/claude-review.yml scripts/init.sh scripts/check.sh \
         scripts/check-gates.sh scripts/test-hooks.sh docs/gates.md PLAN.md; do
  [[ -f "$f" ]] || { echo "missing: $f"; fail=1; }
done
"$PY" -c 'import json,sys; json.load(open(".claude/settings.json"))' || { echo "invalid JSON: .claude/settings.json"; fail=1; }
for s in .claude/skills/*/SKILL.md .claude/agents/*.md; do
  head -1 "$s" | grep -q '^---$' || { echo "missing frontmatter: $s"; fail=1; }
  grep -q '^description:' "$s" || { echo "missing description: $s"; fail=1; }
done
for s in scripts/*.sh .claude/hooks/*.sh; do
  [[ -x "$s" ]] || { echo "not executable: $s"; fail=1; }
  bash -n "$s" || fail=1
done
scripts/test-hooks.sh >/dev/null || { scripts/test-hooks.sh; fail=1; }
[[ $fail -eq 0 ]] && echo "harness OK"
exit $fail
