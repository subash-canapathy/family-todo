# Search and settings

- Gate: design, issue #54. Status: **approved** by the owner, 2026-12-28.
- Spec: PLAN.md Part B sections 4, 7; Amendments 5, 6. Decision: [ADR 0010](../decisions/0010-language-and-formats.md) (proposed).
- Compared with captures d25 to d27, m12, m13 in the [reference walkthrough](reference-walkthrough.md).
- [Mock-ups](../../design/README.md#search-and-settings): "Search", "Settings", and their phone versions.

## Search

- Ctrl+F or the box in the sidebar; on phones, the magnifier on the Lists page. Results replace the task list as you type, from the first
  letter, and come from this device, so search works offline.
- It looks in titles, steps, notes, hashtags and list names of the active account. Every word must match, in any order, at the start of a word. Case and accents don't matter.
- **Order:** lists whose name matches, then open tasks, then a folded Completed group with its count, then Deleted (`sync-and-recovery.md`). Within a
  group: title matches first, then steps, then notes; then the most recently changed.
- **Each result** is a normal task row with its list, the matching words in bold, and, if the match is not in the title, the line where it was found: "Step: Ask about
  **allergies**". The checkbox and star work there. A task completed there stays, ticked, until the search changes.
- Choosing a result opens its details beside the results, at the step or note that matched. "Show in list" opens the list at that task.
- **Hashtags:** typing # lists the tags in use with their counts. Clicking a hashtag anywhere opens the same search.
- Esc clears the search and returns to where you were, at the same place in the list. On a phone, Back does.

| State | What shows |
|-------|------------|
| Box empty | Tags in use. No history of past searches is kept |
| Nothing found | "Nothing matches 'balloons'." If completed or deleted tasks match, those groups open by themselves |
| Lists still loading | Results so far, and "Still loading 2 lists" |
| Another account is signed in | "Only Maya's Microsoft account is searched", with a button to switch |

## Settings

One page with groups; on phones each group is its own page. Changes apply at once; there is no Save. A search box isn't needed at this size.

"You" settings follow the account to every device. "Device" settings stay on this one.

| Group | Setting | Default | For |
|-------|---------|---------|-----|
| **Accounts** | Each account, with its drive and space left; Add account; Sign out | | |
| **Notifications** | What this device still needs (`onboarding.md`) | | Device |
| | Reminders | On | Device |
| | Shared list activity: someone joins; adds, completes, reopens or deletes | Off | You |
| | Assigned to you. Still arrives from muted lists | On | You |
| | Mute one list: also in that list's menu | Off | You |
| | Show task names in notifications. Off says "You have a reminder" | On | Device |
| | Start when I sign in (Windows, Mac) | Asked at setup | Device |
| **Tasks** | New tasks go to the top | On | You |
| | Starred tasks move to the top | On | You |
| | Ask before deleting tasks | On | You |
| | Understand dates in plain words; keep those words in the title | On; off | You |
| | Play a sound when completing | On | Device |
| | Right-click menus (Windows, Mac). Off leaves the ... button and the keyboard | On | Device |
| **Smart views** | Important, Planned, Assigned to me | On | You |
| | All, Completed | Off | You |
| | Hide smart views that are empty | Off | You |
| | Tasks due today appear in My Day | On | You |
| **Appearance** | System, Light, Dark | System | Device |
| | Text size: System, then 100% to 200% | System | Device |
| | Reduce motion | System | Device |
| **Language and region** | Time: System, 12-hour, 24-hour | System | You |
| | Week starts on: System, Saturday, Sunday, Monday | System | You |
| **Your data** | Import from Microsoft To Do; Export everything; Export as text; Import a backup; Recently deleted | | |
| **About** | Version and Check for updates; Privacy; Licences; Copy details for a problem report | | |

- **Deleting a list always asks**, whatever the setting (`lists.md`).
- **List themes** are set in the list itself, so Settings doesn't repeat them.
- **Week start** changes calendars and Planned's groups only. Repeats always count weeks from Monday (ADR 0005).
- **Privacy:** the app sends no usage data and no crash reports by itself (Amendment 10d). "Copy details for a problem report" shows the text first; it holds the version, the system
  and error codes, never task text, names or addresses.
- **Updates:** the first release is downloaded by hand (ADR 0003), so the app says when a newer version exists and opens its page.
- Changing a setting that needs the connection, such as adding an account, says so when offline. All others work offline.
- "You" settings live in the person's own private file in the drive, next to My Day, never in a shared list. This needs a line in sync-design.md once accepted.

## Keyboard and screen readers

- Ctrl+comma opens Settings; Esc closes it and returns focus to where it was.
- Down from the search box moves into the results. The number of results is announced once typing pauses: "4 open tasks, 2 completed".
- A match outside the title is read as part of the row: "Order the cake, found in step, ask about allergies".
- Settings groups are headings. A switch reads its name, state and explanation in one go. What a switch changes happens without moving focus.

## Open questions for the owner

1. No usage data and no automatic crash reports in the first release. We would learn about problems only when someone tells us. OK? (Answered on 2026-12-28: yes.)
2. Task names show in notifications by default, also on a locked phone unless the phone hides them. OK?
3. English only in the first release, with dates and times in the system's format. OK? (Answered on 2026-12-28: yes.)
