#!/usr/bin/env bash
# CI only: runs the system checks of lib/probe on the ad-hoc signed Mac build
# (docs/evals/probe-free-builds.md, PR-2, PR-3 and PR-5). It goes away with lib/probe.
# Usage: macos.sh <Family ToDo.app>
set -euo pipefail
app="$1"
binary="$app/Contents/MacOS/Family ToDo"
work="$(mktemp -d)"
failed=0
result() { echo "$1 $2 $3"; if [[ "$1" == FAIL ]]; then failed=1; fi; }
windows() { osascript -e 'tell application "System Events" to get {name, name of windows} of (processes whose visible is true)' 2>&1 || true; }
password_window() { osascript -e 'tell application "System Events" to get value of static texts of windows of process "SecurityAgent"' 2>&1 || true; }

# Runs one check for at most 40 seconds: a password window would wait for ever.
check() { # <check> <log>
  "$binary" "--probe=$1" >"$2" 2>&1 & local pid=$!
  for _ in {1..80}; do kill -0 "$pid" 2>/dev/null || break; sleep 0.5; done
  if kill -0 "$pid" 2>/dev/null; then
    echo "still waiting after 40 seconds; windows: $(windows); password window: $(password_window)"
    kill -9 "$pid"
  fi
  wait "$pid" 2>/dev/null || true
  grep '^probe:' "$2" || cat "$2"
}
secret() { sed -nE "s/^probe: $1 $2: (made-up-[0-9]+)$/\1/p" "$3"; }
compare() { # <id> <log of the saving> <log of the reading>
  local any=FAIL keychain saved read
  for keychain in 'login keychain' 'data protection keychain'; do
    saved="$(secret 'saved in' "$keychain" "$2")"
    read="$(secret 'read from' "$keychain" "$3")"
    echo "$1 $keychain: saved '$saved', read '$read'"
    if [[ -n "$saved" && "$saved" == "$read" ]]; then any=PASS; fi
  done
  result "$any" "$1" 'at least one keychain gives the secret back'
}

sw_vers
codesign -dv "$app" 2>&1 | grep -E 'Signature|CDHash'
check save "$work/save"
check read "$work/read"
compare PR-2 "$work/save" "$work/read"

new_version() { # <build number> <signed by> [codesign options]
  plutil -replace CFBundleVersion -string "$1" "$app/Contents/Info.plist"
  codesign --force --sign "$2" "${@:3}" --preserve-metadata=entitlements "$app"
  codesign -d -r- -vv "$app" 2>&1 | grep -E 'Signature|Authority|designated' || true
}
echo 'The same app as a new version, signed ad hoc again:'
new_version 999 -
check read "$work/updated"
# Known to be able to fail, and a question for the owner, so it doesn't turn the job red.
( compare PR-3 "$work/save" "$work/updated" )

echo 'The same, with both versions signed by one free certificate that we made ourselves:'
# Would that spare people the password window after an update? A trial, so it can't fail the job.
own_certificate() (
  set -e
  [[ -n "${GITHUB_ACTIONS:-}" ]] || { echo 'skipped: this changes the keychains, so it runs on GitHub only'; exit 0; }
  name='Family ToDo probe' password="$(uuidgen)" keychain="$work/probe.keychain-db"
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 2 -keyout "$work/key.pem" -out "$work/cert.pem" -config /dev/stdin 2>/dev/null <<EOF
[req]
distinguished_name = subject
x509_extensions = usage
prompt = no
[subject]
CN = $name
[usage]
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF
  /usr/bin/openssl pkcs12 -export -inkey "$work/key.pem" -in "$work/cert.pem" -out "$work/cert.p12" -passout "pass:$password"
  security create-keychain -p "$password" "$keychain"
  security unlock-keychain -p "$password" "$keychain"
  security import "$work/cert.p12" -k "$keychain" -P "$password" -T /usr/bin/codesign
  security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" >/dev/null
  security list-keychains -d user -s "$keychain" login.keychain-db
  security delete-generic-password -a 'probe login keychain' >/dev/null
  new_version 1000 "$name" --keychain "$keychain"
  check save "$work/save-own"
  new_version 1001 "$name" --keychain "$keychain"
  check read "$work/updated-own"
  compare 'PR-3 (own certificate)' "$work/save-own" "$work/updated-own"
)
own_certificate || echo 'the trial with our own certificate did not run to the end'

echo 'Notification with the window closed:'
open -n --stdout "$work/notify" --stderr "$work/notify-errors" "$app" --args --probe=notify
for _ in {1..60}; do grep -q 'close the window now' "$work/notify" 2>/dev/null && break; sleep 0.5; done
sleep 3
osascript -e 'tell application "System Events" to tell process "Family ToDo" to click button 1 of window 1' || echo 'could not press the close button'
sleep 4
if pgrep -f "$binary" >/dev/null; then
  echo "permission prompt: $(osascript -e 'tell application "System Events" to tell process "NotificationCenter" to get entire contents of windows' 2>&1 || true)"
  echo "windows of the app: $(osascript -e 'tell application "System Events" to count windows of process "Family ToDo"' 2>&1 || true)"
fi
for _ in {1..80}; do pgrep -f "$binary" >/dev/null || break; sleep 0.5; done
pkill -f "$binary" || true
cat "$work/notify" "$work/notify-errors"
if grep -Eq 'due, [0-9]{1,4} ms late, window closed: true' "$work/notify"; then
  result PASS PR-5 'the app ran on without a window until the notification was due'
else
  result FAIL PR-5 'the app ran on without a window until the notification was due'
fi
# macOS also lists a notification that nobody allowed, so the list counts only together with the permission.
if grep -q 'allowed: true, in Notification Center: 1' "$work/notify"; then
  result PASS PR-5 'macOS lists the notification as delivered'
elif grep -q 'allowed: true, in' "$work/notify"; then
  result FAIL PR-5 'macOS allowed the notification but does not list it'
elif grep -Eq 'permission failed|permission asked, allowed: false|notification failed' "$work/notify"; then
  echo 'REFUSED PR-5 delivery: see the answer of macOS above' # an answer for RM10, not a fault of the script
else
  echo 'NOT RUN PR-5 delivery: nobody answered the permission prompt'
fi
exit "$failed"
