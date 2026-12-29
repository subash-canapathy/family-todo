# Build plan: epics, stories, tasks and sequence

- Issue #70. Status: **approved** by the owner, 2026-12-28, with the implementation gate ([gates.md](../gates.md), PLAN.md Amendment 11).
- Evaluated before any building in [build-sequence.md](../evals/build-sequence.md); this version includes the fixes from that evaluation.
- Sources: [PLAN.md](../../PLAN.md) Part B, ADRs 0001-0010, [sync-design.md](sync-design.md), [reminders-design.md](reminders-design.md), [release-pipeline.md](release-pipeline.md), [docs/design](../design/README.md).

## How to read it

- **Epic** (E1) > **user story** (1.2) > **task** (1.2a). A story becomes one GitHub issue, worked with `/feature`. A task is about one pull request.
- **After** lists what must be merged first. A story or epic number means all its tasks. ALL means everything else.
- **Size** compares effort, it is not a time: S is one small change, M a normal one, L the most one pull request should hold.
- **Phase** is the earliest point the story may start. Inside a phase, "After" decides.
- Every story also needs its eval spec in `docs/evals/` first, its scenarios in the mock-data gate (H2) switched on, and the accessibility checks from 1.3 passing. These are not repeated below.
- H1 and H2 are harness work in their own issues. They are here because the app depends on them.

## Phases

| Phase | Outcome | Can be tried by the family | Target |
|---|---|---|---|
| 0 Settle | Open decisions are written down; the owner approves the implementation gate | | mid January 2027 |
| 1 Prove the stack | Rich text, printing and screen readers work in Flutter, or we switch stack | Test app | end of January |
| 2 First usable app | One list, tasks, notes and dates, syncing between two windows on one computer | Mock data only | end of February |
| 3 Daily use | Lists, My Day, search and settings on mock data, without reminders yet; real OneDrive and Google Drive tested | Mock data only | April 6 |
| 4 Family and real drives | Reminders and sharing; lists kept in real drives | Mock data; real accounts in tests only | May 11 |
| 5 Import and trial | Import from To Do, widget, family trial on real lists | Real lists | June 1 |
| 6 Release | Manual checks passed, version 1.0 published | Everyone | June 8, 2027 |

Microsoft To Do retires on June 30, 2027, so June 8 leaves the family three weeks to move over. The dates are targets worked back from that day, not estimates.
They need about six merged pull requests a week with three stories at a time. The first real check is how long phases 1 and 2 take.

**Two stop points**

| | Question | Goes on when | Otherwise |
|---|---|---|---|
| 1, after 1.2c | Is Flutter good enough (ST1)? | All note formatting works by keyboard and is announced; rows, headings and regions are exposed to each screen reader; printing and PDF are right on Windows and macOS | Editor or printing: try one other package, two weeks at most. Rows, headings or regions: no fix inside Flutter. Then ADR 0001's fallback: all app code from 1.3 on is built in TypeScript. Weak Android printing is not a reason to switch, as lists.md already allows it to be left out |
| 2, after 12.2c, and 12.4 for Android | Do the real drives behave as ADR 0002 assumes? | Every row of 0.3a passes | The row's fallback goes in, its engine and drive parts before 12.5 and its screens before 12.6a is done. Rows marked "owner decides" need a new ADR first. If only one provider fails, work goes on with the other, but version 1.0 needs both (Amendment 2) unless the owner decides otherwise |

