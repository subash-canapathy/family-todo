# Cross-platform stack comparison (issue #7)

- Gate: architecture (in progress). Proposed decision: [ADR 0001](../decisions/0001-cross-platform-stack.md).
- Spec: PLAN.md Part B sections 4, 5, 6, 7, the synchronization acceptance requirements, Amendments 1-3.
- Evidence checked 2026-12-07. **V** = an official doc says so. **U** = unverified, with a spike proposed.
  **N** = third-party news, not official.

## What decides this
1. **One sync engine.** Acceptance requirements 1-12 are the riskiest part of the product. A stack that
   lets the sync engine, local store and provider clients be written and tested **once** removes most of
   the risk of three diverging implementations.
2. **OS features no stack covers alone.** Every option needs some platform-native code for the
   Android home-screen widget (AppWidget/Glance in Kotlin) and the Android Google Picker
   (`AuthorizationRequest` with `PICKER_OAUTH_TRIGGER`) [9][23]. The real questions are how much glue
   each stack needs and whether its desktop side is any good.
3. **Time.** About 29 weeks remain until 2027-06-30, and the design gate still has to happen. The team
   is one owner plus Claude sessions.
4. **No hosting** (CLAUDE.md). Every option below runs without a server. Reminders while the app is
   closed rely on **local OS scheduling**. Change detection relies on polling. Push stays out of scope
   unless an ADR from #11 says otherwise.

## Platform facts that apply to every stack
| Need | Platform mechanism | Status |
|---|---|---|
| Windows reminder while app closed | `ScheduledToastNotification` fires "regardless of whether your app is running", but is **dropped if the PC is off for more than 5 minutes past the time**. A background time trigger is recommended for guaranteed delivery [20] | V |
| Android exact reminders | `SCHEDULE_EXACT_ALARM` is denied by default for new installs on Android 14+. `USE_EXACT_ALARM` is only for calendar or alarm-clock apps, enforced by Play policy [21]. Whether a to-do app qualifies is unknown | V / U (policy fit) |
| Android background sync | WorkManager periodic work has a 15-minute minimum [22] | V |
| macOS reminders while closed | UNUserNotificationCenter calendar triggers are delivered by the OS | U (spike S1) |
| macOS background polling (Mac App Store sandbox) | Login items/agents in Mac App Store apps are unclear | U (owner question Q1) |
| Microsoft sign-in without MSAL | Authorization code flow with PKCE for public clients, `consumers` tenant for personal accounts. Refresh tokens need `offline_access` [25] | V |
| Google sign-in on desktop | Loopback redirect still supported for **Desktop** OAuth clients (deprecated only for Android/iOS/Chrome clients) [24] | V |
| Google Picker | Desktop: opens in the system browser and returns `picked_file_ids` on the redirect. Android: `AuthorizationRequest` with `PICKER_OAUTH_TRIGGER`. Only `drive.file` is allowed [23] | V |

Consequence: sign-in can use standard OAuth 2.0 with PKCE through the system browser on every stack
(RFC 8252 pattern), without depending on an MSAL or Google SDK binding for each framework. On Android,
Google needs the native Play services authorization API, which is a small piece of Kotlin.

## Options table
Key: + good, ~ workable with native glue, - gap or high risk. Numbers in brackets point to Sources.

