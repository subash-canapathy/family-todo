# Sample data and test scenarios

A made-up household and the scenarios the app's tests run on it (PLAN.md Amendments 7 and 8). The CI job `mock-tests`
runs [`scripts/test-mock-data.sh`](../../../scripts/test-mock-data.sh) on every pull request.

| File | Holds |
|------|-------|
| `household.json` | Two families, one per provider: people, lists, tasks, and what is personal to each person. "Today" is 2027-01-06 |
| `scenarios/repeats.json` | Repeat rules, what was completed, and the next date (ADR 0005) |
| `scenarios/views.json` | What each smart view, search and sort shows |
| `scenarios/reminders.json` | A local reminder time, a time zone, and the moment it fires |
| `scenarios/copies.json` | What duplicating, copying and moving keep (ADR 0006), tried on every task in the household |
| `scenarios/sync.json` | Steps on several devices and what must hold afterwards, with the words used in steps and checks explained |

**This is not the storage format.** The app's tests load the household into `MockDriveStore` as ordinary edits, so the format of
`list.json` stays free to change. `modes` says which mock drive a sync scenario runs on: `graph` refuses stale writes, `drive` can lose them.

## How to read a scenario

- Before step 1 the household is loaded, synced everywhere and quiet, and all counters are at zero. The manual order is the order in the file.
- The clock starts at 2027-01-06T17:45:00Z and moves on one second per step. `at` gives a change another moment.
- Devices contact the drive only when a step says so (`sync`, `syncUntilQuiet`, `start`, `ownerAudit`, and the owner's sharing steps), never by
  polling in between. `syncUntilQuiet` skips devices that are offline or gone.
- In `views.json` the order counts for Important, Completed and sorting. Elsewhere only which tasks show is compared.
- The random simulation runs `seeds` on a pull request and `releaseSeeds` before a release.

## What the check does

1. **Always:** the data is consistent and made up (only `example.com`-style addresses), every synchronization requirement 1-12 has a sync scenario
   on both mock drives, and the expected dates, views and reminder times match a second, independent calculation. The expected results in
   `sync.json` and `copies.json` can't be calculated this way; people review them. The
   log names every active scenario whose content changed.
2. **Once the app exists** (a `pubspec.yaml` outside `spikes/`; the app's own is at the root of the repo and names the exact Flutter version): it runs all the app's tests. Any failure fails the check, and so does an `active` scenario
   without a passing test, or with a skipped one.

## Status of a scenario

| Status | Meaning |
|--------|---------|
| `planned` | Not built yet. Listed, never fails a pull request, but fails `scripts/test-mock-data.sh --release` |
| `active` | A passing test is required from now on. It can't go back to `planned`, be deleted or lose a mode |
| `retired` | No longer wanted. Needs a `reason` that names the ADR or amendment that changed it, and stays listed |

The pull request that builds a behaviour turns its scenarios `active`. A test claims a scenario by putting its ID at the start of
its name: `[REPEAT-02]`, or `[SYNC-01 graph]` and `[SYNC-01 drive]` for scenarios with modes. Read the inputs and
expected results from these files; don't copy them into the test.

## Not here yet

- Import from Microsoft To Do: recorded-style sample answers (ADR 0009) come with the import work.
- Formatted notes: the format isn't decided (PLAN.md Part B section 9), so notes here are plain text.
- Large lists for speed tests: generate them in the test from a fixed seed.
- Anything that needs a real drive, phone or screen reader: release checks (Amendments 7 and 8).
