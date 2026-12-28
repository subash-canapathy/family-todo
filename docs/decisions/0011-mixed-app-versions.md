# 0011. Different app versions on one shared list

- Status: proposed (the owner accepts it by merging the pull request that adds it)
- Gate: architecture (settled before the list file format, build plan task 2.1b)
- Spec references: PLAN.md Part B sections 5, 7, 9; synchronization acceptance requirements 2, 5, 6, 8, 10, 12; issue #38

## Context
Updates are downloaded by hand (ADR 0003), so one family will run different app versions for weeks. Every authorized device reads, joins and rewrites
the whole `list.json` (ADR 0002). An older app that drops what it doesn't know would therefore erase a newer app's data for everyone.
There is no server that could convert data or force an update.

The first release is the oldest app that will ever touch a list. Whatever it can't do about newer data can't be added to it later,
so these rules have to be in version 1.0.

## Options considered
1. **Any newer file is read-only in an older app.** Simple and safe. But one person's update stops the rest of the family from ticking off
   groceries, even when the new version only added a colour.
2. **An older app always writes and keeps what it doesn't know.** Nobody is ever stopped. But some changes can't be handled by ignoring them, such as a new
   way to work out the next date of a repeating task, and then two versions show different lists.
3. **Both: unknown data is kept and joined by everyone, and the file says when that isn't enough.** Most updates only add things and stop nobody. The
   few that don't are switched on by the owner's app, when the family is ready. **Chosen.**
4. **Each version writes its own file.** Two truths for one list, which the hard rules forbid.

## Decision

### 1. Three numbers in the header of every shared file
| Field | Meaning |
|-------|---------|
| `format` | The newest format whose additions may be in the file. For information only |
| `minWriter` | The oldest format an app must understand to write the file |
| `minReader` | The oldest format an app must understand to show it. Never above `minWriter` |

- An app knows one number, the format it understands. It is a counter, not the app version. The first release has 1, and so do all three fields.
- The header has its own checksum. Its place, its field names and the way both checksums are made never change, so every app can always read these numbers.
  They count only if the header's checksum is right. If it isn't, the file is damaged.
- The numbers join by taking the highest. Each device remembers the highest valid ones it has seen for a list and obeys those, even if the file shows lower ones after an overwrite.
  They go down only when an owner device cancels a false raise (section 4).
- `list.json`, the inboxes, each person's personal document, the local database and export files all have them. An older app never changes or resets a newer database: it asks for the update.
  It refuses a newer export before importing anything.

| The app understands | It can |
|---------------------|--------|
| `minWriter` or more | Do everything, and keeps what it doesn't know |
| `minReader` or more, but less than `minWriter` | Show the list, read-only |
| Less than `minReader` | Show its last copy with its date, read-only |

### 2. Unknown data is kept and joined, never dropped
- Everything in a file is stored in one of a few fixed shapes: a field with its timestamp, an add-wins set, a set of records, an item with its parent and
  deletion marker. The shape is written in the file. An older app can therefore join data it doesn't know, by its shape, with the same result as a newer app.
- Unknown fields, items and header fields are kept exactly as they were read, on the drive and in the local database, also when the file is rebuilt after damage.
- Each field and kind of item is marked in the file with what happens to it: kept or dropped in a move, kept or dropped in a copy, and, for a repeating task, whether it belongs to the series or to one
  occurrence. An older app follows the marks for data it doesn't know, so a later field like the assignee isn't carried into a list where it doesn't belong.
- A change (op) carries the format it was written in, and says what it does in terms of these shapes. Its `kind` is only a label. An unknown kind with known shapes is applied. If the shape
  itself is unknown, the change stays in the inbox, untouched: it isn't applied, isn't counted as seen, and isn't cleaned up, however old it is.
  A later change to an item the app hasn't seen yet waits in the same way. Only changes to items deleted for good are set aside in `archive/`.
