# Evals: a repeating task comes back once, on the right day

- Issue #116, story 2.5 in the [build plan](../architecture/build-plan.md). Written on 2026-12-29.
- Spec: [ADR 0005](../decisions/0005-recurring-tasks-and-my-day-dates.md), [ADR 0011](../decisions/0011-mixed-app-versions.md), PLAN.md Part B requirement 7.
- **Checked by:** `packages/engine/test/repeats_test.dart`, also with random steps on three devices. "Together" means: both offline first, then both have all changes, in either order. SYNC-12, SYNC-13 and SYNC-31 check the same through the drive and wait for 2.4a.

| Id | What happens | Pass when |
|---|---|---|
| RE-1 | Each case of `mock-data/scenarios/repeats.json` | The next date is the expected one |
| RE-2 | Rules on random dates, against a slow day-by-day calculation | Both give the same next date |
| RE-3 | A task with a note, star, category, assignee and steps, one ticked, is finished | The next one has all of it with no step ticked, on the rule's next date. The finished one keeps its steps as they were, its due date, and the day and person |
| RE-4 | Two people finish the same one, on different days, together. Then one of them had finished several more, or both had | One finished task for each date, one open task. The earliest day counts for the date both finished. The open one never replaces a finished one |
| RE-5 | Someone undoes finishing it, then finishes it again. The same while another person finishes it, or the next one. Undo when the finished task is gone or hasn't arrived | After the undo it is open with its old date and ticks. In the end one finished and one open task. If the next one was finished, the undone one is an open task of its own |
| RE-6 | Someone reopens an older finished one | It is a task of its own, also for later undos. The next date stays |
| RE-7 | The due date of one is moved, also past the next date; then it is finished | Only that one moves. The next is on the first rule date after its original date and not before today |
| RE-8 | The rule changes, also while someone else finishes the task, together | The next date follows the new rule and isn't before the change. Finished ones stay |
| RE-9 | Someone renames the task, writes a note, adds or ticks a step while another person finishes it, together | The new name, note and step are on the next one. A tick or date for the old one changes nothing on the next |
| RE-10 | Repeat is turned on for a task with and without a date, turned off again, and the date is removed. Someone else finishes it meanwhile | It gets the first matching date; it keeps its date and doesn't come back; it doesn't repeat either. What someone else finished is finished once |
| RE-11 | The repeating task is deleted, also for good with the clean-up, also after an undo by one person | Finished ones stay and show |
| RE-12 | A rule this app doesn't know, a field and a kind of item from a newer app | It can't be finished or its date changed, and can be deleted. With a known rule, unknown data goes along as marked |

**Accepted for now:**
- Someone finishes a plain task while another person turns its repeat on, together: repeat wins, and the task is open.
- Someone finishes an occurrence well before its date, turns repeat off and on again: the new rule starts after the date they finished, not at the new due date. ADR 0005 calculates every next date from the last finished one.
- Rare orders of three or more undos and reopenings by two people, all offline, can show one occurrence as two tasks. Nothing is lost, and either can be deleted.
