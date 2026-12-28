#!/usr/bin/env bash
# The single quality gate. CI runs exactly this; run it locally before /ship.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/validate-harness.sh
scripts/lint-factory.sh
[[ -n "${SKIP_GATES:-}" ]] || scripts/check-gates.sh "${GATES_BASE:-origin/main}"
if [[ -n "${SKIP_APP:-}" ]]; then echo "SKIP_APP is set: the app was NOT checked."; exit 0; fi
scripts/check-app.sh
