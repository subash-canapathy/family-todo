#!/usr/bin/env bash
# Enforces docs/gates.md: gate order, owner-only approvals, and which paths may change at each stage.
# Usage: scripts/check-gates.sh [base-ref]   (CI passes the PR base; locally defaults to origin/main)
set -euo pipefail
cd "$(dirname "$0")/.."
base="${1:-origin/main}"
source scripts/lib/python.sh
"${PY[@]}" - "$base" <<'PY'
import os, re, subprocess, sys
base = sys.argv[1]
ORDER = ["functionality", "architecture", "design", "implementation"]

def gates(text):
    m = re.search(r"<!-- gates:begin.*?-->(.*?)<!-- gates:end -->", text, re.S)
    if not m: sys.exit("docs/gates.md: gates table markers missing")
    out = {}
    for row in m.group(1).splitlines():
        cells = [c.strip() for c in row.strip().strip("|").split("|")]
        if cells and cells[0] in ORDER: out[cells[0]] = cells[1]
    missing = [g for g in ORDER if g not in out]
    if missing: sys.exit(f"docs/gates.md: missing gates {missing}")
    return out

errors = []
cur = gates(open("docs/gates.md").read())

# 1. Order: a gate can only be past not-started if every earlier gate is approved.
for i, g in enumerate(ORDER):
    if cur[g] != "not-started":
        for prev in ORDER[:i]:
            if cur[prev] != "approved":
                errors.append(f"gate '{g}' is '{cur[g]}' but earlier gate '{prev}' is '{cur[prev]}'")

# 2. Changed files vs base (skip when base is unavailable, e.g. first push).
try:
    changed = subprocess.check_output(["git", "diff", "--name-only", f"{base}...HEAD"], text=True).split()
    try:
        old = gates(subprocess.check_output(["git", "show", f"{base}:docs/gates.md"], text=True, stderr=subprocess.DEVNULL))
    except subprocess.CalledProcessError:
        old = {g: "not-started" for g in ORDER}
except subprocess.CalledProcessError:
    print(f"(base {base} not found; skipping diff checks)"); changed, old = [], cur

# 3. Only the owner may flip a gate to approved.
author, owner = os.environ.get("PR_AUTHOR"), os.environ.get("REPO_OWNER")
newly = [g for g in ORDER if cur[g] == "approved" and old.get(g) != "approved"]
if newly and author and owner and author != owner:
    errors.append(f"only the owner ({owner}) can approve gates; PR by {author} approves {newly}")

# 4. Path rules for the current stage (first gate not yet approved).
stage = next((g for g in ORDER if cur[g] != "approved"), None)
always = ("PLAN.md", "docs/gates.md", "docs/decisions/", "docs/evals/", ".claude/", ".github/",
          "scripts/", "CLAUDE.md", "README.md", ".gitignore", ".gitattributes", ".nvmrc", "CONTRIBUTING.md", "LICENSE", "spikes/README.md", "workledger-reports/")
extra = {"functionality": (), "architecture": ("docs/architecture/", "spikes/"),
         "design": ("docs/architecture/", "spikes/", "docs/design/"),
         "implementation": ("docs/architecture/", "spikes/", "docs/design/", "design/")}
if stage is not None:
    allowed = always + extra.get(stage, ())
    bad = [f for f in changed if not f.startswith(allowed)]
    if bad:
        errors.append(f"current stage is '{stage}'; these paths need a later gate: " + ", ".join(bad[:20]))

print("gates:", ", ".join(f"{g}={cur[g]}" for g in ORDER), "| stage:", stage or "implementation (approved)")
if errors:
    print("\n".join("ERROR: " + e for e in errors)); sys.exit(1)
print("gates OK")
PY
