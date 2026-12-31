# Evals: changes survive a crash and stay with their account

- Issue #113, story 2.3 in the [build plan](../architecture/build-plan.md). Written on 2026-12-29. All pass, except LS-9: its settings are right, the check on a phone is not run.
- Spec: PLAN.md Part B section 5 (requirement 5) and section 7; [ADR 0011](../decisions/0011-mixed-app-versions.md); [sync-design.md](../architecture/sync-design.md).
- **Checked by:** `packages/engine/test/local_store_test.dart`, except LS-9. Sending the waiting changes is story 2.4.
- An eval passes only if everything under "Pass when" is true. Anything not run is "not run", never "pass".

| Id | What happens | Pass when |
|---|---|---|
| LS-1 | Two people use one computer, also with the same ID at different providers | Each has a database of their own. A database put in another account's place is refused and not changed |
| LS-2 | Someone edits, then the app is started again | The edit is there, waiting for the drive, exactly as made |
| LS-3 | The app is killed at a random moment while it saves many edits, and while it makes the store | Every edit it had reported is there; every edit there is whole; no number is used twice afterwards |
| LS-4 | Three processes open a new store at once and edit the same list | All edits are there, with numbers 1, 2, 3 … without gaps, and times that only go up |
| LS-5 | An edit goes wrong halfway | Nothing of it is saved, and its number isn't lost |
| LS-6 | Two syncs of one account at once: in one isolate, two isolates, two processes; the one that syncs is killed; several start at the same moment | Only one runs. After the kill the next one runs. Another account can sync meanwhile |
| LS-7 | A sync saves a new copy and what became of the waiting changes; the drive's times are ahead of the device's clock | All of it or nothing is saved. Later changes get later times. The copy is byte for byte what was saved, also what this app can't read |
| LS-8 | The store of version 1 is opened by an app with version 2; the upgrade fails; an older app opens it afterwards, or has it open already | All data is there. After the failure it is still version 1 and works. The older app says it is too old and changes nothing |
| LS-9 | The app is moved to a new phone, or restored from a backup (release check on a phone; the test only reads the settings) | The new installation starts empty |
| LS-10 | The file is no database any more | It says so, and leaves the file as it is. An empty file counts as new |
| LS-11 | The disk is full; another process keeps the database | Each has an error of its own, nothing is saved, and later edits work |
| LS-12 | The sync says where a list is on the drive, saves a copy, and gives a restored or copied device a new ID (story 2.4) | A copy of another file isn't taken for the current version. People see the last copy with their waiting changes, also if the drive has something too new by now. After a new ID the changes keep their own IDs, times and order, get numbers from 1, and count as not on the drive |
