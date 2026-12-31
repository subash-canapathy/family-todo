# 0005. Recurring tasks and My Day dates

- Status: accepted (owner, 2026-12-28)
- Gate: design
- Spec references: PLAN.md Part B sections 1, 3, 9; synchronization acceptance requirements 3, 6, 7, 11; Amendments 5b, 5c, 6c

## Context
Section 9 leaves recurrence semantics, custom repeat limits and date rules open. [sync-design.md](../architecture/sync-design.md)
already fixes the mechanism: a series has one rule, each occurrence is keyed by its civil date, and the next one is
derived, never stored twice. It leaves missed occurrences to this ADR. Question 8 in
[reminders-design.md](../architecture/reminders-design.md) (snooze choices, reminder carry-over) is still open with the owner; this ADR proposes an
answer to both halves.

## Options considered
**After completing a late task, what comes next?**
1. The next date in the rule, even if it has passed. Simple, but a daily task missed for ten days must be ticked ten times.
2. The first date in the rule that is after the completed one and not before the day it was completed. Missed dates in
   between are skipped. **Chosen.**
3. Count from the day it was completed ("every 3 days after I do it"). Useful, but a second kind of rule. Later, if asked for.

**While a task is overdue, do more copies pile up?** No. A series has exactly one open task at a time.

## Decision
**Rule**
- Presets: daily, weekdays (Monday to Friday), weekly, monthly, yearly. Custom: every 1 to 999 days, weeks, months or
  years, with one or more weekdays when the unit is weeks. No end date or count in the first release, as in To Do's custom repeat (d09).
- The rule is one value: unit, interval, weekdays and the date it takes effect. That date is the anchor for "every 2
  weeks". Weeks in a rule always start on Monday, whatever a device displays, so every device derives the same dates.
- A repeating task always has a due date. Turning on repeat moves the due date to the first matching date on or after
  it (or today, if there was none) and shows it before saving. Removing the due date also removes the repeat, after saying so.
- Dates that don't exist use the last day of the month: monthly on the 31st falls on April 30, then May 31.
  Yearly on February 29 falls on February 28 in other years. The original day is remembered.

**Completing**
- Each occurrence has a *rule date* `d`. Moving the due date changes a separate field, not `d`. Completing records `d` and `c`, the
  civil date on the completing device.
- The open occurrence is always derived from the completion with the **latest `d`**: it falls on the first rule date
  after that `d`, not before its `c`, and not before the rule took effect. So there is never more than one open.
- The open occurrence's ID comes from the series and the ID of the completed occurrence before it, not from its date. A changed date
  therefore never changes the ID, and offline edits are not lost. Step IDs are derived the same way. If two
  people completed a different number offline, the open one is the next in that order that nobody completed (added with #116).
- If two devices complete the same occurrence, the later `d` is kept, then the earliest `c`. This is a deliberate exception to
  "latest change wins" (Amendment 5c): the two people did the same thing, and the earliest date skips the fewest occurrences.
- The completed occurrence keeps its ticked and unticked steps. The next one starts with the same title, note, steps
  (all unticked), importance, assignee and category. It is not in My Day.
- **Undo**, or reopening the latest completed occurrence, removes the completion records that device has seen, so completing it
  again later starts fresh. Reopening an older one detaches it as a single task; the series still counts it as passed.

**Changing**
- Changing the due date moves only this occurrence, even past the next rule date; later ones follow the rule. Changing the repeat
  starts a new effective date today, so the next date is never already overdue, and never touches completed ones.
  Changing title, note or steps carries forward.
- Deleting a repeating task deletes the open occurrence and stops the series. Completed ones stay.

**Reminders (personal, Amendment 6c)**
- Each member's reminder on a repeating task is stored once for the series, in that member's personal doc: days before or after the
  due date, and a local time. Snooze and dismissal belong to one occurrence. So carry-over needs no writing for anyone else.
- Snooze choices: 10 minutes, 1 hour, Tomorrow at 9:00 AM.

**Days**
- Due dates are civil dates with no time zone. "Today", overdue and My Day use the device's current local date
  and change at local midnight.
- My Day stores, in the personal doc: picks (occurrence and civil date), tasks removed for a day ("hidden on date"), and the user's order. They count
  only while the device's date is that date, so the reset needs no write and works offline. Unfinished picks appear in Suggestions the next day.
- After travel or a clock change the app re-reads the date; nothing is deleted.

## Consequences and tests that prove it
- One open task per series keeps lists short, but the app does not show how many times a task was missed.
- Once accepted, the architecture docs need these edits: in sync-design.md, the recurrence paragraph (records with `d` and `c`, the ID rule, no
  series time zone) and the My Day data; in reminders-design.md, reminders stored per series.
- Tests: on-time, early and late completion for every preset; ten missed days gives one tick; month-end and leap-year table;
  two devices completing one occurrence offline on different days, including one that then completes several more, converge on one open task;
  complete, undo, complete later; rule change against completion; moved due date; reminder offset across a clock change;
  My Day across midnight, and travel both ways, with no writes.