- Rules about who may change something are checked by the field or marker that is written, never by `kind`, both for a change and when joining a file.
- Removing content for good, and the other clean-up, works by shape too. It removes the unknown fields and child items of a deleted task with it, so no text stays behind.
- **A value the app can't fully interpret in a field it knows** (a new repeat unit, for example) makes that one task read-only in the older app. It can be
  deleted, but not edited, completed, moved or copied. The rest of the list works as usual.
  Outside a task (a category, a setting, the list's look), only that value can't be changed there. Duplicating a list names the tasks it had to leave out. An export includes everything as it is.
  A note is the exception: unknown formatting makes only the note read-only, and it is moved and copied whole (ADR 0012).
- Limits on length and number (ADR 0012) apply when typing or adding. Reading and joining never refuse or cut data, so a later version can raise a limit.
- A move or copy into a list whose numbers are too low for the task's data is refused, and the app says why. "Make a step a task" is not offered for a step with unknown data, because the step would be removed.
- After an update, the app reads every file and its own stored copy again, so data it kept without knowing it now shows.

### 3. What counts as an addition
| Change in a new version | What it needs |
|-------------------------|---------------|
| New field or item that an older app can ignore without showing or doing something wrong | Nothing; `format` goes up |
| New value in a known field, including an extra part that changes its meaning | Nothing; that task is read-only in older apps |
| New shape, new join rule, new limit on who may change something, or a serious bug in how older apps write | Raise `minWriter` |
| Anything that makes an older app show something wrong, such as a new way to work out the next date | Raise `minWriter` and `minReader` |

A new field that changes how a known one works isn't an addition. It goes inside the known field's value, or the numbers are raised. Every pull request that changes stored data
says which row it is, and raising a number needs its own ADR.

### 4. Only the owner's app raises the numbers
- **Members never raise them.** A member who updates first can't stop anyone, and the owner's app can't be overtaken by a member's. Until the numbers are raised, a feature that needs it is
  off for that list, and the app says that the owner has to update or switch it on.
- **A raise is recorded in the header of the owner's own inbox first,** which only the owner can write, and stays there for good. If `list.json` has higher numbers without such a record, because of a hand edit or a faulty
  app, an owner device of any version cancels them. If the owner's inbox can't be read, nothing is cancelled.
- Each device writes the format it understands to its own person's inbox at its first sync, after each update, and again when the entry is a week old. The age is counted by the drive's clock.
- When a feature needs higher numbers, the owner's app raises them by itself if every device seen in the last 30 days is ready. Someone with access but no entry counts as not ready.
  Otherwise it names the people who aren't, says that the list will be read-only for them until they update, and lets the owner decide.
- A member's inbox never has higher numbers than its list. The member's newer app raises them to the list's only when none of that person's devices seen in the last 30 days is too old. For a personal document, the user is the owner.
- Raising is a join like any other. If an older app overwrites it on Google Drive in the same moment, the next device that has seen the higher numbers and understands them puts them back with its own copy, and
  the older data is converted and joined. This conversion gives the same result on every device and in any order.

### 5. Changes waiting in an app that can no longer write the list
- New edits are not possible, but nothing waiting is thrown away. The app still sends waiting changes to its own inbox if it can write that file. An owner
  device with a newer app takes them into the list. Until the app can see them in `list.json`, they show as waiting, never as saved. If the inbox is too new as well, they stay on the device until the update.
- After the update the app converts what is still waiting and sends it as usual. The changes keep their IDs and times, so nothing doubles and the latest change still wins.
- If the person can't update, for example on an old phone, they can copy their waiting changes as text.
- Newer apps read every older format for good. A list nobody opened for years still opens.

### 6. When the owner's app is the older one
- **It can still write the list (the usual case):** it checks, repairs and cleans up as always, following section 2. Changes it can't apply wait for a newer owner app.
- **It can't, because another of the owner's own devices raised the numbers:** it doesn't repair, rebuild, clean up or invite. All of that waits, which ADR 0008 allows: clean-up
  can be late but never early. **Removing a person always works**, because it only changes permissions in the drive.
- A newer format is never treated as damage. If the header is damaged, the owner's inbox says which numbers are right, also on a newly installed app. An owner app that is too old by those numbers
  leaves the repair to a newer one. If neither can be read, it asks the owner before it rebuilds anything.

### 7. The personal document
If a phone is too old for its user's personal document, reminders keep firing from its last copy. Snooze and dismiss still work on that phone and wait to be sent. My Day, groups
and the settings that follow the account are read-only there until the update.

## Consequences and tests that prove it
- Most updates stop nobody. When one does, the owner chose it, knowing who is affected.
- The price is paid in version 1.0: fixed shapes in the file format (2.1b), room for unknown data in the local database (2.3a), and the read-only states (2.7c, 9.1b).
- Format 1 is frozen when the first real list is kept on a real drive. Before that it can change freely.
- One person who never updates can hold back a feature until the owner decides to go ahead. The owner sees which people still have an older app; nothing is sent outside the drive. On OneDrive, other members could
  probably read these entries in the raw files too, because the list's folder is shared for reading.
- A device that was off for more than 30 days may come back to a read-only list. Its waiting changes are kept (section 5).
- **Tests:** the simulation runs old and new apps on one list, in both mock drive modes. Before a second release exists, the newer app is a test build of the engine with an extra field, item, value, kind and shape, and raised numbers.
  From the second release on, the last released engine, built from its tag, also takes part as a separate process. Sample files of every released format stay in the repo and must always open.
  The cases are in the [sync-design.md test plan](../architecture/sync-design.md#test-plan).
