# Sourced by bash scripts. Sets PY to a Python 3 command that actually runs (an array, since the
# Windows launcher is `py -3`). On Windows, `python3`/`python` can be Microsoft Store stubs that do nothing.
PY=()
for _c in "python3" "python" "py -3"; do
  # shellcheck disable=SC2086
  if $_c -c 'import sys; sys.exit(sys.version_info < (3, 8))' >/dev/null 2>&1; then read -ra PY <<<"$_c"; break; fi
done
unset _c
if [[ ${#PY[@]} -eq 0 ]]; then
  echo "error: Python 3.8+ not found (tried python3, python, py -3). Install it from python.org or winget, then rerun." >&2
  exit 1
fi
