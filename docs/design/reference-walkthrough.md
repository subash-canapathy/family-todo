# Microsoft To Do reference walkthrough

What the Microsoft To Do web app (version 2.135.0) shows, captured on 2026-12-18 at a 1440x900 desktop
viewport and a 390x844 phone viewport. The capture IDs (`d01`, `m01`, ...) name screenshots kept in the
project's private shared folder (`design-reference/`); they are not in this repo because they are
Microsoft's UI. All task content came from a temporary list of made-up tasks, deleted afterwards.

This is parity evidence, not a design. The **Ours** column says how our spec treats each item:
**parity** (keep the behaviour), **differs** (spec changes it), **out** (out of scope), **later** (not in the
first release).

## App shell and layout

| Observed | Captures | Part B | Ours |
|----------|----------|--------|------|
| Three panes on desktop: sidebar (smart views, then user lists, New list, Create group), list pane, task detail pane that opens on the right | d01, d03 | 2, 3 | parity |
| Sidebar can collapse; list pane takes full width | d28 | 6 | parity (Ctrl+1 on Windows) |
| Top bar: app name, search box, settings, help, what's new, account | d01 | 4 | parity for search, settings, account; no help/what's new required |
| Suite app links (Mail, Calendar, People, Files) at the sidebar foot | d01 | 8 | out |
| Phone width: sidebar becomes an overlay drawer behind a hamburger; list title truncates; toolbar buttons lose their labels | m01, m02 | 6 | parity as a reference for Android and narrow desktop windows |
| Phone width: task detail becomes a full-screen page; settings and suggestions become full-height overlays | m03, m10, m13 | 6 | parity |
| Dark mode recolours all panes | d27 | 4 | parity, plus follow-system |

## Lists

| Observed | Captures | Part B | Ours |
|----------|----------|--------|------|
| New list: inline name field in the sidebar, Enter creates and opens it | (walked) | 2 | parity |
| Two views per list: Grid (table with Title, Due Date, Importance columns) and List (card rows) | d01, d02 | 2 | design decision: keep both or only List |
| List options: Rename list, Change theme (5 colour swatches), Print list, Delete list | d13, d17, m07 | 2 | parity; add duplicate list and icon (spec) |
| Delete list asks to confirm: "permanently deleted", cannot be undone | d30 | 2, 7 | differs: spec proposes deleted-item recovery |
| Sort by Importance, Due date, Added to My Day, Alphabetically, Creation date; a chip shows the active sort and clears it | d14, d24, m08 | 2 | parity |
| Group by Categories | d15 | 2 | owner question: depends on keeping categories |
| Create group adds an "Untitled group" row to name | d29 | 2 | parity |
| Share opens "Share list": create an invitation link that anyone with a Microsoft account can use | d18, m14 | 5 | **differs**: invite named people by email through OneDrive or Drive sharing (Amendment 2) |

## Tasks

| Observed | Captures | Part B | Ours |
|----------|----------|--------|------|
| Add-task bar at the top of a list; when focused it shows due, remind and repeat buttons and an Add button | d01, m06 | 1 | parity; natural-language entry per spec |
| Row: completion circle, title, metadata line, star. Metadata order: My Day, steps "0 of 3", due date with repeat icon, reminder, note icon, category | d10, m09 | 1 | parity (category only if kept) |
| In smart views the metadata line starts with the task's home list | d19 | 3 | parity |
| Starring moves the task to the top (setting "Move starred tasks to top") | d10 | 1, 4 | parity |
| Completing moves the task into a collapsible "Completed N" section; titles struck through | d11, d16 | 1, 2 | parity |
| Detail pane: title with completion and star; steps with Next step; Add to My Day; Remind me; Add due date; Repeat; Pick a category; Add file; Add note; footer with hide pane, "Created Today", delete | d03, d10, m03 | 1 | parity, except Add file (later, Amendment 5e) and Pick a category (owner question) |
| Reminder menu: Later today, Tomorrow, Next week, Pick a date & time (calendar plus time picker, Save) | d04, d08 | 1 | parity; reminders are per user on shared lists (Amendment 6c) |
| Due menu: Today, Tomorrow, Next week, Pick a date | d05, m15 | 1 | parity |
| Repeat menu: Daily, Weekdays, Weekly, Monthly, Yearly, Custom (interval, unit, weekdays) | d06, d09, m05 | 1 | parity; semantics are an open item (section 9) |
| Categories: six colours (Blue, Green, Orange, Purple, Red, Yellow) as chips | d07, d10 | 8 | owner question: To Do's categories come from Outlook (section 8 lists Outlook categories as out) |
| Note: plain text with "Updated a few seconds ago" | d10 | 1 | parity, rich text per spec |
| Right-click menu: Add to My Day, Mark as important, Mark as completed, Due today, Due tomorrow, Create new list from this task, Move task to, Copy task to, Delete task | d12 | 1 | parity (setting "Show right-click menus") |

## Smart views

| Observed | Captures | Part B | Ours |
|----------|----------|--------|------|
| My Day: date subtitle; Suggestions pane with Yesterday and Recently added, each with + to add | d19, d19b, m09, m10 | 3 | parity |
| Adding a due date to a My Day task showed "Tasks will now appear in My Day on their due dates" | (walked) | 3 | parity (setting "Show 'Due Today' tasks in My Day") |
| Important: starred tasks from all lists | d20 | 3 | parity |
| Planned: grouped into date buckets ("Tomorrow 1") | d21, m11 | 3 | parity; add Overdue and Today buckets per spec |
| Assigned to me: empty state "Tasks assigned to you in To Do or Planner" | d22 | 3, 5 | parity for shared-list assignment only; no Planner |
| Flagged email | d23 | 8 | out |
| Tasks: the default list; new tasks from smart views land here | d24 | 3 | parity |
| First visit to each smart view shows a coachmark | d20b, d22 | 6 | design decision |
| Empty states use an illustration and one line of help | d22, d23 | all | parity in spirit, our own art |

## Search and settings

| Observed | Captures | Part B | Ours |
|----------|----------|--------|------|
| Typing in the search box replaces the list pane with "Searching for ..."; results grouped under Tasks; Options link | d25, m12 | 4 | parity, plus notes, steps and hashtags |
| Settings General: Confirm before deleting, Add new tasks on top, Move starred tasks to top, Play completion sound, Show right-click menus, Turn on reminder notifications, Turn on dark mode | d26 | 4 | parity for those section 4 lists (deletion confirmation, context menus, reminders, appearance); the others are design decisions |
| Settings Smart lists: Important, Planned, All, Completed, Assigned to me, Auto-hide empty smart lists, Show 'Due Today' tasks in My Day | d26b | 3, 4 | parity |
| Settings Connected apps: Planner, Flagged email | d26b | 8 | out |
| Settings Notifications: email when a list is shared with you | d26b | 5 | differs: sharing goes through the provider's own invitation (see `docs/architecture/sync-design.md`) |
| Settings About: privacy, export your info, version, support IDs | d26c | 7 | parity (export is a spec requirement) |

## Gaps in this walkthrough

Not captured, to cover from Microsoft's documentation or a second pass: the share dialog after a link exists
and the member list (would have created a real invitation), Move/Copy submenus, print preview, drag reorder,
multi-select, keyboard shortcuts, natural-language entry, rich-text note toolbar, hashtags, list emoji icons,
groups holding lists, reminder notifications, and the native Windows, Mac and Android apps.
