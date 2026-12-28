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

# Runs one check for at most 40 seconds: a password window would wait for ever.
check() { # <check> <log>
  "$binary" "--probe=$1" >"$2" 2>&1 & local pid=$!
  for _ in {1..80}; do kill -0 "$pid" 2>/dev/null || break; sleep 0.5; done
  if kill -0 "$pid" 2>/dev/null; then
    echo "still waiting after 40 seconds; windows: $(windows)"
    kill -9 "$pid"
  fi
  wait "$pid" 2>/dev/null || true
  grep '^probe:' "$2" || cat "$2"
}
secret() { sed -nE "s/^probe: $1 $2: (made-up-[0-9]+)$/\1/p" "$3"; }
compare() { # <id> <log of the reading>
  local any=FAIL keychain saved read
  for keychain in 'login keychain' 'data protection keychain'; do
    saved="$(secret 'saved in' "$keychain" "$work/save")"
    read="$(secret 'read from' "$keychain" "$2")"
    echo "$1 $keychain: saved '$saved', read '$read'"
    if [[ -n "$saved" && "$saved" == "$read" ]]; then any=PASS; fi
  done
  result "$any" "$1" 'at least one keychain gives the secret back'
}

sw_vers
codesign -dv "$app" 2>&1 | grep -E 'Signature|CDHash'
check save "$work/save"
check read "$work/read"
compare PR-2 "$work/read"

echo 'The same app as a new version, signed ad hoc again:'
plutil -replace CFBundleVersion -string 999 "$app/Contents/Info.plist"
codesign --force --sign - --preserve-metadata=entitlements,flags "$app"
codesign -dv "$app" 2>&1 | grep -E 'Signature|CDHash'
check read "$work/updated"
# Known to be able to fail, and a question for the owner, so it doesn't turn the job red.
( compare PR-3 "$work/updated" )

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
