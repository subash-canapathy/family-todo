# Distribution, signing and release pipeline

Supports [ADR 0003](../decisions/0003-distribution-signing-release.md). Issue #12. V = checked against an official page (December 2026); U = unverified, needs a spike or an owner check.

Owner decision (2026-12-08): **Phase 1** builds the apps as GitHub Release artifacts; **Phase 2** (store publishing) comes later. The privacy policy is `PRIVACY.md` in this repo.

## Phase 1: GitHub Release builds

| Platform | Artifact | Signing | Install | Updates |
|---|---|---|---|---|
| Windows | Zip of `flutter build windows` output (portable folder) | None | Unzip, run; SmartScreen "More info" > "Run anyway" on first run [W2] | In-app notice, manual download |
| Android | Release APK | Our own app signing key (free) | Allow "install unknown apps" once; developer verification from 2027 [A3] | In-app notice, manual download |
| macOS | Ad-hoc signed `.app` in a zip or DMG | Ad-hoc (`codesign -s -`) | System Settings > Privacy & Security > "Open Anyway" per new download [M3] | In-app notice, manual download |

The in-app notice compares the running version with the latest release from `GET /repos/{owner}/{repo}/releases/latest` at startup. Unauthenticated calls are limited to 60 an hour per IP address, which a family won't reach (U).

### Phase 1 release workflow (issue #71)

[`release.yml`](../../.github/workflows/release.yml) runs when a tag `vX.Y.Z` is pushed. [`package.yml`](../../.github/workflows/package.yml) does the building, for releases and for PRs that touch the app or the packaging. The scripts are in `scripts/release/`. All three systems are built. PRs skip the macOS build, because GitHub is often short of Mac runners: it runs after the merge to `main`, by hand (Actions, Package, Run workflow), and in a release run. If GitHub has no free Mac runner, the release waits: re-run the cancelled job.

