"""Checks the sample data in docs/evals/mock-data and gates on the app's tests. Run by scripts/test-mock-data.sh.

The expected dates, views and reminder times are worked out a second time here, so a slip in the
data is caught before the app is built against it. This is a check on the data, not app code.
"""
import argparse, calendar, json, os, re, shutil, subprocess, sys, unicodedata
from datetime import date, datetime, timedelta, timezone

DATA = "docs/evals/mock-data"
AREAS = ["repeats", "views", "reminders", "copies", "sync"]
STATUSES = ("planned", "active", "retired")
DAYS = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
errors = []


def err(msg):
    errors.append(msg)


# ---------- repeat rules (ADR 0005) ----------
def matches(rule, day):
    start = date.fromisoformat(rule["effective"])
    n = rule["interval"]
    if day < start:
        return False
    if rule["unit"] == "day":
        return (day - start).days % n == 0
    if rule["unit"] == "week":
        monday = lambda x: x - timedelta(days=x.weekday())
        return DAYS[day.weekday()] in rule["weekdays"] and (monday(day) - monday(start)).days // 7 % n == 0
    months = (day.year - start.year) * 12 + day.month - start.month
    n = n * 12 if rule["unit"] == "year" else n
    return months % n == 0 and day.day == min(start.day, calendar.monthrange(day.year, day.month)[1])


def next_date(rule, completions):
    last = max(c["ruleDate"] for c in completions)
    done = min(c["completedOn"] for c in completions if c["ruleDate"] == last)
    day = max(date.fromisoformat(last) + timedelta(days=1), date.fromisoformat(done), date.fromisoformat(rule["effective"]))
    while not matches(rule, day):
        day += timedelta(days=1)
    return day.isoformat()


# ---------- views, search and sort (docs/design) ----------
def plain(text):
    return "".join(c for c in unicodedata.normalize("NFD", text.casefold()) if not unicodedata.combining(c))


def view(home, sc):
    today, me, name = sc["today"], sc["person"], sc["view"]
    lists = [l for l in home["lists"] if me in [l["owner"]] + l["members"] and "deleted" not in l]
    tasks = [(l, t) for l in lists for t in l["tasks"] if "deleted" not in t]
    open_ = [t for _, t in tasks if "completed" not in t]
    done = [t for _, t in tasks if "completed" in t]
    mine = next(p for p in home["personal"] if p["person"] == me)["myDay"]
    ids = lambda ts: [t["id"] for t in ts]
    if name == "myDay":
        picks = {p["task"] for p in mine["picks"] if p["on"] == today}
        hidden = {p["task"] for p in mine["hidden"] if p["on"] == today}
        due = {t["id"] for t in open_ if t.get("due") == today} if sc.get("showDueToday", True) else set()
        return {"open": [i for i in ids(open_) if i in (picks | due) - hidden]}, False
    if name == "leftFromYesterday":
        before = (date.fromisoformat(today) - timedelta(days=1)).isoformat()
        return {"open": [i for i in ids(open_) if i in {p["task"] for p in mine["picks"] if p["on"] == before}]}, False
    if name == "important":
        return {"open": ids(sorted((t for t in open_ if t.get("important")), key=lambda t: t["starredAt"], reverse=True))}, True
    if name == "planned":
        now = date.fromisoformat(today)
        end = now + timedelta(days=(DAYS.index(sc["weekStart"]) - now.weekday() - 1) % 7)
        groups = {}
        for t in open_:
            if "due" in t:
                d = date.fromisoformat(t["due"])
                key = ("overdue" if d < now else "today" if d == now else "tomorrow" if d == now + timedelta(days=1)
                       else "thisWeek" if d <= end else "nextWeek" if d <= end + timedelta(days=7) else "later")
                groups.setdefault(key, []).append(t["id"])
        return {"groups": groups}, False
    if name == "all":
        return {"open": ids(open_)}, False
    if name == "completed":
        return {"completed": ids(sorted(done, key=lambda t: t["completed"]["at"], reverse=True))}, True
    if name == "assignedToMe":
        since = (date.fromisoformat(today) - timedelta(days=30)).isoformat()
        return {"open": ids(t for t in open_ if t.get("assignee") == me),
                "completed": ids(t for t in done if t.get("assignee") == me and t["completed"]["on"] >= since)}, False
    if name == "search":
        def hit(l, t):
            text = [l["name"], t["title"], t.get("note", "")] + [s["title"] for s in t.get("steps", [])]
            words = re.findall(r"#?\w+", plain(" ".join(text)))
            return all(any(w.startswith(q) or w.lstrip("#").startswith(q) for w in words) for q in plain(sc["query"]).split())
        found = ids(t for l, t in tasks if hit(l, t))
        return {"open": [i for i in found if i in ids(open_)], "completed": [i for i in found if i in ids(done)]}, False
    if name == "sort":
        rows = [t for l, t in tasks if l["id"] == sc["list"] and "completed" not in t]
        key = {"due": lambda t: t.get("due", "9999"), "important": lambda t: not t.get("important"),
               "title": lambda t: plain(t["title"])}[sc["sortBy"]]
        return {"open": ids(sorted(rows, key=key))}, True
    raise KeyError(name)


