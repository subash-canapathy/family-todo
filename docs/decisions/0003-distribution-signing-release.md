# 0003. Distribution, signing and release pipeline

- Status: proposed (waits on owner questions R1-R4 and spikes RS1-RS4)
- Gate: architecture
- Spec references: PLAN.md Part B sections 1, 6, 9; Amendments 1, 3b, 4; ADR 0001 (Flutter), ADR 0002 (sync)

## Context
Family ToDo ships a Flutter app on macOS, Windows and Android (ADR 0001), runs no server, and serves one family with one maintainer. The goal is a first release before 2027-06-30. Family members are not technical, so installing and updating must not involve security overrides. Cost and upkeep should be as low as possible.

The details and sources are in [release-pipeline.md](../architecture/release-pipeline.md). V marks a fact checked against an official page in December 2026; U marks one that still needs a spike or a check by the owner. The facts that shape the decision:

- **macOS.** Since macOS 15, Control-click Open no longer gets past Gatekeeper. An app that isn't notarized needs a trip to System Settings > Privacy & Security, likely after every update [M3] (V). Developer ID signing, notarization and keychain access groups all need the paid Apple Developer Program, $99 a year [M1] (V); keychain groups per [M5] (U). Mac App Store builds are sandboxed and reviewed, but not notarized [M2] (V).
- **Windows.** A Microsoft Store developer account is free for individuals since September 2025 [W1] (V). The Store re-signs MSIX packages, so users see no SmartScreen warning [W2] (V). Signing a direct download costs about $120 a year with Azure Artifact Signing (individuals in the US and Canada only) or $150-300 a year for an OV certificate. Either way, new files may get SmartScreen warnings until they build a reputation [W2] (V). An unsigned MSIX won't install without trusting a certificate by hand.
- **Android.** A Play account costs $25 once. A new personal account must run a closed test with 12 testers for 14 days before it can publish to production [A1] (V). The internal testing track takes up to 100 testers by email, needs no full review, isn't searchable, and updates automatically [A2] (V). Android is rolling out developer verification for sideloaded apps: enforcement started in some countries on 2026-09-30 and goes global in 2027. Unverified apps then need a free 20-device account or a slow "advanced" install flow [A3] (V).
- **Updates.** Every store updates apps on its own. Direct downloads need Sparkle on macOS (Flutter `auto_updater`; 1.0.0 is about two years old) with an appcast feed, or a Windows `.appinstaller` file, which fails on redirecting hosts such as GitHub Release assets [W4] (V).
- **CI.** The repository is public, so standard GitHub Actions runners, macOS included, and build-provenance attestations are free [C1] (V for attestations).

## Options considered
| Option | Cost a year | Install and update for family | Upkeep |
|---|---|---|---|
| **A. Stores everywhere**: Microsoft Store, Play internal testing, Mac App Store (unlisted) | $99 (+$25 once) | Store install, automatic updates, no warnings | App review on Mac and Windows; sandbox on Mac |
| **B. Stores for Windows and Android, direct download for Mac**: Developer ID + notarized DMG + Sparkle | $99 (+$25 once) | Clean install; Sparkle updates | Sparkle signing key, appcast on GitHub Pages, aging package |
| **C. Direct downloads everywhere**: signed MSIX, notarized DMG, APK | $220-400 (+ certificate token) | SmartScreen warnings at first; sideloaded APK has no updates and hits the 2027 verification rule | Most: three update mechanisms, certificate renewals |
| **D. Unsigned everywhere** | $0 | Security overrides on every install and update; no keychain access group on Mac | Low, but fails "non-technical family" |

## Decision
Proposed: **Option A, stores everywhere**, with Option B's Mac path as the fallback.

