# Sync status and recovery

- Gate: design, issue #52. Status: **approved** by the owner, 2026-12-28.
- Spec: PLAN.md Part B section 7; synchronization acceptance requirements; Amendments 4, 5, 6. Decision:
  [ADR 0008](../decisions/0008-recovery-and-retention.md) (proposed).
- Builds on [sync-design.md](../architecture/sync-design.md). To Do shows almost none of this, so there is no capture to compare with except d30 (delete for good).
- [Mock-ups](../../design/README.md#sync-and-recovery): "Offline with missed reminders", "A shared list waiting for its owner", "Recently deleted", "Missed reminders", "Access removed".

The status line and its texts are in [navigation.md](navigation.md#sync-status). This doc covers what to do when something is wrong.

## Three promises

1. A change is never shown as saved before it is in the owner's drive.
2. Nothing the user typed disappears without a word, except the older of two changes to the same field (Amendment 5c).
3. Every problem says what happened, whether the work is safe, and who has to do what.

## Conflicts

- Changes to different tasks, or to different parts of one task, are both kept. Nothing is shown.
- Two changes to the same part: the latest wins on every device. The part that changed under an open task is highlighted for a few seconds with "Changed by Daniel", which is also announced. There is no
  "choose a version" window, because the other value is not kept.
- While you type in a field, a change from someone else waits. When you finish, yours is the latest and wins.
- Deleting wins over editing. If you were editing a task someone deleted, a message says so and offers Restore, which brings it back with your edits.
- Two people complete one repeating task: it counts once (ADR 0005).

## Problems and what they say

| Problem | Message | Button |
|---------|---------|--------|
| Offline | "You're offline. Your changes are safe on this device and will sync when you're back." | Try again |
| Sign-in expired | "Sign in again to keep syncing. 3 changes are waiting on this device." | Sign in |
| Your own drive is full | "Your OneDrive is full, so 3 changes can't be saved. Free up some space, then try again." | Open OneDrive; Try again |
| The owner's drive is full | "Priya's OneDrive is full. Your changes to Groceries are waiting on this device." | None |
| The provider is slow or limiting | Nothing beyond "2 waiting to save", unless it lasts over an hour | Try again |
| List file damaged, you are a member | "This list can't be saved right now. Its file in Priya's OneDrive is damaged. It repairs itself the next time Priya's app opens." The list is read-only | None |
| List file damaged, you are the owner | "We repaired New Year dinner. Its file had been changed outside the app. The damaged copy is kept in the list's archive folder." | OK |
| List file missing, you are the owner | "New Year dinner was removed from your OneDrive outside the app." | Put it back; Delete the list |
| List can't be found, you are a member | "Groceries can't be found in Priya's OneDrive. It may have been moved, or your access may have ended." Read-only from this device's copy, which is kept, as it may be the last good one | Try again; Choose the list again (Google); Remove from this device |
| Access clearly removed | See [sharing.md](sharing.md) | Copy my changes; Close and delete them |
| Access is now view-only | "You can now only view Groceries. 2 changes couldn't be saved." | Copy my changes |
| The owner deleted the list | "Priya deleted Groceries." Unsaved changes are kept in case it is restored within 30 days | Copy my changes; Close |
| Your edit was to a task already deleted for good | "Your change to Buy candles couldn't be used, because the task was deleted for good." | Copy my change |
| Device clock more than a day ahead | "This device's date looks wrong. Changes could override newer ones until it is fixed." | Open date settings |
| The list needs a newer app to be changed ([ADR 0011](../decisions/0011-mixed-app-versions.md)) | "Update Family ToDo to change Groceries. Your 2 changes are safe on this device." The list is read-only | Update; Copy my changes |
| The list needs a newer app to be shown | "Update Family ToDo to see the latest Groceries. This is how it looked on December 28." Read-only | Update; Copy my changes |
| One task uses something this version doesn't know | In the task: "Update Family ToDo to change this task." It can still be deleted; the rest of the list works | Update |
| This device is too old for your personal data | "Update Family ToDo on this phone to change My Day, groups and settings. Reminders still work." | Update |
| You own the list, and a new feature would make it read-only for someone | "Daniel's app needs an update first. If you go on, Daniel can only read Groceries until then." | Not now; Go on |
| You are a member, and a new feature waits for the owner | "Priya needs to update and turn this on for Groceries." | OK |

- An interrupted upload, or two apps saving at the same moment, needs no message: the change stays "waiting" until it is confirmed.
- One notice at a time per list, the most serious first; the rest are in the status line's window. Notices don't cover the add bar.
- Clicking the status line opens a small window: last successful sync, what is waiting for each list, any problem, and Sync now.
- A new device, or one that was lost, needs only sign-in: everything saved comes back. Changes that only the lost device had are gone, and the first-run screen doesn't pretend otherwise.

## Recently deleted

In the sidebar's Settings menu and in search results as "Deleted". Lists and tasks from the last 30 days, with who deleted them, days left, Restore, and, for the list's owner, Delete for good (which asks first).
A member sees the deleted tasks of shared lists, but only the owner sees a deleted list. Right after deleting, the Undo message does the same in one step.

## Missed reminders

- At start, and after sleep, a notice says how many reminders could not sound: "3 reminders went off while this device was off". Show opens the list, oldest first. It is reachable from the
  same place until empty.
- Each has Done, Remind me later (10 minutes, 1 hour, Tomorrow 9:00 AM) and Dismiss. Dismiss all asks nothing and has Undo.
- It appears from what is on the device at once and is updated after the sync, so a task finished on another device drops out by itself.
- If the cause was a missing permission, the first line says so with a button to the right system screen.

## Export and backup

Settings, Your data: **Export everything** makes one file that this app can read back, and **Export as text** makes a readable version. Both cover every list of the active account, including shared lists the user
can open. They include the user's own reminders, My Day and groups, and leave out other people's reminders and email addresses. **Import a backup** adds the lists as new private ones and ends with a summary. Importing from Microsoft To Do is in `onboarding.md`.

## Screen readers and keyboard

- Notices are announced once, politely; only "Sign in again", "drive is full" and "access removed" interrupt.
- Buttons name their item: "Dismiss Renew car insurance". The access-removed message takes focus on its heading and returns it to the start view.
- Restoring or dismissing moves focus to the next row, and the result is announced with how many are left.
- A read-only list says so in its heading: "Groceries, shared by Priya, read-only for now".

## Open questions for the owner

1. While a deleted list can still be restored, members could open its raw file in the drive. OK (proposed), or end sharing at once and invite again after a restore?
2. Are 30 days enough for getting deleted tasks and lists back?
3. When someone else's change replaces yours in the same field, is a short "Changed by Daniel" highlight enough?
