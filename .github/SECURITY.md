# Security policy

## Reporting a vulnerability
Please do not open a public issue. Use GitHub's private vulnerability reporting
(**Security → Report a vulnerability** on this repository), or contact the owner
(@subash-canapathy) directly.

## Secrets
- Never commit secrets, tokens, OAuth client secrets or `.env` files. Claude Code is denied read
  access to `.env*` (`.claude/settings.json`), and `.gitignore` excludes them.
- GitHub **secret scanning** and **push protection** are turned on by `scripts/protect-main.sh`
  (free on public repos; private repos need GitHub Advanced Security). With them on, a push that
  contains a recognised credential is blocked before it lands. If push protection blocks you,
  remove the secret from the commit (amend or rebase your own branch) and rotate it; do not use
  the bypass to push a real secret.
- If a secret does reach GitHub, treat it as leaked: revoke and rotate it first, then remove it.
  Deleting the commit does not un-leak it.
- CI secrets (e.g. `CLAUDE_CODE_OAUTH_TOKEN`) live only in repository secrets. The Android signing key lives only
  in the `release` environment, which `v*` tags can use after the owner approves. Workflows never
  echo them and fork PRs do not receive them.
- How the apps hold Microsoft/Google OAuth client credentials is an architecture decision (ADR).
  Whatever it decides, no client secret is committed.

## Automated checks on every PR
| Check | What it catches |
|---|---|
| `codeql` (`.github/workflows/codeql.yml`) | Workflow injection, over-broad permissions, untrusted checkouts |
| `codeql (kotlin)` (`.github/workflows/codeql-kotlin.yml`) | Security mistakes in the Android app's Kotlin. Runs only when that can change. CodeQL can't read Dart: `check` runs `flutter analyze` on it, which finds mistakes but is not a security scan. |
| `harness` (`scripts/validate-harness.sh`) | Third-party actions not pinned to a full commit SHA |
| `pr-title` (`.github/workflows/pr-title.yml`) | PR titles that are not Conventional Commits (the squash commit on `main`) |
| Dependabot (`.github/dependabot.yml`) | Outdated actions, Dart packages and Android build parts (version updates). Vulnerability alerts and security updates are repo settings enabled by `scripts/protect-main.sh`. |
