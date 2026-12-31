# Sync design (issue #10)

- Gate: architecture (approved 2026-12-18). Decision, accepted 2026-12-28: [ADR 0002](../decisions/0002-sync-mechanism.md).
- Spec: PLAN.md Part B: synchronization acceptance requirements 1-12, sections 3, 5, 7, 9; Amendments 1-6.
- **Amendment 4 applies throughout:** sync, reminders and activity notifications run only while the app is running. No background jobs after the app closes. Every cold start runs a full sync before anything else. *Amendment 6 (2026-12-08) widens this: desktop keeps running in the tray / menu bar, Android schedules reminders with the OS and syncs best effort in the background. See [reminders-design.md](reminders-design.md).*
- Owner answers folded in as Amendment 5 (see end).
- Builds on [ADR 0001](../decisions/0001-cross-platform-stack.md): pure-Dart sync engine, SQLite local store.
- Evidence checked 2026-12-07. **V** = an official doc says so. **U** = unverified, spike named. **C** = community source only.

## Constraints that decide the design
1. **No server, one truth.** A shared list lives only in its owner's drive. Collaborator caches and queues are never authoritative.
2. **Provider permissions are the ACL** (Amendment 2). The app keeps no roster except a names-only copy for display (Amendment 9); anything it stores must not be able to grant access.
3. **Conditional writes differ by provider.**
   - Graph documents `if-match` with `412 Precondition Failed` on upload sessions [1] and on PATCH driveItem [3]. The simple `PUT /content` page documents no `if-match` [2] (U, SY1).
   - Drive v3 `files.update` documents **no precondition parameter**, and the File resource has **no `etag` field** [9][10]. A Nov 2026 forum question asking whether `If-Match` works is unanswered [11]. **Design assumption: on Google, concurrent whole-file writes can silently overwrite each other.**
4. **Google `drive.file` is per file.** The app sees only files it created or the user picked [12]. Community reports say picking a folder does not expose its children or files added later [13] (C; SY3).
5. **No push without a server.** Graph webhooks and Drive watch channels need a public HTTPS endpoint [18]. Clients poll while the app is running, including hidden in the tray or menu bar on desktop, and best effort in the background on Android (Amendments 4, 6).
6. **File ownership on Google.** A file a member creates in the owner's folder is likely owned by the member (U, SY3), and ownership can't be moved without the new owner's consent [19]. A removed member could keep editing files they own.

## Options compared
Key: + meets, ~ meets with extra mechanism, - fails or high risk.

| | (a) One JSON snapshot per list, If-Match + client merge | (b) Per-device append-only logs, owner compacts | (c) CRDT library document stored as files | **(D) Owner-created files: CRDT `list.json` + per-member inboxes (recommended)** |
|---|---|---|---|---|
| 1-2 concurrent adds, different fields | + on Graph; **- on Drive** (lost updates) | + | + | + field-level join; retained ops heal lost overwrites |
| 3 same-field conflict | ~ needs merge base kept locally | ~ LWW-HLC | ~ library keeps conflicts; domain policy custom | + LWW by UTC-based HLC timestamp, latest wins (Amendment 5c) |
| 4 delete vs edit | ~ custom | ~ tombstones | ~ custom | + delete wins, edits kept under tombstone |
| 5 offline, "committed" only when accepted | ~ | + | + | + "saved" only when read back from `list.json` |
| 6 idempotent retries | ~ op IDs needed anyway | + (device, seq) | + | + per-device version vector |
| 7 recurrence once | ~ custom | ~ custom | ~ custom | + derived next occurrence, deterministic IDs |
| 8 referential integrity | ~ | ~ | ~ | + reducer invariants; moves = copy then tombstone |
| 9 revocation | + provider blocks writes | **- on Google**: member-owned logs stay editable | same as transport | + members write only owner-owned files |
| 10 corruption, quota, throttling | ~ single point of failure | ~ many files | - opaque binary | + hash-checked JSON, rebuilt from replicas and inboxes |
| 11 time | same in all options | same | same | same |
| 12 convergence | - on Drive | + | + | + join of everything accepted |
| Google `drive.file` | + | **- other devices' new files invisible [13] (C)** without restricted `drive` scope | as transport | + fixed owner-created files, picked once per list |
| OAuth / verification cost | low | Google: restricted scope, verification, possibly security assessment [12] | as transport | low |
| Polling cost | 1 file per list | list children or delta | as transport | 1 metadata read per list per poll |
| Platform reach | all | all | no official Dart Automerge binding (U) [20] | all, pure Dart |
| Operating cost | none | none | none | none |