**Stop point 1 is settled (owner, 2026-12-28): Flutter stays**, with two limits for screen readers accepted (PLAN.md Amendment 12, [results](../evals/st1-test-app.md#results-2026-12-28)). The rest of the hand pass in 1.2c no longer holds up tasks that
wait for 1.2c. If it finds printing wrong, the row above still applies: one other package, two weeks at most.

Only 1.1a, the ST1 test app and the probe would have been lost in a stack switch.

**Checks at the start of each phase:** Microsoft's retirement notice, for an earlier end of the To Do service or a published export file, either of which reopens ADR 0009;
and progress. **On February 28 and March 31** the owner looks at the target dates and chooses what to cut, if anything.

## Sequence

```mermaid
flowchart TD
  E0[E0 Settle open decisions] --> G{{Owner approves implementation}}
  G --> E1[E1 Foundation: project and ST1, 1.1 and 1.2]
  H1[H1 Release packages] --> E1b
  E1 --> S1{{Stop 1: Flutter passes ST1}}
  S1 --> E1b[E1 Look and test builds, 1.3 and 1.4]
  S1 --> E2[E2 Data and sync engine]
  H2[H2 Mock-data tests] --> E2
  E1b & E2 --> E3[E3 Shell and tasks]
  E3 --> E4[E4 Lists] & E5[E5 Smart views] & E6[E6 Search, settings] & E9[E9 Status, recovery]
  E3 --> E7[E7 Reminders] & E8[E8 Sharing]
  E1 --> A[Owner sets up accounts, 12.1] --> D[Drive tests, 12.2] --> S2{{Stop 2: real drives pass}}
  E2 & S2 --> E12[E12 Real drives in the app]
  A & E7 & E8 & E9 --> E10[E10 First run, accounts, import]
  E12 --> E10
  E7 & E10 --> E11[E11 Android widget]
  E4 & E5 & E6 & E11 & E12 --> E13[E13 Trial and release]
```

**At most three stories at a time**, in different parts of the code, because the owner merges every pull request and stacked ones have been lost before.
The usual three: engine and drives (E2, E12), screens (E3 to E6, E8 to E10), and system features (E7, E11, packaging).

---

## Harness work the app depends on

#### H1 Release packages for Windows and Android
*Phase 0 · ADR 0003 Phase 1 · RS4 · issue #71*

| Task | What | After | Size |
|---|---|---|---|
| H1a | Release workflow for a Windows zip and a signed Android APK, with checksums and attestations | - | M |
| H1b | Android signing key made by the owner, stored in the `release` environment, backed up offline | H1a | S |

#### H2 Merges gated on tests that run on sample data
*Phase 0 · Amendments 7, 8 · issue #69*

| Task | What | After | Size |
|---|---|---|---|
| H2a | Made-up sample household, scenarios as data, and the `mock-tests` check on every pull request | - | L |

A story names the scenarios it covers (REPEAT, VIEW, REMIND, COPY, SYNC) in its issue and switches them from planned to active; each then needs a passing test.

---

## E0 Settle the open decisions

Documents only, so this can start before the implementation gate. PLAN.md section 9 says these are settled before implementation.

#### 0.1 As a family on different app versions, we never damage each other's list
*Phase 0 · issue #38 · ADRs 0003, 0011*

| Task | What | After | Size |
|---|---|---|---|
| 0.1a | ADR: how older and newer apps share one `list.json`: unknown fields and changes are kept, when an old app goes read-only, what happens to its waiting changes, and an owner with the older app | - | M |

#### 0.2 As a user, I know the limits before I hit them
*Phase 0 · section 9 · issue #75 · [ADR 0012](../decisions/0012-limits-note-format-and-speed.md)*

| Task | What | After | Size |
|---|---|---|---|
| 0.2a | ADR: longest title, note and step; most steps, tasks, lists and members; how formatted notes are stored and turned into plain text; speed and size targets | - | M |

#### 0.3 As a user, I am asked for the fewest permissions
*Phase 0 · sections 5, 9 · ADR 0002*

| Task | What | After | Size |
|---|---|---|---|
| 0.3a | Table in ADR 0002: for each drive test SY1-SY8, what counts as a pass, the fallback if it fails, and the tasks that change. Today only SY4 has a fallback | - | S |
| 0.3b | ADR: sharing by one folder per list (already the design), the exact Microsoft and Google permissions for owner, member and import, and what it takes to leave Google's "Testing" status, where sign-in expires weekly. Marked "to be confirmed by 12.2" where it rests on a spike | - | M |

#### 0.4 As the owner, my remaining answers are on record
*Phase 0 · ADRs 0001-0004 · reminders-design.md*

| Task | What | After | Size |
|---|---|---|---|
| 0.4a | Set ADRs 0002-0004 from "proposed" to accepted (0001 was accepted with the gate), with the changes from Amendments 6-8 and 11, and replace "accept only after the spikes" in 0003 with the checks before release. Record answers to questions 1, 2 and 4-7 in reminders-design.md, the oldest system versions, and whether a screen-reader user can test (yes or no, no names) | - | S |

---

## E1 Foundation

#### 1.1 As a committer, I can build and test the app on every system
*Phase 1 · ADR 0001 · Part A6*

| Task | What | After | Size |
|---|---|---|---|
| 1.1a | Flutter project with a separate pure-Dart engine package and at least one test, so `mock-tests` has something to run; `pubspec.yaml` at the root with the exact Flutter version; `scripts/check.sh` and CI run format, analysis, tests and builds on Windows, macOS and Android, and keep the builds for download (the script only knows `package.json` today) | 0.4a | M |

Done when: a new clone passes `scripts/check.sh`, and CI offers a test build for each system to download.

#### 1.2 As someone who can't see the screen, I can write formatted notes and print a list (ST1)
*Phase 1 · sections 1, 2, 4 · Amendment 8c · **stop point 1***

| Task | What | After | Size |
|---|---|---|---|
| 1.2a | ST1 test app: note editor with bold, italic, underline and numbered lists, all reachable by keyboard; task rows, headings and regions with names and roles | 1.1a | M |
| 1.2b | ST1 test app: print a list with steps and notes, and save it as PDF, on Windows and macOS; check Android's print service | 1.1a | M |
| 1.2c | ST1 pass by hand with NVDA, Narrator, VoiceOver and TalkBack, by the owner or a helper with written steps; results written into ADR 0001; the owner decides to go on or to switch | 1.1a, 1.2a, 1.2b, 0.4a | M |
| 1.2d | Throwaway probe of what the free builds allow: keep a dummy secret over a restart, also in the ad-hoc Mac build (RS4); one notification with the window closed (RM9, RM10); one Android alarm with the app closed (RM7); one fixed widget (ST3). Runs beside 1.2c and doesn't hold it up | 1.1a | M |

Done when: 1.2d and the hand pass are done. Stop point 1 is settled (Amendment 12).

#### 1.3 As a user, the app looks as designed, light or dark, at any text size
*Phase 2 · design-system.md, accessibility.md*

| Task | What | After | Size |
|---|---|---|---|
| 1.3a | Colours, type, spacing, icons and the shared controls: buttons, fields, menus, dialogs, notices | 1.2c | L |
| 1.3b | Checks every screen reuses: names and roles, target size, contrast in both themes, 200% text at 360 px, all app text in one place | 1.3a | M |

#### 1.4 As a tester, I can install every build and can't mistake it for the real thing
*Phase 2 · ADRs 0002, 0003*

| Task | What | After | Size |
|---|---|---|---|
| 1.4a | `init` scripts, the format hook, Dependabot, code scanning and CLAUDE.md know about Dart and Kotlin | 1.2c | S |
| 1.4b | The release workflow from H1 builds this app, and also makes the macOS zip. Mock builds say "Sample data only" in the app | 1.2c, H1 | M |

---

## E2 Data and sync engine

Pure Dart, no screens, built against the mock drive. Every task runs on GraphLike and DriveLike.

#### 2.1 As a user, two people's changes both survive
*Phase 2 · Req 1, Req 2, Req 3, Req 4, Req 8 · ADR 0002*

| Task | What | After | Size |
|---|---|---|---|
| 2.1a | Changes and how they join: IDs, timestamps, latest change wins, add-wins sets, order keys, deletion markers | 1.2c | L |
| 2.1b | `list.json` and inbox formats: lists, tasks, steps, categories, with the version rules from 0.1 and the limits from 0.2 | 2.1a, 0.1a, 0.2a | M |
| 2.1c | Random-order tests: any order of delivery gives the same list | 2.1a | M |

#### 2.2 As a developer, I can work without a real drive
*Phase 2 · Amendment 7 · ADR 0002*

| Task | What | After | Size |
|---|---|---|---|
| 2.2a | `DriveStore` interface and its contract tests. Adds what ADR 0002 left out: the drive's clock, trash and restore | 1.2c | M |
| 2.2b | `MockDriveStore`: both modes, several users with permissions, a local folder two app windows on one computer can share | 2.2a | L |
| 2.2c | Its faults: every one in the test plan, plus a switch for each bad drive-test result in 0.3a | 2.2b, 0.3a | M |
| 2.2d | Loader that fills it with the H2 sample household; H2's gate runs the Dart tests | 2.2b, 2.1b, H2a | M |

#### 2.3 As a user, my changes survive a crash and never land in the wrong account
*Phase 2 · Req 5 · sections 4, 7*

| Task | What | After | Size |
|---|---|---|---|
| 2.3a | SQLite store per account, waiting changes saved in the same step as the edit, one lock across processes, database upgrades tested from the first version on; two accounts and two processes tested side by side. Android backup is turned off, so a restore can't bring back old waiting changes | 2.1b | L |

#### 2.4 As a user, my devices agree, and "saved" means saved
*Phase 2 · Req 5, Req 6, Req 10, Req 11, Req 12*

| Task | What | After | Size |
|---|---|---|---|
| 2.4a | Sync cycle: inbox, publish, confirm by reading back, pull; full sync at start; polling; one sync at a time; a time limit for every request; a new device ID after the database was restored or copied | 2.2b, 2.3a | L |
| 2.4b | Failures: sign-in expired, drive full, throttled, cut off, overwritten; none loses a change | 2.4a, 2.2c | M |
| 2.4c | Personal document through the same cycle: My Day, groups, list order, settings, reminders | 2.4a | M |
| 2.4d | First simulation: many devices with faults, wrong clocks and restarts at every step, both modes; checks that all copies agree, and measures speed at the sizes from 0.2 | 2.4b, 2.1c | L |

#### 2.5 As a user, a repeating task comes back once, on the right day
*Phase 2 · Req 7, Req 11 · ADR 0005*

| Task | What | After | Size |
|---|---|---|---|
| 2.5a | Repeat rules, completion records, next date, undo, rule changes | 2.1a | L |

#### 2.6 As a user, moving, copying and deleting never loses anything
*Phase 3 · Req 4, Req 8 · ADRs 0006, 0008*

| Task | What | After | Size |
|---|---|---|---|
| 2.6a | Duplicate, copy, and move between lists, including a move cut off half way | 2.4a, 2.4c, 2.5a | L |
| 2.6b | Delete, restore, "delete for good", deleted lists, and the 30-day clean-up by the drive's clock | 2.4a | M |

#### 2.7 As a list owner, my app keeps the shared list healthy
*Phase 3 · Req 9, Req 10 · ADRs 0002, 0007*

| Task | What | After | Size |
|---|---|---|---|
| 2.7a | Owner check: inboxes for new members, healing from them, also when the device that made a change is gone | 2.4b | M |
| 2.7b | Owner clean-up after 30 days, names-only copy, owner-only changes refused from others | 2.7a, 2.6b | M |
| 2.7c | Damaged, missing or hand-edited files: set aside, rebuild, report. Old and new app versions on one list (0.1) | 2.7a | M |
| 2.7d | Removal and view-only access: waiting changes kept, never shown as saved | 2.7a | M |
| 2.7e | Full simulation of Req 1 to Req 12, now with repeats, moves, deletion and the owner check, both modes, with the 0.3a switches on. No real list is kept on a real drive before it passes | 2.4d, 2.5a, 2.6, 2.7a, 2.7c, 2.7d, 2.7b | L |

---

## E3 Shell and tasks

#### 3.1 As a user, I can add and tick off tasks on two devices
*Phase 2 · sections 1, 2 · navigation.md, tasks.md*

The first end-to-end slice. It is deliberately thin, so the engine meets a real screen early.

| Task | What | After | Size |
|---|---|---|---|
| 3.1a | Shell with the three layouts, sidebar, one list, back and focus rules | 1.3a, 1.3b | L |
| 3.1b | Add, complete, reopen, star and rename a task; undo; row states; saved or waiting status line | 3.1a, 2.4a, 2.2d | M |
| 3.1c | Test that runs two copies of the app against one mock drive on Windows and macOS; on Android, two accounts' stores inside one app | 3.1b | M |

Done when: a task added in one window appears in the other on the same computer, also after working offline. The first proof between a phone and a computer is 12.5c.

#### 3.2 As a user, I can give a task steps, a note, a date and a repeat
*Phase 2 · section 1 · ADRs 0005, 0010*

| Task | What | After | Size |
|---|---|---|---|
| 3.2a | Details: title, steps, star, footer; editing while someone else changes the task | 3.1b | M |
| 3.2b | Notes with the editor chosen in 1.2, in the format from 0.2 | 3.2a, 1.2c | M |
| 3.2c | Due date and repeat, with the date pickers | 3.2a, 2.5a | M |
| 3.2d | Categories, and hashtags with suggestions | 3.2a | M |

#### 3.3 As a user, I can work on many tasks at once and undo mistakes
*Phase 3 · section 1 · ADR 0006*

| Task | What | After | Size |
|---|---|---|---|
| 3.3a | Task menu: move to, copy to, new list from task, make a step a task, delete | 3.2a, 2.6 | M |
| 3.3b | Select several, with actions and one undo for all | 3.3a | M |
| 3.3c | Reorder by drag, menu and keys; swipes on phones | 3.1b | M |

#### 3.4 As a user, I can type "babysitter Thursday every week"
*Phase 3 · section 1 · ADR 0010*

| Task | What | After | Size |
|---|---|---|---|
| 3.4a | English date, time and repeat reader in pure Dart, with US and UK order | 2.5a | L |
| 3.4b | Chips in the add bar, rejecting a match, several lines pasted at once. Times are kept in the text until 7.1b turns them into reminders | 3.4a, 3.2c | M |

#### 3.5 As a keyboard user, I never need the mouse
*Phase 3 · sections 4, 6 · navigation.md*

| Task | What | After | Size |
|---|---|---|---|
| 3.5a | All shortcuts, moving between parts, arrow keys, macOS menu bar | 3.3, 4.1a, 5.1a, 6.1b, 6.2a, 9.1a | M |
| 3.5b | First pass by hand of accessibility.md's tasks 2 to 4, 6, 7, 9 and 10, with each screen reader and by keyboard alone | 3.5a, 3.4b | M |

---

## E4 Lists and groups

#### 4.1 As a user, I can make lists and arrange them my way
*Phase 3 · section 2 · lists.md*

| Task | What | After | Size |
|---|---|---|---|
| 4.1a | Create, rename, colour, emoji, background picture | 3.1b | M |
| 4.1b | Order of lists, and groups | 4.1a, 2.4c | M |
| 4.1c | Sort, group by category, show or hide completed | 4.1a, 3.2, 5.1a | M |
| 4.1d | Delete a list with undo, and duplicate it | 4.1a, 2.6 | M |
| 4.1e | "Delete completed tasks older than 6 months", and the notice when a list is nearly full (ADR 0012) | 4.1c, 2.6b, 2.5a | S |

#### 4.2 As a user, I can take a list with me on paper or as text
*Phase 3 · section 2*

| Task | What | After | Size |
|---|---|---|---|
| 4.2a | Print and save as PDF on Windows and macOS, Android if 1.2b said yes; also from smart views | 1.2b, 4.1c, 5.2 | M |
| 4.2b | Send a copy as text | 4.1a | S |

---

## E5 Smart views

#### 5.1 As a user, I plan my day without moving tasks around
*Phase 3 · section 3 · ADR 0005 · smart-views.md*

| Task | What | After | Size |
|---|---|---|---|
| 5.1a | My Day: picks, due today, own order, midnight and travel | 2.4c, 3.2c | M |
| 5.1b | Suggestions | 5.1a | M |

#### 5.2 As a user, I see what is important, planned, open and done
*Phase 3 · section 3 · smart-views.md*

| Task | What | After | Size |
|---|---|---|---|
| 5.2a | Important, All, Completed, Tasks; adding from each | 3.2c | M |
| 5.2b | Planned: its groups, showing one group only, "Move all to today" | 3.2c | M |
| 5.2c | Which views appear, empty views | 5.2a, 5.2b, 2.4c | S |

---

## E6 Search and settings

#### 6.1 As a user, I find any task in seconds, offline
*Phase 3 · section 4*

| Task | What | After | Size |
|---|---|---|---|
| 6.1a | Search index over titles, steps, notes, hashtags and lists, ignoring case and accents, with speed measured at the size set in 0.2 | 2.3a | M |
| 6.1b | Results, jumping to the match, hashtag list | 6.1a, 3.2 | M |

#### 6.2 As a user, the app follows my preferences on every device
*Phase 3 · section 4 · search-settings.md*

| Task | What | After | Size |
|---|---|---|---|
| 6.2a | Settings page; those that follow the account and those that stay on the device, also the width of Details; appearance, text size, reduce motion, formats | 2.4c, 3.1a | M |
| 6.2b | About, licences, "Copy details for a problem report", notice of a new version | 6.2a, 1.4b | S |

---

## E7 Reminders and background

#### 7.1 As a user, a reminder goes off on time, once
*Phase 4 · Req 3, Req 11 · ADR 0004 · Amendments 5b, 6*

| Task | What | After | Size |
|---|---|---|---|
| 7.1a | Scheduler in pure Dart with a fake clock: floating times, clock changes, sleep, snooze, repeats, follow a moved task; test table shared with Kotlin | 2.4c, 2.5a, 2.6a | L |
| 7.1b | Setting a reminder in the details and in the add bar | 7.1a, 3.2c, 3.4b | M |

#### 7.2 As a desktop user, reminders work with the window closed
*Phase 4 · Amendment 6a*

| Task | What | After | Size |
|---|---|---|---|
| 7.2a | macOS: menu bar icon, close hides, Quit stops, open at login, clock and zone changes noticed (RM3, RM5, RM10) | 3.1a, 1.2d, 0.4a | M |
| 7.2b | Windows: tray icon, close hides, Quit stops, start at sign-in, one copy at a time, clock and zone changes noticed (RM5, RM9) | 3.1a, 1.2d, 0.4a | M |
| 7.2c | Notifications on Windows and macOS, opening the task when clicked (RM9, RM10) | 7.1a, 7.2a, 7.2b | M |

#### 7.3 As an Android user, reminders fire when the app is closed
*Phase 4 · Amendment 6a*

| Task | What | After | Size |
|---|---|---|---|
| 7.3a | Kotlin alarms that read the schedule, and re-arm after restart, update and travel (RM1, RM5, RM7) | 7.1a, 1.2d | L |
| 7.3b | Android notifications with Done and Snooze, taken in once by the app | 7.3a | M |
| 7.3c | Background sync, best effort, never at the same time as the app's own; on the mock drive (RM8, first half), whose folder must then also be locked between isolates | 7.3a, 2.4c, 2.4d | M |

#### 7.4 As a user, I learn about reminders I missed
*Phase 4 · Amendment 6d*

| Task | What | After | Size |
|---|---|---|---|
| 7.4a | Missed reminders, dismissed on one device and gone from the others (RM6) | 7.2c, 7.3b | M |

#### 7.5 As a user, reminders work on my own phone and computer
*Phase 4 · Amendment 8b*

| Task | What | After | Size |
|---|---|---|---|
| 7.5a | On real devices, while there is still time to fix it: Doze, phone makers' battery settings, restart, first open on a clean machine (RM7, RM9, RM10, RM11) | 7.4a, 10.1b, 1.4b | M |
| 7.5b | Second pass by hand of accessibility.md: reminders, first run and sharing | 7.4a, 8.3a, 10.1b | M |

---

## E8 Sharing

All on the mock drive with several users first.

#### 8.1 As an owner, I invite my family to a list
*Phase 4 · section 5 · ADR 0007 · sharing.md*

| Task | What | After | Size |
|---|---|---|---|
| 8.1a | Share window: invite, cancel, copy the invitation, refused addresses | 4.1a, 2.7a, 2.7b | M |
| 8.1b | Join a list, by link and by a stand-in for Google's file window | 8.1a | M |
| 8.1c | People, for owner and members; view-only access given on the provider's website | 8.1b, 2.7d | M |

#### 8.2 As a family, we split up the tasks
*Phase 4 · section 5*

| Task | What | After | Size |
|---|---|---|---|
| 8.2a | Assign from details, menu and with @; Assigned to me; "Former member" | 8.1c, 5.2a, 3.4b | M |

#### 8.3 As an owner or member, I can end sharing cleanly
*Phase 4 · Req 9 · Amendment 5d*

| Task | What | After | Size |
|---|---|---|---|
| 8.3a | Leave, remove, stop sharing; "no longer shared with you" with Copy my changes | 8.1c | M |

#### 8.4 As a member, I hear about what concerns me
*Phase 4 · section 5 · Amendment 10c*

| Task | What | After | Size |
|---|---|---|---|
| 8.4a | Notifications of others' changes, grouping, mute, on desktop and, as far as the system allows, on Android | 8.2a, 7.2c, 7.3c, 7.3b, 6.2a | M |
| 8.4b | While you were away, and Recent changes | 8.2a | M |

---

## E9 Sync status and recovery

#### 9.1 As a user, I always know if my work is safe
*Phase 3 · Req 5, Req 10 · sync-and-recovery.md*

| Task | What | After | Size |
|---|---|---|---|
| 9.1a | Full status line and its window; notices for every row of the design's problem table that concerns one person | 3.1b, 2.4b | M |
| 9.1b | Notices for shared lists: owner's drive full, damaged, missing, deleted, newer app version, a change to a task deleted for good | 9.1a, 2.7 | M |

#### 9.2 As a user, I can get deleted things back
*Phase 3 · section 7 · ADR 0008*

| Task | What | After | Size |
|---|---|---|---|
| 9.2a | Recently deleted, restore, delete for good; deleted items in search | 2.6b, 4.1d, 6.1b | M |

#### 9.3 As a user, I can take my data out and back in
*Phase 4 · section 7 · ADR 0008*

| Task | What | After | Size |
|---|---|---|---|
| 9.3a | Export everything, export as text, import a backup | 2.6a, 4.1b, 5.1a, 7.1a | M |

---

## E10 First run, accounts and import

#### 10.1 As a new user, I'm ready in a few minutes
*Phase 4 · onboarding.md · Amendment 6b*

| Task | What | After | Size |
|---|---|---|---|
| 10.1a | Welcome, sign-in steps and their problems, on a stand-in for the provider's pages; the "Bring your tasks" step shows only what already works | 6.2a | M |
| 10.1b | Reminder setup list with live status on each system (RM11) | 10.1a, 7.2, 7.3a, 7.3b | M |

#### 10.2 As a user with two accounts, my lists never mix
*Phase 4 · section 4*

| Task | What | After | Size |
|---|---|---|---|
| 10.2a | Add, switch and sign out; both accounts keep syncing and reminding; warnings about unsaved changes | 10.1a, 7.2c, 7.3c, 9.1a, 9.3a | M |

#### 10.3 As a To Do user, I can rely on the import (before the screens exist)
*Phase 3 · section 7 · ADR 0009*

| Task | What | After | Size |
|---|---|---|---|
| 10.3a | Read one real To Do account with a small tool, answer ADR 0009's open questions, and write made-up samples in the same shape. No real task text enters the repository | 12.1a | S |
| 10.3b | Reader for Microsoft's answers and the field mapping, tested on those samples | 10.3a, 2.1b, 2.5a | M |

#### 10.4 As a To Do user, I bring my lists over before it closes
*Phase 5 · section 7 · ADR 0009 · onboarding.md*

| Task | What | After | Size |
|---|---|---|---|
| 10.4a | The import itself: run, pause, continue, cancel, no doubles | 10.3b, 2.6b, 2.4c, 7.1a | M |
| 10.4b | Choosing lists, progress, report with Invite people, and its place in the first run and Settings | 10.4a, 10.1a, 4.1a, 8.1a | M |
| 10.4c | Run on a real To Do account into a real drive | 10.4b, 12.6a | S |

---

## E11 Android widget

#### 11.1 As an Android user, I see my day on the home screen
*Phase 5 · section 6 · smart-views.md*

| Task | What | After | Size |
|---|---|---|---|
| 11.1a | Widget for My Day or one list, add button, resizing, day change, signed out (ST3) | 5.1a, 7.3a, 10.2a | L |
| 11.1b | Ticking tasks in the widget, through the separate file Kotlin is allowed to write | 11.1a, 7.3b | M |

---

## E12 Real drives

The release gate of Amendments 7 and 8. 12.1 and 12.2 need no screens, so they run beside phase 3.

#### 12.1 As the owner, I set up the accounts once
*Phase 3 · issues #8, #9 · start of March; March 29, 2027 at the latest*

| Task | What | After | Size |
|---|---|---|---|
| 12.1a | Owner: Microsoft and Google app registrations, including the Android one, and one second account for each provider. The spike README gets the missing Android step first | 0.3b, 1.1a, H1b | M |

#### 12.2 As a family, our lists are safe on real drives
*Phase 3 · issues #8, #9 · **stop point 2***

| Task | What | After | Size |
|---|---|---|---|
| 12.2a | OneDrive tests SY1, SY4, SY5, SY6, SY7, SY9 | 12.1a | M |
| 12.2b | Google Drive tests SY2, SY3 (desktop), SY5, SY6, SY7, SY8 | 12.1a | M |
| 12.2c | Results into ADR 0002 and the permissions ADR; mock drive corrected to match what was seen | 12.2a, 12.2b, 2.2c | M |

#### 12.3 As a user, I sign in with my own account
*Phase 4 · section 4 · ST2, RS4*

| Task | What | After | Size |
|---|---|---|---|
| 12.3a | Microsoft sign-in on three systems; tokens in the system's safe store, also in the ad-hoc Mac build (ST2, RS4) | 12.1a, 1.4b, 1.2d | M |
| 12.3b | Google sign-in and file window, with Kotlin on Android (ST2, RS4) | 12.1a, 1.4b, 1.2d | L |

#### 12.4 As an Android user, I can open a list shared on Google Drive
*Phase 4 · **last part of stop point 2***

| Task | What | After | Size |
|---|---|---|---|
| 12.4a | Picking several files at once on Android (SY3, Android part) | 12.3b, 12.2c | S |

#### 12.5 As a user, my lists live in my own drive
*Phase 4 · ADR 0002 · Req 9, Req 12*

| Task | What | After | Size |
|---|---|---|---|
| 12.5a | `OneDriveStore`, passing the same contract tests as the mock | 12.3a, 12.2c, 2.7e | L |
| 12.5b | `GoogleDriveStore`, same | 12.3b, 12.4a, 2.7e | L |
| 12.5c | Nightly tests on real test accounts, two people and two devices each, across Windows, macOS and Android. Sign-ins kept in a protected environment, never used by pull requests | 12.5a, 12.5b, 13.1b | M |
| 12.5d | The hard cases on real drives: a day offline, network cut mid-upload, full drive, a file edited by hand, a removed member | 12.5a, 12.5b | M |

#### 12.6 As a family, we share a real list
*Phase 5 · section 5*

| Task | What | After | Size |
|---|---|---|---|
| 12.6a | Sign-in, inviting, joining and removal in the app on real accounts; wording matched to the real pages. Release builds refuse the mock drive, checked in CI | 12.5a, 12.5b, 8.1c, 8.3a, 10.1a, 8.1b | M |
| 12.6b | Android background sync on real accounts, with sign-in renewed in the background (RM8, second half) | 12.5a, 12.5b, 7.3c | M |

---

## E13 Trial and release

#### 13.1 As a user, I know what happens to my data and stay signed in
*Phase 4 · ADR 0003 · section 7*

| Task | What | After | Size |
|---|---|---|---|
| 13.1a | `PRIVACY.md` | 0.3b, 12.2c | S |
| 13.1b | Google app moved out of "Testing", so sign-in doesn't end every week (steps and fallbacks in ADR 0013). Done early in phase 4, because Google may refuse at first | 13.1a, 12.1a | S |
| 13.1c | Register the Android app with Google's developer verification (free, up to 20 devices) if it applies by then | H1b, 1.4b | S |

#### 13.2 As a family, we use it for real before To Do closes
*Phase 5*

| Task | What | After | Size |
|---|---|---|---|
| 13.2a | Short guide to installing and updating on each system | 1.4b, 6.2b | S |
| 13.2b | First trial week: import, own lists and reminders | 13.2a, 12.6a, 13.1, 12.5c, 12.5d, 10.4, 10.1b, 7.1, 7.5, E3, E4, E5, E6, 9.1, 9.2, 9.3 | M |
| 13.2c | Second trial week: shared lists, widget, two accounts; problems fixed as they are found | 13.2b, 12.6, 8.4, 11.1a, 10.2 | M |

#### 13.3 As a user, version 1.0 is ready for everyone
*Phase 6 · Amendments 7, 8b*

| Task | What | After | Size |
|---|---|---|---|
| 13.3a | Final pass of all twelve tasks in accessibility.md on every row of its matrix | 13.2c, 7.5b, 3.5b | L |
| 13.3b | Final repeat of 7.5a on the release build | 13.2c, 7.5a | S |
| 13.3c | Speed at the sizes from 0.2; no scenario in H2 left as planned | 13.2c, 2.7e | S |
| 13.3d | Tag 1.0, the owner approves the release, three files published. Every task above is done, or the owner dropped it in writing | ALL | S |

---

## If time runs short

Nothing approved is dropped without the owner. These would be offered first, because no other story needs them, in this order: ticking in the widget (11.1b),
printing from smart views (4.2a), grouping by category (4.1c), background pictures (4.1a), hashtag suggestions (3.2d).
If 1.0 itself would miss June 30, the import reader (10.3b) can be offered alone first, saving To Do lists to a file. Sync, sharing, reminders, import and accessibility are not on the list.

## Not in version 1.0

Attachments (issue #36, Amendment 5e). Store publishing and automatic updates (ADR 0003 Phase 2). View-only invitations and handing over a list (ADR 0007).
Languages other than English (ADR 0010). Microsoft's own export file, until its format is known (ADR 0009). Windows widgets, Android share sheet, launcher shortcuts and
quick-add notifications: section 6 lists them for evaluation; proposed answer is not now.
