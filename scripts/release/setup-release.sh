#!/usr/bin/env bash
# Owner-only, run once on your own computer: prepares the repository for signed releases.
#   1. a `release` environment that only v* tags can use and that waits for your approval
#   2. a rule that only repository admins can create, move or delete v* tags
#   3. the Android signing key, made here and stored as secrets of that environment
# Safe to run again: it never replaces an existing key.
# Usage: scripts/release/setup-release.sh [owner/repo]
set -euo pipefail
cd "$(dirname "$0")/../.."
repo="${1:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"
key_dir="$HOME/family-todo-signing-key"
echo "Setting up releases for $repo"

me="$(gh api user --jq .id)"
gh api -X PUT "repos/$repo/environments/release" --input - >/dev/null <<JSON
{ "reviewers": [{ "type": "User", "id": $me }], "prevent_self_review": false,
  "deployment_branch_policy": { "protected_branches": false, "custom_branch_policies": true } }
JSON
policies="repos/$repo/environments/release/deployment-branch-policies"
if [[ -z "$(gh api "$policies" --jq '.branch_policies[] | select(.name == "v*" and .type == "tag") | .id')" ]]; then
  gh api -X POST "$policies" -f name='v*' -f type=tag >/dev/null
fi
echo "ok: release environment (v* tags only, needs your approval)"

if [[ -z "$(gh api "repos/$repo/rulesets" --jq '.[] | select(.name == "release tags") | .id')" ]]; then
  # actor_id 5 is GitHub's built-in repository admin role.
  gh api -X POST "repos/$repo/rulesets" --input - >/dev/null <<'JSON'
{ "name": "release tags", "target": "tag", "enforcement": "active",
  "bypass_actors": [{ "actor_id": 5, "actor_type": "RepositoryRole", "bypass_mode": "always" }],
  "conditions": { "ref_name": { "include": ["refs/tags/v*"], "exclude": [] } },
  "rules": [{ "type": "creation" }, { "type": "update" }, { "type": "deletion" }] }
JSON
fi
echo "ok: only admins can create, move or delete v* tags"

# List first, on its own line, so a failed call stops the script instead of looking like "no key yet".
secrets="$(gh api "repos/$repo/environments/release/secrets" --jq '.secrets[].name')"
if grep -qx ANDROID_SIGNING_KEYSTORE <<<"$secrets" && [[ ! -e "$key_dir" ]]; then
  echo "ok: a signing key is already stored on GitHub; left alone"
else
  if [[ -e "$key_dir" ]]; then echo "Using the existing key in $key_dir"; else scripts/release/make-android-key.sh "$key_dir"; fi
  fingerprint="$(scripts/release/key-fingerprint.sh "$key_dir")"
  live="$(gh api "repos/$repo/environments/release/variables" --jq '.variables[] | select(.name == "ANDROID_CERT_SHA256") | .value')"
  if [[ -n "$live" && "$live" != "$fingerprint" ]]; then
    echo "STOP: $key_dir holds a different key from the one already used for releases. Nothing was changed." >&2; exit 1
  fi
  openssl base64 -A -in "$key_dir/family-todo.p12" | gh secret set ANDROID_SIGNING_KEYSTORE --env release --repo "$repo"
  gh secret set ANDROID_KEYSTORE_PASSWORD --env release --repo "$repo" < "$key_dir/password.txt"
  gh variable set ANDROID_CERT_SHA256 --env release --repo "$repo" --body "$fingerprint"
  echo "ok: signing key stored as secrets of the release environment"
  echo
  echo "BACK UP NOW: copy the folder $key_dir to your password manager or an offline drive."
  echo "GitHub cannot give the key back. If it is lost, everyone has to uninstall the Android app to update."
fi
