# 0001. Cross-platform application stack

- Status: proposed
- Gate: architecture
- Spec references: PLAN.md Part B sections 4, 5, 6, 7; synchronization acceptance requirements 1-12; Amendments 1-3

## Context
Family ToDo ships on macOS, Windows and Android, with no Web app and no hosting (Amendment 1). It
signs in with Microsoft and Google accounts (Amendment 2), includes Microsoft To Do import, and aims
to ship before 2027-06-30 (Amendment 3). Section 6 needs on every platform: an Android home-screen
widget, OS reminders while the app is closed, Ctrl/Cmd shortcuts, printing to PDF on desktop,
rich-text notes, screen-reader support, multiple accounts, and offline editing. The 12 synchronization
acceptance requirements need a sync engine that is provably correct. The team is the owner plus Claude
sessions. The full comparison and evidence are in
[docs/architecture/stack-comparison.md](../architecture/stack-comparison.md).

## Options considered
1. **Flutter.** One Dart codebase for UI and logic. Android widget and Picker glue in Kotlin. Desktop
   UI is custom-drawn. Windows screen-reader support (UIA) and Windows scheduled notifications not yet
   verified.
2. **React Native with react-native-windows and react-native-macos.** Strong Windows support from
   Microsoft; macOS fork cadence unverified; small Windows module ecosystem.
3. **.NET MAUI.** Native controls, first-party MSAL.NET with WAM. macOS only through Mac Catalyst. No
   built-in printing, rich text or local notifications. Yearly major upgrades (MAUI 10 support ends
   2027-05-11).
4. **Tauri v2.** Rust core and web UI. Maintainers say mobile developer experience is still immature;
   notification plugin documents no scheduling.
5. **Kotlin Multiplatform with Compose Multiplatform.** Best Android integration. Desktop on the JVM:
   Windows accessibility via Java Access Bridge, no MSIX output, no desktop notification scheduling.
6. **Fully native on each platform** (SwiftUI/AppKit, WinUI 3, Jetpack Compose), optionally with a
   shared Rust core. Best fidelity, but three UIs and three sync engines unless the core is shared. Not
   feasible by June 2027 for this team.

## Decision
Proposed: **Flutter**. A single Dart codebase holds the domain model, sync engine, provider clients
and UI. The domain model and sync engine are pure Dart packages with no Flutter dependency.

Platform-native code is limited to a `platform/` layer:
- Kotlin: the Android Glance widget, Google Picker authorization (`PICKER_OAUTH_TRIGGER`), alarms and
  WorkManager.
- Windows: a scheduled-toast helper, if the plugin can't do it.

Sign-in uses OAuth 2.0 authorization code with PKCE through the system browser: Microsoft `consumers`
tenant with `offline_access`; Google Desktop client with loopback redirect on Windows and macOS, and the
Play services authorization API on Android. Tokens are kept only in the OS secure store.

This ADR becomes acceptable only after spikes S1 (reminders while closed), S2 (screen readers incl.
Narrator/NVDA), S3 (sign-in and Picker on 3 OSes x 2 providers) and S4 (Android widget) pass. If S1 or
S2 fails on Windows with no native workaround, re-run S1-S4 on .NET MAUI and bring the result back to
the owner. OAuth scopes, the sync mechanism, reminder delivery and distribution channels are separate
ADRs; this ADR doesn't decide them.

## Consequences and tests that prove it
- Synchronization requirements 1-12 are implemented once, in pure Dart. One shared test suite of
  concurrency, retry, offline and timezone scenarios runs headless on Linux CI; cross-device and
  provider acceptance runs use the same engine on all three OSes.
- Android widget, Picker and alarm code is Kotlin with its own instrumented tests on an emulator in CI.
- Desktop UI is custom-drawn. The design gate must spell out macOS and Windows conventions (Cmd/Ctrl
  shortcuts, macOS menus) and an accessibility test matrix with Narrator, NVDA, VoiceOver and TalkBack.
- Community packages (notifications, printing, rich text, secure storage, MSIX) are pinned and updated
  through Dependabot, each with a fallback (vendor it or write a native channel).
- CI needs macOS and Windows runners for packaging: MSIX, notarized macOS build or App Store package,
  Play AAB (spike S5).
- No hosted service. Reminders use local OS scheduling; Windows scheduled toasts are dropped if the PC
  is off for more than 5 minutes past the time, so the app reconciles missed reminders at launch.
- Risk accepted: Flutter desktop stewardship moved to a partner (Canonical, per news reports). Keeping
  the core free of Flutter dependencies keeps a port to another UI stack possible.
- Proof: S1-S6 spike READMEs with pass/fail results in `spikes/7-*/`.
