#!/usr/bin/env bash
# Checks that a release tag may be released, then prints the version (1.2.3 for v1.2.3).
# The tag must be vX.Y.Z, sit on main, and match the version in pubspec.yaml.
# Usage: check-tag.sh <tag> [main-ref]
set -euo pipefail
cd "$(dirname "$0")/../.."
tag="${1:?usage: check-tag.sh <tag> [main-ref]}"; main="${2:-origin/main}"
die() { echo "release blocked: $1" >&2; exit 1; }
[[ "$tag" =~ ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || die "tag '$tag' is not vX.Y.Z"
version="${tag#v}"
commit="$(git rev-parse --verify --quiet "refs/tags/$tag^{commit}")" || die "tag '$tag' does not exist"
[[ "$commit" == "$(git rev-parse HEAD)" ]] || die "the checked-out commit is not the one '$tag' points to"
git merge-base --is-ancestor "$commit" "$main" || die "tag '$tag' is not on main"
[[ -f pubspec.yaml ]] || die "there is no app yet (pubspec.yaml is missing)"
app="$(tr -d '\r' < pubspec.yaml | sed -nE "s/^version:[[:space:]]*[\"']?([^[:space:]\"'+#]+).*/\1/p" | head -1)"
[[ "$app" == "$version" ]] || die "tag says $version but pubspec.yaml says ${app:-nothing}"
echo "$version"
