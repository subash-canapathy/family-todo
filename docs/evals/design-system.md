# Evals: design system

- Issue #94, story 1.3, task 1.3a in the [build plan](../architecture/build-plan.md). Written on 2026-12-28, before the build; nothing has been run yet.
- Spec: PLAN.md Part B sections 1, 2, 4; [design-system.md](../design/design-system.md) (its values are the source of truth); [accessibility.md](../design/accessibility.md);
  [navigation.md](../design/navigation.md#layout-by-window-width).
- Under test: the app's current screen (`lib/st1`) with the lists from [household.json](mock-data/household.json), and the page inside the app that shows every control ("the controls page").
- Persona: **Family**, someone moving from To Do, on macOS, Windows or Android; some use large text or only the keyboard.
- Where a picture and a doc differ, the doc wins ([design/README.md](../../design/README.md)).
- An eval passes only if everything under "Pass when" is true. Anything not run is "not run", never "pass".

## Automated

| Id | Steps | Pass when | Checked by |
|---|---|---|---|
| DS-1 | Compare every colour token and the eight list colours with the doc, light and dark | All values are the same; none is missing | Unit test, values typed from the doc |
| DS-2 | Compute the contrast of each pair in the doc's Contrast table, both themes, with all eight list colours | 4.5:1 or more for text, 3:1 for icons, control borders and focus rings | Unit test |
| DS-3 | Start in light, switch the system setting to dark with the app open, and back | The colours follow each time; the open list, open task and typed text stay | Widget test |
| DS-4 | Read the text styles in use; look for the font files and licence in the app; show a character the font lacks | Atkinson Hyperlegible Next in the documented sizes and weights, with the phone sizes (title 30, tasks 17); font and licence are bundled; no other font is named except as fallback | Widget and unit test; the fallback's look is in DS-13 |
| DS-5 | Read the icons in use; tick a task's star on and off | All are Lucide, from a file in the app, 20 px (14 px in the detail line); only the star of an important task is filled; icon-only buttons have a tooltip and a name | Widget test |
| DS-6 | Open the controls page and use each control by pointer and by keys | Each control named in the issue is there with its states, including all eight task row states; each works both ways; Esc closes menu and dialog and focus returns; Enter never triggers a destructive button by default | Widget test |
| DS-7 | Move the keyboard focus over each kind of control, light and dark | The ring is 3 px and inside the edge: `primary`; white on a coloured header; `onPrimary` on filled buttons and checked boxes | Widget test |
| DS-8 | Measure targets with the platform set to Android, macOS and Windows | Android: every target at least 48 x 48. Desktop: icon buttons at least 44 x 44, sidebar rows at least 40 high. Task rows at least 56 high | Widget test |
| DS-9 | Open the app's screen at 1280 x 800, change list, complete a task | Sidebar 268 px and details 348 px wide. Each list shows its colour and its number of open tasks, which drops by one. The header has the open list's colour. Tasks are in a card, and the completed one moves to the card under Completed | Widget test |
| DS-10 | Run the `test/st1` checks; repeat the size checks on the controls page, in both themes | Regions, row wording, visible focus and F6 still hold. At 200% text, at 360 px and at both together, nothing overflows or scrolls sideways, and task titles are not cut off | Widget test |

## By eye or by hand

Keep the screenshots, with the system, its version and the date, as evidence on the pull request. The sample data differs from the pictures, so compare the look, not the words.

| Id | Where | Steps | Pass when | Status |
|---|---|---|---|---|
| DS-11 | Screenshots at 1280 x 800, light and dark | Put the app's screen beside [light/main.png](../../design/light/main.png) and [dark/main.png](../../design/dark/main.png) | Same colours, type, spacing, corners and order of parts; what is missing is only what the app can't do yet. Search, smart views, sharing and adding tasks are absent, not greyed out; everything shown does something | not run |
| DS-12 | Screenshots, light and dark | Put the controls page beside [light/system.png](../../design/light/system.png) and [dark/system.png](../../design/dark/system.png) | Each control and state matches. Icon lines are evenly thin (1.75 px). Hover, disabled, menu, dialog, field and notice aren't in these pictures: judge them by the doc | not run |
| DS-13 | macOS 26, by the owner | Start the app offline; go through both screens; switch the system between light and dark; use Tab and F6; show a name with an emoji or Chinese letters | Font and icons are there without a network; the switch needs no restart; the focus is always easy to find; no empty squares in place of letters; the owner accepts the look | not run |
| DS-14 | Windows 11 and Android 10 or later, builds from CI | As DS-13; also set the system's text to its largest | As DS-13; text grows with the setting, up to 200%, and stays readable | not run |

**Out of scope:** the three-layout shell with back and focus rules (3.1a), so widths under 1100 px are judged only by DS-10; reusable checks and Windows contrast themes (1.3b); Settings with its theme and
text-size choices, so large text isn't judged on macOS; saving, sync and sharing, since the app has only sample data.

## Open questions

1. **Sidebar rows on Android:** design-system.md and the issue say 40 px, accessibility.md says 48 px for every target there. DS-8 assumes 48 on Android and 40 on desktop.
2. **Long list names in the sidebar:** design-system.md says they wrap, accessibility.md that they may end in an ellipsis. DS-10 accepts either, if the full name is spoken and in the header.
3. **Sidebar weight:** the doc says 600; the pictures use 600 only for the selected list and regular for the rest. DS-4 follows the doc.
4. **Text button:** the issue calls it that; the picture's "Cancel" has a `controlEdge` outline, and the doc doesn't describe it. DS-12 follows the picture.
5. **"Waiting to sync":** the doc has the detail line in `textQuiet`; the picture shows this one in `text`. DS-12 follows the doc.
6. **Lists with an emoji** (Groceries, House): lists.md says the emoji replaces the colour square; the issue says lists show their colour, and the picture shows a square for Groceries. DS-9 accepts either until the owner says.
