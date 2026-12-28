# Stack comparison (issue #7, round 2)

- Gate: architecture (approved 2026-12-18). Decision, accepted 2026-12-28: [ADR 0001](../decisions/0001-cross-platform-stack.md).
- Spec: PLAN.md Part B sections 4, 5, 6, 7, 9; synchronization acceptance requirements 1-12; Amendments 1-4.
- Owner direction (round 2): keep sync simple; one codebase is not required; shortlist only Kotlin/Dart, Go and JS/TS options; no Rust (Tauri out), no .NET MAUI, no Compose Multiplatform. One person plus Claude sessions, aiming to ship before 2027-06-30.
- Evidence checked 2026-12-07. **V** = an official doc says so. **U** = not verified, spike named. **N** = no official support; relies on a community package or our own code.

## What Amendment 4 changes
- Reminders and activity notifications are raised by the running app (an in-app timer plus an immediate local notification). No OS-scheduled alarms, so no exact-alarm permission on Android [C1] and no background workers. Every option can do this.
- Sync is polling only while the app runs, with a full sync at every cold start (sync-design.md). Nothing needs a background runtime, so the choice comes down to UI, OS integration, packaging and how many times we write the sync engine.
- *Amendment 6 (2026-12-08) later added background running: Android OS alarms with a Kotlin receiver and best-effort WorkManager sync, desktop tray / menu-bar presence. Flutter still fits; see [ADR 0004](../decisions/0004-reminders-and-notifications.md).*

## Constraints that hold for every option
1. **Android home-screen widget UI is native.** Flutter's own codelab draws the widget in Kotlin with Android widget XML and passes data from Dart through shared storage [F1] (V). Every option needs a small Kotlin widget that shows the My Day snapshot the app saved last time it ran. Quick-add from the widget opens the app (owner question 3).
2. **Google sign-in and Picker on Android need Kotlin.** Google blocks custom URI schemes for new Android OAuth clients by default and points to its Android SDK [G2] (V). The Android Picker is started through `AuthorizationRequest` with `PICKER_OAUTH_TRIGGER` and returns picked file IDs, multi-select included [G1] (V). On desktop the Picker is a browser OAuth URL whose redirect carries `picked_file_ids` [G1] (V), which works from any stack with a loopback redirect [G3] (V).
3. **Microsoft personal accounts** use auth code + PKCE against the `consumers` or `common` authority. Desktop uses the system browser with a loopback redirect [M1][M2] (V). Android uses MSAL Android or a standard OAuth library.
4. **Sync engine** = pure logic (CRDT join, HLC, reducer, simulated drive) per sync-design.md. It should exist **once**. Two copies double the risk on requirements 3, 7, 8, 11 and 12, because tie-breaks, IDs and time rules must match exactly.

## Options
1. **Flutter everywhere.** Dart UI and engine on Windows, macOS and Android. Kotlin only for the widget and Google sign-in/Picker (and Microsoft sign-in if MSAL Android is used).
2. **Electron desktop + React Native Android, shared TS core.** Two UIs (React DOM, React Native) and one engine.
3. **Electron desktop + Capacitor Android.** One web UI and one TS core; Kotlin Capacitor plugins for the widget and Google.
4. **Electron desktop + native Kotlin Android.** Two UIs and **two engines** (TS and Kotlin) plus shared JSON conformance vectors.
5. **Go.** (a) Wails v3 desktop (Go core + web UI) + gomobile-bound Go core under a Kotlin Android UI; or (b) Fyne everywhere.

## Comparison
Key: + good, ~ workable with extra work, - weak or high risk.

