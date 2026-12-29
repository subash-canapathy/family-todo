# Evals: test builds

- Issue #101, story 1.4 in the [build plan](../architecture/build-plan.md). Written on 2026-12-29.
- Spec: ADR 0002 (mock data is never a real list), [ADR 0003](../decisions/0003-distribution-signing-release.md) Phase 1, PLAN.md A4, Amendment 8.
- Personas: **Dev** is a committer. **Tester** is a family member who gets a build and doesn't know the project.
- Anything not run is "not run", never "pass".

| Id | Who, where | Steps | Pass when | Checked by |
|---|---|---|---|---|
| TB-1 | Dev, new clone | Run `scripts/init.sh` or `init.ps1` without Flutter, with another version, and with the right one | The first two name the version needed and where to get it, and the script ends with an error; the last fetches the packages | Version check: `scripts/test-check-app.sh`. Whole script: by hand |
| TB-2 | Dev, any system | With Claude Code, edit a `.dart` file, then another file; repeat without Dart | Only the Dart file is formatted; the edit is never blocked | `scripts/test-hooks.sh` |
| TB-3 | Dev, GitHub | Look at Insights, Dependency graph, Dependabot after the merge | Actions, Dart and Gradle are listed, each without an error; a Dart update changes the root `pubspec.lock` and `check` passes on it | Setting: `scripts/lint-factory.sh`. Result: by hand, after the merge |
| TB-4 | Dev, CI | Open a PR that touches `android/` | `codeql (kotlin)` builds the app and finishes with Kotlin files scanned | Link to the run |
| TB-5 | Tester, all three | Open the build; go to another page; open a dialog | "Sample data only" is in sight the whole time | Automated |
| TB-6 | Tester, phone 360 px wide, 200% text, light and dark | Open the build | The label is whole, below the camera, 4.5:1 or better, and covers nothing | Automated |
| TB-7 | Tester with a screen reader | Move through the first page | "Sample data only" is read, on every page | Automated that it is exposed; heard by hand in the 3.5b pass |
| TB-8 | Dev, CI | Look at the Package run of a PR that touches the app, and the one after its merge | Windows zip and APK can be downloaded from the first, the macOS zip from the second. Windows and Mac were started from their zip; the Mac app's signature is valid and it is built for Apple and Intel Macs | Job logs |
| TB-9 | Owner | Push a `v*` tag | The draft release has the three packages, `SHA256SUMS.txt`, install steps for each system, and `gh attestation verify` passes for each | That each package is included: `scripts/test-release.sh`. The rest: with the first tag |
| TB-10 | Tester, own computer | Install each build with only the release notes to go by | It opens after the one-time prompt the notes describe | By hand, before the first release (RS4) |

**Out of scope:** refusing the mock drive in release builds (12.6a), the notice of a new version (6.2b), store publishing.

TB-9 can't run yet: `scripts/test-mock-data.sh --release` stops every release while a mock-data scenario is still planned (issue #69).
Until then test builds come from Package runs (for macOS, those on `main`), which need a GitHub sign-in and are kept for 7 days.
