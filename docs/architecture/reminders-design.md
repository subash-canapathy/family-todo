# Reminders and notifications design (issue #11)

- Gate: architecture (in progress). Proposed decision: [ADR 0003](../decisions/0003-reminders-and-notifications.md).
- Spec: PLAN.md Part B sections 1, 3, 4, 5, 6, 9; synchronization acceptance requirements 3, 6, 11, 12; Amendments 4 and 5.
- Builds on [ADR 0001](../decisions/0001-cross-platform-stack.md) (Flutter, thin Kotlin on Android) and [ADR 0002](../decisions/0002-sync-mechanism.md) / [sync-design.md](sync-design.md) (`recentOps`, personal doc, HLC).
- Evidence checked 2026-12-07. **V** = an official doc says so. **C** = community source only. **U** = unverified, spike named.

## Settled inputs
- **Amendment 4:** reminders, activity notifications and sync happen only while the app process runs (open, minimized, or in the background while the OS keeps it alive). Nothing is scheduled with the OS and nothing runs after the app closes. Every cold start runs a full sync, then shows reminders that fell due while the app was closed as a **missed reminders** list.
- **Amendment 5b:** reminders are floating local times. A 9:00 reminder fires at 9:00 in the device's current time zone.
- **Amendment 5c:** same-field conflicts are last-writer-wins by UTC-based HLC.
- No server, no hosting cost.

## Findings

### 1. Does an in-app timer fire while the app is running but not in front?

| OS | What the platform does | What the app must do |
|---|---|---|
| **Android** | Once the activity stops and nothing else is active, the process is *cached*: it can be killed at any time and "apps should cease all work" [A1] V. On Android 14+ cached processes are **frozen 10 seconds** after entering that state, with every thread suspended [A2] V. Doze ignores wakelocks and defers ordinary alarms [A3] V. `onDestroy` is not guaranteed [A1] V. | Treat "not visible" as "not running". On resume, run gap detection (section 3) and move anything that fell due into the missed list. |
| **macOS** | App Nap throttles timers when the app is not frontmost, not drawing and holds no `NSProcessInfo` activity assertion [M1] V; `beginActivity`/`endActivity` prevents it [M2][M3] V. Flutter's macOS template **quits when the last window closes** [F1] V. | Keep running after the window closes (`applicationShouldTerminateAfterLastWindowClosed` → `false`), with Dock and menu-bar presence; Cmd-Q quits. Take a scoped `userInitiatedAllowingIdleSystemSleep` assertion from about 2 minutes before a reminder until it fires. Re-check on wake. |
| **Windows** | Minimized or hidden windows run at Low QoS on battery [W1] V; effect on timer lateness and Efficiency mode is U (RM4). Flutter's default runner exits when the window closes (C). Nothing runs during sleep or hibernate. | Close to the notification area (tray), with Quit in its menu. Catch up after resume (`WM_POWERBROADCAST`) and time change (`WM_TIMECHANGE`) (U, RM4). |

**The Android gap.** Under a strict reading of Amendment 4, Android reminders fire only while the app is on screen (plus about 10 seconds). Anything due while it is in the background lands in the missed list when the user returns. Options:

| Option | Within Amendment 4? | Notes |
|---|---|---|
| **A. Accept the gap** (recommended for v1) | Yes | Honest and simple: a reminder never fires unless the app is on screen. Missed list on every resume, not only cold start. Microsoft's own Android troubleshooting page blames missed reminders on battery optimization [T7] V. |
| B. Kotlin `setExact` with an in-process `OnAlarmListener` | Yes: no `SCHEDULE_EXACT_ALARM` needed and it dies with the process [A4] V | Probably does not fire while the process is frozen [A2], and Doze defers it [A3]. U, RM1. Adopt only if RM1 shows it helps. |
| C. Foreground service while the app is "open", with an ongoing notification | **Needs an owner exception** | Keeps the process out of the cached state. `dataSync` is capped at 6 h per 24 h on Android 15+ [A5] V; `specialUse` needs Play review [A6] V. Doze still defers timers with the screen off (U). Spike RM2. |
| D. OS exact alarms set while the process lives, cancelled on exit | **Needs an owner exception** | A kill skips cleanup [A1], so alarms fire after "close". Needs the user-granted `SCHEDULE_EXACT_ALARM`; a to-do app does not qualify for `USE_EXACT_ALARM` [A7] V. In practice this is the later-release feature. |

