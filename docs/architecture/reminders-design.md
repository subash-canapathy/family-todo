# Reminders and notifications design (issue #11)

- Gate: architecture (approved 2026-12-18). Decision, accepted 2026-12-28: [ADR 0004](../decisions/0004-reminders-and-notifications.md).
- Spec: PLAN.md Part B sections 1, 3, 4, 5, 6, 9; synchronization acceptance requirements 3, 6, 11, 12; Amendments 4, 5 and **6**.
- Builds on [ADR 0001](../decisions/0001-cross-platform-stack.md) (Flutter, thin Kotlin on Android), [ADR 0002](../decisions/0002-sync-mechanism.md) / [sync-design.md](sync-design.md) (`recentOps`, personal doc, HLC) and [ADR 0003](../decisions/0003-distribution-signing-release.md) (Phase 1 distribution: unsigned Windows zip, sideloaded Android APK, ad-hoc signed macOS app; stores in Phase 2).
- Evidence checked 2026-12-07/08. **V** = an official doc says so. **C** = community source or known API not re-read. **U** = unverified, spike named.

## Settled inputs
- **Amendment 6 (owner, 2026-12-08), replacing Amendment 4's "only while running":**
  - a background part ships with the app so reminders fire after the window closes or the app leaves the screen;
  - desktop: the app keeps running with a **Windows notification-area (tray) icon** and a **macOS menu bar icon**, and can start at sign-in;
  - a **first-time setup screen** nudges the user to grant what each OS needs;
  - **reminders are per user**, not shared;
  - kept from Amendment 4: full sync at every cold start, and a missed-reminders list for reminders that could not fire.
- **Amendment 5b:** floating local times (a 9:00 reminder fires at 9:00 wherever the device is). **5c:** last-writer-wins by UTC-based HLC.
- No server, no hosting cost.

## Findings

### 1. What keeps a reminder alive after the window closes

| OS | Platform facts | Mechanism chosen |
|---|---|---|
| **Android** | A process that leaves the screen is *cached* and can be killed at any time [A1] V; on Android 14+ it is frozen 10 s later [A2] V. Doze defers ordinary alarms and jobs [A3] V. | **OS alarms fired by a Kotlin receiver** (section 2). No Flutter engine needed to show a reminder. |
| **macOS** | App Nap throttles timers of a hidden app without an activity assertion [M1][M2] V. Flutter's template quits when the last window closes [F1] V. | **Same process stays alive** after the window closes: `applicationShouldTerminateAfterLastWindowClosed` → `false`, menu bar `NSStatusItem`, Dock icon hidden with the accessory activation policy while the window is closed (C; owner answer 5). Scoped `beginActivity` from ~2 min before a reminder [M2] V. Start at login with `SMAppService.mainApp` (macOS 13+) [M5] V. |
| **Windows** | Hidden windows run at low QoS on battery [W1] V. A Windows Service runs in session 0 and cannot show UI or toasts; Microsoft recommends a hidden app in the user's session [W5] V. | **Same process stays alive hidden** with a tray icon (`Shell_NotifyIcon`), single-instance mutex. Start at sign-in via the `HKCU\…\Run` key with `--background` in Phase 1 (C); MSIX `StartupTask` in Phase 2. |

**Why one process on desktop, not a helper:** a separate login-item or service would be a second sync engine and a second writer to the local SQLite store. Keeping the app itself alive keeps one engine, one store and one scheduler.

**Rejected on Android: a persistent foreground service.** `dataSync` is capped at 6 h per 24 h on Android 15+ [A5] V, `specialUse` needs Play review [A6] V, it shows a permanent notification, and Android 14+ restricts starting it from boot [A9] V. Alarms already wake the app when needed.