| Criterion | Flutter | React Native (+RNW, RN-macOS) | .NET MAUI | Tauri v2 | KMP + Compose MP | Fully native x3 |
|---|---|---|---|---|---|---|
| Shared code | UI and logic in Dart | UI and logic in TS | UI and logic in C# | Rust core + web UI | Logic and UI in Kotlin; desktop on the JVM | None (or shared Rust core via UniFFI) |
| macOS UI | ~ custom-drawn; native menu bar via `PlatformMenuBar` [5] | ~ RN-macOS fork, cadence U | - Mac Catalyst (iPad-style), macOS 14+ [13] | ~ WKWebView | ~ JVM/Skia, no native menus | + AppKit/SwiftUI |
| Windows UI and shortcuts | ~ custom-drawn; `Shortcuts` widget, no native menu bar [5] | + Microsoft-maintained; 0.85 New Architecture only, WinAppSDK 1.8 [10] | + WinUI 3 [13] | ~ WebView2 | ~ JVM/Skia | + WinUI 3 |
| Android widget | ~ native Kotlin widget fed by `home_widget` [9] | ~ native Kotlin | ~ C# AppWidgetProvider, no Glance | ~ native Kotlin | + Glance, same language [26] | + Glance |
| Reminders while closed | ~ `flutter_local_notifications` covers macOS and Android; Windows scheduling **U**, cancel needs MSIX identity [7] | ~ community libraries, U | ~ community plugin, U; WinRT callable from C# | - notification plugin documents no scheduling [17] | - no desktop scheduling API; native interop, U | + direct OS APIs |
| Printing / PDF | + `printing` package (Win, macOS, Android) [8] | ~ per-platform modules, U | - no MAUI API | ~ webview print; macOS U | ~ AWT on desktop, PrintManager on Android | + native |
| Rich-text notes | ~ community editors; accessibility U | ~ community | - none built in | + mature HTML editors | ~ community | + native text views |
| Screen readers | ~ TalkBack, VoiceOver. Windows UIA (Narrator/NVDA) depends on engine build flag [2]; shipping status U | + native controls on Windows | + native controls | + ARIA via platform webview | - Windows via Java Access Bridge, off by default [18] | + best |
| Microsoft sign-in | ~ PKCE + system browser; no official MSAL | ~ same | + MSAL.NET, WAM supports personal accounts [14][15] | ~ PKCE + browser | ~ MSAL Android; PKCE on desktop | + MSAL / WAM |
| Google sign-in + Picker | ~ `google_sign_in` lacks Windows [6]; desktop loopback [24]; Kotlin Picker glue on Android | ~ same | ~ Android binding, U | ~ same | + Android native; loopback on desktop | + |
| Secure tokens | ~ Keychain/DPAPI/Keystore plugins, U | ~ | + platform APIs | ~ OS keyring crates, U | ~ | + |
| Offline store | + SQLite (drift/sqflite) | + SQLite | + SQLite | + SQLite (Rust) | + SQLDelight/Room KMP | ~ three stores |
| Packaging | ~ MSIX via `msix` package; App Store and Play supported | ~ | + MSIX built in; App Store via Catalyst; Play | ~ MSI/NSIS; mobile CI immature [16] | - no MSIX, no cross-builds [19] | + each native |
| Maturity / maintenance | ~ Google owns Flutter; desktop stewardship moved to Canonical (N) [3][4] | ~ small Windows ecosystem (N) [11]; RN-macOS U | - yearly major upgrades; MAUI 10 support ends 2027-05-11 [12] | - Tauri says mobile DX still immature [16] | ~ CMP desktop is young | + stable APIs, 3x upkeep |
| One owner + Claude | + one language, headless tests on Linux CI | + TS, but 3 native toolchains | + C# | ~ Rust + TS + Kotlin | + Kotlin | - Swift + C# + Kotlin |
| June 2027 feasibility | **Plausible** | At risk (macOS) | At risk (Mac, gaps) | At risk (Android) | At risk (desktop) | **Not plausible** |

### Effect on synchronization acceptance requirements
- **1-4, 6-8, 12 (merge, deletion, idempotency, recurrence, integrity, convergence):** every shared stack
  implements and tests these once. Fully native means three implementations that must behave
  identically, a real chance of divergence for 3, 4, 7 and 12.
- **5, 10 (offline queue, interrupted uploads, corrupt files):** stack-neutral; all options have
  transactional SQLite.
- **9 (revocation):** stack-neutral; depends on provider error handling.
- **11 (time and timezone):** every option needs an IANA timezone database. Covered by the sync ADR's tests.

