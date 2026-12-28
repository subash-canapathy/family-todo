---
name: feature
description: Build a feature from a GitHub issue end to end - branch, plan, implement, test, self-review. Use when asked to implement an issue or a new feature.
argument-hint: <issue-number>
---
# /feature $ARGUMENTS

Build the feature described in GitHub issue #$ARGUMENTS, following CLAUDE.md.

0. **Check the gate.** Read `docs/gates.md`. If the `implementation` gate is not `approved`, stop: tell the user which gate is current and suggest `/gate-work` instead.
1. **Read the spec.** Read the issue: `gh api repos/{owner}/{repo}/issues/$ARGUMENTS --jq '.title, .body'` and `gh api repos/{owner}/{repo}/issues/$ARGUMENTS/comments --jq '.[].body'` (use `gh api`; gh porcelain commands fail in cloud sessions). If acceptance criteria are missing or ambiguous, stop and ask the user before writing code.
2. **Branch.** If you are on a pinned `claude/*` branch (cloud sessions), stay on it. If you are on any other non-main branch, ask the user whether it belongs to this issue before reusing it. Otherwise, from an up-to-date `main`: `git switch main && git pull --ff-only && git switch -c feat/$ARGUMENTS-<short-slug>`.
3. **Evals first.** Use the `eval-expert` subagent to write or update the eval spec in `docs/evals/` for this issue's acceptance criteria. If the change touches storage, sync, auth/OAuth scopes, sharing, notifications or platform packaging, consult the `architect` subagent and follow the accepted ADRs.
4. **Plan.** Use the `planner` subagent to produce a short plan (files to touch, data model changes, tests to add, risks). Show the plan to the user and wait for a go-ahead unless they already said to proceed.
5. **Implement** in small steps. Respect the hard rules in CLAUDE.md and the accepted ADRs in `docs/decisions/`. If you hit an unresolved product detail (PLAN.md Part B section 9), stop and ask rather than inventing behaviour.
6. **Test.** Use the `test-writer` subagent to add or update tests for every acceptance criterion. Run `scripts/check.sh` until it passes. Automate every eval that can be automated. Turn the scenarios this issue builds to `active` in `docs/evals/mock-data/scenarios/` and give each a test (see the README there); add scenarios for behaviour none covers.
7. **Customer-hat acceptance.** Use the `eval-expert` subagent to run the evals for this feature and give its customer-view verdict. Fix failures before shipping; list anything not run, with the reason, in the PR.
8. **Self-review.** Run `/review-local` and fix what it finds.
9. Tell the user the feature is ready and suggest `/ship`.
