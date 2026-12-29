# 0002. Serverless sync mechanism

- Status: accepted (owner, 2026-12-28, before the real-drive tests SY1-SY8; they run in March 2027 and stay a release gate, PLAN.md Amendments 7 and 11)
- Gate: architecture
- Spec references: PLAN.md Part B synchronization acceptance requirements 1-12; sections 3, 5, 7, 9; Amendments 1-7, 9, 11

## Context
Family ToDo has no server, and a shared list's only source of truth is its owner's drive (CLAUDE.md, Part B section 5). Provider permissions are the only access control (Amendment 2). Both OneDrive and Google Drive ship in the first release. The sync engine is pure Dart over SQLite (ADR 0001).

Provider facts that shape the decision (details and URLs in [sync-design.md](../architecture/sync-design.md)):
- Graph documents `if-match` / 412 on upload sessions and PATCH, but not on simple `PUT /content`.
- Drive v3 `files.update` documents no precondition, and the File resource has no `etag`, so concurrent whole-file writes on Google can silently overwrite each other.
- Under the non-sensitive `drive.file` scope, an app sees only files it created or the user picked. Community reports say a folder pick does not expose files inside it.
- Neither provider pushes changes without a public endpoint, so clients poll.
- The hard rule forbids relying on a single mutable file, a lock or version history for concurrency.

## Options considered
1. **(a) Single JSON snapshot per list with If-Match and client merge.** Works on Graph, loses updates on Drive.
2. **(b) Per-device append-only logs in the shared folder, merged by every client, compacted by the owner.** Works on OneDrive. On Google it needs the restricted `drive` scope (verification, possibly a security assessment), and member-created log files likely stay member-owned and editable after removal, which weakens revocation.
3. **(c) A CRDT library document (Automerge-style) stored as files.** Still needs (a) or (b) as transport; no official Dart binding; opaque format; domain rules still custom.
4. **(D) Owner-created files only.** A domain-specific CRDT state file per list, joined by any authorized device, plus per-member inboxes that act as retained sources and give attribution the provider enforces.

## Decision
**(D)**.
- **Files.** Each list folder in the owner's drive holds `list.json` (canonical CRDT state) and one `inbox-<memberKey>.json` per member (writable only by that member). Attachments are deferred past the first release (Amendment 5e). The owner's devices create all of them. Member lists come from provider permissions; inboxes grant nothing.
- **Ops.** Every change is an op with a random `opId`, `(deviceId, seq)`, a hybrid logical clock (HLC) and per-field `base`.
- **Conflict policy.**
  - Fields are LWW registers ordered by `(hlc, opId)`, where `hlc` is a UTC millisecond timestamp nudged above any timestamp already seen: the latest change wins and the losing value is discarded (Amendment 5c).
  - Collections are add-wins sets.
  - Ordering uses fractional-index keys.
  - Delete wins, with edits kept under the tombstone and an explicit restore.
  - A recurring task's next occurrence is derived, with deterministic IDs.
  - My Day and other personal state live in each user's own personal document.
- **Sync.** Any authorized device writes its ops to its inbox, then reads, joins and writes `list.json`, with `if-match` on Graph and read-back verification on Drive. An op is reported "saved" only when a read of `list.json` contains it. Devices re-send ops until confirmed. Inboxes keep ops at least 30 days; owner devices audit, heal lost overwrites, attribute and compact.
- **Revocation.** Removing a member only stops sharing (Amendment 5d); members write only owner-owned files, so the provider enforces it. Queued ops of a removed member are never reported saved.
- **Change detection.** Polling (Graph item eTag or delta; Drive `files.get`/`changes.list`) while the app is running, including hidden in the tray / menu bar on desktop, plus best-effort WorkManager sync on Android (Amendments 4, 6; [ADR 0004](0004-reminders-and-notifications.md)). Every cold start runs a full sync first, then shows other members' changes and missed reminders. Nothing syncs after Quit on desktop. Intervals are tuned at the design gate.

- **Storage interface.** The sync engine talks to the drive only through a small `DriveStore` interface, so the backend can be swapped without touching the engine or the UI. It covers what the design needs and no more:
  - read a file's content with a version token (Graph eTag; Drive `version` plus `headRevisionId`);
  - write a file, conditional on that token where the backend supports it, and report whether it does;
  - create files and folders the app owns;
  - grant and remove a member's read or write permission on a file or folder, and list who has access;
  - poll for changes (cheap metadata read per file, or a change feed);
  - map provider failures to one error set: not found, access removed, precondition failed, quota full, throttled with retry delay, auth expired.
