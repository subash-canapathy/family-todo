# Evals: sync engine

- Issue #95, story 2.1 in the [build plan](../architecture/build-plan.md): tasks 2.1a and 2.1c first, 2.1b in the second PR. Written on 2026-12-28. All pass.
- Spec: PLAN.md Part B, synchronization acceptance requirements 1, 2, 3, 4, 6, 8, 12; [sync-design.md](../architecture/sync-design.md);
  ADRs [0002](../decisions/0002-sync-mechanism.md), [0011](../decisions/0011-mixed-app-versions.md), [0012](../decisions/0012-limits-note-format-and-speed.md).
- Personas: **Owner** has the list in their drive; **Member** shares it. The rules are the same on macOS, Windows and Android, so no platform is named.
- No drive, screens or real clock here. A "device" is a copy of the list in memory, with a clock the test sets. A "change" is an op. "Joining" is combining two copies, or a copy and a file.
- Unless a row says otherwise: both devices start from the same list, neither has seen the other's change, and then each gets the other's changes, in both orders, and as a joined copy.
- Every row also needs this to pass: all devices end with the same list. Anything not run is "not run", never "pass".
- **Checked by:** Dart tests in `packages/engine/test`, run by `scripts/check.sh` and CI. Each test name starts with the ID, e.g. `SE-1:`. No square brackets: those are for the mock-data scenarios. An ID passes only if all its tests do.

## How changes join (2.1a) and random order (2.1c)

| Id | Req | What happens | Pass when | Proved end to end by |
|---|---|---|---|---|
| SE-1 | 1 | Owner adds "Rice", Member adds "Beans" | Both are there, once each | SYNC-01 |
| SE-2 | 2 | Owner renames a task, Member sets its due date | The task has the new title and the new date | SYNC-02 |
| SE-3 | 3 | Both rename one task, five minutes apart. Again with exactly the same time | The later title is there, whichever arrives first. At the same time, the higher change ID wins | SYNC-03 |
| SE-4 | 3 | Member's clock is a day slow. Member sees Owner's new title, then changes it | Member's title wins, although their clock shows an earlier time | SYNC-04 |
| SE-5 | 1, 2 | Owner takes a category off a task. Member, who hasn't seen that, puts the same one on again. Then someone who has seen both takes it off | After the first two it is on the task; after the third it is off | None yet |
| SE-6 | 6 | Both complete one occurrence of a repeating task. Then: one device reopens it, having seen only its own completion | Both records are kept. After the reopening, the record it hadn't seen is still there. (Showing one completion and one next date is 2.5a) | SYNC-12, SYNC-13 |
| SE-7 | 4 | Owner deletes a task. Member, offline, changes its note and ticks a step, later by the clock. Then someone restores it | Deleted until the restore, despite the later edits. After it, the task is back with its steps, the new note and the tick | SYNC-05 |
| SE-8 | 4 | Owner deletes a task for good. Member, who hasn't seen that, edits it or restores it, or joins an old copy that still has it. The restore comes before or after the deletion for good | The task and its steps never come back, not even as an empty task. The late change is reported as set aside, so the app can tell the user | SYNC-07, SYNC-35 |
| SE-9 | 4, 8 | Member adds a step offline to a task that Owner deletes for good | No step without a task, in any order. The step is reported as set aside if it comes after the deletion | None yet |
| SE-10 | 4 | Each change only the owner may make, sent by Member: delete for good, delete or restore the list, change the names-only copy. Also with a harmless or unknown `kind`. Then the same from Owner | Nothing changes for Member's; Owner's works. The part of the list being written decides, never the `kind` | SYNC-08, SYNC-34 |
| SE-11 | 4 | The same results are written straight into a copy of the list, with Member as the author, and that copy is joined | The forged parts are ignored; other changes in that copy are joined as usual | None yet |
| SE-12 | 8 | Both move a different task to the same place at once, so both get the same order key. Later someone moves one of them, and moves a third task between them | All tasks are there, once each. The two tied tasks are ordered by their IDs. The moved one lands where it was put. Nothing fits between two tied tasks, so the third lands just after them | SYNC-14 |
| SE-13 | 6 | Every change is delivered twice, also after newer ones; one copy is joined twice; an older copy is joined | Same list as when each came once. Nothing doubles, and nothing newer is lost | SYNC-11 |
| SE-14 | 12 | A newer app sends a change with an unknown field, one with an unknown kind of item, and one with an unknown `kind`, all in known shapes. The older app then edits the same task | All are applied, joined by the same rules, kept exactly and counted as seen. The older app's edit works and loses none of them | None yet |
| SE-15 | 12 | A change has an unknown shape | The list doesn't change. The change is kept untouched, is reported as waiting and isn't counted as seen, also when later changes from that device are | None yet |
| SE-16 | 8, 12 | An edit arrives before the task it edits; a step arrives before its task | It waits: nothing half-made shows, and it isn't counted as seen. Once the task arrives, it is applied, once | None yet |
| SE-17 | 12 | At least 200 fixed seeds. Several devices, some with wrong clocks, make random changes of every kind above, with waiting and forged ones. They are delivered in random order, doubled, one by one, in groups and as joined copies | For each seed, all copies are the same, and the same as applying each change once. Joining in any grouping gives the same. A failure prints its seed, which repeats it | SYNC-29 |