**Why not (a):** on Drive it loses updates; making it safe turns it into (D).
**Why not (b):** fails on Google under `drive.file` and weakens revocation there.
**Why not (c):** doesn't solve transport or domain rules; adds a native dependency and an opaque format, against section 7 portability.

## Recommended design (D)

### Folder and file layout (owner's drive)
`Family ToDo/lists/<listId>/`
- `list.json`: canonical list state. Owner-created.
  - Google: shared **writer** with every member.
  - OneDrive: list folder shared **read** for discovery through one invitation link [7][8]; `list.json` gets **write** for each member (U, SY4).
- `inbox-<memberKey>.json`: one per member, including the owner. Owner-created. **Writer = that member only.** Holds the member's ops, kept at least 30 days after acceptance.
- (Attachments are deferred past the first release, Amendment 5e: no upload slots or `attachments/` folder in v1.)
- `archive/`: removed members' inboxes and quarantined corrupt copies.

`Family ToDo/personal/state.json` + `inbox.json` in each user's own drive use the same mechanism for personal data: My Day (picks, hidden tasks and order), groups, list order, reminders, the settings that follow the account (`docs/design/search-settings.md`), import history (ADR 0009), references to joined lists and when they were joined or left (display only). My Day stays personal (section 3).

- `memberKey` is the provider's stable user ID: Drive `permissionId`; Graph user ID (U, SY4).
- **Member list = the provider permissions** on `list.json` (Google) or the list folder (OneDrive). Inboxes grant nothing and are never used to decide access.
- Google: the member picks `list.json`, and their inbox in one Picker session [17] (U, SY3). OneDrive: the member opens the folder's share link once.

