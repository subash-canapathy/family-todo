# Smart views

- Gate: design, issue #49. Status: **approved** by the owner, 2026-12-28.
- Spec: PLAN.md Part B sections 3 and 6; Amendment 6. Decision: [ADR 0005](../decisions/0005-recurring-tasks-and-my-day-dates.md) (proposed).
- Compared with captures d19 to d24, d26b, m09 to m11 in the [reference walkthrough](reference-walkthrough.md).
- [Mock-ups](../../design/README.md#smart-views): "My Day", "Planned", "Assigned to me", "Important with nothing in it", "My Day suggestions", "Home-screen widget".

Smart views show tasks from all lists of the active account. They never move or copy a task: each row names its home list in that list's colour, and
completing or editing it there changes the one real task.

## The views

| View | Shows | Order | A task added here |
|------|-------|-------|-------------------|
| My Day | Tasks picked for today, plus those due today (setting) | Your own (personal) | Goes to Tasks, and is in My Day |
| Important | Starred, open | Newest star first | Goes to Tasks, starred |
| Planned | Open tasks with a due date | By date group | Goes to Tasks, due today unless another date is typed |
| All | Every open task | Grouped by list | Goes to Tasks |
| Completed | Completed tasks | By day completed, newest first | No add bar |
| Assigned to me | Tasks assigned to you in shared lists | Grouped by list | No add bar; assign from the shared list |
| Tasks | The built-in list for anything without another list | As any list | Goes to Tasks |

The star is shared with the list's members (sync-design.md), so Important includes tasks another member starred. My Day is
always personal.

My Day and Assigned to me also have a folded Completed section: for My Day today's, for Assigned to me the last 30 days. Every view can be
printed. Sort is offered in My Day, Important and Tasks; dragging to reorder works only in My Day and Tasks.

## My Day

- The header shows the date and our one picture. It empties at midnight on the device; tasks stay in their lists, and unfinished ones move to Suggestions.
- **Suggestions** (light bulb): Left from yesterday, Overdue, Due soon, Recently added. Each has + to add it; the group is left
  out when empty. It opens by itself only on the first visit of the day, when My Day is empty, on desktop.
- "Show tasks due today" is on by default. Such a task can be removed from My Day for today without changing its due date.
- If the app is open at midnight, the view changes to the new day once nothing is being typed, and says so.

## Planned

Groups: Overdue, Today, Tomorrow, This week, Next week, Later. Empty groups are left out. The header menu can narrow it to one group,
which also gives the "due today" view the spec asks for without another sidebar entry. Overdue tasks offer "Move all to today", with Undo.
Weeks start on the day the system uses, unless changed in Settings.

## Which views appear

Settings lists Important, Planned, All, Completed and Assigned to me with a switch each, and "Hide smart views that are empty". My Day and Tasks are
always there. Turning a view off never touches tasks. Assigned to me appears by itself once the user is in a shared list.

## States

| View | When empty |
|------|-----------|
| My Day | "What matters today?", the add bar and Suggestions |
| Important | "No important tasks. Tap the star on any task and it shows up here too." |
| Planned | "Nothing planned. Give a task a due date and it shows up here." |
| Assigned to me | "Nothing assigned to you. When someone in a shared list gives you a task, it shows up here." |
| All, Completed | One plain line |

- Each empty view has a small drawing of our own and says what will bring tasks there, so the first-visit pop-ups To Do uses aren't needed.
- While some lists are still syncing, tasks already on the device show, and the status line says Syncing. If one list can't be read, the others still
  show, and a line at the end says which is missing.

## Android widget

A home-screen widget (section 6) for viewing My Day or any one list and adding tasks.

- Shows the date or list name, the tasks with checkboxes, and a + that opens the app at the add bar for that view. Tapping a task opens it, the
  title switches list, and it can be resized. Light and dark follow the system.
- **Ticking tasks in the widget is an optional extra**: section 6 lists it for evaluation. If built, it must respect the rule that Android code never
  writes the task store: the tick, with its time and date, goes to a separate file that the app takes in once, and the widget shows it ticked
  meanwhile. Without it, the boxes are left out and tapping opens the task.
- After sign-out it says "Sign in to see your tasks" and shows no task text. It moves to the new day soon after midnight;
  Android refreshes widgets about every 30 minutes, so it already holds the coming days' tasks.
- Each account's widget says which account it belongs to when there is more than one.

## Keyboard and screen readers

Groups are headings, so a screen reader can jump between them, and read as "Overdue, 1 task". + in Suggestions reads "Add Pick up drinks to My Day";
focus stays on the next suggestion. The widget's rows have a label.

## Open questions for the owner

1. Should tasks due today appear in My Day by themselves (proposed), or only when you add them?
2. Include ticking tasks from the Android widget in the first release, or view and add only? Proposed: include it.
