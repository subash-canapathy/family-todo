# Evals: app layout

- Issue #118, story 3.1, task 3.1a in the [build plan](../architecture/build-plan.md). Written and judged on 2026-12-29.
- Spec: [navigation.md](../design/navigation.md), [accessibility.md](../design/accessibility.md), [design-system.md](../design/design-system.md).
- Under test: `lib/shell` with the lists from [household.json](mock-data/household.json).
- Persona: **Family**, on a phone, in a small or large window, or with only the keyboard.

## Automated

All in `test/shell/layout_test.dart`, except AL-10. All pass.

| Id | Steps | Pass when |
|---|---|---|
| AL-1 | Open the app at 1100 px and wider, from 720 to 1099 px, and under 720 px; repeat with large text | Three parts side by side with a movable line; details over the right of Tasks; one page at a time. Large text counts as less width |
| AL-2 | Open a task, scroll, type in the note, resize through all three layouts and back; move the line first | The list, task, scroll place, typed text and chosen width are still there. The focus never stays on something hidden or covered |
| AL-3 | Go back from details with the system's Back, Alt+Left (Cmd+[ on macOS) and the button on the page | Phone: details, list, Lists, then the app leaves. Wider: details close, then the app leaves. The keys and the button on the page are only for one page at a time; wider windows have Esc and a close button |
| AL-4 | Open and close a task, open a list on a phone | The focus goes to the task's title, back to the task on closing, and to the heading of a page that opens |
| AL-5 | Use only the keyboard in the lists and tasks | Up and Down move between rows; Tab leaves the row's controls for the next part; Enter opens; Space completes, then the next row has the focus, or the one before if it was the last. The ring goes around the whole row |
| AL-6 | Ctrl+1 (Cmd+1 on macOS), then the button in the header; the keys also while typing in a note | The sidebar hides and comes back |
| AL-7 | F6 and Shift+F6 in each layout | They go round the parts on screen, never to a hidden one |
| AL-8 | Scroll a long list, in a normal and in a very low window | The header stays, unless there is too little room for it |
| AL-9 | Tick a task or format a note on a phone, and with details over Tasks | The message shows where nothing covers it |
| AL-10 | Run the [checks for every screen](screen-checks.md) on a list, details, the Lists page and a hidden sidebar, down to 360 x 480, also at 200% text | No problem (`screens_test.dart`) |

## By eye or by hand

| Id | Steps | Pass when | Status |
|---|---|---|---|
| AL-11 | Put screenshots of the three layouts beside the pictures in [design](../../design/README.md), light and dark | Same arrangement, colours and type; what is missing is only what the app can't do yet | pass, from a test tool's screenshots. The checkbox and star in details are still missing (task 3.2a) |
| AL-12 | The Windows build with NVDA, in CI ([script](../../scripts/st1/windows-screen-reader.ps1)): F6, the arrow keys, Space, Enter, Esc | NVDA says the row, title or part that got the focus | judged by the `nvda` check on the pull request |
| AL-13 | Android 10 or later: the Back button and gesture. macOS: Cmd+1, Cmd+[ and resizing by hand | As AL-1 to AL-6 | not run |

**Out of scope:** adding and saving tasks (3.1b), the other parts of Details (3.2), search, smart views, groups, accounts, and remembering the layout after a restart (6.2a).

## Open questions

The answers are our reading, used for this build. The owner can change them on the pull request.

1. **A close button in details on a computer:** the pictures have none. **Answer:** an X, so that a pointer can close them.
2. **Hiding the sidebar by pointer:** the design names only the shortcut, and a button to bring it back. **Answer:** as the design says.
3. **Details over Tasks, and the keyboard moves into Tasks:** the focus could end up under the details. **Answer:** the details close. If only the window got smaller, they stay open and get the focus.
4. **What opens first:** the design says My Day, which doesn't exist yet. **Answer:** Groceries, until it does.
5. **Smallest window:** the app is checked at 360 x 480, but nothing yet stops a person from making the window smaller.