### Data model
- **Op:** `opId` (random 128-bit) · `deviceId` + `seq` · `actor` (memberKey) · `hlc` (hybrid logical clock) · `kind` · `entityId` · `fields{name: value, base}` · `format`; `base` is the opId of the value the device saw before editing.
- **list.json:** header (`format`, `minWriter`, `minReader`, `listId`, `ownerKey`, `writtenBy`, `hlc`, `sha256(body)`, and the header's own checksum); body with entities, one register per field, tombstones and purged-ID set, version vector, and `recentOps` (last 30 days; feeds activity notifications for #11; for a note it holds only that it changed, not the text, [ADR 0012](../decisions/0012-limits-note-format-and-speed.md)).
- **Field register (Amendment 5c):** last writer wins. Winner = highest `(hlc, opId)`, where `hlc` is a UTC millisecond timestamp (see Time); the losing value is discarded, not kept. The join is commutative, associative and idempotent.

### File format 1
Written by `packages/engine/lib/src/file_envelope.dart`, `shared_doc_json.dart` and `op_json.dart`; the names of fields are in `rules.dart`. It can change freely until the first real list is on a real drive (ADR 0011).
- **Around every file:** JSON in exactly three lines: the header, the header's checksum, the body. The header holds the body's checksum. Both are SHA-256 over the exact bytes, so an app can check the version numbers without reading the body.
  This part never changes. A file that was reformatted by hand counts as damaged.
- **Body of `list.json`:** `items` (each with where it is, `fields` as registers, `sets` as add-wins sets, `life` and `forGood` for deletion), `removed` (IDs after the clean-up), `seen` (version vector), `marks`, and `recent` (recent changes and the date they start).
  A value set by the change that made its item doesn't repeat that change's ID and time.
- **Body of an inbox:** `changes`, and `devices` with the format each understands.
- **Extra header fields** of a newer app never change their value. If two copies differ, the larger text stays, so a newer app that needs another value uses a new name.
- **Marks** (move, copy, series; ADR 0011) are written only for fields and items that format 1 doesn't have. Those of format 1 are fixed in every app, so a file can't alter them. A newer app sends the marks with the change that uses
  them. Something without marks is kept in every case.
- **Size:** 2.8 MB for 2,000 usual tasks with every field changed once, and 2,000 recent changes (target 3 MB, ADR 0012).

### Per-field conflict policy (requirements 2, 3)
| Field | Policy |
|---|---|
| title, note (whole value), due date, recurrence rule, importance, assignee, list name, theme (colour, icon, background) | LWW register by UTC-based HLC; latest change wins, loser discarded (Amendment 5c). No character-level text merge. A note is its text and formatting together (ADR 0012). |
| categories (Amendment 10a) | Add-wins set of category IDs on the task. The list holds each category's name and colour as LWW registers. |
| deleted list | LWW register on the list, written by the owner's devices only: deleted or not, by whom, when (ADR 0008). |
| names-only copy of the people (Amendment 9) | Written by the owner's devices from the provider's permissions: name, joined or not, "as of" date. For display and assigning only; never read to decide access. |
| completed / reopened | LWW register; recurring tasks use occurrence records. |
| steps | Add-wins set of step IDs; each step has title, done and position registers; step state unchanged when parent completes or reopens. |
| attachments | Deferred past the first release (Amendment 5e). |
| position | Fractional-index string register; ties broken on entityId; no rebalancing writes. |
| My Day, groups, list order, settings, **reminders** (per user, Amendment 6c) | Personal doc only. All are LWW registers. Reminder time is keyed by task, or by series for a repeating task; snooze and acknowledgement by occurrence ([ADR 0004](../decisions/0004-reminders-and-notifications.md)). |

### On the device
`packages/engine/lib/src/local_store.dart`, one SQLite database per account:
- For each document the last copy as a whole file, also what this app can't read, with its date, and the changes made here that aren't done yet (the outbox). What people see is the copy with those changes applied.
- An edit only adds to the outbox. Its number (`seq`) and time (HLC) are given out in the same transaction, so two processes never use one twice.
- One sync at a time: the one that syncs keeps a transaction open in a second, empty database. That works between processes and between isolates of one process, and ends when the app is killed.
- The database has a version of its own. An older app doesn't open a newer one. Nothing of it goes into Android's backup or to a new phone.
- **A computer restored from a backup, or a copied user folder,** brings back an old database with the same device ID. Two different changes can then have the same device and number, so a number in the version vector doesn't prove that a change arrived. Before it sends anything, a device looks in its inbox and in `list.json` for its own ID: with a number of a waiting change on another change, or with such a number in the version vector while the waiting change itself is in neither. Then it takes a new device ID and gives all its waiting changes, in every document, new numbers. They keep their own IDs, so a change that did arrive doesn't count twice.

### Algorithms
**Local edit:** one SQLite transaction appends the op to the outbox; UI shows "not yet saved to <owner>'s drive". A note being typed is first a local draft with its time and `base`, and becomes one op after a pause (ADR 0012).

**Sync cycle (any device; code: `syncer.dart`),** one document after the other:
1. **Look:** ask for the version of `list.json`. If it is the one in the last copy and no change is waiting, that is all. The same if the list was damaged, too new or view-only last time and nothing has changed since. Else read it.
2. **Push to inbox:** read the inbox, add the waiting changes, write. Graph: upload session with `if-match` [1], again after a 412. Drive: note `version`/`headRevisionId`, read back after writing, again if changes are missing [10]. The device's entry in the inbox's `devices` is written along; a device that never changes anything has none yet (2.7c).
3. **Publish:** join what was read with the last copy, the waiting changes and all other changes in this person's inbox. If the result or its header's numbers are different, write it (conditional as above) and read it back; again from the start if a waiting change is missing or a newer app has raised `minWriter` meanwhile. If more than 30 seconds have passed since the end of the read, such as when the computer slept, read again first; the inbox isn't sent a second time, so a slow connection gets there too.
4. **Confirm:** a change is **saved** (requirement 5) once a read of `list.json` after the write contains it: its number, and not on another change. If a later read doesn't, it is waiting again, and the 10 minutes start again. It stays on the device until a read at least 10 minutes later still shows it, and it was in the inbox before this sync wrote there: then it is **confirmed** and no longer kept here. Its inbox copy stays at least 30 days.
5. **Save** the new copy and what became of the changes, in one transaction. What people see is that copy with the changes that are still waiting. If the file is one this app may not write, the copy is the file itself, byte for byte.

**If sending fails** (drive full, damaged inbox, no permission), nothing goes into the list, because a change must never be only there. What others did still arrives: steps 4 and 5 go on with what was read.

**Repair:** every device puts back what someone overwrote, if it is in its last copy or its waiting changes. The inbox is read only when a change is waiting, so a change that only a lost device ever had, and that got no further than the inbox, waits for the owner check (2.7a).

**Rule for every clean-up:** because the last copies are joined in, whatever is just left out of `list.json` comes back from the next device. A clean-up needs a marker that stays, or a date up to which things are gone and that only goes up (as `recentFrom`). This concerns the finished occurrences in 2.6b, and 2.7b. For the same reason an older file version restored on the provider's website is undone.

**Limits:** a small request without an answer within a minute counts as offline, for all lists. Reading or writing a file may take five minutes, and then only that list waits. A write may still arrive after that, which does no harm. After five attempts in a row that others were faster than, the next sync goes on. If drives turn out to answer with old contents at times (spike SY2), the setting `readsCanBeOld` makes a change count as saved only after two reads at least a minute apart, and an unchanged version only then stops the reading. A store must never give a version newer than the bytes it came with.

**Changes to something deleted for good** by someone else meanwhile are kept in the database until the app has told the person (`LocalStore.setAside`).

**Not here yet:** lists one after the other are too slow for the 10 seconds of ADR 0012 at 50 lists on a slow connection. 2.4d measures it, and syncs several at once and uses the change feed for own lists where needed. Activity notifications come from others' `recentOps` (epic 7).

**Cold start (Amendment 4):** before showing lists as current, the app runs a full sync cycle for the personal doc and every list (push outbox, publish, pull). The UI shows cached data marked "syncing" meanwhile. Afterwards it shows a summary of other members' changes since the last session (from `recentOps`) and a list of reminders that fell due while the app was closed. After the app is quit (desktop) or between Android background syncs, nothing runs; unsent ops wait in the outbox for the next sync (Amendment 6).

**Owner audit** (runs on any owner device while the app is running, including at cold start; normal operation doesn't depend on it): create inboxes for new permission holders (including people added in the provider's web UI); heal `list.json` from inboxes; flag ops whose actor's inbox lacks them after 1 hour as "unverified" (display only); compact (`recentOps` > 30 days dropped, content of tasks deleted more than 30 days ago removed (ADR 0008), tombstones > 90 days purged, lists deleted more than 30 days ago unshared and then moved to the drive's recycle bin, version-vector exceptions pruned); archive removed members' inboxes.

