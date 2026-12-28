#!/usr/bin/env bash
# The single quality gate. CI runs exactly this; run it locally before /ship.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/validate-harness.sh
scripts/lint-factory.sh
[[ -n "${SKIP_MOCK_TESTS:-}" ]] || scripts/test-mock-data.sh --base "${GATES_BASE:-origin/main}"
[[ -n "${SKIP_GATES:-}" ]] || scripts/check-gates.sh "${GATES_BASE:-origin/main}"
scripts/check-app.sh