1. **Windows:** an MSIX built with the Flutter `msix` package and submitted to the Microsoft Store on a free individual account. The listing is hidden (installable from a direct link, not searchable). A private audience is not proposed, because it only admits invited Microsoft accounts, and Google-account family members on Windows would need one (U, RS3). No direct-download MSIX.
2. **Android:** an AAB with Play App Signing and an upload key. Family members join the **internal testing** track by email. Production on Play (after the 12-tester, 14-day closed test) happens only if the owner wants a public listing (R3). No sideloaded APKs.
3. **macOS:** a Mac App Store build, unlisted if Apple approves it, tested through TestFlight. If spike RS2 shows review or the sandbox blocks sign-in or keychain use, fall back to **Developer ID + notarized DMG + Sparkle**, with the appcast as a static file on GitHub Pages.
4. **Mixed versions in one family:** stores roll updates out at different times, so family members will run different app versions against the same shared list. This ADR does not settle how that works, because it is a sync and stored-data decision. It requires ADR 0002 / sync-design.md to define forward compatibility before acceptance: how an older app treats a newer `format`, unknown fields and unknown op kinds (preserve, never drop), what happens to its pending outbox (sync requirement 5), and what happens when the owner's app is the older one. That design needs a sync-simulation test with an old and a new app writing the same list. Tracked in issue #38.
5. **Release pipeline** (outline in release-pipeline.md): pushing a `v*` tag runs one workflow that builds, tests, signs and uploads all three platforms. Signing secrets sit in a GitHub `release` environment that only the owner can approve. Pull-request workflows never see them. Every artifact gets a build-provenance attestation. The pipeline is written at the implementation gate. Spike ST4 (ADR 0001) and RS4 prove it first.
6. **Third-party services:** the Microsoft Store, Google Play, the App Store and, for the fallback only, GitHub Pages are distribution channels run by others, not services this project hosts. They hold no task data. This ADR approves them for distribution only, so the "no hosted service" rule stays on record.

## Consequences and tests that prove it
- **Cost:** $99 a year for Apple plus $25 once for Google; $0 for Microsoft and CI. No certificates to renew apart from Apple's, which the Apple account manages.
- **Release time:** Store and App Store reviews add hours to days for each Mac and Windows release. Play internal testing is near-instant. Urgent fixes still wait for review.
- **Sandbox:** the Mac build is sandboxed, so loopback OAuth (ADR 0001) needs `com.apple.security.network.server` in release entitlements alongside `network.client` and `keychain-access-groups`, and file access is limited to the app container (no change, since all data goes through drive APIs).
- **Store paperwork:** each store needs a privacy policy URL and a data-safety or privacy answer. Google OAuth verification (Drive scopes, issue on OAuth scopes) needs a homepage and privacy policy too. A static page on GitHub Pages covers both (R4).
- **Release changes:** this ADR's spike RS4 replaces ADR 0001's ST4 for packaging and CI.
- **Keys:** a lost upload keystore can be reset through Play support; a lost Sparkle key (fallback only) strands existing Mac users. Keep offline backups of every key outside GitHub.
- **Tests:** RS1-RS4 in release-pipeline.md must pass before acceptance. At the implementation gate, the release workflow runs on a test tag and must produce three signed, installable, attested artifacts, and a second tag must update a family test device on each OS without manual steps.

## Owner questions
- **R1.** Accept $99 a year for the Apple Developer Program? Without it, the Mac app needs a security override on every install and update.
- **R2.** For macOS: Mac App Store (store review each release, no update code to maintain), or Developer ID download with Sparkle (no review, we keep a signing key and an update feed)? Recommendation: Mac App Store if RS2 passes.
- **R3.** Keep all three apps family-only (hidden or unlisted listings, Play internal testing), or list them publicly? Public Play listing needs the 12-tester, 14-day closed test. Either way, individual Apple and Play accounts show your legal name as the seller, even on unlisted or test listings, and both stores ask for an EU trader-status declaration.
- **R4.** May GitHub Pages host the privacy policy page (and the Sparkle feed in the fallback)? It is a static page with no task data.
- **Accounts:** you would open, in your name, an Apple Developer Program membership, a Microsoft Store individual developer account (ID and selfie check), and a Google Play developer account. Signing secrets are added by you to the `release` environment.

## Sources
See [release-pipeline.md](../architecture/release-pipeline.md#sources).
