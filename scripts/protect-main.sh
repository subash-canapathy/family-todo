#!/usr/bin/env bash
# Owner-only: protect main so every change needs a PR and green CI. Run it again after this file changes.
# Usage: scripts/protect-main.sh [owner/repo]
set -euo pipefail
export GH_PAGER=cat  # never stop in a pager on a person's computer
repo="${1:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"
echo "Configuring $repo"

# Squash-merge only, the PR title becomes the commit title (checked by pr-title), delete branches after merge.
gh api -X PATCH "repos/$repo" \
  -F allow_squash_merge=true -F allow_merge_commit=false -F allow_rebase_merge=false \
  -F delete_branch_on_merge=true -F allow_auto_merge=false \
  -f squash_merge_commit_title=PR_TITLE -f squash_merge_commit_message=PR_BODY >/dev/null

# No approval is required: PRs are pushed under the owner's account and GitHub forbids self-approval, so an
# approval rule would force an admin override, which also skips failing checks (owner's decision, 2026-12-29).
# Anyone with write access can therefore merge, and so could the @claude job's token (only the owner starts that job).
# Before giving someone else write access, set the count to 1, and require_code_owner_reviews and
# require_last_push_approval to true, here and in the check in scripts/lint-factory.sh, then run this again.
# enforce_admins=false leaves the owner an override for a stuck check.
gh api -X PUT "repos/$repo/branches/main/protection" --input - >/dev/null <<'JSON'
{
  "required_status_checks": { "strict": true, "contexts": ["check", "harness", "gates", "codeql", "pr-title", "mock-tests"] },
  "enforce_admins": false,
  "required_pull_request_reviews": {
    "required_approving_review_count": 0,
    "require_code_owner_reviews": false,
    "dismiss_stale_reviews": true,
    "require_last_push_approval": false
  },
  "restrictions": null,
  "required_linear_history": true,
  "allow_force_pushes": false,
  "allow_deletions": false,
  "required_conversation_resolution": true
}
JSON
# Security features. Secret scanning and push protection are free on public repos; private repos need
# GitHub Advanced Security, so failures here are reported, not fatal.
gh api -X PATCH "repos/$repo" --input - >/dev/null <<'JSON' || echo "warning: could not enable secret scanning / push protection (needs a public repo or GitHub Advanced Security)"
{ "security_and_analysis": { "secret_scanning": { "status": "enabled" }, "secret_scanning_push_protection": { "status": "enabled" } } }
JSON
gh api -X PUT "repos/$repo/vulnerability-alerts" >/dev/null || echo "warning: could not enable Dependabot alerts"
gh api -X PUT "repos/$repo/automated-security-fixes" >/dev/null || echo "warning: could not enable Dependabot security updates"
gh api -X PUT "repos/$repo/private-vulnerability-reporting" >/dev/null || echo "warning: could not enable private vulnerability reporting"

echo "main is protected: PR + CI (check, harness, gates, codeql, pr-title, mock-tests) required, no approval needed."
echo "Secret scanning, push protection and Dependabot alerts/security updates requested (see warnings above, if any)."
