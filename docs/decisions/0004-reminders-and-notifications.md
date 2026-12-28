# 0004. Reminders and notifications without hosting

- Status: accepted (owner, 2026-12-28; the RM spikes are tested during the build and before the first release, PLAN.md Amendments 7 and 8)
- Gate: architecture
- Spec references: PLAN.md Part B sections 1, 3, 4, 5, 6, 9; synchronization acceptance requirements 3, 6, 11, 12; Amendments 4-8, 10c and 11

## Context
There is no server (CLAUDE.md). Amendment 6 (owner, 2026-12-08) replaces Amendment 4's "only while running": reminders must keep firing after the window closes or the app leaves the screen, desktop apps live in the Windows tray and the macOS menu bar, a first-time setup screen nudges users to allow background running, and reminders are per user. Cold-start full sync and the missed-reminders list stay. Reminders are floating local times (Amendment 5b). The stack is Flutter with a thin Kotlin layer (ADR 0001); activity comes from `recentOps`, personal state from each user's personal doc (ADR 0002). Phase 1 ships an unsigned Windows zip, a sideloaded Android APK and an ad-hoc signed macOS app (ADR 0003; if that changes, RM9/RM10 and the Windows toast limits change with it).

Platform facts that shape the decision (details and URLs in [reminders-design.md](../architecture/reminders-design.md)):
- Android freezes a backgrounded app about 10 seconds after it leaves the screen (Android 14+). Only OS alarms reliably wake it; on Android 12 and newer, exact alarms need `SCHEDULE_EXACT_ALARM`, which the user grants. Android 10 and 11 (the oldest supported is 10, ADR 0001) need no permission.
- A persistent foreground service is capped (`dataSync`) or needs Play review (`specialUse`) and shows a permanent notification.
- A Windows Service cannot show UI or toasts; Microsoft recommends a hidden app in the user's session.
- Flutter's macOS template quits on last window close; App Nap throttles hidden apps.
- Unpackaged Windows apps can show toasts but cannot withdraw them.

## Options considered
1. In-app scheduler only (the earlier proposal): Android reminders fire only on screen. Rejected by Amendment 6.
2. **Desktop: same process kept alive in tray / menu bar, start at sign-in. Android: OS exact alarms fired by a Kotlin receiver, plus best-effort WorkManager sync.**
3. Android persistent foreground service: time caps or Play review, permanent notification.
4. Separate helper process or Windows Service on desktop: second sync engine and store writer; a service can't show toasts.
5. Hosted push relay or drive webhooks: needs a server; not allowed for v1.

## Decision
**Option 2.**
- **Desktop:** closing the window hides it; the process keeps running with a menu bar icon (macOS, Dock icon hidden while the window is closed) or tray icon (Windows) offering Open, Sync now and Quit. Start at sign-in through `SMAppService.mainApp` (macOS 13+) and the `HKCU` Run key (Windows Phase 1; MSIX `StartupTask` in Phase 2). A pure-Dart **ReminderScheduler** ticks against the wall clock and current zone; macOS takes a scoped activity assertion before a reminder. Polling continues while hidden.
- **Android:** Dart writes a reminder schedule of floating civil times; a Kotlin receiver converts them in the current zone (same rules and shared test vectors as Dart), on one `setExactAndAllowWhileIdle` alarm posts due reminders and re-arms; boot, time, zone and update receivers re-arm. Without exact-alarm permission, a windowed alarm (usually up to ~10 min late, longer in Doze). No foreground service. Kotlin never writes the task store (fired keys go to a separate file Dart folds in); foreground and headless syncs share one cross-process lock. WorkManager periodic sync (15 min minimum, Doze-deferred) runs a headless Dart callback for activity notifications, best effort.
- **First-time setup screen** with a live per-OS checklist: notifications; Android exact alarms, battery Unrestricted and maker help; desktop start at sign-in and tray-icon pinning help. Reachable later from Settings.
- **Reminders are per user:** time, snooze and acknowledgement live in each user's personal doc, keyed by task; they follow moves and are dropped after purge or, without a message, after loss of access. sync-design.md's field table is updated to match.
- **Dedupe:** reminder key `(taskId, reminderRev, snoozeRev, occurrence)`; every device of the user fires; acknowledgement withdraws it elsewhere at the next sync (Windows only from Phase 2 MSIX).
- **Activity notifications** from other members' `recentOps`: only "assigned to you" is on from the start (Amendment 10c); own ops excluded, dedupe by `opId`, baseline on first join, more than 3 coalesced, in-app summary after cold start.
- **Missed list** for reminders that couldn't fire (device off, app quit, permission missing): built from cache at cold start, refreshed after sync, kept until acknowledged or 30 days old.

The owner's answers are listed at the end of reminders-design.md. Spikes RM1, RM3, RM5–RM11 become automated functional tests on mock data during implementation, with device-specific parts (Doze, phone makers, first-open prompts) as manual checks before the first release; RM8's sync part needs real accounts and moves with the drive tests to March 2027 (PLAN.md Amendments 7, 8 and 11).

## Consequences and tests that prove it
- No hosting or operating cost.
- Android reminders depend on the user granting exact alarms and, for idle users, battery Unrestricted; the setup screen makes the gaps visible. Background sync on Android is best effort, so shared-list activity may arrive hours late.
- New Android surface: Kotlin alarm and boot receivers and a schedule format shared by Dart and Kotlin. Both are covered by the same fake-clock tests.
- Desktop users stop reminders only by Quit or by turning off start at sign-in.
- Windows Phase 1 can't withdraw a toast acknowledged elsewhere; Phase 2 MSIX fixes it.
- Supersedes ADR 0001's "no exact-alarm permission and no background workers" and ADR 0002's "no background sync" (both annotated).
- Tests: Android reminders fire within 1 min when swiped away, in Doze, after reboot and update; desktop reminders fire with the window closed and after sign-in start; fake-clock property tests for travel, DST, clock changes and long sleeps; per-user reminders never fire for other members; convergence of reminder and acknowledgement across one user's devices; no duplicate notifications from replays or from Dart and Kotlin both firing. Full table in reminders-design.md.
