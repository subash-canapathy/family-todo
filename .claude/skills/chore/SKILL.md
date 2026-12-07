---
name: chore
description: Work a harness, CI, tooling or repo-maintenance issue (label `harness`) through the factory flow. Allowed at every gate. Use for changes to .claude/, .github/, scripts/, CLAUDE.md or PLAN.md Part A.
argument-hint: <issue-number>
---
# /chore $ARGUMENTS

1. Read the issue: `gh api repos/{owner}/{repo}/issues/$ARGUMENTS --jq '.title, .body'` and `gh api repos/{owner}/{repo}/issues/$ARGUMENTS/comments --jq '.[].body'` (use `gh api`; gh porcelain commands fail in cloud sessions). Confirm it is harness or repo-maintenance work. Product, architecture or design work belongs to `/gate-work`; app code to `/feature` or `/fix`.
2. **Branch.** If you are on a pinned `claude/*` branch (cloud sessions), stay on it. If you are on any other non-main branch, ask the user whether it belongs to this issue before reusing it. Otherwise, from an up-to-date `main`: `git switch main && git pull --ff-only && git switch -c chore/$ARGUMENTS-<short-slug>`.
3. **Reproduce or specify first.** For a harness bug, add a check that fails without the fix (for example in `scripts/validate-harness.sh`, `scripts/lint-factory.sh` or a hook smoke test) and run it. For new harness behaviour, add a check that proves it.
4. Make the smallest change that meets the acceptance criteria. Keep `CLAUDE.md`, `PLAN.md` Part A and the skills consistent with each other.
5. Run `scripts/check.sh` until it passes, then `/review-local` and `/ship`.
