# 0005. Recurring tasks and My Day dates

- Status: proposed
- Gate: design
- Spec references: PLAN.md Part B sections 1, 3, 9; synchronization acceptance requirements 3, 6, 7, 11; Amendments 5b, 5c, 6c

## Context
Section 9 leaves recurrence semantics, custom repeat limits and date rules open. [sync-design.md](../architecture/sync-design.md)
already fixes the mechanism: a series has one rule, each occurrence is keyed by its civil date, and the next one is
derived, never stored twice. It leaves missed occurrences to this ADR. ADR 0004 question 8 leaves reminder carry-over
to the design gate.

## Options considered
**After completing a late task, what comes next?**
1. The next date in the rule, even if it has passed. Simple, but a daily task missed for ten days must be ticked ten times.
2. The first date in the rule that is after the completed one and not before the day it was completed. Missed dates in
   between are skipped. **Proposed.**
3. Count from the day it was completed ("every 3 days after I do it"). Useful, but a second kind of rule. Later, if asked for.

**While a task is overdue, do more copies pile up?** Proposed: no. A series has exactly one open task at a time.

## Decision (proposed)
**Rule**
- Presets: daily, weekdays (Monday to Friday), weekly, monthly, yearly. Custom: every 1 to 999 days, weeks, months or
  years, with one or more weekdays when the unit is weeks. No end date or count in the first release, as in To Do's custom repeat (d09).
- A repeating task always has a due date. Turning on repeat with none sets it to the first matching date from today;
  removing the due date also removes the repeat, after saying so.
- Dates that don't exist use the last day of the month: monthly on the 31st falls on April 30, then May 31.
  Yearly on February 29 falls on February 28 in other years. The original day is remembered.

**Completing**
- Completing occurrence `d` records `d` and the completing device's civil date `c`. The next occurrence is the
  first rule date that is after `d` and not before `c`.
- If two devices complete the same `d` offline, the earliest `c` wins on every device, so all derive the same
  next occurrence (requirement 7). Edits made to a next occurrence that is replaced this way move to the one that stays.
- The completed occurrence keeps its ticked and unticked steps. The next one starts with the same title, note, steps
  (all unticked), importance, assignee and category. It is not in My Day.
- A reminder carries over with the same local time and the same number of days before or after the due date. It stays
  personal (Amendment 6c): each member's own reminder carries over for that member only.
- **Undo**, or reopening the latest completed occurrence, makes it the open one again and withdraws the next.
  Reopening an older one brings it back as a single, non-repeating task.

**Changing**
- Changing the due date moves only this occurrence; later ones follow the rule. Changing the repeat affects this
  occurrence and later ones, never completed ones. Changing title, note or steps carries forward.
- Deleting a repeating task deletes the open occurrence and stops the series. Completed ones stay.

**Days**
- Due dates are civil dates with no time zone. "Today", overdue and My Day use the device's current local date
  and change at local midnight.
- A My Day pick is stored with the civil date it was made for and shows only while the device's date is that date, so
  the reset needs no write and works offline. Unfinished picks appear in Suggestions the next day.
- After travel or a clock change the app re-reads the date; nothing is deleted.

## Consequences and tests that prove it
- One open task per series keeps lists short, but the app does not show how many times a task was missed.
- sync-design.md's recurrence paragraph needs `c` added to the occurrence record once this is accepted.
- Tests: on-time, early and late completion for every preset; ten missed days gives one tick; month-end and leap-year table;
  two devices completing one occurrence offline on different days converge on one next task; undo after sync; reminder
  offset across a clock change; My Day across midnight, and travel both ways, with no writes.
