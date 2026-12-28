# 0008. Recovery and retention

- Status: accepted (owner, 2026-12-28)
- Gate: design
- Spec references: PLAN.md Part B sections 7, 9; synchronization acceptance requirements 4, 9, 10; Amendments 5c, 6d

## Context
Section 7 proposes recovery of deleted items without Outlook. [sync-design.md](../architecture/sync-design.md) has a restore step for tasks (30 days)
and removes the last traces of a deleted task after 90 days, and it leaves retention periods and whole lists to a section 9 ADR.

## Options considered
**A deleted list**
1. Move its folder to the drive's own recycle bin at once. Simple, but members lose access, and on Google a restored file may need everyone to
   pick it again (spike SY8).
2. Mark the list as deleted and leave the folder where it is for 30 days, then move it to the drive's recycle bin. Restoring needs no new
   invitations. **Chosen.**

**Losing side of a conflict:** already decided by the owner: the latest change wins and the other value is not kept (Amendment 5c).

## Decision

| What | Kept for | Who can restore |
|------|----------|-----------------|
| Deleted task, with its steps and note | 30 days | Anyone who can edit the list |
| Deleted list, with all its tasks and people | 30 days, then the drive's own recycle bin | Its owner |
| Completed tasks | Until deleted | n/a |
| Missed reminders | Until dealt with, or 30 days | n/a |
| Unsent changes after losing access | Until the person closes the message | n/a |

- A restored task returns to its list as it was. If its list is deleted too, the list has to be restored first.
- Deleting a list removes it from every member's app. While it can still be restored, its file is still shared in the drive, so a member could open
  the raw file there. Choosing "Stop sharing" first ends that at once. When the 30 days are up, sharing ends before the folder is moved to the recycle bin.
- "Delete for good" is possible earlier, for the list's owner only, so no member can undo everyone's safety net. A task leaves every app at the next sync, but
  traces can stay in the drive for 30 days or more: in members' inbox files, recent changes and the provider's own file history. The app says so.
- The 30 days count from when an owner device first sees the deletion, using the drive's clock, not the device's, at both ends. Cleaning up needs a connection, so it can be late but never early.
- Export and backup: the user can export all their lists to one file at any time. Importing it makes new, private lists and never overwrites existing ones.

## Consequences and tests that prove it
- Deleted text stays in the owner's drive for up to 30 days, and longer in the drive's own recycle bin. The app says so.
- sync-design.md needs a "list deleted" marker and early removal of a deleted task's content once this is accepted. Its
  "file deleted outside the app" row changes from restoring by itself to asking the owner first.
- Tests: delete and restore a task and a list with a member offline throughout; edits made to a deleted list on an offline device are kept and
  come back with the restore; nothing is removed before 30 days with a wrong device clock; exported file imports into equal lists.
