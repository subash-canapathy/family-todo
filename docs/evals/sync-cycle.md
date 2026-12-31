# Evals: my devices agree, and "saved" means saved

- Issue #124, story 2.4 in the [build plan](../architecture/build-plan.md). Written on 2026-12-29 for task 2.4a; failures (2.4b), the personal document (2.4c) and the full simulation (2.4d) add their rows.
- Spec: [sync-design.md](../architecture/sync-design.md), Algorithms and Polling; [ADR 0002](../decisions/0002-sync-mechanism.md); PLAN.md Part B requirements 1, 2, 3, 5, 6, 12.
- **Checked by:** `packages/engine/test/syncer_test.dart`, `sync_loop_test.dart` and `sync_scenarios_test.dart` (the active SYNC scenarios of the mock data). Each runs on both kinds of pretend drive.

| Id | What happens | Pass when |
|---|---|---|
| SC-1 | Nothing has changed since the last sync | One small request for each list, nothing read or written |
| SC-2 | A change is sent, and the drive is looked at after each request | It is in the person's inbox before it is in the list. It counts as saved only after a read of the list showed it |
| SC-3 | The app is killed before each request in turn | Never saved too early. In the end the change is there once |
| SC-4 | Someone overwrites the list or the inbox, also between writing and reading back, or 10 minutes later. On OneDrive two write at the same moment | What was lost is sent again, also changes of others that this device had read. The 10 minutes start again. After that it no longer has to be kept here. On OneDrive a newer version is never overwritten |
| SC-5 | The computer sleeps between reading and writing, while someone else writes | It reads again before it writes. A connection that is only slow doesn't stop a change |
| SC-6 | The database is restored from a backup, or copied to a second computer that also goes on. Also with changes made offline afterwards, and when the inbox no longer has the old ones | The device gets a new ID before it sends anything. All changes arrive once |
| SC-7 | A request never gets an answer | The sync ends, the change waits, the next sync sends it. One slow list doesn't stop the others |
| SC-8 | Someone may only look; the list or inbox is damaged; it needs a newer app; the list is gone | Each has its own answer. The file isn't written, the change stays, and what was there still shows. Looking again costs one small request. The person is told about a change to something deleted for good, also after a restart |
| SC-9 | Each bad drive-test result this touches (SY1, SY2, SY6) is switched on | All devices agree in the end. If reads can be old, a change counts as saved only after two reads a minute apart |
| SC-10 | Four devices of three people do random things, some offline, some killed | All devices and the drive have the same, with every change |
| SC-11 | The app runs for a while, with a list open, with changes, with a second window | Everything syncs at the start; the open list every 30 seconds, all every 3 minutes, a change after about a second. Never two at once. Nothing after quitting |
| SC-12 | A list is forgotten on the device, or gets other files, in the middle of a sync | Nothing goes wrong, and other lists sync |
| SC-13 | A change can't be sent: the drive is full or refuses, or the inbox is damaged | What others did still arrives. The change waits and isn't in the list |

**Not here yet:** the wait after "slow down" and growing waits (2.4b), repairing damaged files (2.7c), and telling people about changes of others (4 and 7).
