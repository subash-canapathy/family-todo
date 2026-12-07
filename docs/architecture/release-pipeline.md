# Distribution, signing and release pipeline

Supports [ADR 0003](../decisions/0003-distribution-signing-release.md). Issue #12. V = checked against an official page (December 2026); U = unverified, needs a spike or an owner check.

## Channels per platform

| Platform | Proposed channel | Package | Signing | Updates | Fallback |
|---|---|---|---|---|---|
| Windows | Microsoft Store, hidden listing (direct link) | MSIX (`msix` package) [W3] | Store re-signs [W2] (V) | Store | Direct MSIX + Artifact Signing or OV certificate (cost, SmartScreen) |
| Android | Google Play internal testing (≤100 testers) [A2] | AAB | Play App Signing + upload key | Play | Closed test → production (12 testers × 14 days) [A1] |
| macOS | Mac App Store, unlisted; TestFlight for testing | Sandboxed `.app` → `.pkg` | Apple Distribution + Mac Installer Distribution certificates, provisioning profile | App Store | Developer ID, notarized + stapled DMG [M2], Sparkle via `auto_updater` [U1] |

## Release workflow outline (built at the implementation gate)

`release.yml`, triggered by pushing a tag `vX.Y.Z`. Guards, because a tag trigger alone can't require `main`:
- a tag ruleset so only the owner can create `v*` tags;
- the `release` environment allows deployments only from `v*` tags and needs the owner's approval [C2];
- the verify job fails unless the tagged commit is on `main`.

Each of the three build jobs that hold signing secrets runs in the `release` environment.

1. **verify** (ubuntu): `scripts/check.sh`, Dart tests including the sync simulation suite; fail if the tag doesn't match the version in the app manifest.
2. **version:** build name = tag; build number = `github.run_number` + a fixed offset (strictly increasing for Play `versionCode`; MSIX takes `X.Y.Z.0`).
3. **build-android** (ubuntu, env `release`): `flutter build appbundle`, signed with the upload key; upload to the internal track with `r0adkll/upload-google-play` or Gradle Play Publisher (U).
4. **build-windows** (windows, env `release`): `flutter build windows`, `msix:create --store`; submit with the msstore CLI (`microsoft/setup-msstore-cli`) [W5] (U).
5. **build-macos** (macos, env `release`): import certificates into a temporary keychain; `flutter build macos`; sign, package `.pkg`, upload to App Store Connect with an API key. Fallback path: Developer ID sign with hardened runtime, `notarytool submit --wait`, `stapler staple`, DMG, then sign and publish the Sparkle appcast [M2].
6. **attest** (each build job): `actions/attest-build-provenance` on every artifact [C1] (V); needs `id-token: write`, `attestations: write`.
7. **github-release:** a draft GitHub Release with notes and attestation links. Store binaries are not attached; the release is a record, not a download channel.

Rules: secrets only in the `release` environment, never repository-wide; no `pull_request_target` with PR code; actions pinned by SHA (existing harness rule); Dependabot keeps pins and pub packages current. PR CI builds unsigned artifacts on all three OSes to catch breakage early.

## Secrets (all added by the owner)

| Secret | Platform | Notes |
|---|---|---|
| `ANDROID_UPLOAD_KEYSTORE` (base64), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | Android | Upload key only; Google holds the app signing key. Back up offline. |
| `PLAY_SERVICE_ACCOUNT_JSON` | Android | Service account with release rights for this app only |
| `MSSTORE_TENANT_ID`, `MSSTORE_CLIENT_ID`, `MSSTORE_CLIENT_SECRET`, `MSSTORE_SELLER_ID` | Windows | Partner Center Entra app [W5] (U) |
| `APPLE_DIST_P12`, `APPLE_INSTALLER_P12`, `APPLE_P12_PASSWORD`, `APPLE_PROVISIONING_PROFILE` | macOS (MAS) | |
| `ASC_KEY_P8`, `ASC_KEY_ID`, `ASC_ISSUER_ID` | macOS | App Store Connect API key for upload and notarization; revocable, not tied to a person's password [M4] (V) |
| `DEVELOPER_ID_P12`, `SPARKLE_ED_PRIVATE_KEY` | macOS fallback only | Losing the Sparkle key strands installed users |

