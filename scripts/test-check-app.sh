#!/usr/bin/env bash
# Tests that scripts/check-app.sh fails when any step fails, with stand-ins for flutter and dart.
# Run by scripts/validate-harness.sh.
set -uo pipefail
cd "$(dirname "$0")/.."
root="$PWD"; fail=0
unset SKIP_APP # set by people who skip the app checks; the cases below set it themselves
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/repo/packages/engine" "$tmp/repo/scripts" "$tmp/bin" && cd "$tmp/repo" || exit 1
cp -r "$root/scripts/check-app.sh" "$root/scripts/check-flutter.sh" "$root/scripts/release" scripts/
printf 'environment:\n  flutter: 3.50.4\n' > pubspec.yaml
cat > "$tmp/bin/flutter" <<'SH'
#!/usr/bin/env bash
call="$(basename "$0") $*"
[[ "$1" == --version ]] && { echo "{ \"frameworkVersion\": \"${FAKE_VERSION:-3.50.4}\" }"; exit 0; }
[[ -z "${BREAK:-}" || "$call" != "$BREAK"* ]]
SH
chmod +x "$tmp/bin/flutter"; cp "$tmp/bin/flutter" "$tmp/bin/dart"
export PATH="$tmp/bin:$PATH"
# check <pass|fail> <what the case is> [text the output must hold]
check() {
  local out got=pass
  out="$(scripts/check-app.sh 2>&1)" || got=fail
  [[ "$got" == "$1" && "$out" == *"${3:-}"* ]] || { echo "FAIL (want $1, got $got): $2"; echo "$out" | tail -5; fail=1; }
}
check pass "everything passes" "app OK"
for step in "flutter pub get" "dart format" "flutter analyze" "flutter test" "dart test" "flutter build"; do
  BREAK="$step" check fail "$step fails" "==> $step"
done
FAKE_VERSION=3.49.0 check fail "another Flutter version" "Flutter 3.50.4 is needed, found 3.49.0"
printf '#!/bin/sh\nexit 127\n' > "$tmp/bin/flutter"
check fail "no Flutter" "Flutter 3.50.4 is needed, found none"
SKIP_APP=1 check pass "app checks skipped on request" "NOT checked"
[[ $fail -eq 0 ]] && echo "app checks OK"
exit $fail
