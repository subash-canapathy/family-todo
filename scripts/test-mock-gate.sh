#!/usr/bin/env bash
# Tests scripts/test-mock-data.sh in a throwaway repo, with a stand-in for `flutter` that reports
# whatever results a case asks for. Run by scripts/validate-harness.sh.
set -uo pipefail
cd "$(dirname "$0")/.."
root="$PWD"; fail=0
source scripts/lib/python.sh
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/repo/docs/decisions" "$tmp/repo/docs/evals" "$tmp/bin" && cd "$tmp/repo"
git init -q . && git symbolic-ref HEAD refs/heads/main
git config user.name test && git config user.email test@example.com && git config commit.gpgsign false
cp -r "$root/scripts" scripts && cp -r "$root/docs/evals/mock-data" docs/evals/mock-data
cp "$root/PLAN.md" . && cp "$root"/docs/decisions/*.md docs/decisions/
data=docs/evals/mock-data
export PYTHONUTF8=1; unset SKIP_APP

# The stand-in prints $RESULTS: one "result|test name" per line, result = success, failure or skipped.
cat > "$tmp/bin/flutter" <<'SH'
#!/usr/bin/env bash
[[ "$1 $2" == "pub get" ]] && { touch "$SDK"; exit 0; }
i=0; ok=true
while IFS='|' read -r result name; do
  [[ -n "$name" ]] || continue
  i=$((i+1)); skipped=false
  [[ "$result" == skipped ]] && { skipped=true; result=success; }
  [[ "$result" == success ]] || ok=false
  echo "{\"type\":\"testStart\",\"test\":{\"id\":$i,\"name\":\"$name\"}}"
  echo "{\"type\":\"testDone\",\"testID\":$i,\"result\":\"$result\",\"hidden\":false,\"skipped\":$skipped}"
done <<<"$RESULTS"
[[ -n "${CRASH:-}" ]] && exit 0   # stops without a final "done"
echo "{\"type\":\"done\",\"success\":$ok}"
$ok
SH
# On a new computer `dart pub get` fails in the app's workspace until flutter has fetched its own packages.
printf '#!/usr/bin/env bash\n[[ "$1 $2" != "pub get" || -e "$SDK" ]] && exec "%s/bin/flutter" "$@"\nexit 1\n' "$tmp" > "$tmp/bin/dart"
chmod +x "$tmp/bin/flutter" "$tmp/bin/dart"; export PATH="$tmp/bin:$PATH" SDK="$tmp/sdk-packages"

# status <planned|active|retired> <scenario id> [more fields as JSON]
status() {
  "${PY[@]}" - "$data" "$@" <<'PYEOF'
import glob, json, sys
data, status, sid = sys.argv[1:4]
more = json.loads(sys.argv[4]) if len(sys.argv) > 4 else {}
for path in glob.glob(data + "/scenarios/*.json"):
    doc = json.load(open(path, encoding="utf-8"))
    for s in doc["scenarios"]:
        if s["id"] == sid: s.update(more, status=status)
    json.dump(doc, open(path, "w", encoding="utf-8"))
PYEOF
}
# check <pass|fail> <what the case is> [text the output must hold]
check() {
  local want="$1" out got=pass
  out="$(scripts/test-mock-data.sh --base main ${ARGS:-} 2>&1)" || got=fail
  [[ "$got" == "$want" && "$out" == *"${3:-}"* ]] || { echo "FAIL (want $want, got $got): $2"; echo "$out" | tail -5; fail=1; }
}
reset() { git checkout -q -f main && git clean -fdq; unset RESULTS CRASH ARGS; }
app() { printf 'name: app\ndependencies:\n  flutter:\n    sdk: flutter\n' > pubspec.yaml; mkdir -p test; touch test/a.dart; }

# Every scenario starts as planned here, whatever the real files say by now.
for f in "$data"/scenarios/*.json; do
  "${PY[@]}" -c 'import re,sys; p=sys.argv[1]; s=open(p,encoding="utf-8").read(); open(p,"w",encoding="utf-8").write(re.sub(r"\"status\": \"\w+\"", "\"status\": \"planned\"", s))' "$f"
done
git add -A && git commit -qm base

# 1. The data
check pass "sample data as committed" "No app yet"
ARGS=--release check fail "a release with planned scenarios" "not ready for release"
sed -i.bak 's/maya@example.com/maya@contoso.com/' $data/household.json; check fail "a real-looking address" "contoso.com"; reset
sed -i.bak 's/"next": "2027-04-30"/"next": "2027-05-01"/' $data/scenarios/repeats.json; check fail "a wrong repeat date" "REPEAT-11"; reset
sed -i.bak 's/"open": \["old-bike"\]/"open": ["old-bike", "milk"]/' $data/scenarios/views.json; check fail "a wrong view" "VIEW-05"; reset
sed -i.bak 's/2027-01-06T14:00:00Z/2027-01-06T15:00:00Z/' $data/scenarios/reminders.json
if "${PY[@]}" -c 'import zoneinfo; zoneinfo.ZoneInfo("Europe/London")' 2>/dev/null; then
  check fail "a wrong reminder time" "REMIND-01"
else echo "(no time zone data on this machine: reminder case skipped)"; fi
reset
sed -i.bak 's/"do": "addTask"/"do": "adTask"/' $data/scenarios/sync.json; check fail "an unknown step" "vocabulary"; reset
status retired SYNC-01; check fail "retired without a reason" "SYNC-01: retired needs a reason"; reset
status retired REPEAT-01 '{"reason": "ADR 9999"}'; check fail "retired for an ADR that doesn't exist" "needs a reason"; reset
status retired REPEAT-01 '{"reason": "ADR 0005"}'; check pass "retired with a reason"; reset
status planned SYNC-01 '{"expect": []}'; check fail "a sync scenario that expects nothing" "needs steps and expected"; reset

# 2. The app's tests. Windows can't run the stand-in, which is a bash script; the Linux CI job covers these cases.
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*)
  [[ $fail -eq 0 ]] && echo "mock-data gate OK (data cases only on Windows)"; exit $fail ;;
esac
status active REPEAT-01; check fail "active without an app" "no app with tests"; reset
app; rm -r test; check fail "an app without tests" "no test folder"; reset
app; RESULTS='success|starts' check pass "only planned scenarios"; reset
app; mkdir -p packages/engine/test; printf 'name: engine\nresolution: workspace\n' > packages/engine/pubspec.yaml
RESULTS='success|starts' check pass "a workspace package on a new computer"; reset
app; RESULTS='failure|starts' check fail "any failing test" "tests failed"; reset
app; RESULTS='failure|starts' CI='' SKIP_APP=1 check pass "app tests skipped on request, on a person's computer" "NOT run"
RESULTS='failure|starts' CI=1 SKIP_APP=1 check fail "app tests can't be skipped in CI" "tests failed"; reset
app; RESULTS='success|starts' CRASH=1 check fail "a test run that stops early" "tests failed"; reset
app; status active REPEAT-01
RESULTS='success|repeats [REPEAT-01] daily' check pass "active with a passing test"
RESULTS='success|starts' check fail "active without a test" "no test has it in its name"
RESULTS='skipped|[REPEAT-01] daily' check fail "active with a skipped test" "failed or was skipped"
RESULTS=$'success|[REPEAT-01] a\nskipped|[REPEAT-01] b' check fail "one of two tests skipped" "failed or was skipped"; reset
app; status active SYNC-01
RESULTS='success|[SYNC-01 graph] add' check fail "one mock drive missing" "[SYNC-01 drive] is active"
RESULTS=$'success|[SYNC-01 graph] add\nsuccess|[SYNC-01 drive] add' check pass "both mock drives"; reset
app; RESULTS='success|[REPEAT-99] typo' check fail "a test for an unknown scenario" "isn't a scenario"; reset

# 3. Active can't be undone
app; status active REPEAT-01; status active SYNC-01; status retired REPEAT-02 '{"reason": "ADR 0005"}'
git add -A; git commit -qm active
R=$'success|[REPEAT-01] a\nsuccess|[SYNC-01 graph] b\nsuccess|[SYNC-01 drive] c'
RESULTS="$R" check pass "active on main and still active"
status planned REPEAT-01; RESULTS="$R" check fail "active back to planned" "is active on main but planned"; reset
status planned REPEAT-02; RESULTS="$R" check fail "retired back to planned" "is retired on main but planned"; reset
status active SYNC-01 '{"modes": ["graph"]}'; RESULTS="$R" check fail "an active scenario that loses a mode" "lost a mode"; reset
status active REPEAT-01 '{"title": "New"}'; RESULTS="$R" check pass "changed content is pointed out" "REVIEW: REPEAT-01"; reset

[[ $fail -eq 0 ]] && echo "mock-data gate OK"
exit $fail
