# 0002. Serverless sync mechanism

- Status: proposed
- Gate: architecture
- Spec references: PLAN.md Part B synchronization acceptance requirements 1-12; sections 3, 5, 7, 9; Amendments 1-5

## Context
Family ToDo has no server, and a shared list's only source of truth is its owner's drive (CLAUDE.md, Part B section 5). Provider permissions are the only access control (Amendment 2). Both OneDrive and Google Drive ship in the first release. The sync engine is pure Dart over SQLite (ADR 0001, proposed).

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
Proposed: **(D)**.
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

This ADR becomes acceptable only after spikes SY1-SY8 (folded into #8 and #9) pass, in particular SY3 (Picker picks `list.json` and the member's inbox in one step), SY4 (per-item write permission on OneDrive personal) and SY7 (atomic content replacement).

If SY4 fails, OneDrive members get write access to the list folder, and attribution falls back to the owner audit using `lastModifiedBy`. Reminders fire at the device's current local time (Amendment 5b). Recurrence semantics, other date/time rules and retention periods are separate section 9 ADRs. This ADR fixes only the sync guarantees they rely on.

## Consequences and tests that prove it
- Requirements 1-12 are covered by a pure-Dart simulation suite against a simulated drive with GraphLike (If-Match) and DriveLike (no precondition, forced lost overwrites) modes, with fault injection and per-device clock and timezone skew. Invariant after every run: all replicas == `list.json` == reduce(accepted ops). A nightly provider suite runs on real OneDrive and Google Drive test accounts across Windows, macOS and Android. The mapping is in the test-plan table in sync-design.md.
- Google stays on the non-sensitive `drive.file` scope. Each member picks the list's files once. Attachments are out of the first release; adding them later needs its own ADR (Google members can't reach owner-created attachment files offline under `drive.file`).
- Member changes appear to others once the member's app has published and the other person's app has pulled; both happen only while the apps are running (desktop including tray / menu bar; Android also in best-effort background sync, Amendment 6). The owner doesn't need to be online. Audit and compaction need an owner device.
- Concurrent edits to the same field: the latest UTC timestamp wins and the other value is lost, by owner decision (Amendment 5c). Text is never merged word by word.
- Trust model: people with write access are trusted to write list content. The owner audit's "unverified" attribution flag is a display check, not a security boundary.
- Each sync cycle costs about two writes per active device (inbox + `list.json`) and one metadata read per list per poll. No hosting cost.
- Already downloaded data can't be erased remotely after revocation; the app deletes its cache when the removed user acknowledges.
- Risk: correctness on Drive relies on re-sending and 30-day inbox retention rather than preconditions. The simulation suite has to show a forced lost overwrite always heals, including when the device that made the change is gone.