### 2. Android in detail
- **Exact alarms.** This permission, its settings screen and `canScheduleExactAlarms()` exist only on Android 12+ (API 31). On Android 10 and 11 exact alarms need no permission, so the app checks the API level first and leaves the setup row out. On Android 12+, `SCHEDULE_EXACT_ALARM` is denied by default for new installs targeting API 33+, sideloaded or not; `setExact*` without it throws [A10] V. The setup screen opens `ACTION_REQUEST_SCHEDULE_EXACT_ALARM`; the app checks `canScheduleExactAlarms()` on resume and re-arms on the permission-changed broadcast [A10] V. On Play (Phase 2) a to-do app uses `SCHEDULE_EXACT_ALARM`; `USE_EXACT_ALARM` is only for alarm-clock and calendar apps [A7] V.
- **Which call.** `setExactAndAllowWhileIdle` fires in Doze, at most once per ~9 min per app [A3][A4] V. The app keeps **one** alarm armed for the next due time; the receiver posts every reminder due in that window, then re-arms. `setAlarmClock` is never deferred but shows an alarm icon in the status bar (C); not used.
- **Denied exact alarms:** fall back to `setWindow` (≥ 10 min window) [A4] V. Doze defers it to the next maintenance window [A3], so the setup screen says reminders may come late, and much later when the phone has been lying still.
- **Firing.** A Kotlin `BroadcastReceiver` reads a small **reminder schedule** that Dart writes: each entry holds its key and its floating civil date-time (no instant). On each alarm, boot, time change or zone change, Kotlin converts civil times to instants in the current zone with `java.time` (same gap/overlap rules as Dart, section 4), posts due ones through `NotificationManagerCompat`, and re-arms. Floating-time conversion therefore exists twice (Dart and Kotlin); one shared table of test vectors (travel, DST gaps and overlaps, clock set back) runs against both. Rather than `flutter_local_notifications.zonedSchedule` [F2], our own receiver keeps the dedupe keys under our control.
- **One writer per store.** Kotlin never writes the SQLite task store. It writes fired keys to a separate append-only file; Dart folds them into SQLite at the next launch or background sync. The headless WorkManager isolate and the foreground app never run a sync at the same time: both take one sync lock (`LocalStore.sync`: an open transaction in a second, empty SQLite database, as a lock on a file doesn't work between isolates of one process); the second waits or skips. The outbox `seq` and HLC are read and advanced inside that transaction. Spike RM8 checks it.
- **Re-arming.** Alarms are cleared on reboot and force-stop. Manifest receivers for `BOOT_COMPLETED`, `LOCKED_BOOT_COMPLETED`, `TIME_SET`, `TIMEZONE_CHANGED` are allowed [A11] V, plus `MY_PACKAGE_REPLACED` (C). After a force-stop nothing fires until the next launch (C); the missed-reminders list covers it.
- **Background sync (activity notifications, other members' changes).** WorkManager periodic work, 15 min minimum [A12] V, running a headless Dart callback (`workmanager` plugin) [F3] V. Doze moves it to maintenance windows [A3] V; apps in the *restricted* standby bucket (unused for ~8 days) get one job session and one alarm per day unless the user sets battery to Unrestricted [A13] V. Token refresh in the headless isolate is U (RM8). **Best effort only.**
- **Battery.** The app may open `ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS` (no permission needed); it does not declare `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`, which Play restricts [A3] V.
- **OEM battery killers.** Xiaomi and Huawei may drop scheduled notifications; Samsung caps alarms per app [F2] V. The setup screen shows per-maker help text.

### 3. Showing notifications
- **Android:** `POST_NOTIFICATIONS` runtime permission on 13+; denial blocks all channels [A8] V. Two channels: "Reminders" (high importance) and "Shared list activity".
- **Windows (Phase 1, unpackaged):** a toast needs a registered AUMID with display name, icon and a COM activator GUID; clicks arrive through `INotificationActivationCallback`, even when the app is not running [W2] V. `flutter_local_notifications` accepts the AUMID and GUID [F2] V; whether it registers them itself is U (RM9). **Unpackaged, toasts cannot be cancelled or listed** [F2] V, so a reminder acknowledged on another device stays in Notification Center until it expires. Possible mitigation: a short toast expiry (owner answer 4); the in-app list is the record. Phase 2 MSIX fixes this.
- **macOS:** `requestAuthorization` in context [M4] V; `willPresent` must allow banners while frontmost [M4] V. Behaviour with an ad-hoc signature is U (RM10).
- The 2-device withdrawal rule (section 5) works on Android and macOS; on Windows only from Phase 2.

### 4. Catch-up after sleep, wake, travel
- No single long Dart `Timer`; a scheduler tick of `min(next due − now, 60 s)` recomputed from the **wall clock and current zone** on every tick, resume, wake, clock change and zone change (U, RM5). On Android the alarm is re-armed on the same events.
- **Gap rule:** if now − last tick > 2 minutes (sleep, device off, process killed), reminders due in the gap go to the **missed-reminders list**; a running desktop app raises one summary notification.
- **Floating time (Amendment 5b):** civil date and time, no zone; due when local now ≥ that time. Spring-forward gap: first valid instant. Fall-back overlap: first occurrence only; the fired key is kept across the repeated hour. Clock set back or travel west: no second firing.

### 5. Per-user reminders and deduplication
- **Where reminders live (Amendment 6c):** reminder time, snooze-until and acknowledgement are registers in **each user's personal doc**, keyed by `taskId` (list as a hint), for personal and shared lists alike. A repeating task has one reminder for the whole series (ADR 0005): days before or after the due date and a local time. Snooze and acknowledgement belong to one occurrence. Last-writer-wins by HLC across that user's devices. Matches To Do, where assignees don't get the setter's reminder [T2][T3] (C). sync-design.md's per-field table is updated to match.
- **Following the task:** a cross-list move (copy with `movedFrom`, then tombstone `movedTo`) re-keys the reminder to the new task once the copy is saved. Under a tombstone the reminder is suppressed but kept, so a restore brings it back. After purge (90 days), the next compaction of the personal doc drops it. If the user loses access to the list, the reminder stops firing and is dropped at compaction, without a message (owner answer 6).
- **Import (section 7):** an imported To Do task's `isReminderOn`/`reminderDateTime` [T4] maps to the importer's personal doc. A passed reminder on a one-time task is left out; on a repeating task the series reminder is kept and only the passed occurrence stays silent ([ADR 0009](../decisions/0009-import-from-microsoft-to-do.md)).
- **Reminder key:** `(taskId, reminderRev, snoozeRev, occurrence)`. Snoozing or reaching the next occurrence of a recurring task makes a new key that fires again; nothing else does.
- **Same user, several devices:** every device fires (none can tell whether another was seen; owner answer 7). Dismiss, snooze or complete writes the acknowledgement to the personal doc; other devices withdraw their notification at their next sync (not possible on Windows Phase 1, section 3) and leave it out of their missed-reminders list. Completing the task also suppresses it.
- **Activity notifications** from other members' `recentOps` after a pull (foreground, desktop background, or Android background sync): only "assigned to you" is on from the start (Amendment 10c); own ops excluded; dedupe by `opId`; joins from permission-list changes on the owner's devices, and from the names-only copy (Amendment 9) on members' devices, who can't read the permission list; baseline on first join; more than 3 new ops coalesced into one; after a cold start, an in-app "changes since you were away" summary instead of a burst of OS notifications.

### 6. First-time setup screen (requirements for the design gate)
Shown at first run and reachable from Settings. It lists each item with a live status (granted / missing) and a button that opens the right OS screen. Skipping is allowed; missing items stay visible in Settings.

| OS | Items |
|---|---|
| Android | 1. Allow notifications (`POST_NOTIFICATIONS` prompt, Android 13+). 2. Allow "Alarms & reminders" (`ACTION_REQUEST_SCHEDULE_EXACT_ALARM`, Android 12+). 3. Battery "Unrestricted" (`ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS` / app details, checked with `isIgnoringBatteryOptimizations`). 4. Maker-specific help (Samsung, Xiaomi, Huawei…). |
| Windows | 1. Start at sign-in (toggle; writes the Run key). 2. Notifications on (`ms-settings:notifications`). 3. How to show the tray icon on the taskbar (only the user can move it out of the overflow [W6] V; `ms-settings:taskbar`). 4. Note that Focus mode holds notifications. |
| macOS | 1. Allow notifications, Alerts style recommended. 2. Open at login (`SMAppService`; `openSystemSettingsLoginItems()` if approval is needed [M5] V). 3. Note that closing the window keeps the app in the menu bar; Quit stops reminders. |

### 7. Later options (not needed for v1, kept for the cost record)

| Option | Server? | Cost | Notes |
|---|---|---|---|
| OS-scheduled local reminders on desktop too (Windows `ScheduledToastNotification` [W4], macOS `UNCalendarNotificationTrigger`) | No | $0 | Would cover "app quit" on desktop. Windows drops a scheduled toast if the PC was off > 5 min past its time [W4] V. |
| Sender-triggered push relay (FCM/WNS/APNs) for activity notifications | Yes | FCM free; functions free to 2M calls/month [G1] V; ~$0–10/month under ~1,000 users (U) | Needs its own ADR and a non-authoritative device-token registry. |
| Graph webhooks / Drive watch channels | Yes; public HTTPS endpoint, renewals [G2][G3] V | Similar, plus domain and operations | Server holds drive tokens: highest privacy cost. |

## Recommended v1 design
- **ReminderScheduler** (pure Dart, injected `Clock` and `ZoneProvider`): computes due reminders from the personal doc, applies the floating-time and gap rules, owns fired/acknowledged state, and writes the **reminder schedule** the Android receiver reads.
- **AndroidReminderAlarms** (Kotlin): one armed exact (or windowed) alarm, a receiver that posts due reminders, boot/time/zone/update re-arm receivers.
- **BackgroundSync**: desktop polls in process while hidden (same intervals as "app running" in sync-design, tuned at design); Android runs WorkManager periodic sync, best effort.
- **NotificationAdapter**, one per OS (`show`, `withdraw(tag)` where supported, activation stream, permission state).
- **DesktopPresence** (native shims): macOS menu bar item and accessory policy, `SMAppService`; Windows tray icon, Run key, single instance, re-add after Explorer restarts. Menu: Open, Sync now, Quit.
- **SetupScreen** state: per-OS checklist from section 6, re-checked on every resume.
- **MissedReminderList:** reminders that fell due while the device was off, the app was quit, or permissions were missing. Built from cache immediately at cold start (marked "may be out of date" if the full sync fails or takes over 15 s), refreshed after sync, persisted until acknowledged or 30 days old.
- **ActivityNotifier:** section 5 rules; settings for reminders, shared-list activity and "assigned to you", and a mute per list.

## Test plan
| Spec requirement | Tests |
|---|---|
| Amendment 6a | Android: reminder fires within 1 min with the app swiped away, in Doze, after reboot, after app update (RM7). Desktop: reminder fires with the window closed and after sign-in start (RM9, RM10). Quit leaves nothing running. |
| Amendment 6b | Each setup item shows the right status and its link opens the right OS screen on each OS and maker (RM11). Denied exact alarms → windowed fallback and a visible warning. |
| Amendment 6c | A reminder set on a shared task by A never fires for B; it lives only in A's personal doc. |
| Amendment 6d / 4 | Cold start: missed-reminders list built from cache, refreshed after sync, survives a kill before acknowledgement; no burst of OS notifications. |
| Amendment 5b, req 11 | Fake-clock property tests: travel both ways, DST gap and overlap in three zones, clock set back, 8 h sleep. Never a double fire, never a lost reminder (fired or listed as missed). The same tests drive the Android schedule writer. |
| Req 3, 12 | Reminder edited on two of one user's devices: latest wins; schedule, snooze and acknowledgement converge. |
| Req 6 | Replayed `recentOps` and personal-doc pulls raise no repeated notifications; the Android receiver and Dart never both fire one key. |
| Req 6, 12 (Android processes) | Foreground app and headless WorkManager sync started together: one sync runs, outbox `seq` and HLC never repeat, no lost op; Kotlin fired-key file folded in exactly once. |
| Floating time in Kotlin | The shared test-vector table passes on the Kotlin converter and the Dart scheduler. |
| Permission denied (6d) | Notifications denied on Android, macOS or Windows: reminders due go to the missed-reminders list and the setup screen shows the gap. |
| Snooze, recurrence | A snoozed reminder fires again at snooze-until; the next occurrence fires once. |
| Moves and deletes | Reminder follows a cross-list move; suppressed under a tombstone, back on restore; dropped after purge or loss of access. |
| Section 5 activity | One case per activity kind; own ops excluded; coalescing above 3; baseline on join; Android background sync raises them best effort. |

## Spikes
- **RM1 (reduced):** Android lifecycle check that Dart timers stop when cached, confirming all Android firing goes through alarms.
- **RM3 (macOS):** timer lateness with the window closed and the app alive, with and without the scoped assertion; catch-up after wake. Pass: within 60 s.
- **RM5:** clock and time-zone change events reach Dart on all three OSes.
- **RM6:** acknowledging on one device withdraws the notification on the others within one sync (Android, macOS).
- **RM7 (Android 14 and newer on Pixel and Samsung, plus Android 10, the oldest supported; sideloaded APK):** exact-alarm grant flow, swipe-away, Doze, reboot, update, zone change, force-stop, restricted bucket. Pass: within 1 min in Doze; re-armed after reboot and update.
- **RM8:** headless WorkManager sync on OneDrive and Google Drive including token refresh; 48 h of intervals, optimized vs Unrestricted.
- **RM9 (Windows, unpackaged zip):** AUMID and activator registration, click activation hidden and not running, Run key, tray icon, Explorer restart, SmartScreen / Smart App Control. Replaces RM4.
- **RM10 (macOS 26+, ad-hoc signed):** `SMAppService` status and whether approval survives rebuilds; notification authorization and delivery; accessory policy; first open through Gatekeeper.
- **RM11:** every setup-screen deep link on each OS and on Samsung, Xiaomi and Pixel.
- RM2 (foreground service) is dropped because no foreground service is used; RM4 (MSIX) is replaced by RM9 because Phase 1 ships an unpackaged zip.

## Owner answers
All questions are answered. 4 to 7 were answered on 2026-12-28 on a decision card.

1. **Android without exact alarms:** the reminder still comes, but late: usually by up to about 10 minutes, longer in Doze. The setup list says so. (Approved with the design, 2026-12-28: `onboarding.md`.)
2. **Android background sync:** best effort for shared-list activity and other members' changes. Reminders don't depend on it. (Amendment 6a.)
3. **Start at sign-in:** on, with a switch in setup. (Approved with the design, 2026-12-28.)
4. **Windows Phase 1:** a reminder handled on another device may stay in Windows Notification Center until it expires. Accepted until the Store (MSIX) build in Phase 2.
5. **macOS Dock icon:** hidden while the window is closed; the menu bar icon stays.
6. **Losing access to a list:** its reminders are dropped without a message.
7. **Several devices:** a reminder fires on every device of the user, and is withdrawn elsewhere once acknowledged, where the system allows it.
8. **Snooze choices and reminders on repeating tasks:** ADR 0005.
9. **Amendment 6's wording:** confirmed when the owner merged it (PR #40).

## Sources
- [A1] https://developer.android.com/guide/components/activities/process-lifecycle
- [A2] https://source.android.com/docs/core/perf/cached-apps-freezer
- [A3] https://developer.android.com/training/monitoring-device-state/doze-standby
- [A4] https://developer.android.com/develop/background-work/services/alarms/schedule
- [A5] https://developer.android.com/develop/background-work/services/fgs/timeout
- [A6] https://developer.android.com/develop/background-work/services/fgs/service-types
- [A7] https://support.google.com/googleplay/android-developer/answer/16558241
- [A8] https://developer.android.com/develop/ui/views/notifications/notification-permission
- [A9] https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start
- [A10] https://developer.android.com/about/versions/14/changes/schedule-exact-alarms
- [A11] https://developer.android.com/guide/components/broadcast-exceptions
- [A12] https://developer.android.com/develop/background-work/background-tasks/persistent/getting-started/define-work
- [A13] https://developer.android.com/topic/performance/appstandby
- [M1] https://developer.apple.com/library/archive/documentation/Performance/Conceptual/power_efficiency_guidelines_osx/AppNap.html
- [M2] https://developer.apple.com/documentation/foundation/processinfo/beginactivity(options:reason:)
- [M4] https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications
- [M5] https://developer.apple.com/documentation/servicemanagement/smappservice
- [W1] https://learn.microsoft.com/en-us/windows/win32/procthread/quality-of-service
- [W2] https://learn.microsoft.com/en-us/windows/apps/design/shell/tiles-and-notifications/send-local-toast-other-apps
- [W4] https://learn.microsoft.com/en-us/windows/apps/design/shell/tiles-and-notifications/scheduled-toast
- [W5] https://learn.microsoft.com/en-us/windows/win32/services/interactive-services
- [W6] https://learn.microsoft.com/en-us/windows/win32/shell/notification-area
- [F1] https://github.com/flutter/flutter/blob/master/packages/flutter_tools/templates/app/macos.tmpl/Runner/AppDelegate.swift
- [F2] https://pub.dev/packages/flutter_local_notifications
- [F3] https://pub.dev/packages/workmanager
- [T2] (C) https://techcommunity.microsoft.com/discussions/to-do/assign-task-reminders-to-assigned-individuals/3658137/replies/4197166
- [T3] (C) https://techcommunity.microsoft.com/discussions/to-do/shared-to-do-list---can-you-assign-remindersnotifications/4365711
- [T4] https://learn.microsoft.com/en-us/graph/api/resources/todotask
- [G1] https://firebase.google.com/pricing
- [G2] https://learn.microsoft.com/en-us/graph/change-notifications-delivery-webhooks
- [G3] https://developers.google.com/workspace/drive/api/guides/push
