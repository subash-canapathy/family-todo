#!/usr/bin/env bash
# Opens the signing key in a folder made by make-android-key.sh with its password and prints the
# certificate's SHA-256 fingerprint. Fails if the folder is incomplete or the password is wrong.
# Usage: key-fingerprint.sh <key-directory>
set -euo pipefail
cd "${1:?usage: key-fingerprint.sh <key-directory>}"
KEYSTORE_PASSWORD="$(cat password.txt)"; export KEYSTORE_PASSWORD
fp="$(openssl pkcs12 -in family-todo.p12 -nokeys -passin env:KEYSTORE_PASSWORD \
  | openssl x509 -noout -fingerprint -sha256 | sed 's/.*=//' | tr -d ':\r\n' | tr 'A-F' 'a-f')"
[[ "$fp" =~ ^[0-9a-f]{64}$ ]] || { echo "no usable signing key in $PWD" >&2; exit 1; }
printf '%s' "$fp"