## File formats (2.1b, second PR)

| Id | Req | What happens | Pass when | Proved end to end by |
|---|---|---|---|---|
| SE-18 | 12 | Write `list.json` and an inbox with lists, tasks, steps, categories, deleted items and waiting changes; read them; write again. Add unknown fields, items and header fields first | Everything is the same after each round, unknown data included. The header has the three version numbers, all 1, and both checksums. Recent changes say that a note changed, without its text, and never blank a note | None yet |
| SE-19 | 3, 12 | Change one character in the header, then in the body. Cut the file short. Then read an undamaged file with a higher `minWriter`, then also a higher `minReader`, with a body this version can't read | The first three are reported as damaged and never joined. The last two are reported as "may show, not write" and "may do neither", never as damaged | SYNC-25 (damage only) |
| SE-20 | 1 | Each limit of ADR 0012 for titles, steps, notes, names, tasks and categories: one below, at, and one above, with emoji. Then two people offline go over a limit together | Typing or adding is refused above the limit, with both numbers. Reading and joining keep everything, uncut. Deleting makes room at once | None yet |
| SE-21 | n/a | Write a list with 2,000 usual tasks, every field changed once, and 2,000 recent changes, from a fixed seed | `list.json` is at most 3 MB. Measured: 2.76 MB | None yet |

## End to end, later
The SYNC scenarios are in [`mock-data/scenarios/sync.json`](mock-data/scenarios/sync.json). They need several devices and the mock drive, so **all stay `planned` here**.
SYNC-01 to SYNC-05, SYNC-08 and SYNC-14 can turn `active` once 2.2d (loader) and 2.4a (sync cycle) are merged. The others named above also wait for later tasks,
such as 2.4b (failures), 2.4d (simulation), 2.5a (repeats) and 2.6b (deletion and clean-up). A passing SE row doesn't count as a passing SYNC scenario.

**Out of scope:** the drive (2.2), local storage (2.3), "saved" and the sync cycle (2.4), next dates (2.5), moves and the 30-day clean-up (2.6), access removed and the owner's check (2.7).
Time zones, clock changes, a full drive and screen readers don't apply: there are no reminders, drives or screens here.

## Settled while building
- Order keys end in random digits, so two people moving tasks to the same place almost never get the same key. If they do, no other task is moved to make room.
- A forged owner-only change counts as seen, because it will never be applied and would otherwise leave a gap for good.
- If a copy holds something forged, the good parts are joined, but not its record of what it has seen, because something may be missing from it.

## Open questions
For the owner or an ADR; no row above decides them. Until then the engine follows the general rules: the latest wins for 1, a deleted item stays deleted for 2 and 3.

1. **ADR candidate:** someone restores a task while another person, who hasn't seen that, deletes it again. Which one wins?
2. **ADR candidate:** someone deletes a step while another person ticks or renames it. Is the step gone, as for a task, or does it stay?
3. **ADR candidate:** someone deletes a category from the list while another person puts it on a task. What does the task show?
4. **ADR candidate:** ADR 0006 has no row for who added a task. The engine drops it in a move and a copy, like the assignee, so no member's ID ends up in another list.
5. A member could write the owner's name as the author. Joining can't notice that; only the check against the owner's own inbox can (sync-design.md), and it comes later. SE-10 and SE-11 don't claim it.
