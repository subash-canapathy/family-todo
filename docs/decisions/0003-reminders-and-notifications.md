# 0003. Reminders and notifications without hosting

- Status: proposed
- Gate: architecture
- Spec references: PLAN.md Part B sections 1, 3, 4, 5, 6, 9; synchronization acceptance requirements 3, 6, 11, 12; Amendments 4 and 5

## Context
There is no server (CLAUDE.md). Amendment 4 limits reminders, activity notifications and sync to while the app process runs, with a full sync and a missed-reminders list on every cold start (built from cache if that sync fails or stalls). Reminders are floating local times (Amendment 5b). The stack is Flutter with a thin Kotlin layer (ADR 0001, proposed); activity comes from `recentOps` in `list.json` and personal state lives in each user's personal doc (ADR 0002, proposed).

Platform facts that shape the decision (details and URLs in [reminders-design.md](../architecture/reminders-design.md)):
- Android caches a process once it leaves the screen and, on Android 14+, freezes it 10 seconds later. Timers stop. Exact OS alarms need a user-granted permission, and a to-do app can't use `USE_EXACT_ALARM`.
- macOS App Nap throttles background timers unless the app holds an activity assertion; Flutter's macOS template quits when its last window closes.
- Windows needs package identity (MSIX) to manage delivered toasts; Flutter's default runner exits when the window closes.
- Neither drive provider pushes changes without a public endpoint; any delivery while the app is closed needs either OS-scheduled notifications or a hosted relay.
- To Do's shared-list reminders appear to be personal to whoever set them (community reports only).

## Options considered
1. **In-app scheduler only, no OS scheduling** (fires while the process runs; missed list otherwise).
2. Option 1 plus an Android foreground service while the app is open (needs an owner exception to Amendment 4).
3. OS-scheduled local notifications on each OS (contradicts Amendment 4; the cheapest later-release path, no server).
4. A hosted push relay (FCM/WNS/APNs) or drive webhooks (needs a server and an ADR; contradicts the no-hosting rule for v1).

## Decision
Proposed: **Option 1.**
- A pure-Dart **ReminderScheduler** ticks at most every 60 s against the wall clock and current zone, and re-evaluates on resume, wake, clock change and zone change. A gap of more than 2 minutes sends anything that fell due into the **missed list** (cold start, Android resume, desktop wake).
- One **NotificationAdapter** per OS behind one interface shows and withdraws immediate notifications only. `flutter_local_notifications` first; native fallbacks behind the same interface.
- Desktop keeps the process alive after the window closes (pending owner answer Q3 in reminders-design.md): macOS stays in the Dock/menu bar, Windows closes to the tray; both quit explicitly. macOS takes a scoped activity assertion just before a reminder.
- Android: reminders fire only while the app is on screen; others appear in the missed list on return. No foreground service, no OS alarms.
- **Reminders are personal** (pending owner answer Q2): reminder time, snooze-until and acknowledgement live in each user's personal doc, keyed by task, also for shared lists; entries follow cross-list moves and are dropped after purge. On acceptance, sync-design.md's per-field table moves "reminder" from `list.json` to the personal doc.
- Every running device of a user fires (pending owner answer Q4); an acknowledgement written to the personal doc withdraws the notification on the others after their next poll.
- **Activity notifications** come from other members' `recentOps` after each pull: own ops excluded, dedupe by `opId`, baseline on first join, more than 3 ops coalesced, an in-app summary (not OS notifications) after cold start. Two settings: reminders and shared-list activity.
- On exit the app leaves nothing scheduled with the OS.

Acceptance waits on spikes RM1, RM3, RM4, RM5 and RM6 and on the owner's answers to the open questions in reminders-design.md. RM2 runs only if the owner allows option 2.

## Consequences and tests that prove it
- No hosting or operating cost.
- Android reminders never fire unless the app is on screen; otherwise they appear on the missed list. This is the visible cost of Amendment 4, and the first thing to revisit for the later "delivery while closed" release, where OS-scheduled local notifications (option 3) are the cheapest path.
- Desktop users must quit the app explicitly to stop reminders; the tray/menu-bar presence is part of the design gate.
- Until this ADR is accepted, sync-design.md's per-field table still lists "reminder" as a shared `list.json` field; the two documents disagree on purpose until the owner answers Q2.
- Windows needs MSIX (already in ADR 0001) for toast management.
- Tests: fake-clock property tests for travel, DST, clock changes and long sleeps (never a double fire, never a lost reminder); after exit or kill, nothing scheduled with the OS on all three OSes; two-device convergence of reminder and acknowledgement; replayed pulls raise no duplicate notifications; one case per activity kind. Full table in reminders-design.md.