| Criterion | 1 Flutter | 2 Electron + RN | 3 Electron + Capacitor | 4 Electron + Kotlin | 5 Go (Wails / Fyne) |
|---|---|---|---|---|---|
| Sync engines to write | **1** (Dart) | 1 (TS) | **1** (TS) | **2** (TS + Kotlin) | 1 (Go) |
| UIs to write | **1** | 2 | **1** | 2 | 2 (Wails) / 1 (Fyne) |
| Languages | Dart + small Kotlin | TS + Kotlin | TS + small Kotlin | TS + Kotlin (large) | Go + TS + Kotlin / Go + Kotlin |
| Android widget | ~ Kotlin + home_widget [F1] (V) | ~ Kotlin | ~ Kotlin plugin [J7] (V) | + native Glance | ~ Kotlin |
| Notifications while running | ~ community plugin (N) | + Electron [J4] (V) / ~ RN community (N) | + Electron [J4], Capacitor official [J6] (V) | + | ~ (U) |
| Shortcuts, menus | + Shortcuts/Actions [F3] (V); native menu bar macOS only [F4] (V), in-app menus on Windows | + Electron Menu/accelerators [J5] (V) | + same | + | ~ |
| Printing / PDF | ~ `printing` package, all 3 OSes (N) | + Electron print/printToPDF [J2] (V); ~ RN | + Electron [J2] (V); ~ Android WebView print via small plugin (U) | + / + PrintManager | - (U) |
| Rich-text notes | ~ community editor, e.g. flutter_quill (N); ST1 | + web editors / - RN has none built in | **+ one web editor everywhere** | ~ two editors | - Fyne: no editor found (U) |
| Screen readers | ~ Flutter semantics; VoiceOver, TalkBack, Narrator/NVDA listed [F2] (V); desktop depth ST1 | + Chromium on desktop | + Chromium desktop, Android WebView | + | - Fyne API only since v2.8 [O3] (V), coverage U |
| Multi-account, wrong-identity guard | + in our core | + | + | ~ twice | + |
| OAuth PKCE MS + Google | ~ loopback on desktop + Kotlin on Android | + MSAL Node [M2] (V) + Kotlin | + MSAL Node [M2] + Kotlin plugin | + MSAL Node + MSAL Android | ~ x/oauth2 + Kotlin |
| Secure token storage | ~ flutter_secure_storage (N) over Keychain / Credential Manager / Keystore | + safeStorage [J1] (V) + Keystore glue | + safeStorage [J1] + Keystore plugin (N) | + | ~ |
| Offline SQLite | + one driver everywhere, `sqlite3` package (N) | ~ two drivers | ~ two drivers (U / N) | ~ two | + modernc / gomobile (U) |
| Windows packaging | + MSIX via `msix` package, Store or own site [F5] (V) | + Forge MSIX maker / winapp [J3] (V) | + same | + | ~ Wails MSIX guide [O1] (V, beta) |
| macOS: notarize / Mac App Store | + [F6] (V) | + MAS guide [J8] (V) | + same | + | ~ (U) |
| Play | + [F7] (V) | + | + | + | ~ gomobile experimental [O2] (V) |
| Footprint | + small native binary (size U, ST4) | - Electron ships Chromium (size U, ST4) | - desktop same; + Android uses system WebView | - desktop | + Fyne / ~ Wails uses system WebView |
| CI on GitHub Actions | + one toolchain; engine tests on Linux | ~ two toolchains | ~ Node + Gradle | ~ Node + Gradle, double engine tests | ~ |
| Maintenance (1 person) | **+ one toolkit, one engine** | - two UIs | + one UI, two shells | - two of everything | - beta/experimental pieces |
| Timeline to 2027-06-30 | + | - | + | - | - |
| Sync requirements 1-12 | + engine once (pure Dart) | + | + | ~ divergence risk on 3, 7, 8, 11, 12 | ~ |
| Time zones (requirement 11) | ~ IANA zones via `timezone` package (N) | ~ Intl (U for Temporal) | ~ same | + java.time | + Go `time` |
| Operating cost | Store accounts only; no hosting | same | same | same | same |

## Why not 2, 4, 5
- **2:** the UI is built twice, and React Native has no rich-text editor, so it would need a WebView editor anyway. Option 3 gets the same shared core with one UI.
- **4:** two sync engines go against "implement once". Matching tie-breaks, hashes and recurrence IDs across languages is exactly where requirements 3, 7 and 12 break.
- **5:** Wails v3 is in beta and its Android support is experimental [O1]. Go Mobile calls itself experimental [O2]. Fyne's accessibility API only arrived in v2.8 [O3], and no rich-text editor was found. Option 5a also means three languages and two UIs.

## Recommendation
**Option 1, Flutter everywhere**, with Kotlin only for the Android widget and Google sign-in/Picker (and MSAL Android if spike ST2 prefers it). One toolkit, one UI, one pure-Dart sync engine (matches sync-design.md), one SQLite driver, small installers. Engine tests run on Linux CI.

**Fallback: Option 3 (Electron + Capacitor, shared TS core).** Switch if ST1 shows Flutter desktop rich text, printing or screen-reader support is not good enough. Option 3 wins on rich text, printing and desktop accessibility. It costs a desktop download that ships its own Chromium (size measured in ST4), two SQLite and token-storage adapters, and two app shells. The sync design carries over unchanged (TS instead of Dart).