**Why a single mutable file is acceptable here (hard rule):** correctness rests on the CRDT join, retained sources (outbox until confirmed, inboxes 30+ days, owner audit), op IDs plus version vector, and only optionally on `If-Match`. A lost overwrite on Drive is temporary and repaired by the next writer or audit.

**Recurrence (requirement 7, [ADR 0005](../decisions/0005-recurring-tasks-and-my-day-dates.md); code: `repeats.dart`):**
- **One item, the series, stays for good.** It has a rule register (unit, interval, effective date, weekdays, and the day and month if they differ from the effective date's) and a set of completion records `{of, d, c}`: the occurrence, its rule date, and the civil date on the completing device. So an edit made offline is never lost on an occurrence that others have finished meanwhile: it is on the series.
- **The open occurrence is derived,** never stored: from the record with the latest `d`, then the earliest `c`. It falls on the first rule date after that `d`, not before its `c`, and not before the rule took effect. Its ID is `H(series, ID of the completed occurrence before it)`; the first one has the ID of the series. If that one has a record too, because two people completed a different number offline, it is the next in the chain that has none. Moving a date never changes an ID.
- **What belongs to one occurrence only** (a moved due date, a step's tick, and fields a newer app marks `series: false`) is in a field named `due@<occurrence>`; the plain name is for the first one. So occurrences never overwrite each other, and an undo finds everything as it was. A kind of item marked so names its occurrence in `occurrence`.
- **Completing** adds a record and makes a separate task with a copy of everything, steps included. Its ID and its steps' IDs are hashes of the occurrence's, so two people who complete the same one make the same task. `occurrence: {series, of}` says where it came from, and the add-wins set `finished: {on, by}` who completed it. It isn't inside the series and needs nothing from it, so it outlives it.
- **Undo** removes the entries of the latest occurrence that this device has seen, in the records and in `finished` (observed-remove), so another person's completion stays. The copy is then hidden until the series goes on without that occurrence, because someone else completed a later one. Then it shows as an open task of its own. **Reopening an older one** makes it a task of its own; its record stays.
- **Turning repeat off** stores `{only: occurrence, d}` instead of a rule. If someone else completes that occurrence meanwhile, it is done and nothing is open.
- **In the sync** the ops of one action are published together, because each sync sends all that is waiting. Else an occurrence could show as open and finished for a while.
- **For the clean-up (2.6b):** removing a series also removes its hidden copies, or they would show. Records, old ticks and old moved dates grow by about 0.1 KB each; decide there how those of long-finished occurrences go. **For moves (2.6a):** occurrence IDs contain the series' ID, so a move that changes it must translate the names.

Concurrent or retried completions therefore give one completion and one next instance.

**Deletion (requirement 4):** tombstone; delete wins over concurrent or stale edits, which are kept under the tombstone. Restore is an explicit op (section 7 recovery, 30 days). The 30 days count from when an owner device first sees the deletion, by the drive's clock at both ends. "Delete for good" is an op only the owner's devices may write; it removes the content at the next compaction, and the tombstone's ID stays. The first-seen time is stored per deletion `opId`; the earliest wins, and deleting again starts a new one. Compaction reads all inboxes first, then sets a permanent "content removed" marker. Later edits, restores, healing and rebuilds never refill it; they go to `archive/` and the user is told. Edits to purged entities never recreate them; they go to `archive/` and the user is told.

**Owner-only ops (ADRs 0007, 0008):** deleting or restoring the list, "delete for good", and the names-only copy. Members can write `list.json`, so every reducer ignores such an op if its actor is not `ownerKey`. Before removing content, unsharing or recycling, an owner device also checks that the op is in the owner's own inbox, which only the owner can write, and keeps it there until the action is done.

**View-only access given in the provider's website (ADR 0007):** the list is read-only for that person, and no ops are queued. Ops queued before the change are kept and can be copied out, as after a removal.

**Referential integrity (requirement 8):** children of a tombstoned task stay attached to the tombstone. Cross-list move = copy (with `movedFrom`, wait until saved) then tombstone source (`movedTo`) under a `moveId`; both steps retry safely; failure leaves a visible linked duplicate, never a loss. Assignment cleared on move (as in To Do). A repeating task takes its rule and latest completion with it, and a completion made in the old list during the move is passed on (ADR 0006). Assignees without permission show as "former member".

**Attachments:** deferred past the first release (Amendment 5e). A later design must handle Google members without the restricted Drive scope.

**Time (requirement 11):** each op's `hlc` is the device's clock in UTC milliseconds, raised to just above the highest timestamp the device has already seen, plus a counter. In normal use this is simply "latest UTC timestamp wins" (Amendment 5c); the raise only matters when a device's clock is behind, so an edit made after seeing a value is never beaten by it. Devices > 1 day ahead get a warning. Due dates are civil dates. Recurrence works on civil dates and has no time zone (ADR 0005). Reminders in a spring-forward gap move to the first valid instant; in a fall-back overlap they use the first. **Reminders are floating local times (Amendment 5b):** a 9:00 reminder fires at 9:00 in the device's current time zone wherever it is. My Day holds `(occurrence, civilDate)` picks, `(occurrence, civilDate)` hidden entries and the user's order in the personal doc, so the daily reset needs no write.

### Mixed app versions ([ADR 0011](../decisions/0011-mixed-app-versions.md))
- **Header check first.** After the header's own checksum, and before the body's checksum and any join or write, an app compares the format it understands with `minWriter` and `minReader`, using the higher of the file's numbers and the highest valid ones it remembers. Below `minWriter` it skips step 2 (publish) and the owner audit. Below `minReader` it also keeps showing its last copy.
- **Join by shape.** Registers, add-wins sets, record sets and entities (with parent and tombstone) are marked as such in the file. Unknown ones are joined by the same rules, kept verbatim in SQLite, and count for the HLC.
- **Version vector.** An op is recorded as seen only when its whole effect was applied, or when it can never have one: it breaks an owner-only rule, or its item was deleted for good. An op with an unknown shape leaves a gap, stays in the inbox past 30 days and is never archived as done. So does an op whose target entity isn't known yet; only ops on purged IDs go to `archive/`. Pruning exceptions never closes such a gap, whatever its age.
- **Owner-only rules** are checked by the register or marker written, not by the op's `kind`, also when joining a file.
- **Compaction** removes unknown fields and child entities together with the deleted task they belong to. An unknown entity with its own expired tombstone is removed too, but never one without.
- **Inbox.** It also holds `devices{deviceId: format, asOf}` for that member's devices. An app that may not write `list.json` still does step 1 (push to inbox) if the inbox's own numbers allow it.
- **Raising** `minWriter` or `minReader` is done by owner devices only, recorded first in the header of the owner's inbox. A device that has seen higher valid numbers than the file now shows (a lost overwrite on Drive) and understands them restores them, with its own replica joined in. An owner device cancels numbers that have no such record; the cancelled raise's ID stays in the header, so devices forget the numbers they remembered from it.

### Polling
| Who | Graph | Drive |
|---|---|---|
| Member, per shared list | `GET /drives/{d}/items/{id}?select=eTag,cTag`, one request per list per poll; delta on another user's folder U (SY6) | `files.get(version,md5Checksum)`, 5 quota units; or one `changes.list` (100 units) for all picked files [14][15] (coverage U, SY6) |
| Owner devices | `delta` on own drive [4]; 410 means full resync | `changes.list` on own files |
| Interval (tunable at design gate) | Full sync at cold start; 30 s for the list that is open; 3 min for all while the app is running; 1 s after a change made here (`sync_loop.dart`); desktop: same while hidden in the tray / menu bar, none after Quit; Android: WorkManager periodic, best effort, 15 min minimum (Amendment 6) | same |

Drive project quota is 1,000,000 units/min and 325,000 per user/min [15]; at 50 units/min per device, about 20,000 devices with the app open at once. Closed apps cost nothing.

### Failure handling (requirement 10)
| Failure | Behaviour |
|---|---|
| Interrupted upload | JSON content replaced by one request, old or new (U, SY7). Ops stay pending until saved. |
| Token expiry | Refresh, else re-auth prompt [16]. Queue kept; never written under another account. |
| Quota | Graph 507 [6]; Drive 403 `storageQuotaExceeded` [16]. Pending kept; member sees "<owner>'s drive is full". |
| Throttling | Graph 429/503 with `Retry-After` [5][6]; Drive rate-limit errors with truncated exponential backoff [15][16]. |
| Corrupt or externally edited `list.json` | Never overwritten blindly. Members go read-only ("waiting for <owner>"); an owner device quarantines the bad file to `archive/`, rebuilds from replica + inboxes, writes and reports. |
| File deleted outside the app | Owner device asks the owner first: put it back, or delete the list (ADR 0008). Putting it back restores from trash (keeps ID) or recreates; on Google a new ID means members pick again. Members see "can't be found" and keep their cached copy. |
| Written by a newer app than this one understands | Not damage, so never quarantined or rebuilt. Read-only until updated; waiting ops are kept (ADR 0011). |
| Concurrent overwrite (Drive) | Healed by re-sending and owner audit. |

### Revocation (requirement 9)
- Removing a member (in the app or provider web UI) removes their permissions on `list.json`/folder and their inbox. Removal is only a stop-sharing action (Amendment 5d): nothing in the list is changed. All are owner-owned, so **the provider rejects later writes** (Graph 403/404, Drive 404/403 [16]). Propagation delay measured in SY5.
- The removed member's queued ops stay local, marked "not saved: access removed", exportable as text, never shown as saved. Cached list deleted once acknowledged.
- Ops accepted before removal stay accepted; owner audit folds the rest of the inbox and archives it.
- **Boundary:** already downloaded data can't be erased remotely.

### Convergence (requirement 12)
Canonical state = join of every op the owner's drive accepted. Every op stays recoverable (outbox until confirmed, inbox 30+ days) until it is in `list.json`. All clients run the same deterministic reducer, so after activity stops every view equals `list.json` = reduce(all accepted ops).

## Test plan
Pure-Dart engine tests on Linux CI against a **simulated drive** (`MockDriveStore`, ADR 0002) with **GraphLike** (eTag, `if-match` → 412) and **DriveLike** (no precondition, injected lost overwrites) modes. Fault injection: 401, 403/404 revocation, 412, 429/503, 507/quota, truncated or corrupted bodies, external edits and deletes, per-device clock skew and timezone. Seeded simulation/property tests: random devices and offline periods, then quiescence, then invariant check. Provider tests on real OneDrive and Drive test accounts run nightly.

| Req | Engine tests (simulated drive, both modes) | Provider / cross-device acceptance |
|---|---|---|
| 1 | Two devices add different tasks offline, any sync order: both present; property over 10k seeds | 2 accounts x 2 devices per provider add at once |
| 2 | Title vs due date edited concurrently: both kept | Same on real providers |
| 3 | Same-field edits: latest (hlc, opId) wins on every replica regardless of delivery order; loser discarded; a device with a slow clock that edits after seeing a value still wins | Conflict identical on Windows, macOS, Android |
| 4 | Delete vs edit: stays deleted, edit kept, restore works, purged IDs never recreated; a wrong device clock never purges early; restore racing purge never gives an empty task; deleted list restored with offline edits; forged owner-only op ignored | Delete on one device while another edits offline |
| 5 | Ops pending until read back; kill process at every step: nothing reported saved early; reconnect or next cold start sends each once | Airplane mode 24 h, edit, reconnect; edit, quit app, relaunch next day |
| 6 | Duplicate every request/response: no duplicate tasks, steps, completions, occurrences | Network drop during publish, retry |
| 7 | N devices complete same occurrence concurrently incl. retries: one completion, one next instance; rule edit vs completion deterministic; same occurrence completed on different days while one device then completes several more; undo racing a completion; ten missed days give one tick | Two phones complete a daily task at once |
| 8 | Concurrent reorder, step edit, move: no orphans; retried move gives no loss, at most linked duplicate; equal keys tie-break identically; completion during a move is passed on | Move between two owners' lists while source is edited |
| 9 | Revoke during queued ops: 403/404, marked "access removed", never saved; prior accepted ops kept; inbox archived; a hand-edited names-only copy changes nobody's access | Remove member in app and in web UI; measure propagation |
| 10 | Each failure above: no op lost, correct status; corrupt file quarantined and rebuilt; lost overwrite healed by re-send and by audit with originator gone | Kill network mid-upload; fill drive to quota; hand-edit `list.json` |
| 11 | ±1 day clock skew: causal edits win; DST in 3 zones; due dates stable across zones; My Day reset with no write | Change device timezone and clock on Android and desktop |
| 12 | After every simulation: replicas == `list.json` == reduce(accepted ops); compaction preserves state | Nightly: 3 OSes x 2 providers converge |

**Old and new app on one list ([ADR 0011](../decisions/0011-mixed-app-versions.md)),** both modes, each also as part of the random simulation:

| Case | Expected |
|---|---|
| The new app adds an unknown field, item and op kind; the old app edits, syncs and rebuilds the file | Nothing unknown is lost or altered; `list.json` is the same as if only new apps had joined it |
| Both apps edit the same task, which has an unknown field, in any delivery order | Same result on every device |
| A task has a repeat rule the old app can't interpret | Read-only there, can be deleted; every other task works |
| `minWriter` is raised while the old app is offline with waiting changes | Nothing shown as saved early; the changes reach the inbox, a new owner device takes them in; after the update each is there once. If the inbox is too new as well, they stay on the device until the update |
| `minReader` is raised | The old app shows its last copy with its date, and writes nothing to `list.json` |
| The old app overwrites a raise (DriveLike) | The numbers come back and no change is lost; an old app that saw the raise doesn't write again |
| `minWriter` is set to 99 by hand, or the header is damaged | An owner device cancels or repairs it, and everyone can write again |
| A member's op of an unknown kind writes an owner-only field | Ignored by both apps |
| An op creates an item of an unknown shape, a later op edits it, and the old owner app cleans up for 60 days | Both are applied by the first newer owner app |
| The old app completes a repeating task with unknown fields and child items | Same next occurrence and IDs on every device, following the marks |
| A member's new app meets a list with lower numbers | It never raises them; the feature is off |
| The owner's app is the older one, still allowed to write | Audit, healing and compaction work; an op it can't apply stays in the inbox and is applied by a newer owner app |
| The owner's app is too old to write | No rebuild, clean-up or quarantine, also with a damaged header; removing a member still works |
| The old app deletes a task with unknown fields and child items, and the 30 days pass | No content of it is left in `list.json` |
| The old app moves such a task to another list | Those marked to be kept arrive, the others don't; refused if the other list's numbers are too low |
| The old app is installed over a newer local database, or imports a newer export | The database is untouched and nothing is imported; the app asks for the update |
| A phone is too old for the personal document | Reminders still fire; snooze waits and is sent after the update |
| The old app updates | Data it kept without knowing it now shows, also when the file didn't change |

## Owner answers (Subash, 2026-12-07; PLAN.md Amendment 5)
1. A member's change reaching others only after both apps have run since: **acceptable for the first release.**
2. Reminders: **always the device's current local time.**
3. Same field changed on two devices: **latest change by UTC timestamp wins**; no conflicting versions kept.
4. Removing someone: **only stops sharing**; earlier changes stay.
5. Attachments opened only in the browser for Google members: **not acceptable; attachments deferred** past the first release (backlog).

## Spikes (fold into #8 OneDrive and #9 Drive)
**Deferred to a release gate (PLAN.md Amendment 7, 2026-12-18).** The owner chose to build against a mock drive first. These spikes run before the first release and before a real backend is used for shared lists, not before the architecture gate. The run plan, account setup and cleanup are in [spikes/8-9-drive-storage](../../spikes/8-9-drive-storage/README.md). Until then the engine and the app use `MockDriveStore` (ADR 0002), whose GraphLike and DriveLike modes encode the assumptions below; a failing spike changes the mock and the affected backend, not the app above the interface.

| # | Question | Method | Pass / fail |
|---|---|---|---|
| SY1 (#8) | Does Graph honour `if-match` on simple `PUT /content` and upload sessions? | 100 writes with stale eTag per route | 412 every time on the route we use |
| SY2 (#9) | Does Drive `files.update` honour `If-Match`; do `version`/`headRevisionId` reveal interleaving? | Two concurrent writers, 1,000 rounds | Expected no precondition; pass if interleaved writes are reliably detectable |
| SY3 (#9) | `drive.file` visibility and ownership | Folder pick exposure; cross-app file reads; multi-file pick in one session on Android, macOS, Windows; ownership of member-created files after removal | Multi-file pick works in one step; others recorded |
| SY4 (#8) | Per-item permissions on personal OneDrive | Folder shared read, child shared write; record stable user ID, also in `lastModifiedBy`; repeat with 20 people (ADR 0012) | Provider enforces both; 20 people work, or the limit is lowered |
| SY5 (#8, #9) | Revocation propagation | Remove member, write every 5 s | Time to 403/404 under 5 min |
| SY6 (#8, #9) | Poll cost and coverage | Graph item GET in another drive; delta on shared folder; Drive `changes.list` coverage of picked files; quota per device-day | Changes detected within one interval; within quota |
| SY7 (#8, #9) | Atomic content write when interrupted | Cut connection mid-write 100 times | Always old or new, never partial |
| SY8 (#9) | Restore from trash keeps file ID and Picker grant | Trash `list.json`, restore, member reads | Member access unchanged |
| SY9 (#8) | Restore from OneDrive's recycle bin | With `Files.ReadWrite` alone: trash a list's folder, restore it, member reads and writes | Same ID, member access unchanged |

This table is a summary. The exact pass rules, and what changes if a test fails, are in [ADR 0002](../decisions/0002-sync-mechanism.md#if-a-drive-test-fails).

## Sources
[1] https://learn.microsoft.com/en-us/graph/api/driveitem-createuploadsession
[2] https://learn.microsoft.com/en-us/graph/api/driveitem-put-content
[3] https://learn.microsoft.com/en-us/graph/api/driveitem-update
[4] https://learn.microsoft.com/en-us/graph/api/driveitem-delta
[5] https://learn.microsoft.com/en-us/graph/throttling
[6] https://learn.microsoft.com/en-us/graph/errors
[7] https://learn.microsoft.com/en-us/graph/api/driveitem-invite
[8] https://learn.microsoft.com/en-us/graph/api/shares-get
[9] https://developers.google.com/workspace/drive/api/reference/rest/v3/files/update
[10] https://developers.google.com/workspace/drive/api/reference/rest/v3/files
[11] (C) https://discuss.google.dev/t/drive-api-v3-supported-if-match-contract-for-media-only-file-replacement/410305
[12] https://developers.google.com/workspace/drive/api/guides/api-specific-auth
[13] (C) https://discuss.google.dev/t/google-drive-sheets-api-with-drive-file-scope-on-shared-folder-files/402266
[14] https://developers.google.com/workspace/drive/api/guides/manage-changes
[15] https://developers.google.com/workspace/drive/api/guides/limits
[16] https://developers.google.com/workspace/drive/api/guides/handle-errors
[17] https://developers.google.com/workspace/drive/picker/guides/desktop-mobile-picker
[18] https://learn.microsoft.com/en-us/graph/change-notifications-delivery-webhooks
[19] https://developers.google.com/workspace/drive/api/guides/transfer-file
[20] https://automerge.org/docs/reference/api/
