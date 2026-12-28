#!/usr/bin/env bash
# Creates the Android app signing key with a random password. Needs only openssl.
# Called by setup-release.sh for the real key and by CI for a throwaway one.
# Usage: make-android-key.sh <new-directory>
set -euo pipefail
dir="${1:?usage: make-android-key.sh <new-directory>}"
[[ ! -e "$dir" ]] || { echo "$dir already exists; refusing to overwrite a signing key" >&2; exit 1; }
umask 077
mkdir -p "$(dirname "$dir")"
# Work in a temporary folder and rename it at the end, so a failure never leaves half a key behind.
# Relative file names keep openssl working in Git Bash on Windows, where path conversion has to be
# off for the /CN=... argument.
work="$dir.partial.$$"
trap 'rm -rf "$work"' EXIT
mkdir "$work"
(
  cd "$work"
  export MSYS_NO_PATHCONV=1
  KEYSTORE_PASSWORD="$(openssl rand -hex 24)"; export KEYSTORE_PASSWORD
  openssl req -x509 -newkey rsa:4096 -sha256 -days 10950 -subj "/CN=Family ToDo" \
    -passout env:KEYSTORE_PASSWORD -keyout key.tmp -out certificate.pem 2>openssl.log || { cat openssl.log >&2; exit 1; }
  openssl pkcs12 -export -name family-todo -inkey key.tmp -in certificate.pem \
    -passin env:KEYSTORE_PASSWORD -passout env:KEYSTORE_PASSWORD -out family-todo.p12
  rm -f key.tmp openssl.log
  printf '%s' "$KEYSTORE_PASSWORD" > password.txt
)
"$(dirname "$0")/key-fingerprint.sh" "$work" > "$work/certificate-sha256.txt"
mv "$work" "$dir"
