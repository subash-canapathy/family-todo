#!/usr/bin/env bash
# Creates the Android app signing key with a random password. Needs only openssl.
# Called by setup-release.sh for the real key and by CI for a throwaway one.
# Usage: make-android-key.sh <new-directory>
set -euo pipefail
dir="${1:?usage: make-android-key.sh <new-directory>}"
[[ ! -e "$dir" ]] || { echo "$dir already exists; refusing to overwrite a signing key" >&2; exit 1; }
umask 077
mkdir -p "$dir"
export KEYSTORE_PASSWORD; KEYSTORE_PASSWORD="$(openssl rand -hex 24)"
# MSYS_NO_PATHCONV: stops Git Bash on Windows from rewriting /CN=... as a path.
MSYS_NO_PATHCONV=1 openssl req -x509 -newkey rsa:4096 -sha256 -days 10950 -subj "/CN=Family ToDo" \
  -passout env:KEYSTORE_PASSWORD -keyout "$dir/key.tmp" -out "$dir/certificate.pem" 2>/dev/null
openssl pkcs12 -export -name family-todo -inkey "$dir/key.tmp" -in "$dir/certificate.pem" \
  -passin env:KEYSTORE_PASSWORD -passout env:KEYSTORE_PASSWORD -out "$dir/family-todo.p12"
rm -f "$dir/key.tmp"
printf '%s' "$KEYSTORE_PASSWORD" > "$dir/password.txt"
openssl x509 -in "$dir/certificate.pem" -noout -fingerprint -sha256 | sed 's/.*=//' | tr -d ':\r\n' | tr 'A-F' 'a-f' > "$dir/certificate-sha256.txt"
