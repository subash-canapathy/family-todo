# Evals: working without a real drive

- Issue #100, story 2.2 in the [build plan](../architecture/build-plan.md). Written on 2026-12-29. All pass.
- Spec: [ADR 0002](../decisions/0002-sync-mechanism.md) (storage interface, mock, "If a drive test fails"), PLAN.md Amendment 7.
- **Checked by:** Dart tests in `packages/engine/test`. MD-1 to MD-9 are the contract in `test/support/drive_contract.dart`. The mock passes it in both modes, in memory and in a folder with two windows; the real drives have to pass it too (12.5).
- An eval passes only if everything under "Pass when" is true. Anything not run is "not run", never "pass".

| Id | What happens | Pass when |
|---|---|---|
| MD-1 | A file is made, read, written and read again | The content is exact, and its version changes with it |
| MD-2 | Someone writes based on an old version | OneDrive: refused, nothing changes. Google: accepted, the later write stays |
| MD-3 | A file is made where one with that name exists | The first keeps its content. OneDrive refuses the second, Google makes a second file |
| MD-4 | Someone who wasn't invited tries to look, read and write | Nothing works, and they see no files |
| MD-5 | A member may read a list's folder and write one inbox in it | Exactly that works. They can't write the other inbox, add files, see or change who has access, or delete |
| MD-6 | The owner invites, changes a right to view-only, and removes the person twice | Each takes effect at once. What the member wrote before stays |
| MD-7 | The owner and a member change files; the owner asks what changed | Each change to the owner's files is listed once, not the member's own files. A cursor that is no good says so |
| MD-8 | A list's folder goes to the recycle bin and comes back | Nobody can read or write it meanwhile. Then it has the same ID, content and access |
| MD-9 | A file that doesn't exist; the drive's clock | "Not found"; the time is in UTC |
| MD-10 | Google: a member uses shared files before and after picking them | Only picked files work, on all devices of that person. Picking a folder doesn't show what is in it |
| MD-11 | Three app windows, each a program of its own, write one file 15 times each | All 45 changes are in the file |
| MD-12 | The folder holds what a killed app leaves behind in the middle of a write (put there by the test); the app is started again | The complete old content is there, and writing works |
| MD-15 | An invitation to someone the provider doesn't know yet is cancelled, or accepted; a file is open to anyone with the link | It shows as access without a person, and can be ended. Once accepted, the person's ID is there |
| MD-13 | Each fault in the test plan and each switch for a failed drive test (2.2c) | The store behaves as described in `mock_faults.dart`. A fault ends when it should; a drive without the switch behaves as designed |
| MD-14 | The sample household is loaded (2.2d) | Every list, task, step, date and right of `household.json` is there, in both modes. What is personal to someone waits for the personal document (2.4c) |

**No switch for these failed drive tests:** those where ADR 0002 says "owner decides" (Android can't pick at all, a file can't be picked, nobody can be invited to write), because a new ADR comes
first; a too small permission for members (SY4), which only a real sign-in shows; and being told to slow down (SY6), which is the fault `throttled`. SY1's "only simple `PUT` works" looks the same from outside the store.