## Cost

| Item | Year 1 | Later |
|---|---|---|
| Apple Developer Program [M1] (V) | $99 | $99 |
| Google Play developer account | $25 | $0 |
| Microsoft Store individual account [W1] (V) | $0 | $0 |
| GitHub Actions, attestations, Pages (public repo) [C1] | $0 | $0 |
| **Total** | **$124** | **$99** |

Fallback costs, only if chosen: Windows direct download $120-300 a year for signing [W2]; nothing extra for the Mac Developer ID path.

## Spikes needed before acceptance

| # | Question | Method | Pass |
|---|---|---|---|
| RS1 | Can a family stay on Play internal testing for good? | Draft app, internal track only; a second family Google account opts in by link, installs, gets two updates | Install and both updates arrive with no production listing (the help page says the opt-in link needs "Published" status [A2]) |
| RS2 | Does a sandboxed Flutter Mac build pass App Store review with drive sign-in? | A build that really signs in (Microsoft and Google loopback PKCE), stores tokens in the keychain and lists drive files, with `network.client` + `network.server`; TestFlight, then submit unlisted | TestFlight install works; sign-in and token refresh work in the sandbox; review passes (guideline 4.8 [M6]). A minimum-functionality (4.2) rejection is inconclusive, not a fail |
| RS3 | Microsoft Store for a family-only app | Free individual account; submit the RS2-equivalent Windows build as MSIX with a `runFullTrust` justification; hidden listing | Certified; installable from a direct link by a Microsoft account and by a Windows user signed in to the app with Google; automatic update on the next submission. A minimum-functionality rejection is inconclusive |
| RS4 | End-to-end CI | Spike ST4 (ADR 0001) run through the workflow above on a test tag | All three artifacts signed, uploaded and attested from GitHub Actions; CI minutes and sizes recorded |

RS1 needs the Play account; RS2 needs the Apple account (R1) and informs R2; RS3 needs the Microsoft Store account; RS4 needs all three. Each spike can start as soon as its account exists.

## Sources
- [M1] Apple Developer Program, what's included: https://developer.apple.com/programs/whats-included/
- [M2] Notarizing macOS software: https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
- [M3] Gatekeeper change in macOS Sequoia: https://developer.apple.com/news/?id=saqachfa
- [M4] Customizing the notarization workflow: https://developer.apple.com/documentation/security/customizing-the-notarization-workflow
- [M5] Flutter macOS entitlements and sandbox: https://docs.flutter.dev/platform-integration/macos/building ; keychain access groups (Apple developer forums, not official docs, U): https://developer.apple.com/forums/thread/826107
- [M6] App Review Guidelines, login services: https://developer.apple.com/app-store/review/guidelines/#login-services
- [W1] Free Microsoft Store registration for individual developers: https://blogs.windows.com/windowsdeveloper/2025/09/10/free-developer-registration-for-individual-developers-on-microsoft-store/
- [W2] Code signing options for Windows apps: https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options
- [W3] Flutter Windows deployment: https://docs.flutter.dev/deployment/windows
- [W4] App Installer troubleshooting: https://learn.microsoft.com/en-us/windows/msix/app-installer/troubleshoot-appinstaller-issues ; distribution feature status: https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/distribution-feature-status
- [W5] msstore CLI in GitHub Actions: https://learn.microsoft.com/en-us/windows/apps/publish/msstore-dev-cli/github-actions
- [A1] Play testing requirements for new personal accounts: https://support.google.com/googleplay/android-developer/answer/14151465
- [A2] Play internal testing: https://support.google.com/googleplay/android-developer/answer/9845334
- [A3] Android developer verification: https://developer.android.com/blog/posts/android-developer-verification-rolling-out-to-all-developers-on-play-console-and-android-developer-console
- [U1] `auto_updater` (Sparkle / WinSparkle): https://pub.dev/packages/auto_updater
- [C1] Artifact attestations: https://docs.github.com/actions/security-guides/using-artifact-attestations-to-establish-provenance-for-builds
- [C2] Deployment environments and required reviewers: https://docs.github.com/actions/deployment/targeting-different-environments/using-environments-for-deployment
