# Navigation and app shell

- Gate: design, issue #47. Status: **approved** by the owner, 2026-12-28.
- Spec: PLAN.md Part B sections 2, 3, 4, 6; Amendments 1, 4, 5, 6.
- Compared with captures d01, d03, d10, d19, d21, d28, m01, m02, m03, m09 in the [reference walkthrough](reference-walkthrough.md).
- Looks and measurements: [design-system.md](design-system.md). Pictures of every screen are
  in [`/design`](../../design/README.md).

The owner approved To Do's structure with our own look on 2026-12-28. Still a working assumption: we have not walked the
native To Do apps (README question 2).

## Structure

The app has three parts, always in this order, from general to specific:

1. **Lists** (sidebar): search, smart views, lists and groups, New list, then the account and sync status.
2. **Tasks** (list pane): a coloured header with the list's name and actions, the add-task bar, tasks, Completed.
3. **Details** (detail pane): everything about one task. My Day uses the same place for Suggestions.

Sidebar order: Search; My Day, Important, Planned, All, Completed, Assigned to me, Tasks; the user's lists and
groups in their own order; New list and New group; account, sync status and Settings. All and Completed are off by
default (proposed); `smart-views.md` covers the visibility settings. Outlook, Planner and flagged-email entries are
left out (section 8). A list's row shows its colour or emoji, name, a people icon when shared, and the number
of open tasks.

## Layout by window width

| Width | Lists | Tasks | Details |
|-------|-------|-------|---------|
| 1100 px and up | Sidebar, 268 px | Fills the space | Pane on the right, 348 px at first, resizable |
| 720 to 1099 px | Sidebar, 268 px | Fills the space | Slides over the right side of the task list |
| Under 720 px | Full page (the Lists page) | Full page | Full page |

- **The line between Tasks and Details can be moved** (owner, 2026-12-29), so a task with many steps can have more room. Drag it, or
  focus it and press Left or Right; a double-click brings back 348 px. Details are never under 280 px, nor Tasks under 400. A small
  window can show less than the chosen width without forgetting it. The width belongs to the device and is remembered once Settings
  are stored (task 6.2a).
- Width decides the layout, not the operating system. Phones held upright get one page at a time, as does a narrow
  desktop window; Android tablets and wide phones on their side get the panes. Large text sizes count as less width, so the layout
  steps down before text is squeezed. Smallest supported desktop window: 360 x 480 px.
- **Ctrl+1 / Cmd+1 hides the sidebar** at 720 px and up. A button at the left of the header brings it back.
  Section 6 calls this a compact sidebar; the web app hides it (d28), and we propose the same.
- Resizing keeps the open list, the open task, the scroll position and any text being typed.

### Phone differs from the To Do web app on purpose

To Do's web app hides the lists behind a menu button at phone width. We make Lists a real page instead:
Back from a list goes to Lists, one level at a time, and nothing is hidden behind an icon. The add-task bar sits at the bottom of the
screen, near the thumb; on desktop it stays at the top. On Android, system Back first closes an open menu, search or selection, then goes from
details to list to Lists, then leaves the app. In the wider layouts it closes the details, then leaves the app.

## Opening the app

- First launch goes to setup (`onboarding.md`). Later launches open **My Day**, which is always there. Starting at sign-in (Amendment 6a) opens no window: the app goes straight to the tray
  or menu bar, and missed reminders raise one summary notification. A reminder or activity notification opens its task directly; Back from there goes to the task's list.
- Every cold start shows the cached tasks at once, then runs the full sync (Amendments 4, 6d). The user can work
  during the sync, and the status line says Syncing until it ends.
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

The menu follows ADR 0004's "Open, Sync now, Quit". The macOS Dock icon hides while the window is closed
(owner, 2026-12-28). Android has no equivalent; its My Day home-screen widget needs its own design in `smart-views.md`.

## Accounts

The account button in the sidebar opens the list of signed-in accounts, Add account, and Sign out. One account is
active at a time: switching replaces all lists, so tasks from two accounts are never mixed on one screen
(section 4). The active account's picture and name are always visible at the bottom of the sidebar, and at the top of
the Lists page on a phone. A shared list always belongs to the active account's provider.

A notification names its account when more than one is signed in, and opening it switches to that account first, visibly. Signing
out with changes that are not saved yet warns how many would be lost and offers to wait or export them. Whether the
accounts in the background keep syncing and reminding is open question 4.

## Sync status

One line under the account name, in words and with an icon, never colour alone. When the sidebar is hidden, or a list fills
the page, every state except saved also shows in the header, with its text.