### 2. Showing a notification (immediate only)
- **Android:** apps targeting 13+ start with notifications off; request `POST_NOTIFICATIONS` in context, and a denial blocks all channels [A8] V. Two channels, "Reminders" (high importance) and "Shared list activity", so each can be switched off as in To Do's settings [T1] V.
- **Windows:** a toast needs an AUMID; clicks arrive through a COM activator that can launch the app [W2][W3] V. Ship as MSIX (already in ADR 0001): `flutter_local_notifications` can list or remove delivered toasts only with package identity [F2] V, and we need that to withdraw stale toasts.
- **macOS:** `requestAuthorization` in context; provisional authorization exists [M4] V. While the app is frontmost, banners appear only if the `willPresent` delegate allows them [M4] V. Mac App Store sandbox behaviour is U (RM3).
- **Package:** `flutter_local_notifications` supports Android, macOS and Windows, including Android permission and channels [F2] V. Windows click activation is not documented (U, RM4). Fallbacks behind the same interface: Kotlin `NotificationManagerCompat`, Windows App SDK `AppNotificationManager` [W3], `UNUserNotificationCenter` through a platform channel.

### 3. Catch-up after sleep, wake, resume, travel
- Never set one long Dart `Timer` to the due time; monotonic time probably stops during suspend (U), so it would fire late by the length of the sleep. Use a **scheduler tick** of `min(next due − now, 60 s)`, recomputed from the **wall clock and current zone** on every tick, resume, wake, clock change and zone change (Android `TIME_SET`/`TIMEZONE_CHANGED`, macOS `NSSystemClockDidChange`/`NSSystemTimeZoneDidChange`, Windows `WM_TIMECHANGE`) (U, RM5).
- **Gap rule:** if now − last tick > 2 minutes, reminders that fell due inside the gap go to the missed list. A visible app shows them in place; a still-running desktop app raises one summary notification. Applies to Android resume as well as cold start.
- **Floating time (Amendment 5b):** stored as a civil date and time with no zone; due when local now ≥ that time.
  - Spring-forward gap: fire at the first valid instant (same rule as recurrence in sync-design).
  - Fall-back overlap: fire on the first occurrence only; the fired key (below) is kept across the repeated hour, which is what stops a second firing.
  - Clock set back or travel west: no second firing, because fired state is keyed by reminder revision.

### 4. Microsoft To Do parity
- Shared-list activity notifications: someone joins, adds a task, completes, unchecks, deletes, or assigns a task to you. On Windows, Android and iOS, switchable under Settings → Shared list activity. Android delivery uses Google's push service, which is server-based [T1] V.
- **Reminders on shared tasks appear to be personal:** users report that assignees don't receive the setter's reminder [T2][T3] (C). Graph stores `isReminderOn`/`reminderDateTime` on the task without saying whose reminder it is [T4] V.
- Snooze presets exist on Android (C) [T5]; official docs don't describe snooze [T6]. Whether To Do fires on all of a user's devices is not documented (U).

### 5. Deduplication
- **Reminder key:** `(taskId, reminderRev, snoozeRev, occurrence)`. `reminderRev` is the winning `(hlc, opId)` of the reminder register; `snoozeRev` is the winning rev of snooze-until (empty if never snoozed); `occurrence` is the civil date of a recurring task's occurrence (empty otherwise). Snoozing or moving to the next occurrence therefore makes a new key that fires again; nothing else does.
- **Same user, several devices:** every running device fires (none can know whether another is in front). Dismiss, snooze or complete writes `ackRev` to the personal doc. On its next poll, each other device withdraws its notification (cancel by tag, `removeDeliveredNotifications`, remove the toast) and leaves it out of its missed list. Completing the task also suppresses it.
- **Many reminders due during one sleep:** one summary notification plus the missed list.
- **Activity notifications**, from `recentOps` after a pull:
  - exclude ops whose actor is my own memberKey (any of my devices);
  - dedupe by `opId` in a local notified set;
  - joins come from permission-list changes, keyed by `(listId, memberKey, "join")`;
  - on first join of a list, take a baseline so old history doesn't fire;
  - more than 3 new ops from one pull become one coalesced notification;
  - at cold start, an in-app "changes since you were away" summary, no OS notifications.

### 6. Auxiliary services for a later release (delivery while closed)

| Option | Server? | Running cost | Limits |
|---|---|---|---|
| **OS-scheduled local reminders**: Android `setAlarmClock` / `setExactAndAllowWhileIdle` (user-granted `SCHEDULE_EXACT_ALARM`) or inexact alarms re-armed at boot [A4]; Windows `ScheduledToastNotification` [W4]; macOS `UNCalendarNotificationTrigger` | No | $0 | Only reminders known at the last run. Windows drops a scheduled toast if the PC was off more than 5 minutes past its time [W4] V. No activity notifications. |
| Sender-triggered push relay: after publishing, the client calls a function that fans out to FCM / WNS / APNs | Yes | FCM is free; functions free up to 2M invocations/month [G1] V. Estimate $0–10/month below about 1,000 users (U). | Needs a non-authoritative device-token registry and its own ADR. |
| Drive watching: Graph webhooks, Drive watch channels | Yes; public HTTPS endpoint, validation within 10 s, renewals; Drive channels last ≤ 1 day (files) / ≤ 1 week (changes) [G2][G3] V | Similar compute plus a domain and operations time | Server holds users' drive tokens: highest privacy and verification cost. |

