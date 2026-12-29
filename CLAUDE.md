# Family ToDo — Claude Code project guide

A Microsoft To Do replacement for macOS, Windows and Android (no Web app: it would need hosting) with Microsoft-account or
Google-account sign-in, task data mastered in the user's own OneDrive / Google Drive, and
family list sharing. The plan, with the software factory spec (Part A), product spec (Part B) and roadmap (Part C), is [`PLAN.md`](PLAN.md).

## Gates come first
This project is built in **owner-approved stages**: functionality → architecture → design →
implementation. Current status is in [`docs/gates.md`](docs/gates.md). Before any task:
1. Read `docs/gates.md` and identify the current stage (the first gate that is not `approved`).
2. Only do work that stage allows. CI (`scripts/check-gates.sh`) rejects PRs that touch paths a later gate owns.
3. Never mark a gate `approved` yourself. Only the owner approves, in their own PR or review.
4. If asked for work a later gate owns (e.g. app code before implementation approval), say so and offer the current stage's work instead.

## Hard rules
- **The stack is Flutter/Dart with a little Kotlin** (ADR 0001). The owner kept it after ST1, with two screen-reader limits accepted (PLAN.md Amendment 12). Any other framework needs an ADR.
- Follow the order in `docs/architecture/build-plan.md`: a task starts only when everything in its "After" column is merged.
- No server or hosted service unless an accepted ADR approves it, and never a second authoritative task store. A shared list's single source of truth is the owner's drive.
- Do not assume a single mutable JSON file, a file lock or drive version history solves concurrency. Sync behaviour must meet the synchronization acceptance requirements in PLAN.md Part B.
- Unresolved details (PLAN.md Part B section 9) become ADRs in `docs/decisions/`. Never settle them silently in code.
- Never commit secrets, tokens, client secrets or `.env` files.
- Every change lands through a PR against `main`; never push to `main`. Only the owner merges.
- Keep PRs small and focused. Run `scripts/check.sh` before opening one.

## Software factory workflow
**Dogfooding rule:** every change after the bootstrap PR, infrastructure or app, goes through this flow. No direct pushes and no hand-made PRs that skip the skills. If the harness gets in the way, file a `harness` issue and fix it through the same flow (PLAN.md A2).

1. Work starts from a GitHub issue (Feature, Bug or Planning template; harness work uses Bug or Planning with the `harness` label). The issue is the brief.
2. Harness, CI and repo chores (label `harness`), at any gate: `/chore <issue#>`.
   Planning stages: `/gate-work <issue#>` produces spec amendments, architecture comparisons, ADRs, spikes or design docs for the current stage.
3. Implementation stage only: `/feature <issue#>` or `/fix <issue#>`.
4. `/review-local` to self-review, then `/ship` to open the PR.
5. CI (check, harness, gates) and the Claude review bot run on the PR; the owner can mention `@claude` on a PR or issue for follow-ups (it ignores everyone else).
6. The owner squash-merges, only when CI is green and the bot review has no unresolved blocking findings. GitHub requires the checks, not an approval.
   - Before anyone else gets write access, the owner turns the approval rule back on in `scripts/protect-main.sh`; without it they could merge on their own.

### Subagent personas
In `.claude/agents/`: `planner`, `test-writer`, `reviewer`, plus
- `architect`: Microsoft 365/OneDrive/Graph, Google Workspace/Drive and cross-platform expert. Collaborator for architecture-gate work, feasibility questions and reviews of changes to storage, sync, auth/OAuth scopes, sharing, notifications or platform packaging.
- `eval-expert`: turns spec and acceptance criteria into eval specs in `docs/evals/` before building, and judges finished features from the customer's side.

## Branches and commits
- Branches: `plan/<issue#>-<slug>`, `adr/<issue#>-<slug>`, `spike/<issue#>-<slug>`, `feat/<issue#>-<slug>`, `fix/<issue#>-<slug>`, `chore/<issue#>-<slug>`.
- If a Claude Code cloud session pins a `claude/*` branch, keep it; don't try to rename it. Don't reuse a leftover branch from another issue.
- Use `gh api` (REST) for GitHub calls in skills and agents; `gh issue` / `gh pr` porcelain fails in cloud sessions. `scripts/lint-factory.sh` enforces this.
- Commits: Conventional Commits (`docs: …`, `feat: …`, `fix: …`, `chore: …`, `test: …`).

## Commands
- `scripts/init.sh` / `scripts/init.ps1`: one-time setup after cloning. Checks the Flutter version and fetches the packages.
- `scripts/check.sh`: harness validation, gate checks, then the app's checks (`scripts/check-app.sh`: format, analysis, tests, a build). Needs the exact Flutter version in `pubspec.yaml`. `SKIP_APP=1` skips the app's checks, only for changes without app files.
- `flutter run -d macos` (or `windows`, or a phone): start the app. `flutter test` tests the app; `dart test` in `packages/engine` tests the engine.
- Releases: `package.yml` builds the Windows zip, Android APK and macOS zip (macOS after a merge to `main` and for releases; no Mac jobs run on PRs), `release.yml` turns a `v*` tag into a draft release. Runbook: `docs/architecture/release-pipeline.md`.

## Architecture
Flutter app plus a separate pure-Dart sync engine (ADRs 0001, 0002).
- `lib/`, `test/`: the app; `lib/shell/` is its layout, `lib/design/` its controls. Words people see go in `lib/texts.dart`; every screen gets a `checkScreen` call in `test/design/screens_test.dart`. `packages/engine/`: the engine, which never imports Flutter. One pub workspace, so one `pubspec.lock`.
- `android/`, `macos/`, `windows/`: the system projects. No `web/` (Amendment 1).
- Kotlin lives only in `android/`, for what Flutter can't do there. CodeQL scans it (`codeql-kotlin.yml`); it can't read Dart, which `flutter analyze` checks.
- The format hook runs `dart format` on each Dart file you edit. Nothing formats Kotlin: follow the style of the file.
- `lib/test_build_label.dart` puts "Sample data only" above every page. It stays until real drives come in (build plan, 12.6a).
- The app ID is `io.github.subashcanapathy.familytodo` on Android and macOS. It is permanent once released, and so are `CompanyName` and `ProductName` in `windows/runner/Runner.rc`.

See PLAN.md Part A for how the harness works.
