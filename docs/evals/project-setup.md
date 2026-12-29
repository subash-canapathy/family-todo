# Evals: project setup

- Issue #78, story 1.1, task 1.1a in the [build plan](../architecture/build-plan.md). Written on 2026-12-28; no results yet.
- Spec: PLAN.md A4 and A6 (checks), Part B section 6 (platforms), Amendment 1 (no Web app), [ADR 0001](../decisions/0001-cross-platform-stack.md).
- Personas: **Dev** is a committer with a new clone. **Family** is someone moving from To Do who gets a test build.
- Unless a row says otherwise: new clone, Flutter 3.50.4 on the PATH. Break things only on a throwaway branch, and undo each break before the next.
- An eval passes only if everything under "Pass when" is true. Anything not run is "not run", never "pass".

| Id | Who, where | Steps | Pass when | Checked by |
|---|---|---|---|---|
| PS-1 | Dev, any system | Read the root `pubspec.yaml`; run `flutter pub get` | It is a Flutter project; `environment` has `flutter: 3.50.4` exactly, not a range; packages install | Automated, in CI |
| PS-2 | Dev, any system | Read the pubspec of `packages/engine`; then import `package:flutter` in an engine file and run `scripts/check.sh` | No Flutter dependency, direct or through another package; the check fails and names the import | Pubspec by review; import by a manual break, output kept |
| PS-3 | Dev, any system | Run `scripts/check.sh` with nothing changed | Format, analysis, app tests, engine tests and a build all run, visible in the output; exit code 0 | Automated, in CI |
| PS-4 | Dev, any system | One at a time, in the app and then in the engine: bad formatting, an analysis error, a failing test. Then a break that only the build finds | Every break gives a non-zero exit code, and the output shows which step failed | Manual breaks, output kept |
| PS-5 | Dev, any system | Run `scripts/check.sh` without Flutter on the PATH, then with another version | Both fail, and the message names 3.50.4; the app checks are never skipped silently | Script test with a fake `flutter` |
| PS-6 | Dev, no Flutter | Run `SKIP_APP=1 scripts/check.sh` | App checks are skipped and the output says so; harness and gate checks still run; exit code 0 | Script test |
| PS-7 | Dev, CI | Open one PR that changes only docs and one that changes only `packages/engine` | CI never sets `SKIP_APP=1` for the engine PR; its app checks and all three builds run | Links to both runs |
| PS-8 | Dev, CI | Open a PR that touches the app; look at the `package.yml` run | Windows, macOS and Android are built from this app, not the sample app; three artifacts can be downloaded; a failed build makes the run red | Link to the run |
| PS-9 | Dev, CI | Same run: the Windows and macOS jobs start the app they built | Each app is still running after a short wait; an app that crashes at start fails the job | Job log; one deliberate crash |
| PS-10 | Dev, any system | Count the tests in the app and in the engine | At least one in each; each checks something real and fails when that is broken | Test output and review |
| PS-11 | Family, Android 10 | Read the minimum version from the built APK; install and open it on Android 10 | `minSdkVersion` is 29; it installs and opens | APK check in CI; emulator or phone, screenshot |
| PS-12 | Family, macOS 26 | Read `LSMinimumSystemVersion` from the built app; open it on macOS 26 | The value is 26.0; it opens | Check in CI; screenshot |
| PS-13 | Dev, any system | Look for a `web/` folder and a web build in scripts and CI | Neither exists | Automated search |
| PS-14 | Dev, Android | Read the package name from the built APK | Exactly `io.github.subashcanapathy.familytodo`; it can't change after the first release without a new install | APK check in CI |
| PS-15 | Family, all three | Look at the Android launcher and app info, the Windows title bar and file properties, and the macOS menu bar, Finder and Dock | "Family ToDo" everywhere, same capitals and space; no `family_todo` or "Flutter Demo" | Manual, screenshots |

**Out of scope:** init scripts, hooks, Dependabot, code scanning, macOS in releases and the "Sample data only" label ([test-builds.md](test-builds.md));
ST1 screens and the screen-reader pass (1.2). To Do parity, offline, sharing, time zones, quota and sync don't apply: there are no tasks or drives yet.

## Open questions

1. Settled: `scripts/check.sh` builds for the computer it runs on: macOS, Windows, or on Linux an Android APK. Linux without the Android SDK only compiles the app and says so.
2. Chosen in the PR for #78: the macOS bundle ID is the same as the Android package name. The owner confirms both by merging it.
3. Does "Family ToDo everywhere" include file names? The release zip is `family-todo-…`. PS-15 judges only names the system shows, not file names.
4. The Windows zip can't refuse Windows 10 at install (ADR 0001), so no eval claims that it does.
