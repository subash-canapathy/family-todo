#!/usr/bin/env bash
# Signs a built APK and checks the result. Runs outside the app build, so Gradle, plugins and app
# code never see the key. Replaces the debug signature Flutter's template puts on release builds.
# Usage: sign-apk.sh <in.apk> <out.apk>
# Env: KEYSTORE_FILE, KEYSTORE_PASSWORD, EXPECTED_CERT_SHA256 (hex, colons allowed)
set -euo pipefail
in="${1:?usage: sign-apk.sh <in.apk> <out.apk>}"; out="${2:?usage: sign-apk.sh <in.apk> <out.apk>}"
for v in KEYSTORE_FILE KEYSTORE_PASSWORD EXPECTED_CERT_SHA256; do
  [[ -n "${!v:-}" ]] || { echo "::error::$v is empty. Has the owner run scripts/release/setup-release.sh?"; exit 1; }
done
tools="$(find "${ANDROID_HOME:?ANDROID_HOME is not set}/build-tools" -mindepth 1 -maxdepth 1 -type d ! -name '*-*' | sort -V | tail -1)"
"$tools/zipalign" -c -P 16 4 "$in" >/dev/null || { echo "::error::$in is not aligned (4 bytes, 16 KB pages for native libraries)"; exit 1; }
"$tools/apksigner" sign --ks "$KEYSTORE_FILE" --ks-type PKCS12 --ks-key-alias family-todo \
  --ks-pass env:KEYSTORE_PASSWORD --out "$out" "$in"
rm -f "$out.idsig"
"$tools/zipalign" -c -P 16 4 "$out" >/dev/null || { rm -f "$out"; echo "::error::signing broke the alignment"; exit 1; }
certs="$("$tools/apksigner" verify --print-certs "$out")"
found="$(sed -nE 's/.*certificate SHA-256 digest: ([0-9a-f]{64}).*/\1/p' <<<"$certs" | sort -u)"
want="$(tr -d ':[:space:]' <<<"$EXPECTED_CERT_SHA256" | tr 'A-F' 'a-f')"
[[ "$found" == "$want" ]] || { rm -f "$out"; echo "::error::signed with an unexpected certificate: ${found:-none}, expected $want"; exit 1; }
badging="$("$tools/aapt2" dump badging "$out")"
if grep -q '^application-debuggable' <<<"$badging"; then rm -f "$out"; echo "::error::the APK is debuggable"; exit 1; fi
grep -E '^(package|minSdkVersion|targetSdkVersion|native-code)' <<<"$badging"
echo "signed $out with certificate $found"
