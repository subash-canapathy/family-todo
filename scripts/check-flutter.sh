#!/usr/bin/env bash
# Checks that Flutter is installed in the exact version pubspec.yaml names. Used by check-app.sh and the init scripts.
set -uo pipefail
cd "$(dirname "$0")/.."
want="$(scripts/release/install-flutter.sh --print-version)" || exit 1
have="$(flutter --version --machine 2>/dev/null | sed -nE 's/.*"frameworkVersion": *"([^"]+)".*/\1/p')" || true
[[ "$have" == "$want" ]] && { echo "Flutter $want"; exit 0; }
echo "Flutter $want is needed, found ${have:-none}: https://docs.flutter.dev/install/archive" >&2
exit 1
