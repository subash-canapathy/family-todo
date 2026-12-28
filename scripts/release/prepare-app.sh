#!/usr/bin/env bash
# CI only: decides what gets packaged and writes app_dir=<path> to GITHUB_OUTPUT.
# The app at the repo root once pubspec.yaml exists. Before that, a throwaway `flutter create` app
# made on the runner (never committed), so the packaging steps are tested before the app exists.
# Usage: prepare-app.sh <allow-sample: true|false>
set -euo pipefail
cd "$(dirname "$0")/../.."
if [[ -f pubspec.yaml ]]; then
  app_dir=.
elif [[ "${1:-false}" == "true" ]]; then
  app_dir="${RUNNER_TEMP//\\//}/sample/family_todo"
  mkdir -p "$(dirname "$app_dir")"
  flutter create --platforms=android,windows --org dev.sample --project-name family_todo "$app_dir"
  echo "::notice::No app in the repo yet: packaging a throwaway sample app."
else
  echo "::error::There is no app to release: pubspec.yaml is missing at the repo root."; exit 1
fi
echo "app_dir=$app_dir" >> "$GITHUB_OUTPUT"