1. **verify:** `check-tag.sh` stops the release unless the tag is on `main`, an app exists and the tag matches the version in `pubspec.yaml`. Then the repo's checks, which include the app's analysis and tests, and the mock-data suite (issue #69) run; a missing suite fails the release. The build number is the run number + 1000, so it always goes up, as Android updates need. Don't rename `release.yml`: a new file restarts the run number.
2. **package / windows:** `flutter build windows --release`, zipped with the Visual C++ runtime. The job unpacks the zip, checks the runtime files and starts the app. A clean PC is still a manual check (RS4).
3. **package / macos:** `flutter build macos --release`, ad-hoc signed and zipped. The job unpacks the zip, checks the signature, that it is built for Apple and Intel Macs, and starts the app.
4. **package / android:** `flutter build apk --release`. This job has no key; the result carries only Flutter's debug signature.
5. **sign-android:** the only job with the key. It uses the `release` environment, waits for the owner's approval, builds nothing, and signs with `apksigner`. It fails if the certificate is not the expected one or the APK is debuggable. Signing outside Gradle keeps the key away from app and plugin code, and the app scaffold needs no signing setup.
6. **draft-release:** attests the three files [C1] and creates a draft GitHub Release with checksums. The owner publishes it.

**On PRs** the APK is signed with a throwaway key. `pubspec.yaml` stays at the repo root and pins an exact Flutter version under `environment: flutter:`.

**One-time setup, by the owner:** run `scripts/release/setup-release.sh` on your own computer. It creates the `release` environment, the rule that only admins can create `v*` tags, and the Android key, then stores the key as environment secrets. Back up the folder it prints: GitHub can't give the key back, and without it nobody can update the Android app without uninstalling it.

**To release:** merge a PR that raises `version:` in `pubspec.yaml`, then `git tag v1.2.3 && git push origin v1.2.3` on that commit, approve the signing job, and publish the draft.

**To check a download:** `gh attestation verify <file> --repo subash-canapathy/family-todo`.

### Facts re-checked on 2026-12-28
- **Windows Smart App Control** (V [W6]): on Windows 11 PCs where it is on, it blocks unsigned files that have no reputation. Unlike SmartScreen, it has no "Run anyway" for a single app [W7]. Those PCs need Smart App Control turned off or the Phase 2 Store build. Check each family PC under Windows Security > App & browser control.
- **Android developer verification** (V [A4]): the free limited-distribution account now covers 50 devices, not 20, and needs no ID check. The global rollout starts in January 2027 and expands over several months to every install source. Register the app's package name and key there before the first family release. Each family phone also has to be authorized once, by a link or QR code [A5].

## Phase 2: store publishing (later)

| Platform | Channel | Package | Signing | Updates | Fallback |
|---|---|---|---|---|---|
| Windows | Microsoft Store, hidden listing (direct link) | MSIX (`msix` package) [W3] | Store re-signs [W2] (V) | Store | Direct MSIX + Artifact Signing or OV certificate (cost, SmartScreen) |
| Android | Google Play internal testing (≤100 testers) [A2] | AAB | Play App Signing, given the Phase 1 key; new upload key | Play | Closed test → production (12 testers × 14 days) [A1] |
| macOS | Mac App Store, unlisted; TestFlight for testing | Sandboxed `.app` → `.pkg` | Apple Distribution + Mac Installer Distribution certificates, provisioning profile | App Store | Developer ID, notarized + stapled DMG [M2], Sparkle via `auto_updater` [U1] |

Phase 2 changes to the workflow: Android builds an AAB and uploads it with `r0adkll/upload-google-play` or Gradle Play Publisher (U); Windows runs `msix:create --store` and submits with the msstore CLI (`microsoft/setup-msstore-cli`) [W5] (U); macOS imports certificates into a temporary keychain, signs, packages a `.pkg` and uploads to App Store Connect with an API key (fallback: Developer ID, `notarytool submit --wait`, `stapler staple`, DMG, signed Sparkle appcast [M2]). The GitHub Release stays as a record.

## Secrets (all added by the owner)

| Secret | Phase | Notes |
|---|---|---|
| `ANDROID_SIGNING_KEYSTORE` (base64), `ANDROID_KEYSTORE_PASSWORD` | 1 | App signing key, made by `setup-release.sh`; handed to Play App Signing in Phase 2. Back up offline. The certificate fingerprint is the variable `ANDROID_CERT_SHA256`, which is not secret. |
| `PLAY_SERVICE_ACCOUNT_JSON` | 2 | Service account with release rights for this app only |
| `MSSTORE_TENANT_ID`, `MSSTORE_CLIENT_ID`, `MSSTORE_CLIENT_SECRET`, `MSSTORE_SELLER_ID` | 2 | Partner Center Entra app [W5] (U) |
| `APPLE_DIST_P12`, `APPLE_INSTALLER_P12`, `APPLE_P12_PASSWORD`, `APPLE_PROVISIONING_PROFILE` | 2 (MAS) | |
| `ASC_KEY_P8`, `ASC_KEY_ID`, `ASC_ISSUER_ID` | 2 | App Store Connect API key for upload and notarization; revocable, not tied to a person's password [M4] (V) |
| `DEVELOPER_ID_P12`, `SPARKLE_ED_PRIVATE_KEY` | 2, Mac fallback only | Losing the Sparkle key strands installed users |

## Cost

| Item | Phase 1 | Phase 2, year 1 | Phase 2, later |
|---|---|---|---|
| Apple Developer Program [M1] (V) | $0 | $99 | $99 |
| Google Play developer account | $0 | $25 | $0 |
| Microsoft Store individual account [W1] (V) | $0 | $0 | $0 |
| GitHub Actions, Releases, attestations (public repo) [C1] | $0 | $0 | $0 |
| **Total** | **$0** | **$124** | **$99** |

Fallback costs, only if chosen: Windows direct download $120-300 a year for signing [W2]; nothing extra for the Mac Developer ID path.

## Spikes
ADR 0003 Phase 1 was accepted on 2026-12-28, before RS4 ran. RS4 is tested during the build, with a check by hand before the first release (Amendment 8).

| # | Question | Method | Pass |
|---|---|---|---|
| RS1 | Can a family stay on Play internal testing for good? | Draft app, internal track only; a second family Google account opts in by link, installs, gets two updates | Install and both updates arrive with no production listing (the help page says the opt-in link needs "Published" status [A2]) |
| RS2 | Does a sandboxed Flutter Mac build pass App Store review with drive sign-in? | A build that really signs in (Microsoft and Google loopback PKCE), stores tokens in the keychain and lists drive files, with `network.client` + `network.server`; TestFlight, then submit unlisted | TestFlight install works; sign-in and token refresh work in the sandbox; review passes (guideline 4.8 [M6]). A minimum-functionality (4.2) rejection is inconclusive, not a fail |
| RS3 | Microsoft Store for a family-only app | Free individual account; submit the RS2-equivalent Windows build as MSIX with a `runFullTrust` justification; hidden listing | Certified; installable from a direct link by a Microsoft account and by a Windows user signed in to the app with Google; automatic update on the next submission. A minimum-functionality rejection is inconclusive |
| RS4 | Phase 1 end to end (replaces ST4 in ADR 0001) | The Phase 1 workflow on a test tag, with a hello-world that signs in to Microsoft and Google and stores tokens in the OS store | Three artifacts on a draft Release, attested; each installs on a clean machine with only the one-time prompt; on the ad-hoc Mac build, keychain token storage survives a restart; CI minutes and sizes recorded |

RS4 runs first. Its build and packaging part needs no accounts; its sign-in part moves with the drive tests (Amendment 8d). RS1-RS3 belong to Phase 2: RS1 needs the Play account, RS2 the Apple account (R1, informs R2), RS3 the Microsoft Store account.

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
- [W6] SmartScreen reputation and Smart App Control: https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation
- [W7] Smart App Control FAQ: https://support.microsoft.com/windows/smart-app-control-faq-285ea03d-fa88-4d56-882e-6698afdb7003
- [A5] Limited distribution: https://developer.android.com/developer-verification/guides/limited-distribution
- [A4] Android developer verification in 2027: https://developer.android.com/blog/posts/android-developer-verification-2027 ; FAQ: https://developer.android.com/developer-verification/guides/faq
- [U1] `auto_updater` (Sparkle / WinSparkle): https://pub.dev/packages/auto_updater
- [C1] Artifact attestations: https://docs.github.com/actions/security-guides/using-artifact-attestations-to-establish-provenance-for-builds
- [G1] Google OAuth refresh token expiration (Testing status): https://developers.google.com/identity/protocols/oauth2#expiration
- [C2] Deployment environments and required reviewers: https://docs.github.com/actions/deployment/targeting-different-environments/using-environments-for-deployment
