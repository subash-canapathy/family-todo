#!/usr/bin/env bash
# CI only: installs Flutter from its official repository and puts it on PATH for later steps.
# The version is the exact one in pubspec.yaml (environment: flutter:). REHEARSAL_VERSION is used
# only while there is no app.
# Usage: install-flutter.sh [--print-version]
set -euo pipefail
cd "$(dirname "$0")/../.."
REHEARSAL_VERSION=3.50.4
if [[ -f pubspec.yaml ]]; then
  version="$(tr -d '\r' < pubspec.yaml | sed -nE "/^environment:/,/^[^[:space:]#]/s/^[[:space:]]+flutter:[[:space:]]*[\"']?([0-9]+\.[0-9]+\.[0-9]+)[\"']?[[:space:]]*(#.*)?$/\1/p" | head -1)"
  [[ -n "$version" ]] || { echo "pubspec.yaml must pin one exact version, for example 'flutter: $REHEARSAL_VERSION' under environment:" >&2; exit 1; }
else
  version="$REHEARSAL_VERSION"
fi
[[ "${1:-}" == "--print-version" ]] && { echo "$version"; exit 0; }
dir="${RUNNER_TEMP:?run this in GitHub Actions}/flutter"
git clone --quiet --depth 1 --branch "$version" https://github.com/flutter/flutter.git "$dir"
if [[ "${RUNNER_OS:-}" == "Windows" ]]; then cygpath -w "$dir/bin" >> "$GITHUB_PATH"; else echo "$dir/bin" >> "$GITHUB_PATH"; fi
"$dir/bin/flutter" --disable-analytics >/dev/null
"$dir/bin/flutter" --version
