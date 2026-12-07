#!/usr/bin/env bash
# Formats the file Claude just edited, if a formatter is configured. Never blocks.
# Uses node (needed for prettier anyway) to read the hook input, so it works on Windows without python3.
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
[[ -f package.json && -f node_modules/prettier/bin/prettier.cjs ]] || exit 0
file="$(node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{try{console.log((JSON.parse(s).tool_input||{}).file_path||"")}catch{}})' 2>/dev/null)"
file="${file//$'\r'/}"
[[ -n "$file" && -f "$file" ]] || exit 0
node node_modules/prettier/bin/prettier.cjs --write --log-level warn "$file" >/dev/null 2>&1 || true
exit 0
