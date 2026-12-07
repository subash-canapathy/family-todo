---
name: feature
description: Build a feature from a GitHub issue end to end - branch, plan, implement, test, self-review. Use when asked to implement an issue or a new feature.
argument-hint: <issue-number>
---
# /feature $ARGUMENTS

Build the feature described in GitHub issue #$ARGUMENTS, following CLAUDE.md.

0. **Check the gate.** Read `docs/gates.md`. If the `implementation` gate is not `approved`, stop: tell the user which gate is current and suggest `/gate-work` instead.
1. **Read the spec.** `gh issue view $ARGUMENTS --comments`. If acceptance criteria are missing or ambiguous, stop and ask the user before writing code.
2. **Branch.** From an up-to-date `main`: `git switch main && git pull --ff-only && git switch -c feat/$ARGUMENTS-<short-slug>`.
3. **Plan.** Use the `planner` subagent to produce a short plan (files to touch, data model changes, tests to add, risks). Show the plan to the user and wait for a go-ahead unless they already said to proceed.
4. **Implement** in small steps. Respect the hard rules in CLAUDE.md and the accepted ADRs in `docs/decisions/`. If you hit an unresolved product detail (PLAN.md Part B section 9), stop and ask rather than inventing behaviour.
5. **Test.** Use the `test-writer` subagent to add or update tests for every acceptance criterion. Run `scripts/check.sh` until it passes.
6. **Self-review.** Run `/review-local` and fix what it finds.
7. Tell the user the feature is ready and suggest `/ship`.
