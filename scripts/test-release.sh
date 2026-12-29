#!/usr/bin/env bash
# Tests the release scripts that need no Flutter or Android tools. Run by scripts/validate-harness.sh.
# Building, signing and starting the packages is tested by .github/workflows/package.yml.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
root="$PWD"; fail=0
bad() { echo "FAIL: $1"; fail=1; }
for s in scripts/release/*.sh; do
  [[ -x "$s" ]] || bad "$s is not executable"
  bash -n "$s" || fail=1
done
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

# Signing key: opens with its password, matches its fingerprint, is never overwritten.
scripts/release/make-android-key.sh "$tmp/key" || bad "make-android-key.sh"
fp="$(scripts/release/key-fingerprint.sh "$tmp/key")"
[[ "$fp" =~ ^[0-9a-f]{64}$ && "$fp" == "$(cat "$tmp/key/certificate-sha256.txt")" ]] || bad "key fingerprint"
[[ ! -e "$tmp/key/key.tmp" ]] || bad "temporary private key left behind"
scripts/release/make-android-key.sh "$tmp/key" 2>/dev/null && bad "an existing key was overwritten"
mkdir "$tmp/bin" && printf '#!/bin/sh\nexit 1\n' > "$tmp/bin/openssl" && chmod +x "$tmp/bin/openssl"
PATH="$tmp/bin:$PATH" scripts/release/make-android-key.sh "$tmp/broken" 2>/dev/null && bad "openssl failure ignored"
[[ -z "$(find "$tmp" -name 'broken*')" ]] || bad "a failed run left a partial key behind"
printf 'wrong' > "$tmp/key/password.txt"
scripts/release/key-fingerprint.sh "$tmp/key" >/dev/null 2>&1 && bad "accepted a key whose password is wrong"

# Tag rules, in a throwaway repo.
mkdir "$tmp/repo" && cd "$tmp/repo" || exit 1
git init -q . && git symbolic-ref HEAD refs/heads/main
git config user.name test && git config user.email test@example.com
git config commit.gpgsign false && git config tag.gpgsign false
mkdir scripts && cp -r "$root/scripts/release" scripts/
commit() { git add -A && git commit -qm x --allow-empty; }
# tag <pass|block> <tag> <why>: may HEAD be released as <tag>?
tag() {
  local got=pass
  git tag "$2"; scripts/release/check-tag.sh "$2" main >/dev/null 2>&1 || got=block
  [[ "$got" == "$1" ]] || bad "tag $2: want $1, got $got ($3)"
}
commit; tag block v0.0.1 "no app yet"
printf 'name: family_todo\nversion: 1.2.3+4 # note\nenvironment:\n  sdk: ^3.9.0\n  flutter: 3.50.4\ndependencies:\n  flutter:\n    sdk: flutter\n' > pubspec.yaml
commit; tag pass v1.2.3 "version matches"
[[ "$(scripts/release/check-tag.sh v1.2.3 main)" == 1.2.3 ]] || bad "check-tag.sh must print the version"
tag block v1.2.4 "version differs"
tag block 1.2.3 "no v"
tag block v1.2.3-beta "not X.Y.Z"
commit; scripts/release/check-tag.sh v1.2.3 main >/dev/null 2>&1 && bad "accepted a tag that is not the checked-out commit"
git checkout -q -b side; sed -i.bak 's/1\.2\.3/2.0.0/' pubspec.yaml; commit; tag block v2.0.0 "not on main"

[[ "$(scripts/release/install-flutter.sh --print-version)" == 3.50.4 ]] || bad "pinned Flutter version not read"
sed -i.bak 's/flutter: 3.50.4/flutter: ">=3.50.0"/' pubspec.yaml
scripts/release/install-flutter.sh --print-version >/dev/null 2>&1 && bad "accepted a Flutter version range"

# Every package that package.yml builds reaches the release.
for name in windows macos android-signed; do
  grep -A3 'uses: actions/download-artifact@' "$root/.github/workflows/release.yml" | grep -q "name: $name\$" || bad "release.yml leaves out the $name package"
done

[[ $fail -eq 0 ]] && echo "release scripts OK"
exit $fail
