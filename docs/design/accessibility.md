# Accessibility

- Gate: design, issue #54. Status: **approved** by the owner, 2026-12-28.
- Spec: PLAN.md Part B section 4; Amendment 8.
- Gathers the target, the rules for every screen and the test matrix. Keys are in [navigation.md](navigation.md#keyboard), contrast in [design-system.md](design-system.md#contrast), and
  each doc has its own screen-reader notes.
- [Mock-ups](../../design/README.md#accessibility): "Text at 200%, phone", "Design system".

## Target

**WCAG 2.2 level AA**, applied to a native app the way W3C's guidance for software (WCAG2ICT) describes. This is a target we test against, not a certificate.
Everything can be done with a keyboard alone on Windows and macOS, and with a screen reader on all three systems. A failure of either blocks the release.

**Accepted limits for version 1.0** (owner, 2026-12-28, PLAN.md Amendment 12). Flutter itself causes both, so they don't block the release:
- On Windows, a screen reader is silent when moving through typed text by letter, word or line, and reads the whole text again after each typed letter.
- On Windows, and by Flutter's source on macOS, headings are not announced as headings. Regions are, by name, so F6 and Tab are the way around.

## Rules for every screen

| Rule | How our design meets it |
|------|-------------------------|
| Nothing by colour alone | Overdue, offline, shared, selected and list names also have words, a shape or an icon |
| Contrast | 4.5:1 for text, 3:1 for icons, borders and focus, light and dark |
| Every drag has another way | Move up, Move down, Move to and Move to group in the menus, also by touch; Alt+Up and Down |
| Every swipe and hover has another way | The task's menu holds the same actions; nothing appears only on hover |
| Target size | 48 px on Android, 44 px for icon buttons on desktop, never below WCAG's 24 px |
| Text up to 200% | Wraps; only list names in the sidebar may end in an ellipsis, with the full name spoken and in the header; fewer panes when space runs out; no sideways scrolling |
| No time limits | Undo messages wait while focused, pointed at, or when a screen reader is on; Ctrl+Z works after they are gone |
| Focus always visible, never covered | 3 px ring; the add bar and notices don't lie over the focused row |
| Motion | 150 ms at most, none with reduced motion; nothing blinks |
| Sound is never the only sign | Completing also changes the row; a reminder is also a notification |
| Errors | In words, beside the field, with what to do; focus goes to the first one |
| Same names everywhere | A button's spoken name begins with its visible text, so voice control works |
| Signing in | In the provider's own pages in the system browser, so password managers and passkeys work |
| No trap | Esc or Back leaves every window; focus returns to where it came from |

## Reading order and announcements

- Lists, then Tasks, then Details. Each is a named region with a heading.
- Moving focus is for things the user started. Things that happen by themselves (sync, a family member's change) are announced politely and never move focus; the exception is a
  view that closes because access ended.
- At most one announcement per action. Several changes from others arrive as one: "3 changes in Groceries".

## What Flutter may not give us

These need checking in the first implementation increment (ST1, Amendment 8). ST1 includes one pass by hand with each screen reader, because a
failure of either of the first two means the stack fallback in ADR 0001, and that must be known early. *Result: rows, regions and formatting are announced with NVDA, headings are not; the owner kept Flutter ([ST1 results](../evals/st1-test-app.md#results-2026-12-28)).*

| Doubt | Plan if it is so |
|-------|------------------|
| The note editor's formatting is not announced | Another editor package; if none works, the fallback stack |
| Rows, headings and regions aren't exposed to Narrator, NVDA or VoiceOver on desktop | None within Flutter; fallback stack |
| Announcements work differently on each system, and Android discourages them | Live regions on Android; announcements elsewhere only where they work; every message is also on screen |
| Custom actions don't reach desktop screen readers | Not relied on: every action is a real button or menu item |
| Windows contrast themes, or reduced motion, aren't reported on desktop | A small native check; Settings has Reduce motion. *Found: Flutter's Windows source reports that a contrast theme is on, but not its colours, so the app has to ask Windows for those (#104).* |
| The macOS text size isn't reported | Text size in Settings |

## Test matrix

| System | Screen reader | Input | Also |
|--------|---------------|-------|------|
| Windows 11 | NVDA, Narrator | Keyboard, voice access | Contrast theme, 200% display scale, 200% text |
| macOS 26 and current | VoiceOver | Keyboard, with and without full keyboard access; Voice Control | Increase contrast, reduce motion, 200% in Settings |
| Android 10 and current | TalkBack | Hardware keyboard, Switch Access | Largest font and display size, reduce motion |

The oldest supported systems are Windows 11, macOS 26 and Android 10 (owner, 2026-12-28; ADR 0001).

- **In CI, on every change:** each screen has names and roles for all controls, targets are large enough, contrast holds in both themes, and nothing overflows at 200% text and at 360 px width.
  A new screen gets all of this from one `checkScreen` call in `test/design/screens_test.dart`, one for each state worth checking (a dialog, an empty list). Its words go in `lib/texts.dart`.
- **By hand, before the first release and after big changes:** the twelve tasks below, on each row of the matrix (Amendment 8b). No daily screen-reader user is available to test (owner, 2026-12-28), so the owner or a helper follows written steps, and the results say so.

1. Sign in and finish setup. 2. Add a task with a date in plain words. 3. Complete it and undo. 4. Add and tick a step. 5. Set a reminder and answer it when it goes off. 6. Reorder two tasks.
7. Move a task to another list. 8. Share a list, and join one. 9. Search for a word in a note. 10. Work offline, and tell when everything is saved.
11. Import two lists from To Do and find a task that lost something. 12. Copy unsaved changes after access to a list is removed.

**Pass:** each is finished without sight (screen-reader rows) or without a pointer (keyboard rows), and without help.

## Open questions for the owner

1. Is WCAG 2.2 AA the right target (proposed)?
2. Do you know someone who uses a screen reader every day and could try the app before the first release? (Answered on 2026-12-28: no.)
3. Which is the oldest Windows, macOS and Android version your family uses? (Answered on 2026-12-28: Windows 11, macOS 26, Android 10.)
