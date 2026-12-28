# 0006. What duplicating, copying and moving keep

- Status: proposed
- Gate: design
- Spec references: PLAN.md Part B sections 1, 2, 5, 9; synchronization acceptance requirement 8; Amendments 2, 5e, 6c

## Context
Section 2 asks which fields list duplication preserves and that it never retains sharing. Section 5 says moving an
assigned task between lists removes the assignment. Section 9 leaves the field list open.

## Options considered
For a duplicated list, whether completed tasks come back open:
1. Keep them completed: an exact copy, but a reused packing list then has to be unticked by hand.
2. Open everything: fits the purpose the spec gives, reusable templates. **Proposed.**
3. Ask every time: one more question in a simple action.

## Decision (proposed)

| Field | Duplicate list | Copy task | Move task |
|-------|----------------|-----------|-----------|
| Title, note, steps, importance, category (if categories are kept) | Kept | Kept | Kept |
| Completed tasks and ticked steps | Reopened | Reopened | Kept as they are |
| Due date, repeat | Kept, as a new series | Kept, as a new series | Kept, same series |
| Reminder | Not copied | Not copied | Follows the task, for people who can open the new list |
| My Day | Not copied | Not copied | Follows the task, same condition |
| Assignee | Not copied | Not copied | Removed |
| List name, colour, icon, background | Kept; name gets "copy" | n/a | n/a |
| Members and sharing | Never copied | n/a | The new list's |
| Completion and change history | Not copied | Not copied | Stays with the old list |

- **New list from this task:** the list takes the task's title; steps become tasks and keep only their title and ticked state. The
  original task stays unchanged. **Make a step a task:** a new task with the step's title in the same list; the step is removed.
- A moved repeating task takes its rule and latest completion with it, so the next date is right. A completion made in
  the old list while the move was under way is passed on to the new one.
- A duplicate is a private list in the current user's own drive, also when a member duplicates someone else's list.
- Moving out of a shared list takes the task away from its members, so the app asks first and says who loses it. Moving into a
  shared list says who will see it, once per list.
- A move is a copy, then a removal once the copy is saved (sync-design.md). If it stops half way the user sees the task in both
  lists, marked "Move not finished", never in neither.

## Consequences and tests that prove it
- Dates in a duplicated list can be in the past; the app does not shift them.
- Attachments are not covered (Amendment 5e); the ADR that brings them in extends this table.
- Tests: a table test per field and column; duplicating a shared list yields no permissions and no member data;
  a move interrupted at each step, and retried, never loses the task.
