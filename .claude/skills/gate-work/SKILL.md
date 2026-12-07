---
name: gate-work
description: Do planning work for the current approval gate (spec amendments, architecture comparison, ADRs, feasibility spikes, design docs) from a GitHub issue. Use for any work before the implementation gate is approved.
argument-hint: <issue-number>
---
# /gate-work $ARGUMENTS

1. Read `docs/gates.md`; the current stage is the first gate not `approved`. Read `PLAN.md` (Part B is the product spec).
2. Read the issue: `gh api repos/{owner}/{repo}/issues/$ARGUMENTS --jq '.title, .body'` and `gh api repos/{owner}/{repo}/issues/$ARGUMENTS/comments --jq '.[].body'` (use `gh api`; gh porcelain commands fail in cloud sessions). If the issue asks for work a later gate owns, stop and explain which gate it needs. If it is labelled `harness` or is repo chore work, use `/chore` instead.
3. **Branch.** If you are on a pinned `claude/*` branch (cloud sessions), stay on it. If you are on any other non-main branch, ask the user whether it belongs to this issue before reusing it. Otherwise branch from an up-to-date `main` as `plan/`, `adr/` or `spike/$ARGUMENTS-<slug>`.
4. Do the stage's work (see the table in `docs/gates.md`):
   - **functionality:** propose precise amendments to `PLAN.md` Part B; list open questions for the owner instead of answering them yourself. Use the `eval-expert` subagent to turn each spec section into measurable success criteria and eval specs in `docs/evals/`; use the `architect` subagent for any feasibility question the spec raises.
   - **architecture:** work with the `architect` subagent: it drafts the options comparison and ADRs with cited official docs and proposes spikes for unverified provider assumptions. Ask the `eval-expert` subagent to check each proposal against the success criteria in `docs/evals/`. Compare options with evidence (official docs, spike results), cite sources, record each decision as an ADR from `docs/decisions/0000-template.md` with status `proposed`. Spikes go in `spikes/<n>-<slug>/` with a README of question, method, result.
   - **design:** workflows, screens, accessibility target and conflict/recovery UX in `docs/design/`, traced to PLAN.md Part B sections. Use the `eval-expert` subagent to walk each design through the evals as the customer and report gaps; consult the `architect` subagent where a design depends on platform or provider behaviour.
5. Never change a gate's status to `approved`. You may set the current gate to `in-progress` or `pending-signoff` when its outputs are complete.
6. Run `scripts/check.sh`, then `/review-local` and `/ship`.
