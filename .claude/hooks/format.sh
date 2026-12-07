#!/usr/bin/env bash
# Formats the file Claude just edited, if a formatter is configured. Never blocks.
input="$(cat)"
file="$(printf '%s' "$input" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("tool_input",{}).get("file_path",""))' 2>/dev/null)"
[[ -z "$file" || ! -f "$file" ]] && exit 0
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
if [[ -f package.json ]] && [[ -x node_modules/.bin/prettier ]]; then
  node_modules/.bin/prettier --write --log-level warn "$file" >/dev/null 2>&1 || true
fi
exit 0
