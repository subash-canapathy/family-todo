# 0009. What the import from Microsoft To Do brings over

- Status: accepted (owner, 2026-12-28)
- Gate: design
- Spec references: PLAN.md Part B sections 7, 8, 9; Amendments 3, 5e

## Context
The first release must import from Microsoft To Do (Amendment 3b). Microsoft retires the To Do apps on June 30, 2027. The service and its API stop
on separate dates, not yet announced, and personal accounts can't move to Planner [1]. Microsoft promises an export before then, but hasn't said what it
contains [1]. The Microsoft Graph To Do API works with personal accounts and needs only the read permission `Tasks.Read` [2].

## Options considered
1. **Read through Graph.** Works today, and tells us exactly which fields arrive. Ends whenever Microsoft stops the API.
2. **Read Microsoft's export file.** May outlive the API, but its format is unknown.
3. **Both.** Graph in the first release; the file once its format is published, if it holds something worth reading. **Chosen.**

## Decision
The API's task and list fields [3][4] decide what can come over:

| In To Do | In Family ToDo |
|----------|----------------|
| Lists and their names, including emoji in the name | Same. The built-in Tasks list goes into our Tasks |
| Title, note, steps and their ticks, star, due date | Same |
| Completed tasks | Same, with the day completed. That day can be one off, because Microsoft returns it as midnight UTC [5]. Can be left out |
| Date created | Same |
| Reminder | The person's own reminder, as a local time. A passed reminder on a one-time task is not brought over, so nothing goes off all at once. On a repeating task the reminder is kept and only the passed occurrence stays silent |
| Repeat | Same when our rules can express it (ADR 0005). Otherwise the task arrives with its due date, without the repeat, and is named in the report |
| Categories | Our labels, by name. Their colours are not part of a task in the API, so each gets one of ours, which can be changed |
| Links to other apps | Added at the end of the note |
| Shared lists | A private copy. Who was in it, and who had which task, is not in the API |
| Attached files | Not brought over (Amendment 5e). The report names each task that had files |
| List colours, groups, My Day, manual order | Not in the API |
| Start date; "in progress", "waiting" and similar states | Not brought over; the task arrives open. The To Do app doesn't show these |
| Flagged email | Left out (section 8) |

- **It only reads.** Nothing in To Do is changed or deleted. The permission is asked for when the import starts, not at sign-in. The app
  stops using it when the import ends, and deletes the sign-in if it was only for the import. Microsoft keeps the permission on record until the person removes
  it in their account, and the report says how.
- A person who uses Family ToDo with Google can import too, by signing in to Microsoft for this one purpose. It adds no Microsoft account to the app.
- **Shared lists:** lists the person owns are ticked. Lists shared with them are not, because if each family member imported them there would be
  several copies. The owner imports, then invites the others.
- **Interrupted:** each run has its own saved random ID. The IDs of lists, tasks and steps are made from it and the To Do ID, so continuing never makes doubles
  (acceptance requirement 6), also after a restart.
- **Cancelled:** removes only what this run added to the unfinished list and nobody has changed since. The user's own tasks are never touched, also in Tasks.
- **Run again:** a list already imported is marked with the date and left unticked. Importing it again makes a separate new list and never merges
  into, or overwrites, the first. A second import of Tasks makes a list called "Tasks (imported)".

## Consequences and tests that prove it
- To recognise a second run, the To Do ID of each imported list and the date are kept in the person's personal doc for as long as the list exists. sync-design.md needs a line
  for this once accepted.
- Every row that loses something is counted in the report where the API gives a number, and named where it doesn't (section 7).
- If Microsoft ends the API before the first release, option 2 becomes the only way in, and this ADR must be reopened.
- Unknown until the release gate: whether lists shared with a person are returned for personal accounts, and whether tasks can be counted without reading them all.
- Formatting inside notes depends on what the API returns, and must be checked with real data at the release gate (Amendment 7). At least the plain text is kept.
- Tests on recorded sample answers: every row of the table; each repeat pattern; completed occurrences of a repeating task, which must not start new series; time zones east
  and west of UTC; answers in several pages; cancelling an import into Tasks that already has tasks; an import stopped half way and continued; the same import twice; 5,000 tasks;
  Microsoft asking the app to slow down.

## Sources (read December 2026)
- [1] https://support.microsoft.com/en-us/planner/to-do-to-planner
- [2] https://learn.microsoft.com/en-us/graph/api/todo-list-lists
- [3] https://learn.microsoft.com/en-us/graph/api/resources/todotask
- [4] https://learn.microsoft.com/en-us/graph/api/resources/todotasklist
- [5] https://learn.microsoft.com/en-us/answers/questions/567068/to-do-completeddatetime-and-timezone (a user report, not documentation)
