# 0001. Cross-platform stack

- Status: accepted (owner, 2026-12-28, with the implementation gate; kept by the owner after ST1 the same day, with two screen-reader limits: PLAN.md Amendment 12) (owner chose Flutter as the lead stack, 2026-12-07; ST1 and ST3 become automated functional tests during implementation, ST1 first, and ST4 is replaced by RS4: PLAN.md Amendment 8)
- Gate: architecture
- Spec references: PLAN.md Part B sections 4, 5, 6, 7, 9; synchronization acceptance requirements 1-12; Amendments 1-4

## Context
Family ToDo ships on macOS, Windows and Android (Amendment 1), with no server, and each user's drive is the source of truth. Amendment 4 limits reminders, activity notifications and sync to while the app is running, with a full sync on every cold start, so the stack needs no background runtime or OS-scheduled notifications. *Amendment 6 (2026-12-08) changes this: see [ADR 0004](0004-reminders-and-notifications.md).*

The sync engine is pure logic (sync-design.md, ADR 0002) and should be written once. One person plus Claude sessions maintain it, aiming to ship before 2027-06-30. The owner shortlisted Kotlin/Dart, Go and JS/TS stacks and excluded Rust (Tauri), .NET MAUI and Compose Multiplatform. A single codebase is not required.

Facts that hold for every option (details and URLs in [stack-comparison.md](../architecture/stack-comparison.md)):
- The Android home-screen widget UI must be native Kotlin.
- Google sign-in and the Drive Picker on Android go through Google's Android `AuthorizationClient` (custom URI schemes are blocked for new Android clients), which means Kotlin.
- On desktop, both providers use system-browser PKCE with a loopback redirect, and the Google Picker is a browser OAuth URL that returns the picked file IDs.

## Options considered
1. **Flutter everywhere** (Dart UI + engine; Kotlin for the widget and Google sign-in/Picker).
2. **Electron desktop + React Native Android** with a shared TS core: two UIs; React Native has no rich-text editor.
3. **Electron desktop + Capacitor Android**: one web UI and one TS core; best rich text, printing and desktop accessibility; desktop download ships its own Chromium; two SQLite and token-storage adapters.
4. **Electron desktop + native Kotlin Android**: two UIs and two sync engines, risking divergence on requirements 3, 7, 8, 11 and 12.
5. **Go**: Wails v3 is in beta with experimental Android support; Go Mobile is experimental; Fyne's accessibility API is new and it has no rich-text editor.

## Decision
**Option 1, Flutter**, for macOS, Windows and Android.
- One Dart codebase for the UI, the sync engine (pure Dart, no Flutter imports) and storage. Local store: SQLite through one driver on all three OSes.
- Kotlin only for the Android widget (reads a My Day snapshot the app writes), Google `AuthorizationClient` sign-in and Picker, and Microsoft sign-in on Android if spike ST2 prefers MSAL Android. Each sits behind a narrow message-channel interface.
- Desktop sign-in: system browser + loopback PKCE for Microsoft (`consumers` or `common`) and Google; desktop Picker via the browser URL flow.
- Tokens in the OS store: Keychain, Windows Credential Manager, Android Keystore.
- Reminders and activity notifications: in-app timers raising immediate local notifications while the app runs; no exact-alarm permission and no background workers (Amendment 4). *Superseded for background running by Amendment 6 and [ADR 0004](0004-reminders-and-notifications.md): Android OS alarms with a Kotlin receiver and best-effort WorkManager sync; desktop tray / menu-bar presence.*
- Distribution: MSIX (Store or signed download), notarized macOS app (Mac App Store per owner answer), Google Play. Builds and tests run on GitHub Actions.
- **Fallback:** Option 3 (Electron + Capacitor, TS core) if spike ST1 fails. ADR 0002 and its test plan carry over with TS in place of Dart.

*Accepted on 2026-12-28 before the spikes ran (Amendments 8 and 11). ST1 decides whether Flutter stays, by the rule for stop point 1 in the build plan; the other spikes are tests during the build and before release.* *Amendment 7 (2026-12-18): ST2's real-account legs (Microsoft and Google sign-in with two accounts, the Picker) move with the storage spikes to the release gate; see [spikes/8-9-drive-storage](../../spikes/8-9-drive-storage/README.md).* No package manifest or app code is added before the implementation gate.

## Consequences and tests that prove it
- The sync engine exists once. Its simulation suite (ADR 0002, requirements 1-12) runs as plain Dart tests on Linux CI; nightly provider tests run the same engine on Windows, macOS and Android.
- Two languages: Dart plus a small Kotlin layer, with Android instrumented tests on CI for the widget and the `AuthorizationClient` channel.
- Rich text, printing/PDF, secure storage, notifications, SQLite and time zones depend on community packages, each wrapped behind an interface and pinned; ST1 and ST2 must pass first.
- Desktop controls are drawn by Flutter, not native. The native menu bar exists only on macOS; Windows uses in-app menus. Keyboard shortcuts (PLAN.md section 6) are tested per OS.
- **Oldest supported systems (owner, 2026-12-28):** Windows 11, macOS 26 and Android 10 (API 29). Older ones are not supported or tested. The project setup sets the macOS and Android minimums in the build. The Windows zip has no installer to check the version, so Windows 10 is unsupported but not blocked.
- Accessibility: the design gate defines the screen-reader matrix (NVDA/Narrator, VoiceOver, TalkBack); ST1 sets the minimum bar. No daily screen-reader user is available to test (owner, 2026-12-28); the owner or a helper does the hand checks from written steps.
- **ST1 so far (2026-12-28, [results](../evals/st1-test-app.md#results-2026-12-28)):** with NVDA on Windows, rows, regions, states and all four note formats are spoken and the print window works. Headings are not exposed on
  Windows, nor by its source on macOS, and moving through typed text is silent on Windows, in Flutter's own text field too. By the rule for stop point 1 that meant the fallback; the owner kept Flutter and accepted both limits (PLAN.md Amendment 12), because the rest works and no daily screen-reader user is known. VoiceOver, Narrator and TalkBack are not tested yet.
- No hosting cost. Store accounts and signing certificates are the only operating costs.
- Background reminders after the app closes (a later release item) would need native Android alarm and desktop scheduling work; this ADR does not cover that.
- Tests: ST1 (rich text, print/PDF, screen readers on 3 OSes), ST2 (PKCE + Picker + token storage, two accounts), ST3 (widget after app is killed), ST4 (signed MSIX, notarized/MAS build, Play AAB in GitHub Actions; sizes recorded).
