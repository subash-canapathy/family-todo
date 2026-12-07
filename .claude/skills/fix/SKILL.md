---
name: fix
description: Fix a bug from a GitHub issue - reproduce with a failing test first, then fix. Use when asked to fix a bug or issue.
argument-hint: <issue-number>
---
# /fix $ARGUMENTS

0. Read `docs/gates.md`. Bugs in harness/docs files can be fixed at any stage; app bugs need the `implementation` gate approved.
1. `gh issue view $ARGUMENTS --comments`. Restate the bug, expected vs actual behaviour.
2. Branch from up-to-date `main`: `fix/$ARGUMENTS-<short-slug>`.
3. **Reproduce first:** write a test that fails because of the bug. Run it and confirm it fails for the right reason.
4. Find the root cause (not just the symptom) and fix it with the smallest sensible change.
5. Run `scripts/check.sh` until green, then `/review-local`.
6. Tell the user it is ready for `/ship`.
