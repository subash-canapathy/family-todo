---
name: fix
description: Fix a bug from a GitHub issue - reproduce with a failing test first, then fix. Use when asked to fix a bug or issue.
argument-hint: <issue-number>
---
# /fix $ARGUMENTS

0. Read `docs/gates.md`. Bugs in harness/docs files can be fixed at any stage; app bugs need the `implementation` gate approved.
1. Read the issue: `gh api repos/{owner}/{repo}/issues/$ARGUMENTS --jq '.title, .body'` and `gh api repos/{owner}/{repo}/issues/$ARGUMENTS/comments --jq '.[].body'` (use `gh api`; gh porcelain commands fail in cloud sessions). Restate the bug, expected vs actual behaviour.
2. **Branch.** If you are on a pinned `claude/*` branch (cloud sessions), stay on it. If you are on any other non-main branch, ask the user whether it belongs to this issue before reusing it. Otherwise, from an up-to-date `main`: `git switch main && git pull --ff-only && git switch -c fix/$ARGUMENTS-<short-slug>`.
3. **Reproduce first:** write a test that fails because of the bug. Run it and confirm it fails for the right reason.
4. Find the root cause (not just the symptom) and fix it with the smallest sensible change.
5. Run `scripts/check.sh` until green. For app bugs, ask the `eval-expert` subagent to add an eval for the scenario to `docs/evals/` if none covered it, and to confirm the fix from the customer's side. Then `/review-local`.
6. Tell the user it is ready for `/ship`.
