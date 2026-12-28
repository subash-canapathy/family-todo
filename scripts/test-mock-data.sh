#!/usr/bin/env bash
# Checks the made-up sample data and, once the app exists, runs its tests on it (docs/evals/mock-data/README.md).
# Usage: scripts/test-mock-data.sh [--release] [--base <ref>]   (--release also fails while scenarios are still planned)
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib/python.sh
PYTHONUTF8=1 exec "${PY[@]}" scripts/lib/mock_data.py "$@"
