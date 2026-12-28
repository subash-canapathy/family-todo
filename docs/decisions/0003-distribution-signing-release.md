# 0003. Distribution, signing and release pipeline

- Status: accepted for Phase 1 (owner, 2026-12-28; RS4 is tested during the build and before the first release, PLAN.md Amendment 8). Phase 2 stays a proposal until the owner answers R1-R3 and spikes RS1-RS3 have run
- Gate: architecture
- Spec references: PLAN.md Part B sections 1, 6, 9; Amendments 1, 3b, 4, 6, 8, 11; ADR 0001 (Flutter), ADR 0002 (sync)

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
| **D. Unsigned or self-signed builds on GitHub Releases** | $0 | One security prompt per install; manual updates; no keychain access group on Mac | Lowest; fine for early family use, not for the long run |

## Decision
In two phases. **Owner decision (2026-12-08): build the apps as GitHub artifacts first and leave store publishing for later.**

### Phase 1: GitHub Release builds (now through first family use)
No store accounts, no Apple membership, no certificates to buy. Cost: $0.

1. **Where builds go:** pushing a `v*` tag runs one release workflow on GitHub Actions. It builds all three platforms and attaches them to a GitHub Release on this public repository. Release assets don't expire and anyone in the family can download them without a GitHub account. (Workflow run artifacts are not used for this: they expire and need a GitHub sign-in.)
2. **Android:** a release APK, signed with our own app signing key kept in the `release` environment. Android installs only signed APKs. Keeping one key from the start means a later move to Play can hand this key to Play App Signing, so existing installs keep updating (U, check at Phase 2). Family members allow "install unknown apps" once. Android's developer verification for sideloaded apps (enforcement global in 2027 [A3]) applies from then on; the free limited-distribution account (up to 50 devices as of December 2026) covers a family, so registering is a Phase 1 task before that date (U: date and steps).
3. **Windows:** a zip of the Flutter Windows build (portable app folder). Windows shows a SmartScreen warning on first run ("More info" > "Run anyway"). Windows 11 PCs with Smart App Control on block an unsigned app outright (found 2026-12-28, [W6]). An MSIX is not used in Phase 1: it won't install unless signed by a trusted certificate.
4. **macOS:** an ad-hoc signed `.app` in a zip or DMG. On macOS 15 and later, each new download needs System Settings > Privacy & Security > "Open Anyway" once [M3]. Whether keychain token storage works in an ad-hoc build is part of spike RS4 (U); if it doesn't, Phase 2's Apple membership moves earlier.
5. **Updates:** no auto-update. The app checks the GitHub Releases API at startup and shows "a new version is available" with a link to the release. No server is involved. Family members download and install updates by hand.
6. **Security:** every artifact gets a build-provenance attestation [C1] and a SHA-256 checksum in the release notes. Only the owner can create `v*` tags, and the release job runs in a `release` environment that needs the owner's approval.

### Phase 2: store publishing (later, owner decides when)
The recommended target when the family is ready for store installs and automatic updates: **stores everywhere**, as in Option A.
- **Windows:** MSIX in the Microsoft Store (free individual account), hidden listing.
- **Android:** AAB on Google Play internal testing ($25 once), reusing the Phase 1 key.
- **macOS:** Mac App Store, unlisted ($99 a year), with Developer ID + notarized DMG + Sparkle as the fallback.

Questions R1-R3 below decide the details at that point. Nothing in Phase 1 blocks Phase 2.

### Both phases
- **Mixed versions in one family:** members will run different app versions against the same shared list, more so with manual updates. This ADR does not settle how that works, because it is a sync and stored-data decision. Issue #38 settles it, before the list file format is built (build plan task 2.1b) and so before any release: how an older app treats a newer `format`, unknown fields and unknown op kinds (preserve, never drop), what happens to its pending outbox (sync requirement 5), and what happens when the owner's app is the older one. Tracked in issue #38.
- **Privacy policy (owner decision, 2026-12-08):** a Markdown file in this repository, `PRIVACY.md`, linked by its GitHub URL. It is written at the implementation gate, before the first family release, when the app's data handling is final. No GitHub Pages site is needed now.
- **Third-party services:** GitHub Releases (Phase 1) and the Microsoft Store, Google Play, the App Store and GitHub Pages for the Mac fallback's update feed (Phase 2) are distribution channels run by others, not services this project hosts. They hold no task data. This ADR approves them for distribution only, so the "no hosted service" rule stays on record.

## Consequences and tests that prove it
- **Cost:** Phase 1 is $0. Phase 2 is $99 a year for Apple plus $25 once for Google.
- **Family experience in Phase 1:** a one-time security prompt per install on each OS, and manual updates. Acceptable for early family use; Phase 2 removes both.
- **Google sign-in in Phase 1:** while the Google OAuth consent screen stays in "Testing" status, refresh tokens for Drive scopes expire after 7 days, so Google users would sign in weekly [G1] (V). Moving the consent screen to production, which may need the privacy policy URL, belongs to the OAuth scopes ADR, not this one (U).
- **Keys:** keep an offline backup of the Android key outside GitHub. Losing it means family members uninstall and reinstall to update.
- **Release changes:** spike RS4 replaces ADR 0001's ST4 for packaging and CI.
- **Tests:** RS4 is split (Amendment 8). During the build, an automated test runs the release workflow on a test tag; it must produce three installable, attested artifacts on a GitHub Release, and an older build must show the "new version available" notice. Whether an ad-hoc signed Mac build keeps a stored secret over a restart is tried early (build plan task 1.2d). Before the first release, by hand: each build installs and opens on a clean machine with only the one-time prompt, and Microsoft and Google sign-in work in it. RS1-RS3 run only when Phase 2 starts.

## Owner questions (Phase 2, not needed now)
- **R1.** Accept $99 a year for the Apple Developer Program? Without it, the Mac app keeps needing a security override on every install and update.
- **R2.** For macOS: Mac App Store (store review each release, no update code to maintain), or Developer ID download with Sparkle (no review, we keep a signing key and an update feed)? Recommendation: Mac App Store if RS2 passes.
- **R3.** Keep all three apps family-only (hidden or unlisted listings, Play internal testing), or list them publicly? Public Play listing needs the 12-tester, 14-day closed test. Either way, individual Apple and Play accounts show your legal name as the seller, and both stores ask for an EU trader-status declaration.
- **Accounts:** you would open, in your name, an Apple Developer Program membership, a Microsoft Store individual developer account (ID and selfie check), and a Google Play developer account.

## Sources
See [release-pipeline.md](../architecture/release-pipeline.md#sources).