Cheapest later path: OS-scheduled local reminders (no server). For activity notifications while closed, the sender-triggered relay is the cheapest hosted option. Neither is in v1.

## Recommended v1 design
Components inside the Flutter app:
- **ReminderScheduler** (pure Dart, injected `Clock` and `ZoneProvider`): wall-clock tick, gap detection, DST rules, fired and acknowledged state. Fully testable with a fake clock.
- **NotificationAdapter**, one per OS behind one interface (`show`, `withdraw(tag)`, activation stream, permission state). Android: two channels and an in-context permission request. Windows: MSIX AUMID toasts; stale toasts removed at startup. macOS: `willPresent` banners; scoped activity assertion before a reminder.
- **LifecycleHost** (small native shims): macOS keeps running after the window closes; Windows closes to tray; wake, clock and zone events are forwarded to Dart.
- **MissedReminderList:** filled at cold start after the full sync, and on any gap (including Android resume). Cleared by acknowledgement.
- **ActivityNotifier:** fed by `recentOps` and permission-list changes; applies the rules in section 5. Respects the two per-type settings (section 4 of the spec).

**Where state lives.**
- Reminder time, snooze-until and `ackRev` live in **each user's personal doc**, keyed by `(listId, taskId)`, for personal and shared lists alike. Reminders stay private, like My Day, and match To Do (C). Last-writer-wins by HLC still applies across that user's devices.
- The local SQLite store keeps only per-device data: fired reminder keys and notified `opId`s.
- This changes the "reminder" entry in sync-design.md's per-field table (which puts it in `list.json`). If the owner accepts personal reminders, that table is amended in the same PR that accepts ADR 0003.
- Due date and recurrence stay shared in `list.json`. How a reminder moves to the next occurrence of a recurring task belongs to the recurrence ADR (section 9).
- **Following the task:** reminder entries are keyed by `taskId` with the list as a hint. A cross-list move (copy with `movedFrom`, then tombstone with `movedTo`, sync-design) re-keys the entry to the new task when the copy is saved. A tombstoned task's reminder is suppressed but kept, so a restore brings it back; when the task is purged (90 days) or the user loses access to the list, the owner of the personal doc drops the entry at the next compaction.
- **Import (section 7):** an imported To Do task's `isReminderOn`/`reminderDateTime` maps to the importer's personal doc. Flagged for the migration ADR.

**Cold start when sync fails (Amendment 4):** the full sync runs first, but the missed list must not wait on it forever. If the sync fails or the device is offline, or it hasn't finished within 15 seconds, the missed list is built from the local cache and marked "may be out of date", then refreshed when the sync completes. Missed reminders persist in SQLite until acknowledged, so a kill before acknowledgement doesn't lose them.

**Exit check (Amendment 4):** after exit, the app leaves no OS alarms, scheduled toasts or pending `UNNotificationRequest`s.

## Test plan
| Spec requirement | Tests |
|---|---|
| Amendment 4 | After exit and after a kill: zero pending alarms, scheduled toasts and UN requests (instrumented, all three OSes). Cold start: missed list built after the full sync; no burst of OS notifications. |
| Amendment 5b, req 11 | Fake-clock property tests: travel east and west, DST gap and overlap in three zones, clock set back, 8-hour sleep gap. Never a double fire, never a lost reminder (fired or listed as missed). |
| Req 3, 12 | Reminder edited on two of one user's devices (same field, personal doc): latest UTC timestamp wins, all devices converge on one schedule; `ackRev` and snooze converge. |
| Snooze, recurrence | A snoozed reminder fires again at snooze-until; the next occurrence of a recurring task fires once. |
| Missed list | Survives a kill before acknowledgement; built from cache on an offline or failed cold-start sync, then refreshed; Android resume after a background gap fills it (fake lifecycle in unit tests, real device in RM1). |
| Task moves and deletes | Reminder follows a cross-list move; is suppressed under a tombstone and returns on restore; is dropped after purge or loss of access. |
| Windows toasts | Stale toasts from a previous run are removed at startup. |
| Req 6 | Replayed or duplicated `recentOps` and personal-doc pulls raise no repeated notifications. |
| Section 5 | One case per activity kind; own ops excluded; coalescing above 3 ops; baseline on join. |
| Sections 4, 6 | Per-type notification toggles; permission denied shows an in-app banner and the missed list still works. |