def same(want, got, ordered):
    norm = (lambda x: x) if ordered else (lambda x: sorted(x) if isinstance(x, list) else {k: sorted(v) for k, v in x.items()})
    return all(norm(want.get(k, type(got[k])())) == norm(got[k]) for k in got) and set(want) <= set(got)


# ---------- reminders (Amendment 5b) ----------
def fires_at(local, zone):
    from zoneinfo import ZoneInfo
    tz, wall = ZoneInfo(zone), datetime.fromisoformat(local)
    # First instant at which the local clock shows the wanted time or later, on or after it.
    guess = wall.replace(tzinfo=timezone.utc) - timedelta(hours=15)
    while guess.astimezone(tz).replace(tzinfo=None) < wall:
        guess += timedelta(minutes=1)
    return guess.strftime("%Y-%m-%dT%H:%M:%SZ")


# ---------- the data itself ----------
def load(path):
    with open(path, encoding="utf-8") as f:
        text = f.read()
    for m in re.findall(r"[\w.+-]+@([\w-]+(?:\.[\w-]+)+)", text):
        if not re.search(r"(^|\.)(example\.(com|org|net)|example|test|invalid)$", m):
            err(f"{path}: address at '{m}'. Use example.com, example.org or example.net only")
    return json.loads(text)


def check_household(home):
    people = {p["id"]: p for p in home["people"]}
    for p in home["people"]:
        if "@" not in p["email"]:
            err(f"person {p['id']}: email missing")
    seen, tasks = set(), {}
    for l in home["lists"]:
        for x in [l["id"]] + [t["id"] for t in l["tasks"]]:
            if x in seen:
                err(f"id used twice: {x}")
            seen.add(x)
        who = [l["owner"]] + l["members"]
        if any(w not in people for w in who):
            err(f"list {l['id']}: unknown person")
            continue
        if len({people[w]["provider"] for w in who}) > 1:
            err(f"list {l['id']}: shared across providers (Amendment 2 allows one provider per list)")
        cats = {c["id"] for c in l.get("categories", [])}
        for t in l["tasks"]:
            tasks[t["id"]] = (l, t)
            where = f"task {t['id']}"
            if "assignee" in t and (t["assignee"] not in who or not l["members"]):
                err(f"{where}: assigned to someone who isn't in the list")
            if set(t.get("categories", [])) - cats:
                err(f"{where}: unknown category")
            if bool(t.get("important")) != ("starredAt" in t):
                err(f"{where}: important and starredAt go together")
            if "repeat" in t and ("due" not in t or not matches(t["repeat"], date.fromisoformat(t["due"]))):
                err(f"{where}: due date doesn't fit its repeat rule")
    for p in home["personal"]:
        can_see = {i for i, (l, _) in tasks.items() if p["person"] in [l["owner"]] + l["members"]}
        used = [x["task"] for k in ("picks", "hidden") for x in p["myDay"][k]] + [r["task"] for r in p["reminders"]]
        for x in set(used) - can_see:
            err(f"personal data of {p['person']}: can't see task {x}")
    if {p["person"] for p in home["personal"]} != set(people):
        err("every person needs personal data, once")
    return tasks


