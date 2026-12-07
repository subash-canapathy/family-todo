#!/usr/bin/env bash
# Sanity checks for the factory harness itself: required files exist and config parses.
set -euo pipefail
cd "$(dirname "$0")/.."
fail=0
for f in CLAUDE.md .claude/settings.json .github/CODEOWNERS .github/pull_request_template.md \
         .github/workflows/ci.yml .github/workflows/claude-review.yml .github/workflows/codeql.yml \
         .github/workflows/pr-title.yml .github/SECURITY.md scripts/init.sh scripts/check.sh \
         scripts/check-gates.sh docs/gates.md PLAN.md; do
  [[ -f "$f" ]] || { echo "missing: $f"; fail=1; }
done
python3 -c 'import json,sys; json.load(open(".claude/settings.json"))' || { echo "invalid JSON: .claude/settings.json"; fail=1; }
for s in .claude/skills/*/SKILL.md .claude/agents/*.md; do
  head -1 "$s" | grep -q '^---$' || { echo "missing frontmatter: $s"; fail=1; }
  grep -q '^description:' "$s" || { echo "missing description: $s"; fail=1; }
done
for s in scripts/*.sh .claude/hooks/*.sh; do
  [[ -x "$s" ]] || { echo "not executable: $s"; fail=1; }
  bash -n "$s" || fail=1
done
# Every third-party action is pinned to a full commit SHA (Dependabot keeps the pins current).
while IFS= read -r line; do
  ref="${line#*uses:}"; ref="${ref%%#*}"; ref="$(echo "$ref" | tr -d " \"'")"
  [[ "$ref" == ./* || "$ref" =~ @[0-9a-f]{40}$ ]] || { echo "action not pinned to a commit SHA: $line"; fail=1; }
done < <(grep -HnE '^[[:space:]-]*uses:' .github/workflows/*.yml)
# Hook smoke tests
echo '{"tool_input":{"command":"git push origin main"}}' | .claude/hooks/guard-bash.sh 2>/dev/null && { echo "guard-bash did not block push to main"; fail=1; }
echo '{"tool_input":{"command":"git status"}}' | .claude/hooks/guard-bash.sh || { echo "guard-bash blocked a safe command"; fail=1; }
[[ $fail -eq 0 ]] && echo "harness OK"
exit $fail
