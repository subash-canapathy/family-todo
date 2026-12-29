#!/usr/bin/env bash
# The app's checks: packages, format, analysis, tests and a build for this computer. Stops at the first failure.
# Run by scripts/check.sh. CI builds all three systems in .github/workflows/package.yml.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -n "${SKIP_APP:-}" ]]; then echo "SKIP_APP is set: the app was NOT checked."; exit 0; fi
if ! scripts/check-flutter.sh; then
  echo "For a change without app files you can run SKIP_APP=1 scripts/check.sh; CI still checks the app." >&2
  exit 1
fi
step() { echo "==> $*"; "$@"; }
step flutter pub get --enforce-lockfile
step dart format --output=none --set-exit-if-changed lib test packages
step flutter analyze
step flutter test
for package in packages/*/; do (cd "$package" && step dart test) || exit 1; done # macOS has bash 3.2, where set -e misses a failed ( )
case "$(uname -s)" in
  Darwin) step flutter build macos --debug ;;
  MINGW*|MSYS*|CYGWIN*) step flutter build windows --debug ;;
  *)
    if [[ -n "${ANDROID_HOME:-}" ]]; then step flutter build apk --debug
    else
      echo "(no Android SDK, ANDROID_HOME is not set: compiling the app without packaging it)"
      # For this computer: building SQLite into the default, Android, needs the Android SDK.
      case "$(uname -m)" in aarch64|arm64) cpu=arm64 ;; *) cpu=x64 ;; esac
      step flutter build bundle --target-platform="linux-$cpu"
    fi ;;
esac
echo "app OK"