## Spikes (proposed; run with #8/#9 or on their own)
- **RM1 (Android 14–16, Pixel and Samsung):** how late a Dart `Timer` and a Kotlin `OnAlarmListener` fire at 1, 5, 30, 120 minutes after Home, screen on and off; confirm the 10-second freeze. Pass: behaviour recorded and the missed-list path proven.
- **RM2 (only if the owner allows option C):** `specialUse` foreground service while the app is open: Play acceptance, lateness under Doze, battery.
- **RM3 (macOS):** timer lateness with the window hidden, covered, closed (app alive), with and without the scoped assertion; catch-up after wake; notifications in a sandboxed Mac App Store build. Pass: within 60 s.
- **RM4 (Windows):** MSIX + `flutter_local_notifications`: click activation when running and not; removing stale toasts; lateness minimized on battery and in Efficiency mode; Modern Standby; close to tray.
- **RM5:** clock and time-zone change events reach Dart on all three OSes.
- **RM6:** acknowledging on one device withdraws the notification on the others within one poll interval.

## Open questions for the owner
1. **Android:** accept "reminders fire while the app is on screen; otherwise they show in the missed list" (option A, recommended), or grant an exception for option C (foreground service with an ongoing notification while the app is open) or D (OS alarms)?
2. **Shared tasks:** should a reminder be personal to whoever set it (recommended, matches To Do) or shared with every member?
3. **Desktop close:** does closing the window keep the app running in the tray / menu bar (recommended, needed for reminders) or quit it?
4. **Several devices:** fire on every running device and withdraw on acknowledgement (recommended)?
5. Snooze presets and reminder carry-over for recurring tasks: settle at the design gate or in the recurrence ADR?

## Sources
- [A1] https://developer.android.com/guide/components/activities/process-lifecycle
- [A2] https://source.android.com/docs/core/perf/cached-apps-freezer
- [A3] https://developer.android.com/training/monitoring-device-state/doze-standby
- [A4] https://developer.android.com/develop/background-work/services/alarms/schedule ; https://developer.android.com/about/versions/14/changes/schedule-exact-alarms
- [A5] https://developer.android.com/develop/background-work/services/fgs/timeout
- [A6] https://developer.android.com/develop/background-work/services/fgs/service-types
- [A7] https://support.google.com/googleplay/android-developer/answer/16558241
- [A8] https://developer.android.com/develop/ui/views/notifications/notification-permission
- [M1] https://developer.apple.com/library/archive/documentation/Performance/Conceptual/power_efficiency_guidelines_osx/AppNap.html
- [M2] https://developer.apple.com/documentation/foundation/processinfo/beginactivity(options:reason:)
- [M3] https://developer.apple.com/documentation/foundation/processinfo/activityoptions
- [M4] https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications
- [W1] https://learn.microsoft.com/en-us/windows/win32/procthread/quality-of-service
- [W2] https://learn.microsoft.com/en-us/windows/apps/design/shell/tiles-and-notifications/send-local-toast-other-apps
- [W3] https://learn.microsoft.com/en-us/windows/apps/develop/notifications/app-notifications/app-notifications-quickstart
- [W4] https://learn.microsoft.com/en-us/windows/apps/design/shell/tiles-and-notifications/scheduled-toast
- [F1] https://github.com/flutter/flutter/blob/master/packages/flutter_tools/templates/app/macos.tmpl/Runner/AppDelegate.swift
- [F2] https://pub.dev/packages/flutter_local_notifications
- [T1] https://support.microsoft.com/en-us/todo/get-notifications-for-shared-lists
- [T2] (C) https://techcommunity.microsoft.com/discussions/to-do/assign-task-reminders-to-assigned-individuals/3658137/replies/4197166
- [T3] (C) https://techcommunity.microsoft.com/discussions/to-do/shared-to-do-list---can-you-assign-remindersnotifications/4365711
- [T4] https://learn.microsoft.com/en-us/graph/api/resources/todotask
- [T5] (C) https://techcommunity.microsoft.com/discussions/to-doinsiders_android/custom-snooze-time-on-todo-android-app/1174076
- [T6] https://support.microsoft.com/en-us/todo/add-due-dates-and-reminders-in-microsoft-to-do
- [T7] https://support.microsoft.com/en-us/todo/troubleshoot-reminder-issues-in-microsoft-to-do-for-android
- [G1] https://firebase.google.com/pricing
- [G2] https://learn.microsoft.com/en-us/graph/change-notifications-delivery-webhooks
- [G3] https://developers.google.com/workspace/drive/api/guides/push