## Risks
| Risk | Mitigation |
|---|---|
| Rich text, printing, secure storage, notifications and SQLite in Flutter rely on community packages (N) | ST1/ST2; pin versions; keep each behind a small interface so a package can be swapped |
| Flutter desktop draws its own widgets; menu bar native only on macOS [F4] | Owner question 1; design gate sets platform conventions |
| Desktop screen-reader quality (NVDA/Narrator, VoiceOver) | ST1 pass criteria; accessibility matrix at the design gate |
| Kotlin glue (widget, Google AuthorizationClient + Picker) must stay in step with Dart | Keep it under ~500 lines behind a narrow message-channel API; ST2/ST3 |
| Windows token storage protects against other users, not other apps of the same user | Accept for v1; document in security notes |
| Store signing/notarization slows releases | ST4 builds all three signed artifacts in CI before the implementation gate |

## Owner questions
1. Flutter draws its own controls, so on desktop it looks consistent across platforms but not identical to native Windows/macOS apps. Acceptable?
2. For the first release, do you want the Microsoft Store and Mac App Store, or are direct downloads (signed MSIX, notarized DMG) plus Google Play enough? Stores add review time and account fees but handle updates. Moved to [ADR 0003](../decisions/0003-distribution-signing-release.md): GitHub Release builds first, stores later (questions R1-R3).
3. Is it OK if the widget's "add task" button opens the app's quick-add screen rather than saving from the widget itself while the app is closed?
4. If spike ST1 fails, do you accept switching to Electron + Capacitor, with its larger desktop download?

## Spikes (throwaway code in `spikes/`, about 2 days each)
| # | Question | Method | Pass / fail |
|---|---|---|---|
| ST1 | Can Flutter desktop deliver rich-text notes, printing/PDF and screen-reader access? | Notes editor with bold, italic, underline, numbered list; print a list with steps and notes and save as PDF; operate both with NVDA and Narrator, VoiceOver, TalkBack | All formatting reachable by keyboard and announced; PDF correct on 3 OSes; else fall back to Option 3 |
| ST2 | Sign-in and Picker glue | Desktop loopback PKCE for Microsoft `consumers` and Google; Android Kotlin `AuthorizationClient` with multi-file Picker, plus MSAL Android vs plain PKCE; tokens in OS stores; two accounts | Refresh survives restart on 3 OSes; picked IDs in one step; no cross-account token use |
| ST3 | Widget without the app running | Kotlin widget reads a My Day snapshot written by Dart; tap opens task or quick-add | Shows last-synced data after the app is killed; opens the right screen; TalkBack labels present |
| ST4 | Packaging and CI | GitHub Actions: signed MSIX, notarized DMG + sandboxed Mac App Store build, Play internal-track AAB; record size and CI minutes; same for an Electron hello-world | All install on clean machines; sizes and CI minutes recorded |

## Sources
- [C1] https://capacitorjs.com/docs/apis/local-notifications
- [F1] https://codelabs.developers.google.com/flutter-home-screen-widgets
- [F2] https://docs.flutter.dev/ui/accessibility/assistive-technologies
- [F3] https://docs.flutter.dev/ui/interactivity/actions-and-shortcuts
- [F4] https://api.flutter.dev/flutter/widgets/PlatformMenuBar-class.html
- [F5] https://docs.flutter.dev/platform-integration/windows/building
- [F6] https://docs.flutter.dev/deployment/macos
- [F7] https://docs.flutter.dev/deployment/android
- [G1] https://developers.google.com/workspace/drive/picker/guides/desktop-mobile-picker
- [G2] https://developers.googleblog.com/en/improving-user-safety-in-oauth-flows-through-new-oauth-custom-uri-scheme-restrictions/
- [G3] https://developers.google.com/identity/protocols/oauth2/native-app
- [M1] https://learn.microsoft.com/en-us/entra/identity-platform/v2-oauth2-auth-code-flow
- [M2] https://learn.microsoft.com/en-us/entra/identity-platform/tutorial-v2-nodejs-desktop
- [J1] https://www.electronjs.org/docs/latest/api/safe-storage
- [J2] https://www.electronjs.org/docs/latest/api/web-contents
- [J3] https://learn.microsoft.com/en-us/windows/apps/dev-tools/winapp-cli/guides/electron-packaging
- [J4] https://www.electronjs.org/docs/latest/api/notification
- [J5] https://www.electronjs.org/docs/latest/api/menu
- [J6] https://capacitorjs.com/docs/apis/local-notifications
- [J7] https://capacitorjs.com/docs/android/custom-code
- [J8] https://www.electronjs.org/docs/latest/tutorial/mac-app-store-submission-guide
- [O1] https://docs-preview.wails.io/status/
- [O2] https://pkg.go.dev/golang.org/x/mobile
- [O3] https://docs.fyne.io/api/v2/fyne/accessible/
- Community packages (N), pinned at implementation: printing, sqlite3, flutter_quill, flutter_secure_storage, flutter_local_notifications, timezone (pub.dev)