| State | Text | Also shown |
|-------|------|-----------|
| Every change confirmed | All changes saved | |
| A change was just made | Saving… | Replaces "All changes saved" at once |
| Checking the drive, including at cold start | Syncing… | |
| Online, but the drive is slow or refusing for now | 2 waiting to save | "Waiting to sync" on each affected task |
| Offline, nothing waiting | Offline | One notice in the list pane |
| Offline, changes waiting | Offline, 2 waiting | Notice, and "Waiting to sync" on each affected task |
| Needs attention: this user can fix it (signed out, own drive full) | Needs attention | Notice with the reason and one button that helps |
| Needs attention: someone else must act (owner's drive full, list file damaged) | Waiting for Daniel | Notice that says who and why, with no button |

"All changes saved" appears only once each change has been read back from the list in the owner's drive
([sync-design.md](../architecture/sync-design.md), acceptance requirement 5), so a member's change can stay "waiting" until
then. Clicking the line, Ctrl+R / Cmd+R, or pull-to-refresh on Android syncs now. Conflict wording is in
`sync-and-recovery.md`.

## States

| State | What the list pane shows |
|-------|--------------------------|
| First sync, nothing cached | Header with the name, then grey row shapes; after 10 seconds, "Still loading your lists" and Try again |
| Offline, nothing cached | "Connect to the internet to load your lists" and Try again |
| Empty list | One line ("Nothing here yet. Add the first task.") and the add-task bar focused on desktop |
| Everything completed | "All done", with the Completed section below it |
| Offline | Tasks and lists still work; one notice. Inviting people, adding an account and signing in are disabled and say they need a connection |
| Access removed while the list is open | The list closes and the app goes to the start view. A notice names the list, says it is no longer shared with you, and stays until acknowledged. Unsent edits are kept, marked "Not saved: access removed", and can be exported |
| List deleted on another device | Same, but the notice says the list was deleted |
| List file missing or damaged | The list stays open, read-only, from the copy on this device, with a notice. Recovery is in `sync-and-recovery.md` |

## Keyboard

The Ctrl shortcuts come from section 6; the other keys are proposed. On macOS, Cmd replaces Ctrl.

| Key | Action |
|-----|--------|
| Ctrl+N | Focus the add-task bar |
| Ctrl+L | New list |
| Ctrl+F | Search |
| Ctrl+T | Add or remove the selected task from My Day |
| Ctrl+D | Complete or reopen the selected task |
| Ctrl+R | Sync now |
| Ctrl+1 | Show or hide the sidebar |
| Ctrl+comma | Settings |
| Cmd+W, Cmd+Q (macOS) | Close the window (the app stays in the menu bar), quit |
| Ctrl+Z | Undo |
| F6, Shift+F6 | Next or previous part: Lists, Tasks, Details. Tab also gets there, since Macs often need Fn for F6 |
| Up, Down | Move between rows |
| Left, Right | Collapse or expand a group in Lists; move the line beside Details when it has the focus |
| Alt+Left (Cmd+[ on macOS) | Back, in the one-page layout |
| Enter | Open the task's details |
| Space | Complete or reopen the focused task (selects it while several are being selected) |
| Delete (also Backspace on macOS) | Delete, with confirmation when that setting is on |
| Esc | Close the menu, then details, then clear search |

- Arrow keys move between rows. Only the focused row is in the Tab order: Tab goes through its checkbox, title and star,
  then leaves for the next part.
- Enter, Space, Delete and the arrows act on rows only when a row has focus, never while typing in a field.
- Opening details moves focus to the task title there; closing them returns focus to the task it came from.
- When a list closes by itself, focus moves to the heading of the view that replaces it.
- When a task is completed or deleted, focus moves to the next row, or the previous one if it was last.
- Single-letter shortcuts are not used, so they can't clash with typing or screen-reader keys.

## Screen readers

- The three parts are named regions: "Lists", the current list's name, and "Task details". The list name is the
  page heading; "Completed" and the Planned groups are headings below it.
- A task's title reads as one item, in the order of the detail line: "Order the cake, not completed, important, due tomorrow, reminder
  9:00 AM, 1 of 3 steps done, has a note, assigned to you". It adds the list name in smart views, and overdue, repeat, My Day
  and "waiting to sync" when they apply.
- The checkbox and star stay separate controls, and delete is in the task menu. They are not offered only as custom actions,
  because Flutter may not expose those on Windows and macOS; spike ST1 checks it.
- A sidebar row reads "New Year dinner, shared list, 5 open tasks, selected".
- Changes of sync state are announced politely, and only for Offline, Needs attention and the return to saved. New notices
  (missed reminders, access removed) are announced once.
- Opening a page on a phone moves focus to its heading.

## Open questions for the owner

1. Open on My Day at every launch (proposed), or always return to the last list?
2. On phones, Lists as its own page and the add bar at the bottom (proposed), or To Do's slide-over menu?
3. To Do on the web also has a Grid (table) view. Proposed: leave it out and keep one good list view.
4. With two accounts signed in, should the one not on screen keep syncing and reminding? Proposed: yes.
