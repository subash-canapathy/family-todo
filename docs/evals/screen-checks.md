# Evals: checks for every screen

- Issue #103, story 1.3, task 1.3b in the [build plan](../architecture/build-plan.md). Written and judged on 2026-12-29.
- Spec: [accessibility.md](../design/accessibility.md) ("Rules for every screen", "Test matrix"); [design-system.md](../design/design-system.md); [ADR 0010](../decisions/0010-language-and-formats.md).
- Under test: `checkScreen` in `test/design/screen_checks.dart`, and the app's screens in `test/design/screens_test.dart`.
- Persona: **Family**, someone who uses large text, only the keyboard, or a screen reader; and whoever builds the next screen.

| Id | Steps | Pass when | Checked by | Status |
|---|---|---|---|---|
| SC-1 | Give the checks a small screen with one mistake: no heading; a control without a name, without a role or too small; an icon button without a tooltip; pale, see-through or faded text; dark text on something dark; text on a gradient; a pale icon; another font or icon set; text cut off, also only by the height of the window; text that ignores the text size or shrinks to fit; a part that scrolls sideways | Each is reported, in words that name the control, and nothing else is; the same screen without mistakes reports nothing | `screen_checks_test.dart` | pass |
| SC-2 | The same by keyboard: a control Tab skips; one only a pointer can use; one that screen readers miss; one far down a long list; a focus without a ring, or covered | As SC-1 | `screen_checks_test.dart` | pass |
| SC-3 | Check the test app, a list with only a few details, the page with every control, and a dialog, as a phone, the smallest window (360 x 480), half a screen, a full window and a tablet, at 100% and 200% text, light and dark | No problem, with the sizes of Android on the phone and tablet (48 px) and of desktop elsewhere (44 px, sidebar rows 40 px high) | `screens_test.dart` | pass |
| SC-4 | On a page longer than the window, press Tab on the last control, and Shift+Tab on the first | The page scrolls to the control that gets the focus | `screens_test.dart`; `app_look_test.dart` in the app itself | pass; failed before this task |
| SC-5 | Write a word in a screen's own code | A test names the file, the line and the word | `texts_test.dart` | pass |
| SC-6 | Open the app before and after | Same words, except "1 open task" in place of "1 open tasks" for a screen reader | The older tests of the wording, unchanged | pass |

**What the checks can't tell:** whether a name makes sense, whether the reading order is right, contrast of borders and coloured squares (DS-2 checks those colours), hover, and anything a real screen reader does. Text on a
picture or a colour gradient is reported, because it needs its own check. A control that works by pointer and is hidden from both screen readers and keyboard isn't found. Since task 3.1a the keyboard check also uses the up and down arrows, for rows that take one Tab stop together.

**Out of scope:** Windows contrast themes (#104), and the system checks page, which is only for testing the free builds and goes away.

**Left out of the word check:** the page with every control, the code that reads the sample data, prints and stores notes (their words are moved, what is left are field names), icon names and the system checks page (`lib/probe`), all listed at the top of `texts_test.dart`.
