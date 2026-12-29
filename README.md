# Family ToDo

A Microsoft To Do replacement for macOS, Windows and Android. Sign in with a Microsoft or Google
account; your tasks live in your own OneDrive or Google Drive; share lists with your family.
There is no Web app and no server: a Web app would need hosting, and the whole point is that
the apps run on top of the storage you already have.

**Status:** planning. See [`docs/gates.md`](docs/gates.md) for the current approval gate and
[`PLAN.md`](PLAN.md) for the product and factory spec.

## Contributor Guide

Most side projects stall the same way: one person holds all the context, and nobody else can
ship without asking them. So before any app code, we built the factory that builds the app.
It is not a CI pipeline with AI bolted on. It is an operating model: every change starts as a
GitHub issue, Claude Code does the work through a fixed set of skills, and the change lands as
a PR that merges only when CI, the Claude review bot and the owner all agree. All of it lives in
this repo, so anyone who clones it inherits the same guardrails. The full spec is
[`PLAN.md`](PLAN.md) Part A.

### Getting Started
```
git clone https://github.com/subash-canapathy/family-todo && cd family-todo
scripts/init.sh          # or scripts/init.ps1 on Windows
claude                   # CLAUDE.md, skills, subagents, hooks and permissions load on their own
```
`init` checks for git, gh, Node, Claude Code, Python and the right Flutter version, fetches the app's packages, signs you in to GitHub and validates
the harness before you touch anything. Claude Code cloud sessions skip it; they keep whatever
`claude/*` branch the session pins.

**Building the app:** install the [Flutter version](https://docs.flutter.dev/install/archive) named in
[`pubspec.yaml`](pubspec.yaml), exactly. For Android you need Android Studio, for macOS Xcode 26, and for
Windows Visual Studio with "Desktop development with C++"; `flutter doctor` tells you what is missing. Then
`scripts/check.sh` checks everything, and `flutter run` starts the app. Every PR that touches the app also
offers test builds for Windows and Android, under Artifacts in its Package run. The macOS one comes from the
Package run on `main` after the merge.

**Windows:** install [Git for Windows](https://git-scm.com/downloads/win) (it provides Git Bash),
Node.js and Python 3 from python.org or winget (the Microsoft Store `python3` alias does not count). Claude Code runs this
repo's hooks with Git Bash; `scripts/init.ps1` checks all of this and runs `scripts/test-hooks.sh`.
If Claude Code can't find Git Bash, set `CLAUDE_CODE_GIT_BASH_PATH` to its `bash.exe`. Without it,
the push-to-main guard hook blocks every command rather than letting them through.

### Gates: Four Stages, One Approver
Work moves through functionality -> architecture -> design -> implementation, and the owner
signs off on each one. The current stage is the first row in [`docs/gates.md`](docs/gates.md)
that is not `approved`. `scripts/check-gates.sh` fails a PR that moves a gate ahead of one not yet approved,
flips a gate without the owner, or touches files a later stage owns (no app code until
implementation is approved). The skills read the same table, so Claude turns down out-of-stage
work long before CI has to.

### From Issue to Main
One issue -> one focused PR -> one squash merge. Pick the skill by the issue and the gate:

| Skill | Use it for |
|-------|-----------|
| `/gate-work <issue#>` | Spec amendments, architecture comparisons, ADRs, spikes, design docs, until implementation is approved |
| `/feature <issue#>`, `/fix <issue#>` | App work, once implementation is approved |
| `/chore <issue#>` | Anything labelled `harness` (CI, skills, scripts, docs), at any gate |
| `/review-local`, then `/ship` | Self-review, then commit, push and open the PR from the template |

Inside a skill, three subagents in [`.claude/agents/`](.claude/agents/) take turns: `planner`
writes a short plan and never edits a file, `test-writer` covers every acceptance criterion with
OneDrive and Google Drive mocked, and `reviewer` sorts findings into Must fix / Should fix / Nits.
Branches are `plan/`, `adr/`, `spike/`, `feat/`, `fix/` or `chore/<issue#>-<slug>`. Commits and
PR titles follow Conventional Commits, because the squashed PR title becomes the commit on `main`.

**Dogfooding rule.** Every change after the bootstrap PR goes through this flow, including
changes to the factory itself. When the harness gets in the way, file a `harness` issue and fix
it with `/chore`. The issue list doubles as the friction log.

### What Runs on a PR
- **CI** (`ci.yml`): `check`, `harness` and `gates`, plus a `hooks` job that tests the guard hook on Windows.
- **Packaging** (`package.yml`): builds the Windows zip and Android APK when a PR touches the app or the release scripts. The Mac app is built after the merge to `main`, not on the PR. Each desktop app is started from its zip. Test builds say "Sample data only" on every page.
- **macOS scripts** (`macos.yml`): tests the hooks and release scripts on a Mac after a merge to `main` that changes them.
- **No Mac jobs on PRs**, because GitHub is often short of Mac runners. To test a branch on a Mac first, open Actions, pick "Package" or "macOS scripts", choose Run workflow and select the branch. A Mac job on `main` that was cancelled without starting only needs a re-run.
- **Security:** `codeql` (workflows) and `pr-title` (Conventional Commit titles). `codeql (kotlin)` runs when the Android app can change; it isn't a required check. Every action is pinned to a commit SHA, and `scripts/validate-harness.sh` enforces it. See [`SECURITY.md`](.github/SECURITY.md) to report a vulnerability.
- **Mock-data tests** (`mock-tests` in `ci.yml`): checks the [made-up household](docs/evals/mock-data/README.md) and, once the app exists, runs its tests on it.
- **Claude review bot** (`claude-review.yml`): leaves inline comments on every push. It skips fork and Dependabot PRs, since neither gets secrets.
- **`@claude`** (`claude.yml`): the owner mentions it on a PR or issue and Claude picks the work up in Actions. It ignores everyone else, because it spends the owner's Claude subscription.

Dependabot opens weekly bumps for GitHub Actions, Dart packages and the Android build. Labels start nothing; they are there for people and skills.

### Guardrails
- **On your machine:** `.claude/settings.json` denies merges, force pushes and reading `.env`. The `guard-bash.sh` hook checks every shell command and blocks pushes and commits to `main`, force pushes, merges (including through `gh api`), branch-protection and repo-settings writes and `--no-verify`. It fails closed: if it can't run, it blocks.
- **On GitHub:** the owner runs `scripts/protect-main.sh` to protect `main`. A change needs a PR, green `check`, `harness`, `gates`, `codeql`, `pr-title` and `mock-tests`, an up-to-date branch and every conversation resolved. It needs no approval. Squash merges only, no force pushes. The same script turns on secret scanning and push protection.
- **Merging:** only the owner merges, and only when CI is green and the bot has no unresolved blocking findings. GitHub enforces the checks, not who merges, so the owner turns the approval rule back on in `scripts/protect-main.sh` before giving anyone else write access.

### Working in Parallel
Parallelize across issues, not inside a skill. Run one Claude session per issue, each in its own
clone or git worktree (`git worktree add ../family-todo-27 -b chore/27-readme`). A few rules keep
that from turning into merge pain:
1. One issue, one branch, one PR. Never pick up a leftover branch from another issue.
2. No stacked PRs. Target `main`, always.
3. Shared files like `ci.yml` are the contention point; whichever PR merges second rebases first.
4. Gates stay serial. Threads run in parallel within a stage, never across stages.

If you are new here, start small. Pick one `harness` issue, run `/chore` on it and watch the
whole loop once, end to end. That one run teaches the factory faster than this README can.
