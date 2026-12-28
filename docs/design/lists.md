# Lists and groups

- Gate: design, issue #49. Status: **approved** by the owner, 2026-12-28.
- Spec: PLAN.md Part B section 2. Decision: [ADR 0006](../decisions/0006-what-copies-and-moves-keep.md) (proposed).
- Compared with captures d01, d02, d13 to d17, d24, d29, d30, m07, m08 in the [reference walkthrough](reference-walkthrough.md).
- [Mock-ups](../../design/README.md#lists-and-groups): "List menu", "Editing a list".

## What is shared and what is yours

| Seen by everyone in a shared list | Only for you |
|-----------------------------------|--------------|
| Name, colour, icon, background | Its place in your sidebar and its group |
| Tasks and their manual order | Sorting, grouping, showing completed tasks |

So sorting never moves things for the rest of the family. The Edit list window says when a change is seen by others.

## Creating and editing

- **New list** (Ctrl+L) opens an empty list with its name selected; typing and Enter is enough. An empty name becomes "Untitled list".
- **Edit list** has name, eight colours and an icon. The icon is any emoji and replaces the colour square in the sidebar. Colour names are read out
  and shown as tooltips.
- **Background picture**: a small set that ships with the app, or a plain colour (default). Pictures get a dark layer behind the title so white text
  keeps 4.5:1. Your own photos are a later addition.
- "Tasks" is the built-in list. It can be recoloured, but not renamed, shared or deleted.

## Sidebar order and groups

- Drag lists and groups to order them, or drop a list on a group. The keyboard equal is Alt+Up / Alt+Down, and "Move up", "Move down" and "Move to group" in the list's menu; groups have the first two as well.
- **New group** adds a named row. Groups fold, and folded groups show the total of open tasks. One level only.
- A group's menu: Rename, Ungroup. Ungroup keeps every list. There is no way to delete lists by deleting a group.

## List menu

| Item | Notes |
|------|-------|
| Edit name, colour and icon; Background picture | |
| Share; Move up; Move down; Move to group | Share is also in the header; see `sharing.md` |
| Sort by | Importance, Due date, Added to My Day, A to Z, Date created. Choosing the same one again reverses it |
| Group by | Category. Tasks without one come last; a task with several appears under the first |
| Show or hide completed tasks | Remembered for each list |
| Delete completed tasks older than 6 months | Says how many, and "for everyone" on a shared list; one Undo; restorable for 30 days ([ADR 0012](../decisions/0012-limits-note-format-and-speed.md)). Disabled when there are none |
| Duplicate list | Makes "New Year dinner copy", private, with everything open again (ADR 0006), and opens it |
| Print or save as PDF | See below |
| Send a copy as text | Opens the system's share or mail window with the list name, open tasks, due dates and steps; notes are an option. No members or reminders. Says "This doesn't share the list" |
| Leave list, for members; Delete list, for the owner | `sharing.md` covers leaving |

- **Sort** shows as a chip above the tasks, "Sorted by due date", with a button that clears it. Clearing brings back the manual order, which a sort
  never changes. Tasks without a value go last; ties keep the manual order. New tasks go to their sorted place.
- **Print** offers Steps and Notes as options and a preview: black on white, empty boxes to tick by hand. On Windows and macOS. Android
  gets it if its system print service proves good enough in spike ST1; until then "Send a copy as text" is the way.

## Deleting a list

The question always appears, whatever the setting: "Delete New Year dinner? Its 7 tasks go too." For a shared list it adds "It disappears from Daniel's
and Priya's apps too." The button says "Delete list". A message with Undo follows, and the list can be restored for a time. How
long, and how a whole list comes back, is settled with `sync-and-recovery.md`. To Do deletes for good; our spec asks for recovery (section 7).

## States

| State | What shows |
|-------|------------|
| No lists of your own yet | Under Tasks: "Make a list for groceries, a trip or the house", and New list |
| Empty list, everything completed | See [navigation.md](navigation.md) |
| Very long name | Wraps in the header; one line with an ellipsis in the sidebar, full name in the tooltip |
| Two lists with one name | Allowed. Shared ones add the owner's name in menus: "Groceries (Priya)" |

## Keyboard and screen readers

Menus use arrow keys, Enter and Esc. Edit list keeps focus inside until closed, then returns it. Colours and icons are single-choice groups moved
through with arrows and read as "Plum, selected, 3 of 8". Reordering announces "Groceries, 2 of 5, in group Home".

## Open questions for the owner

1. Duplicating a list opens every completed task again, so it works as a template (proposed), or keep them ticked?
2. When a list with dates is duplicated, should the copy offer "Clear dates"? Proposed: yes, one tick box, off by default.
3. Is a built-in set of background pictures enough for the first release, without your own photos?
