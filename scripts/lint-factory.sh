#!/usr/bin/env bash
# Lints the factory's Claude Code config for patterns known to break the flow, and smoke-tests the guard hook.
# - gh porcelain (gh issue / gh pr / ...) fails in cloud sessions; skills and agents must use `gh api`.
# - skills that create branches must handle the pinned claude/* branch of cloud sessions.
# - the guard hook must block merges and owner-only settings, including via `gh api`.
set -uo pipefail
shopt -s nullglob
cd "$(dirname "$0")/.."
fail=0
files=(.claude/skills/*/SKILL.md .claude/agents/*.md)
(( ${#files[@]} )) || { echo "no skills or agents found"; exit 1; }
porcelain='\bgh (issue|pr|repo|run|workflow)\b'
hits=$(grep -nE "$porcelain" "${files[@]}"); rc=$?
(( rc == 2 )) && { echo "grep failed"; exit 1; }
[[ -n "$hits" ]] && { echo "Use \`gh api\` instead of gh porcelain (fails in cloud sessions):"; echo "$hits"; fail=1; }
# self-test: the pattern must catch porcelain
echo 'run gh pr create now' | grep -qE "$porcelain" || { echo "porcelain pattern self-test failed"; fail=1; }
for f in .claude/skills/*/SKILL.md; do
  if grep -q 'git switch -c' "$f" && ! grep -q 'claude/\*' "$f"; then
    echo "$f creates a branch but does not handle the pinned claude/* branch of cloud sessions"; fail=1
  fi
done
[[ -f .claude/skills/chore/SKILL.md ]] || { echo "missing /chore skill for harness issues"; fail=1; }
hook=.claude/hooks/guard-bash.sh
blocked() { printf '{"tool_input":{"command":%s}}' "$(python3 -c 'import json,sys;print(json.dumps(sys.argv[1]))' "$1")" | "$hook" >/dev/null 2>&1; [[ $? -eq 2 ]]; }
for c in "gh pr merge 3" "gh api -X PUT repos/{owner}/{repo}/pulls/3/merge" "gh api -X PUT repos/o/r/branches/main/protection --input -" \
         "gh api -X DELETE repos/o/r/branches/main/protection" "gh api -X PATCH repos/o/r -f visibility=public"; do
  blocked "$c" || { echo "guard hook did not block: $c"; fail=1; }
done
for c in "gh api repos/{owner}/{repo}/issues/3 --jq .title" "gh api -X PATCH repos/o/r/issues/3 -f state=closed" "git status"; do
  blocked "$c" && { echo "guard hook blocked a safe command: $c"; fail=1; }
done
# protect-main.sh, run against a fake gh: a PR and the six checks are required, an approval is not, and no pager opens
fake=$(mktemp -d)
cat >"$fake/gh" <<'SH'
#!/usr/bin/env bash
[[ "${GH_PAGER:-}" == cat ]] || { echo "pager not disabled" >&2; exit 1; }
[[ "$*" == *"/branches/main/protection"* ]] && cat >"$FAKE_OUT"
exit 0
SH
chmod +x "$fake/gh"
FAKE_OUT="$fake/protection.json" PATH="$fake:$PATH" env -u GH_PAGER bash scripts/protect-main.sh o/r >/dev/null && python3 - "$fake/protection.json" <<'PY' \
  || { echo "scripts/protect-main.sh does not set the agreed protection (issues #93, #109)"; fail=1; }
import json, sys
p = json.load(open(sys.argv[1]))
r = p["required_pull_request_reviews"]  # null would allow direct pushes
assert (r["required_approving_review_count"], r["require_code_owner_reviews"], r["require_last_push_approval"]) == (0, False, False), r
assert p["required_status_checks"] == {"strict": True, "contexts": ["check", "harness", "gates", "codeql", "pr-title", "mock-tests"]}
assert p["required_conversation_resolution"] and not p["allow_force_pushes"] and not p["allow_deletions"]
PY
rm -rf "$fake"
# @claude must only run for the repo owner (protects the owner's Claude usage on a public repo)
grep -q "github.actor == github.repository_owner" .github/workflows/claude.yml \
  || { echo ".github/workflows/claude.yml must restrict @claude to the repo owner (github.actor == github.repository_owner)"; fail=1; }
grep -q "COLLABORATOR" .github/workflows/claude.yml && { echo ".github/workflows/claude.yml still lets collaborators trigger @claude"; fail=1; }
# GitHub is often short of macOS runners, and a job that gets none hangs and then fails the PR (issues #84, #105).
# In a workflow that runs on PRs, a job that names a macOS runner must skip itself there.
mac_on_prs() {
  awk -v skip="    if: github.event_name != 'pull_request'" '
    function report() { if (pr && mac && !skipped) { print file ": " job; found = 1 } mac = skipped = 0 }
    FNR == 1 { report(); file = FILENAME; pr = jobs = 0; job = "" }
    /^ *#/ { next }
    /^on:.*pull_request/ || /^  pull_request(_target)?:/ { pr = 1 }
    /^jobs:/ { jobs = 1 }
    jobs && /^  [A-Za-z0-9_-]+: *(#.*)?$/ { report(); job = $1 }
    jobs && /macos-/ { mac = 1 }
    $0 == skip { skipped = 1 }
    END { report(); exit !found }' "$@"
}
mac_on_prs .github/workflows/*.yml && { echo "these jobs need a macOS runner on PRs (often unavailable); add: if: github.event_name != 'pull_request'"; fail=1; }
# self-test: a Mac job on PRs is caught, one that skips PRs is not
printf 'on:\n  pull_request:\njobs:\n  mac:\n    runs-on: macos-26\n' | mac_on_prs - >/dev/null || { echo "macOS runner self-test failed: not caught"; fail=1; }
printf "on:\n  pull_request:\njobs:\n  mac:\n    if: github.event_name != 'pull_request'\n    runs-on: macos-26\n" | mac_on_prs - >/dev/null && { echo "macOS runner self-test failed: false alarm"; fail=1; }
# Dependabot and code scanning cover the app: Dart packages, the Android build and the Kotlin code
for e in github-actions pub gradle; do
  grep -q "package-ecosystem: $e\$" .github/dependabot.yml || { echo ".github/dependabot.yml does not cover $e"; fail=1; }
done
grep -q "languages: java-kotlin" .github/workflows/codeql-kotlin.yml || { echo "code scanning does not cover Kotlin"; fail=1; }
# Dependabot PRs get no Actions secrets; the review job must skip them instead of failing
grep -q "dependabot\[bot\]" .github/workflows/claude-review.yml \
  || { echo ".github/workflows/claude-review.yml must skip Dependabot PRs (they get no Actions secrets)"; fail=1; }
# Personas: architect and eval-expert must exist and be wired into the skills that need them
for a in architect eval-expert; do [[ -f .claude/agents/$a.md ]] || { echo "missing agent: .claude/agents/$a.md"; fail=1; }; done
for pair in "gate-work:architect" "gate-work:eval-expert" "feature:eval-expert" "feature:architect" "fix:eval-expert" "review-local:architect"; do
  sk="${pair%%:*}"; ag="${pair##*:}"
  grep -q "\`$ag\`" ".claude/skills/$sk/SKILL.md" || { echo "/$sk does not use the $ag agent"; fail=1; }
done
(( fail == 0 )) && echo "factory lint OK"
exit $fail
