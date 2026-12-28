#!/usr/bin/env bash
# Owner-only, run once: protect main so every change needs a PR, green CI and owner approval.
# Usage: scripts/protect-main.sh [owner/repo]
set -euo pipefail
repo="${1:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"
echo "Configuring $repo"

# Squash-merge only, the PR title becomes the commit title (checked by pr-title), delete branches after merge.
gh api -X PATCH "repos/$repo" \
  -F allow_squash_merge=true -F allow_merge_commit=false -F allow_rebase_merge=false \
  -F delete_branch_on_merge=true -F allow_auto_merge=false \
  -f squash_merge_commit_title=PR_TITLE -f squash_merge_commit_message=PR_BODY >/dev/null

# enforce_admins=false lets the owner merge their own PRs (GitHub forbids self-approval).
gh api -X PUT "repos/$repo/branches/main/protection" --input - <<'JSON'
{
  "required_status_checks": { "strict": true, "contexts": ["check", "harness", "gates", "codeql", "pr-title", "mock-tests"] },
  "enforce_admins": false,
  "required_pull_request_reviews": {
    "required_approving_review_count": 1,
    "require_code_owner_reviews": true,
    "dismiss_stale_reviews": true,
    "require_last_push_approval": true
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

echo "main is protected: PR + CI (check, harness, gates, codeql, pr-title, mock-tests) + code-owner approval required."
echo "Secret scanning, push protection and Dependabot alerts/security updates requested (see warnings above, if any)."
