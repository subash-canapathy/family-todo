---
name: review-local
description: Review the current branch's diff against main before opening a PR - correctness, tests, project rules. Use before /ship or when asked to self-review.
---
# /review-local

Use the `reviewer` subagent on `git diff main...HEAD`. Report findings grouped as
**Must fix**, **Should fix** and **Nits**, each with file:line. Then fix the Must-fix items,
re-run `scripts/check.sh`, and summarise what changed.