def check_scenario(area, doc, sc, home, tasks):
    sid = sc["id"]
    if area == "repeats":
        got = next_date(sc["rule"], sc["completions"])
        for c in sc["completions"]:
            if not sc.get("completionsFromEarlierRule") and not matches(sc["rule"], date.fromisoformat(c["ruleDate"])):
                err(f"{sid}: {c['ruleDate']} doesn't fit the rule")
        if got != sc["expect"]["next"]:
            err(f"{sid}: expects {sc['expect']['next']}, the rules give {got}")
    elif area == "views":
        got, ordered = view(home, sc)
        if not same(sc["expect"], got, ordered):
            err(f"{sid}: expects {sc['expect']}, the rules give {got}")
    elif area == "reminders":
        at, zone = sc["at"], sc["zone"]
        try:
            got = fires_at(at, zone)
        except (ImportError, KeyError):  # Python 3.8, or Windows without the tzdata package
            if os.environ.get("CI"):
                raise
            print(f"(no time zone data on this machine; {sid} not recalculated)")
            return
        if got != sc["expect"]["firesAt"]:
            err(f"{sid}: expects {sc['expect']['firesAt']}, the rules give {got}")
    elif area == "copies":
        if sorted(sum(sc["expect"].values(), [])) != sorted(doc["fields"]):
            err(f"{sid}: every field must be kept, reopened or dropped, once")
    elif area == "sync":
        lists = {l["id"] for l in home["lists"]}
        devices = set(doc["devices"]) | {"all", "drive"}
        if not sc["steps"] or not sc["expect"]:
            err(f"{sid}: needs steps and expected results")
        if not sc["modes"] or set(sc["modes"]) - {"graph", "drive"}:
            err(f"{sid}: modes must be graph, drive or both")
        for x in sc["steps"] + sc["expect"]:
            if x.get("device", "all") not in devices:
                err(f"{sid}: unknown device {x['device']}")
            if "task" in x and x["task"] not in tasks:
                err(f"{sid}: unknown task {x['task']}")
            for l in [x.get("toList", sc["list"])] + x.get("lists", []):
                if l not in lists:
                    err(f"{sid}: unknown list {l}")
        for kind, used in (("do", sc["steps"]), ("check", sc["expect"])):
            for x in used:
                if x.get(kind) not in doc["vocabulary"][kind]:
                    err(f"{sid}: '{x.get(kind)}' isn't in the vocabulary")


def real_reason(text):
    adrs = {f[:4] for f in os.listdir("docs/decisions")}
    with open("PLAN.md", encoding="utf-8") as f:
        plan = f.read()
    return any(n in adrs for n in re.findall(r"ADR (\d{4})", text)) or any(
        f"**Amendment {n} (" in plan for n in re.findall(r"Amendment (\d+)", text))


def check_data():
    home = load(f"{DATA}/household.json")
    tasks = check_household(home)
    everything, covered = {}, set()
    for area in AREAS:
        doc = load(f"{DATA}/scenarios/{area}.json")
        for sc in doc["scenarios"]:
            sid = sc["id"]
            if sid in everything:
                err(f"scenario id used twice: {sid}")
            everything[sid] = sc
            if sc["status"] not in STATUSES:
                err(f"{sid}: status must be one of {', '.join(STATUSES)}")
            if sc["status"] == "retired" and not real_reason(sc.get("reason", "")):
                err(f"{sid}: retired needs a reason that names an existing ADR or amendment")
            check_scenario(area, doc, sc, home, tasks)
            if sc["status"] != "retired":
                covered |= {(r, m) for r in sc["requirements"] for m in sc.get("modes", [])}
    for r in range(1, 13):
        for m in ("graph", "drive"):
            if (r, m) not in covered:
                err(f"synchronization requirement {r} has no scenario on the '{m}' mock drive")
    return everything


def check_ratchet(now, base):
    """An active scenario may only be retired, never turned back to planned, deleted or cut down to one mode."""
    guarded = ("active", "retired")
    git = lambda *a: subprocess.run(["git", *a], capture_output=True, encoding="utf-8")
    if git("rev-parse", "--verify", "-q", base + "^{commit}").returncode:
        if os.environ.get("CI"):
            err(f"base {base} not found, so active scenarios can't be compared")
        else:
            print(f"(base {base} not found; not comparing active scenarios)")
        return
    for area in AREAS:
        old = git("show", f"{base}:{DATA}/scenarios/{area}.json")
        if old.returncode:
            continue  # the file is new
        for sc in json.loads(old.stdout)["scenarios"]:
            new = now.get(sc["id"], {"status": "deleted"})
            if sc["status"] not in guarded:
                continue
            if new["status"] not in guarded:
                err(f"{sc['id']} is {sc['status']} on {base} but {new['status']} here. Fix the behaviour, or retire it with a reason")
            elif new["status"] == "active" and set(sc.get("modes", [])) - set(new.get("modes", [])):
                err(f"{sc['id']} is {sc['status']} on {base} and lost a mode here")
            elif {**new, "status": ""} != {**sc, "status": ""}:
                print(f"REVIEW: {sc['id']} was {sc['status']} on {base} and its content changed")


# ---------- the app's tests ----------
def packages():
    files = subprocess.check_output(["git", "ls-files", "--cached", "--others", "--exclude-standard", "--", "pubspec.yaml", "*/pubspec.yaml"],
                                    encoding="utf-8").splitlines()
    return [os.path.dirname(f) or "." for f in files if not f.startswith("spikes/")]


