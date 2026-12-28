# Evaluation of the build sequence

- Issue #70. Done on 2026-12-28, before any app code, on [build-plan.md](../architecture/build-plan.md).
- Verdict: **the first draft was not ready; the version in the repository is, with the risks listed at the end.** The two reviews were of the first draft.
  Their fixes were checked with the script and by one more review for contradictions, not by repeating both.

## How it was checked

1. **By script**, over every task: each "After" exists, there are no circles, nothing waits for a later phase, nothing is left out of the release, and all 12 sync
   requirements and all open spikes (SY1-SY8, ST1-ST3, RS4, RM1-RM11 except the dropped RM2 and RM4) have a task.
2. **By simulation:** the tasks handed out to 1, 2, 3 and 4 stories at a time, longest remaining chain first.
3. **As a customer:** the `eval-expert` compared the plan with the spec, the design docs and ADRs 0005-0010.
4. **As an architect:** the `architect` looked for missing links between tasks, late discoveries, and stop points without a rule.

## What was wrong and what changed

| # | Found in the first draft | Change |
|---|---|---|
| 1 | Version 1.0 could be released without six tasks, one of them setting a reminder, because nothing waited for them | The release waits for every task; the trial waits for everything the family will use |
| 2 | The big sync test ran before repeats, moves, deletion and the owner check existed, and the real drives didn't wait for it | Full simulation added (2.7e); the real drives wait for it |
| 3 | A failed drive test had no planned answer, except SY4 | A fallback for each test is written first (0.3a), and the mock drive can act out each bad result (2.2c) |
| 4 | The real drives were tested in April, after sharing was built on assumptions about them | Account setup and drive tests moved to March, beside phase 3 |
| 5 | The import met real To Do data only in May, though Microsoft may end its service at a date it hasn't announced | One real account is read in March (10.3a); Microsoft's notice is checked at each phase |
| 6 | Screen readers and real phones were checked by hand only in the last week | Passes at the end of phases 3 and 4 (3.5b, 7.5); the last week repeats them |
| 7 | The free Mac build might not keep sign-ins or show notifications, which would mean paying Apple $99 a year; found out in April | Throwaway probe in January (1.2d), with one Android alarm and one widget |
| 8 | Stop point 1 waited for work that a stack switch throws away, and had no clear rule | Rule written down; packaging of the app comes after it |
| 9 | Google drive tests, sign-in and account setup waited for each other in a circle on Android | Android file picking is its own task after sign-in (12.4) |
| 10 | Google signs test users out every week, which would break the nightly tests | Privacy policy and leaving "Testing" come before them (13.1) |
| 11 | Nothing kept the mock drive out of real builds | Mock builds are labelled (1.4b); release builds refuse the mock (12.6a) |
| 12 | "Two devices" in phase 2 was really two windows on one computer; phase 3 promised reminders that come in phase 4 | Wording corrected |
| 13 | About a dozen missing links between tasks, and seven tasks too large for one pull request | Links added, tasks split |

## Result

| | First draft | Now |
|---|---|---|
| Tasks (stories) | 102 (49) | 121 (54) |
| Total size, S = 1, M = 2, L = 3 | 215 | 244 |
| Longest chain | 39 | 43 |
| Time needed with 1, 2, 3, 4 stories at once, in the same units | 215, 112, 80, 68 | 244, 126, 90, 76 |

- **Three at a time is the right number.** A second story at once nearly halves the time and a third takes off another 29%. A fourth takes off 16% more, and more
  changes would meet in the same files.
- **The longest chain** runs through ST1, the change format, the sync cycle, moves, reminders on Android, the trial and the last checks. A delay there moves the release;
  most other tasks have room.
- **Phase 1 decides everything:** over 100 of the 121 tasks wait for ST1 (1.2c). That is why it comes first.

## Risks that stay

| Risk | Why it stays | What limits it |
|---|---|---|
| Drive tests in March still come after the engine is written | The owner chose mock data first (Amendment 7). He moved these tests forward to March (Amendment 11). Nothing technical stops them from running in February, right after 1.1a | 0.3a, the mock drive's switches, and only the drive layer should change |
| The dates have little slack: about six merged pull requests a week until June, each merged by one person | No comparable app work has been done here yet, so the pace is unknown | Review on February 28 and March 31; list of cuts in the plan |
| Hand checks need people and devices: Windows, a Mac, an Android phone, and someone who uses a screen reader | Can't be automated | Asked in 0.4a: no daily screen-reader user is available, so the owner or a helper follows written steps. First needed in January |
| Microsoft may end the To Do service early, or change its export | Not announced | Checked at each phase; the import reader can be offered alone first |

## Run it again

Repeat steps 1 and 2 when tasks or links in the plan change, and steps 3 and 4 if a stop point fails.
