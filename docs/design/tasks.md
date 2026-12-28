# Tasks

- Gate: design, issue #49. Status: **approved** by the owner, 2026-12-28.
- Spec: PLAN.md Part B section 1; Amendments 5, 6c. Decisions: [ADR 0005](../decisions/0005-recurring-tasks-and-my-day-dates.md)
  and [ADR 0006](../decisions/0006-what-copies-and-moves-keep.md), both proposed.
- Compared with captures d03 to d12, m03, m05, m06, m15 in the [reference walkthrough](reference-walkthrough.md).
- [Mock-ups](../../design/README.md#tasks): "Adding a task", "Task menu", "Custom repeat", "Several tasks selected", "Choosing a due date".

## Adding a task

- The add bar is at the top on desktop and at the bottom on phones. Ctrl+N focuses it. Enter adds the task and leaves the bar ready
  for the next one. Pasting several lines offers to add one task per line.
- While typing, buttons for due date, reminder, repeat and, on shared lists, assignee sit below the text.
- **Plain-words dates.** "Book the babysitter Thursday at 6pm every week" highlights the words it understood and shows
  them as chips: Thu, Dec 31; 6:00 PM; Weekly. Removing a chip turns those words back into ordinary text. A date alone
  sets the due date; a time also sets a reminder. English on all three systems in the first release. Settings has
  on/off, and whether the words stay in the title.
- On shared lists, typing @ offers the members; picking one assigns the task.
- Typing # offers hashtags already in use. Hashtags are ordinary text in titles, notes and steps; clicking one searches for it.
- Chips are reached with Tab and removed with Delete. The @ and # lists use the arrows; Enter picks a name without adding the
  task, Esc closes the list, and the number of matches is announced.
- A blank title adds nothing. Clearing an existing title brings the old one back.
- New tasks go to the top of the list (setting). In My Day, Important, Planned and All they are saved to
  Tasks with the matching property, and the bar says so: "Saves to Tasks".

## A task in the list

Row layout and states are in [design-system.md](design-system.md). Clicking the row opens details; the checkbox and star
work directly in the row.

- **Completing** ticks the box, plays the sound if it is on, and moves the task to Completed. A message with **Undo** stays
  for 8 seconds, stops counting while focused or pointed at, and stays until dismissed when a screen reader is on. Ctrl+Z also undoes
  the last complete, move or delete anywhere outside a text field. A repeating task's message names the next date: "Done. Next: Mon, Jan 4."
- **Reopening** puts the task back where it was. Steps keep their ticks either way.
- **Starring** moves the task to the top when that setting is on.
- Tasks can be dragged to reorder, onto a list in the sidebar to move, or onto My Day to add. Every drag has a menu
  or keyboard equal: Alt+Up / Alt+Down moves the focused task (Option on macOS). Reordering is off while a sort is active, and trying it
  says why, with a button to clear the sort.
- On phones, swiping right completes and swiping left offers Delete. Both are also in the task's menu.

## Details

In this order; anything not set shows as a quiet row that adds it.

| Row | Behaviour |
|-----|-----------|
| Title, checkbox, star | Title is edited in place and wraps |
| Steps | Enter adds the next one. Drag reorders, or Alt+Up / Alt+Down while the step's row, not its text, has focus. Each step's menu: Move up, Move down, Make it a task, Delete. The row shows "1 of 3" |
| Assigned to | Shared lists only. Members with edit access, "You" first |
| My Day | Add or remove |
| Reminder | Later today, Tomorrow, Next week, Pick a date and time. Says "Only you get this" on shared lists |
| Due date | Today, Tomorrow, Next week, Pick a date, each with its real date beside it |
| Repeat | Daily, Weekdays, Weekly, Monthly, Yearly, Custom. Custom shows the rule in a sentence with the next date before saving, and weekday buttons are read by full name |
| Category | Any number of coloured labels (Amendment 10a): pick from those in use, or type a new name and choose one of the eight colours. On a shared list everyone sees them |
| Note | Bold, italic, underline, numbered list, links. Toolbar appears while editing; Ctrl+B, I, U. Stored as described in [ADR 0012](../decisions/0012-limits-note-format-and-speed.md) |
| Footer | Who added it and when; Delete |

- There is no Save button. Changes are kept as they are made; Undo (Ctrl+Z) works while the details are open.
- Later today is three hours from now, on the hour, and is left out after 8 PM. Tomorrow and Next week (Monday) remind
  at 9:00 AM. Times follow the device (Amendment 5b).
- If someone else changes a field while it is being edited, typing is not interrupted. The latest change wins (Amendment 5c).
- If the task is deleted elsewhere while open, details close with a notice. Unsent text can be copied from it.
- "Add file" is absent in the first release (Amendment 5e, issue #36).

## Task menu

Right-click, the Menu key or Shift+F10 on desktop; long-press then More on phones. The same menu is behind the ... button at the top of the details, on every system.

Add to My Day; Mark as important; Complete; Due today; Due tomorrow; Remove due date; Move up; Move down; New list from this task; Move to;
Copy to; Delete. "Move to" and "Copy to" list the user's lists with their colours, then New list. "New list from this task" makes a
list named after the task and turns its steps into tasks; the original stays. What each keeps is in ADR 0006;
moving removes the assignee, and moving in or out of a shared list first says who will see or lose the task.

## Selecting several

- **Desktop:** Ctrl-click or Shift-click, Shift+Up / Shift+Down, Ctrl+Space for one row, or Ctrl+A in the list. **Phone:** long-press one, then tap others.
- The header becomes a bar: "3 selected", Select all, Cancel, and Complete, My Day, Due, Move, Delete. The ... menu has Mark as
  important, Copy and, on shared lists, Assign.
- Checkboxes turn into round selection marks, so selecting is never mistaken for completing, and Space
  selects instead of completing. Rows don't open details meanwhile.
- One Undo reverses the whole action. Esc or Back leaves selection.

## Deleting

With "Ask before deleting tasks" on (the default), one question names the task or the count, and says when a
repeating task will stop repeating. Either way Undo follows, and
deleted tasks can be restored for a time (30 days is
proposed in sync-design.md; settled with `sync-and-recovery.md`). On a shared list the question adds "for everyone".

## Read-only and problems

| Case | What happens |
|------|--------------|
| List is read-only (file damaged, or view-only access given in the provider's website) | Tasks open; controls are disabled; a notice says why |
| Move stopped half way | Task in both lists, marked "Move not finished", with Finish and Undo |
| Reminders not allowed by the system | The reminder is saved; a line under it says it can't sound yet, with a button to fix it |
| A title, step or note reaches its limit, or the list is full | Typing or adding stops and a message gives the number; nothing is cut (ADR 0012) |
| The note has formatting from a newer app | The note is read-only, with "Update the app to edit this note"; the rest of the task works |
| Assignee has left the list | Shows "Former member"; the task stays assigned until changed |

## Screen readers

- Details is a form; each row reads its label and value: "Due date, tomorrow, button".
- Highlighted date words are announced once typing pauses: "Due Thursday December 31, reminder 6 PM, repeats weekly".
- Undo messages are announced and reachable with F6. Selecting announces the count. Moving a task announces its new place, "3 of 5".

## Open questions for the owner

1. Does a repeating task finished late skip the dates it missed? (Answered on 2026-12-28: yes, skip them.)
2. Is English-only for plain-words dates fine for the first release? (Answered on 2026-12-28: yes.)
