#!/usr/bin/env bash
# The single quality gate. CI runs exactly this; run it locally before /ship.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/validate-harness.sh
scripts/lint-factory.sh
[[ -n "${SKIP_GATES:-}" ]] || scripts/check-gates.sh "${GATES_BASE:-origin/main}"
[[ -n "${SKIP_MOCK_TESTS:-}" ]] || scripts/test-mock-data.sh --base "${GATES_BASE:-origin/main}"
if [[ ! -f package.json ]]; then
  echo "No app yet (package.json missing): skipping lint/test/build."
  exit 0
fi
has() { node -e "process.exit(require('./package.json').scripts?.['$1'] ? 0 : 1)"; }
for s in lint typecheck test build; do
  if has "$s"; then echo "==> npm run $s"; npm run --silent "$s"; else echo "==> (no '$s' script, skipped)"; fi
done
