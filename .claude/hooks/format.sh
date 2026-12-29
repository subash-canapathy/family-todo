#!/usr/bin/env bash
# Formats the Dart file Claude just edited. Never blocks: scripts/check.sh is what fails on bad formatting.
# Kotlin has no formatter here: Flutter doesn't bring one, and there is very little of it.
# Uses node to read the hook input, so it works on Windows without python3.
cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
file="$(node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{try{console.log((JSON.parse(s).tool_input||{}).file_path||"")}catch{}})' 2>/dev/null)"
file="${file//$'\r'/}"
[[ "$file" == *.dart && -f "$file" ]] || exit 0
command -v dart >/dev/null && dart format "$file" >/dev/null 2>&1
exit 0