### OAuth scope and verification cost
The stack makes no difference. Scopes come from the sharing ADRs (#8/#9). The stack only affects how
much glue is needed for the Picker flow.

### Operating cost
No hosting in any option. Fixed costs are store and signing fees: Apple Developer Program, Google Play
registration, and Microsoft Store registration or a Windows signing certificate. Amounts are **U**;
confirm in S5.

## Recommendation
**Flutter**, with native code in a small `platform/` layer:
- Kotlin: Glance widget, Picker authorization, exact-alarm handling, WorkManager.
- Windows: a scheduled-toast helper if the plugin fails S1.
- Swift only if needed.

Second choice: **.NET MAUI** (native controls, first-party MSAL with WAM; against it: Mac Catalyst,
printing and rich text by hand, forced yearly upgrades). Third: **KMP + Compose Multiplatform** (best
on Android, weak desktop accessibility, MSIX and notifications). Tauri and React Native are rejected for
Android and macOS maturity respectively. Fully native is rejected on timeline and the triplicated sync
engine. The recommendation stands only if spikes S1-S4 pass. If S1 or S2 fails on Windows with no
workaround, re-run the same spikes on MAUI before the gate closes.

## Risks
- Flutter's Windows accessibility depends on the UIA build flag [2] (S2).
- Custom-drawn desktop UI may feel non-native; the design gate must define Mac/Windows conventions.
- Flutter desktop stewardship changed hands (N) [4]. Mitigation: keep the sync engine and domain model
  as pure Dart with no Flutter dependency, so they stay portable.
- Rich-text editor and printing come from community packages; pin versions, keep a vendoring plan.
- Android exact alarms: Play may reject `USE_EXACT_ALARM` for a to-do app [21]. Fallback: ask for
  `SCHEDULE_EXACT_ALARM` or accept inexact reminders. Settled in ADR for #11.
- Windows scheduled toasts are dropped if the PC is off for more than 5 minutes [20]; reconcile missed
  reminders at launch.
- Timeline: full parity on 3 OSes and 2 providers plus import in about 29 weeks is tight on **any** stack.

## Open questions for the owner
- Q1. macOS distribution: Mac App Store, notarized direct download, or both?
- Q2. Windows distribution: Microsoft Store only, or also direct MSIX/EXE (needs a signing certificate)?
- Q3. Is a custom-drawn UI (Flutter) acceptable, or must controls look native on each desktop OS?
- Q4. If June 2027 slips, which platform and provider pair ships first?
- Q5. Minimum OS versions (Windows 10 or 11 only, macOS version, Android API level)?
- Q6. Which language would you rather read and review: Dart, C# or Kotlin?

## Spikes (in `spikes/7-<slug>/`, throwaway)
| # | Question | Method | Pass / fail |
|---|---|---|---|
| S1 | Do reminders fire with the app closed? | Schedule 3 reminders on Windows (MSIX), macOS, Android 14+; quit the app, reboot Android, cancel one | Pass: all fire on time, cancelled one doesn't, Android survives reboot |
| S2 | Do screen readers work on desktop? | List, task detail, rich-text note; Narrator + NVDA, VoiceOver, TalkBack | Pass: every control named, logical focus order, all actions reachable |
| S3 | Sign-in and Picker on all 3 OSes? | Microsoft personal account with PKCE; Google desktop loopback + Android AuthorizationRequest; Picker returns IDs; tokens in OS secure store; silent refresh after restart | Pass on 3 OSes x 2 providers |
| S4 | Android widget with shared data? | Glance widget shows My Day from the app's SQLite store, quick-add, open list; WorkManager poll | Pass: widget updates within one poll and quick-add syncs |
| S5 | CI packaging and costs? | GitHub Actions: signed MSIX, notarized macOS build, Play AAB | Pass: green builds; record minutes and fees |
| S6 | Print to PDF? | List with steps and notes to PDF on Windows/macOS, Android print | Pass: readable output, notes included |

## Sources
[1] https://docs.flutter.dev/ui/accessibility/assistive-technologies
[2] https://flutter.googlesource.com/mirrors/flutter/+/HEAD/docs/platforms/desktop/windows/Accessibility-on-Windows.md
[3] https://flutter.dev/blog/flutter-darts-2026-roadmap
[4] (N) https://www.omgubuntu.co.uk/2026/05/flutter-desktop-canonical-maintained
[5] https://api.flutter.dev/flutter/widgets/PlatformMenuBar-class.html
[6] https://pub.dev/packages/google_sign_in
[7] https://pub.dev/packages/flutter_local_notifications
[8] https://pub.dev/packages/printing
[9] https://codelabs.developers.google.com/flutter-home-screen-widgets
[10] https://devblogs.microsoft.com/react-native/react-native-windows-v0-85-is-here/
[11] (N) https://www.devclass.com/development/2026/01/20/microsoft-updates-react-native-for-windows-developers-ask-why-not-use-maui/4079595
[12] https://dotnet.microsoft.com/en-us/platform/support/policy/maui
[13] https://learn.microsoft.com/dotnet/maui/supported-platforms
[14] https://learn.microsoft.com/entra/msal/dotnet/acquiring-tokens/using-web-browsers
[15] https://learn.microsoft.com/en-us/entra/msal/dotnet/acquiring-tokens/desktop-mobile/wam
[16] https://v2.tauri.app/blog/tauri-20/
[17] https://v2.tauri.app/ko/plugin/notification/
[18] https://kotlinlang.org/docs/multiplatform/compose-desktop-accessibility.html
[19] https://kotlinlang.org/docs/multiplatform/compose-native-distribution.html
[20] https://learn.microsoft.com/en-us/windows/apps/develop/notifications/app-notifications/app-notifications-scheduled
[21] https://developer.android.com/about/versions/14/changes/schedule-exact-alarms
[22] https://developer.android.com/guide/background/persistent/getting-started/define-work
[23] https://developers.google.com/workspace/drive/picker/guides/desktop-mobile-picker
[24] https://developers.google.com/identity/protocols/oauth2/resources/loopback-migration
[25] https://learn.microsoft.com/en-us/entra/identity-platform/v2-oauth2-auth-code-flow
[26] https://developer.android.com/codelabs/glance