def run_tests(folder):
    """Runs one package's tests. Returns {test name: passed}, where a skipped test hasn't passed."""
    with open(os.path.join(folder, "pubspec.yaml"), encoding="utf-8") as f:
        pubspec = f.read()
    flutter = re.search(r"sdk:\s*flutter", pubspec)
    tool = "flutter" if flutter else "dart"
    exe = shutil.which(tool)
    if not exe:
        err(f"{folder}: {tool} isn't installed, so the app's tests can't run")
        return {}
    print(f"==> {tool} test ({folder})", flush=True)
    # A package in the app's workspace shares its packages with the app, so only flutter can fetch them.
    getter = "flutter" if "resolution: workspace" in pubspec else "dart"
    if not flutter and subprocess.run([shutil.which(getter) or getter, "pub", "get"], cwd=folder, stdout=subprocess.DEVNULL).returncode:
        err(f"{folder}: {getter} pub get failed")
        return {}
    cmd = [exe, "test", "--machine"] if flutter else [exe, "test", "--reporter", "json"]
    proc = subprocess.Popen(cmd, cwd=folder, stdout=subprocess.PIPE, encoding="utf-8", errors="replace")
    names, results, finished = {}, {}, False
    for line in proc.stdout:
        try:
            e = json.loads(line)
        except ValueError:
            print(line, end="")
            continue
        if not isinstance(e, dict):
            continue
        if e.get("type") == "testStart":
            names[e["test"]["id"]] = e["test"]["name"]
        elif e.get("type") == "error":
            print(f"FAILED {names.get(e['testID'], '?')}\n{e['error']}\n{e.get('stackTrace', '')}")
        elif e.get("type") == "testDone" and not e.get("hidden"):
            name = names[e["testID"]]
            ok = e["result"] == "success" and not e.get("skipped")
            results[name] = results.get(name, True) and ok
        elif e.get("type") == "done":
            finished = e.get("success") is True
    if proc.wait() or not finished:
        err(f"{folder}: the app's tests failed")
    print(f"{len(results)} tests, {sum(results.values())} passed")
    return results


def check_tests(scenarios):
    folders = packages()
    if not folders:
        for sid, sc in scenarios.items():
            if sc["status"] == "active":
                err(f"{sid} is active, but there is no app with tests yet")
        print("No app yet (no pubspec.yaml): sample data checked, no app tests to run.")
        return
    if os.environ.get("SKIP_APP") and not os.environ.get("CI"):
        print("SKIP_APP is set: sample data checked, the app's tests were NOT run.")
        return
    claimed = {}
    for folder in folders:
        if not os.path.isdir(os.path.join(folder, "test")):
            err(f"{folder}: has no test folder")
            continue
        for name, ok in run_tests(folder).items():
            # Group names come first in a test's full name, so look for the tag anywhere in it.
            for tag in re.findall(r"\[([A-Z]+-\d+(?: (?:graph|drive))?)\]", name):
                claimed[tag] = claimed.get(tag, True) and ok
    wanted = {}
    for sid, sc in scenarios.items():
        for tag in [f"{sid} {m}" for m in sc["modes"]] if "modes" in sc else [sid]:
            wanted[tag] = sc["status"]
    for tag, status in wanted.items():
        if status == "active" and not claimed.get(tag):
            err(f"[{tag}] is active but " + ("its test failed or was skipped" if tag in claimed else "no test has it in its name"))
    for tag in claimed:
        if tag not in wanted:
            err(f"a test is named [{tag}], which isn't a scenario (sync scenarios need the mode, such as [SYNC-01 graph])")
        elif wanted[tag] == "planned" and claimed[tag]:
            print(f"[{tag}] passes but is still planned: turn it active in {DATA}/scenarios/")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--release", action="store_true", help="also fail while any scenario is still planned")
    p.add_argument("--base", default="origin/main")
    a = p.parse_args()
    scenarios = check_data()
    check_ratchet(scenarios, a.base)
    if not errors:
        check_tests(scenarios)
    count = {s: [i for i, sc in scenarios.items() if sc["status"] == s] for s in STATUSES}
    if a.release and count["planned"]:
        err("not ready for release, still planned: " + ", ".join(count["planned"]))
    print("scenarios: " + ", ".join(f"{len(v)} {k}" for k, v in count.items()))
    if errors:
        print("\n".join("ERROR: " + e for e in errors))
        sys.exit(1)
    print("mock data OK")


if __name__ == "__main__":
    main()