- **Backends.**
  - `MockDriveStore`: an in-memory store, optionally persisted to a local folder, with several simulated users and their permissions. It has a GraphLike mode (version tokens, 412 on a stale write) and a DriveLike mode (no precondition, forced lost overwrites), plus fault injection (the error set above, truncated writes, latency, clock skew). The engine's simulation suite uses it, and app development runs against it with seeded sample data until the real backends exist. It needs no account, network or credentials.
  - `OneDriveStore` and `GoogleDriveStore`: written once the provider spikes pass. They must pass the same contract tests as the mock, so anything the mock allows and a real provider refuses shows up as a failing contract test.
- **Mock data is never a source of truth for a real list.** The mock backend is a development and test tool; a release build only offers the real backends.

Spikes SY1-SY9 (issues #8 and #9) must pass before the first release and before a real backend is used for shared lists (PLAN.md Amendment 7; SY9 was added with issue #100). They run in March 2027, March 29 at the latest (Amendment 11), and are stop point 2 in the [build plan](../architecture/build-plan.md). The ones that matter most are SY3 (Picker picks `list.json` and the member's inbox in one step), SY4 (per-item write permission on OneDrive personal) and SY7 (atomic content replacement). The plan for running them is in [spikes/8-9-drive-storage](../../spikes/8-9-drive-storage/README.md).

If SY4 fails, OneDrive members get write access to the list folder, and attribution falls back to the owner audit using `lastModifiedBy`. Reminders fire at the device's current local time (Amendment 5b). Recurrence semantics, other date/time rules and retention periods are separate section 9 ADRs. This ADR fixes only the sync guarantees they rely on.

### If a drive test fails
Added for build plan task 0.3a. A row passes only if everything in "Passes when" is true; the pass column in sync-design.md is a summary of it. A fallback goes in without asking again: its engine and drive parts
before 12.5, its screens before 12.6a is done. Where the table says **owner decides**, no fallback keeps the promises of this ADR, or it costs users something, so a new ADR is needed first.
"Tasks" are those in the [build plan](../architecture/build-plan.md) that change if the test fails.

| Test | Passes when | If it fails | Tasks |
|---|---|---|---|
| SY1 OneDrive refuses outdated writes | The way we write (upload session) answers 412 to all 100 outdated writes and changes nothing. That includes 20 where the file changes after the session was opened and before its last part. Simple `PUT` is only recorded | Only simple `PUT` works: use that. Neither works: `OneDriveStore` reports that it has no conditional writes, and OneDrive is handled like Google Drive, by reading back and sending again | 2.2c, 2.4a, 12.5a |
| SY2 Google Drive shows overwrites | In 1,000 rounds with two writers, every overwritten change is noticed from `version`, `headRevisionId` or reading back, at the latest by the check 10 minutes after the write. An `If-Match` that happens to work is recorded, not relied on | Version numbers unreliable: ignore them and compare the changes inside the file. Reading back sometimes gives old content: a change counts as saved only after two reads, at least a minute apart, contain it | 2.2c, 2.4a, 12.5b |
| SY3 Google's file window | On Windows, macOS and Android one visit gives the app `list.json` and the member's inbox, both can then be read and written, and a pick made on one device also counts on the person's others. Whether a folder pick shows its files, and who owns a file a member makes, is only recorded: the design uses neither | Several files can't be picked at once: two visits, one after the other, in the same Join. A pick counts on one device only: pick once per device. Both are more than the one step in section 5, which the owner accepts with this table. Android can't pick at all: **owner decides**, because someone with only a phone couldn't join. The inbox or `list.json` can't be picked: **owner decides**, because without the inbox the owner's app can't heal a lost change | 2.2c, 8.1b, 12.3b, 12.4a, 12.5b, 12.6a |
| SY4 OneDrive rights for each file | With the folder shared to read and two files to write, the member can write `list.json` and their own inbox, and can't write another inbox or add a file. The link from the invitation opens the list. The ID in the permission is the same before and after the person accepts, and equals the one their app sees. The owner finds the same ID in `lastModifiedBy` after the member writes (added 2026-12-29). All with `Files.ReadWrite` alone, on an account new to the app ([ADR 0013](0013-permissions-and-google-testing-status.md)) | See the steps below the table. People can't be invited to write at all: **owner decides** | 2.2c, 2.6b, 2.7a, 2.7b, 8.1a, 8.1b, 8.1c, 10.1a, 12.3a, 12.5a, 12.6a |
| SY5 Removal takes effect | After removal in the app and on the provider's website, the member's writes are refused within 5 minutes, and still are 24 hours later | Up to an hour: the app says how long it can take, and shows "Removing" until the time measured has passed. Longer, or never: the owner's app moves the list to new files and invites the others again. It keeps taking in their changes from the old inboxes until each has joined the new files, but none from the removed person | 2.2c, 2.7d, 8.1b, 8.3a, 12.5d, 12.6a |
| SY6 Noticing changes | A change shows within one polling interval, on the member's side too. 24 hours of polling as designed bring no "slow down" answer (429, 503), and on Google stay under a tenth of the per-minute limit | No version on someone else's file: read the whole file and compare its checksum. Change feed misses picked or shared files: ask for each list by itself. Told to slow down: 60 seconds for the open list, 10 minutes otherwise | 2.2c, 2.4a, 7.3c, 12.5a, 12.5b |
| SY7 Cut-off writes | After 100 cuts at different points, the file is always the complete old or the complete new one | Change the way of writing and repeat the test: on Google the upload in parts, on OneDrive simple `PUT` if SY1 allows it. Still partial files: the checksum finds them, and the device whose own write was cut may write its complete copy again. That is the one exception to "only an owner device repairs"; if that device is gone, the owner's app repairs as after any damage | 2.2c, 2.4b, 2.7c, 9.1b, 12.5a, 12.5b |
| SY8 Back from Google's trash | `list.json` has the same ID, and the member can read and write it without picking again | Members pick the list again, once; the message says why. The app never puts the file of a live list in the trash, so this happens only after someone deletes it in Drive | 2.2c, 2.7c, 9.1b, 12.5b |
| SY9 Back from OneDrive's recycle bin (added 2026-12-29) | With `Files.ReadWrite` alone, the app brings a list's folder back; it has the same ID, and the member can read and write it without a new invitation. Microsoft's page names only `Files.ReadWrite.All` for this [1] | The app never asks for the wider permission by itself. It tells the owner to restore the folder on the OneDrive website, and finds it again by its ID. New ID or lost access: the owner's app invites the others again | 2.2c, 2.7c, 9.1b, 12.2a, 12.5a |

[1] https://learn.microsoft.com/en-us/graph/api/driveitem-restore

**If SY4 fails**, each part has its own answer:
- *Rights on single files don't work inside a shared folder:* share the two files without the folder. The member list is then read from the permissions on `list.json`, as on Google, and the invitation
  text carries the drive and file IDs, so one link is enough.
- *That fails too:* write access to the list folder, and attribution from `lastModifiedBy`, as said above. Members could then also write the owner's inbox, which proves that a deletion came from the owner. So in this case
  the owner's inbox for the list stays outside the shared folder, where only the owner can write.
- *`Files.ReadWrite` is too small for members:* `Files.ReadWrite.All`, asked at the first Join.
- *The IDs differ:* add `User.Read` at sign-in and compare again. Still different: the owner's app makes up the `memberKey`, stores it with the permission's ID, and puts it in the invitation text. If only the ID in
  `lastModifiedBy` differs, that matters only together with the step before: then the **owner decides**.
- *The link doesn't open the list:* the invitation text carries the drive and file IDs.

`MockDriveStore` gets one switch for each failure above (2.2c), and the full simulation runs with each on (2.7e). What only a real sign-in or file window can show is tried in 12.3 to 12.6. If a fallback fails too, the **owner decides**.

## Consequences and tests that prove it
- Requirements 1-12 are covered by a pure-Dart simulation suite against a simulated drive with GraphLike (If-Match) and DriveLike (no precondition, forced lost overwrites) modes, with fault injection and per-device clock and timezone skew. Invariant after every run: all replicas == `list.json` == reduce(accepted ops). A nightly provider suite runs on real OneDrive and Google Drive test accounts across Windows, macOS and Android. The mapping is in the test-plan table in sync-design.md.
- Google stays on the non-sensitive `drive.file` scope. Each member picks the list's files once. Attachments are out of the first release; adding them later needs its own ADR (Google members can't reach owner-created attachment files offline under `drive.file`).
- Member changes appear to others once the member's app has published and the other person's app has pulled; both happen only while the apps are running (desktop including tray / menu bar; Android also in best-effort background sync, Amendment 6). The owner doesn't need to be online. Audit and compaction need an owner device.
- Concurrent edits to the same field: the latest UTC timestamp wins and the other value is lost, by owner decision (Amendment 5c). Text is never merged word by word.
- Trust model: people with write access are trusted to write list content. The owner audit's "unverified" attribution flag is a display check, not a security boundary.
- Each sync cycle costs about two writes per active device (inbox + `list.json`) and one metadata read per list per poll. No hosting cost.
- Already downloaded data can't be erased remotely after revocation; the app deletes its cache when the removed user acknowledges.
- Contract tests: one suite runs against `MockDriveStore` in both modes on every CI run, and against the real backends in the nightly provider suite once they exist.
- Risk: building the app on the mock first means a provider surprise surfaces late. The interface keeps the cost of that inside the backend and the engine's write path; the SY fallbacks above say what changes.
- Risk: correctness on Drive relies on re-sending and 30-day inbox retention rather than preconditions. The simulation suite has to show a forced lost overwrite always heals, including when the device that made the change is gone.
