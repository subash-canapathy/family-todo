# Navigation and app shell

- Gate: design (in progress), issue #47. Status: **proposed**, for the owner to review.
- Spec: PLAN.md Part B sections 2, 3, 4, 6; Amendments 1, 4, 5, 6.
- Compared with captures d01, d03, d10, d19, d21, d28, m01, m02, m03, m09 in the [reference walkthrough](reference-walkthrough.md).
- Looks and measurements: [design-system.md](design-system.md). Mock-up screens are on a design canvas shared with
  the owner; they are exported to the repo after this gate is approved (issue #45).

Working assumptions, not owner decisions: we keep To Do's structure with our own look (README question 1), and we
have not walked the native To Do apps (question 2).

## Structure

The app has three parts, always in this order, from general to specific:

1. **Lists** (sidebar): search, smart views, lists and groups, New list, then the account and sync status.
2. **Tasks** (list pane): a coloured header with the list's name and actions, the add-task bar, tasks, Completed.
3. **Details** (detail pane): everything about one task. My Day uses the same place for Suggestions.

Sidebar order: Search; My Day, Important, Planned, All, Completed, Assigned to me, Tasks; the user's lists and
groups in their own order; New list and New group; account, sync status and Settings. All and Completed are off by
default, as in To Do; `smart-views.md` covers the visibility settings. Outlook, Planner and flagged-email entries are
left out (section 8). A list's row shows its colour or emoji, name, a people icon when shared, and the number
of open tasks.

## Layout by window width

| Width | Lists | Tasks | Details |
|-------|-------|-------|---------|
| 1100 px and up | Sidebar, 268 px | Fills the space | Pane on the right, 348 px |
| 720 to 1099 px | Sidebar, 268 px | Fills the space | Slides over the right side of the task list |
| Under 720 px, and Android phones | Full page (the Lists page) | Full page | Full page |

- Width decides the layout, not the operating system, so a narrow desktop window behaves like the phone layout and
  an Android tablet gets the panes. Smallest supported desktop window: 360 x 480 px.
- **Ctrl+1 / Cmd+1 hides the sidebar** at 720 px and up. A button at the left of the header brings it back.
- Resizing keeps the open list, the open task, the scroll position and any text being typed.

### Phone differs from the To Do web app on purpose

To Do's web app hides the lists behind a menu button at phone width. We make Lists a real page instead:
Back from a list goes to Lists, one level at a time, and nothing is hidden behind an icon. The add-task bar sits at the bottom of the
screen, near the thumb; on desktop it stays at the top. On Android, system Back goes from details to list to Lists, then leaves the app.

## Opening the app

- First launch goes to setup (`onboarding.md`). Later launches open **My Day**, or the last list if My Day is
  hidden. A reminder or activity notification opens its task directly; Back from there goes to the task's list.
- Every cold start shows the cached tasks at once, then runs the full sync (Amendments 4, 6d). The user can work
  during the sync.
- If reminders were missed, a notice above the tasks says how many and has a Show button (details in
  `sync-and-recovery.md`).

## Closed window, tray and menu bar (Amendment 6a)

| | Windows | macOS |
|---|---|---|
| Closing the window | App stays in the notification area | App stays in the menu bar |
| First time only | A one-time message says the app is still running, why, and how to quit | Same |
| Icon click | Left-click opens the window; right-click opens the menu | Click opens the menu |
| Menu | Open Family ToDo, Sync now, Quit | Same |
| Quit | Stops reminders and sync; the menu item reads "Quit (reminders stop)" | Same |

The menu follows ADR 0004's "Open, Sync now, Quit". Whether the macOS Dock icon hides while the window is closed is
still an owner question there (question 5). Android has no equivalent; its My Day home-screen widget needs its own design in `smart-views.md`.

## Accounts

The account button in the sidebar opens the list of signed-in accounts, Add account, and Sign out. One account is
active at a time: switching replaces all lists, so tasks from two accounts are never mixed on one screen
(section 4). The active account's picture and name are always visible at the bottom of the sidebar, and at the top of
the Lists page on a phone. A shared list always belongs to the active account's provider.

## Sync status

One line under the account name, in words and with an icon, never colour alone.

| State | Text | Also shown |
|-------|------|-----------|
| Everything accepted by the drive | All changes saved | |
| Syncing for more than 2 seconds | Syncing… | |
| Offline or waiting | Offline, 2 waiting | "Waiting to sync" on each affected task; one notice in the list pane |
| Needs the user (sign-in expired, drive full, access lost) | Needs attention | Notice with the reason and one button that fixes it |

"All changes saved" appears only once the owner's drive has accepted every change (acceptance requirement 5).
Clicking the line, Ctrl+R / Cmd+R, or pull-to-refresh on Android syncs now. Conflict wording is in
`sync-and-recovery.md`.

## States

| State | What the list pane shows |
|-------|--------------------------|
| First sync, nothing cached | Header with the name, then grey row shapes; after 10 seconds, "Still loading your lists" and Try again |
| Empty list | One line ("Nothing here yet. Add the first task.") and the add-task bar focused on desktop |
| Everything completed | "All done", with the Completed section below it |
| Offline | Everything still works; one notice |
| List removed or access lost while open | The list closes, the app goes to My Day, and a notice names the list and says it is no longer shared with you |

## Keyboard

Shortcuts from section 6. On macOS, Cmd replaces Ctrl.

| Key | Action |
|-----|--------|
| Ctrl+N | Focus the add-task bar |
| Ctrl+L | New list |
| Ctrl+F | Search |
| Ctrl+T | Add or remove the selected task from My Day |
| Ctrl+D | Complete or reopen the selected task |
| Ctrl+R | Sync now |
| Ctrl+1 | Show or hide the sidebar |
| F6, Shift+F6 | Next or previous part: Lists, Tasks, Details |
| Up, Down | Move between rows |
| Enter | Open the task's details |
| Space | Complete or reopen the focused task |
| Delete | Delete, with confirmation when that setting is on |
| Esc | Close the menu, then details, then clear search |

- Lists and Tasks are each a single Tab stop with arrow keys inside; Tab from a row reaches its checkbox, details
  and star. Closing details returns focus to the task it came from.
- When a task is completed or deleted, focus moves to the next row, or the previous one if it was last.
- Single-letter shortcuts are not used, so they can't clash with typing or screen-reader keys.

## Screen readers

- The three parts are named regions: "Lists", the current list's name, and "Task details". The list name is the
  page heading; "Completed" and the Planned groups are headings below it.
- A task reads as one item: "Order the cake, not completed, important, due tomorrow, 1 of 3 steps done, assigned to
  you". Complete, star and delete are also available as custom actions.
- A sidebar row reads "New Year dinner, shared list, 5 open tasks, selected".
- Changes of sync state are announced politely, and only for Offline, Needs attention and the return to saved.
- Opening a page on a phone moves focus to its heading.

## Open questions for the owner

1. Open on My Day at every launch (proposed), or always return to the last list?
2. On phones, Lists as its own page and the add bar at the bottom (proposed), or To Do's slide-over menu?
3. To Do on the web also has a Grid (table) view. Proposed: leave it out and keep one good list view.
