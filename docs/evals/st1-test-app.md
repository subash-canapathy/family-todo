# Evals: ST1 test app

- Issue #79, story 1.2, tasks 1.2a, 1.2b and 1.2c in the [build plan](../architecture/build-plan.md). Written on 2026-12-28; results so far are at the end.
- Spec: PLAN.md Part B sections 1, 2, 4; Amendment 8; [ADR 0001](../decisions/0001-cross-platform-stack.md); [ADR 0012](../decisions/0012-limits-note-format-and-speed.md) part 2 (notes);
  [accessibility.md](../design/accessibility.md); [navigation.md](../design/navigation.md#screen-readers); [lists.md](../design/lists.md) (Print).
- Under test: a temporary one-screen app with the Groceries list from [household.json](mock-data/household.json). "Birthday cake for Priya's mum" has steps and a note. The sample notes are plain text, so the tester or test adds the formatting.
- Persona: **Family**, someone moving from To Do who can't see the screen or can't use a mouse.
- An eval passes only if everything under "Pass when" is true. Anything not run is "not run", never "pass".

## Proved in CI

Widget and PDF tests show what the app offers to the system. They can't show what a screen reader says, so they never settle stop point 1 alone.

| Id | Steps | Pass when | Checked by |
|---|---|---|---|
| ST1-1 | Read the semantics tree | Three named regions, in this order: "Lists", "Groceries", "Task details". The list name is a heading; Lists and Task details have one each | Widget test |
| ST1-2 | Read one task row, then tick and star it | The title is one item that includes not completed, important, due date, steps done and "has a note". Checkbox and star are separate, named controls; their state changes when used | Widget test |
| ST1-3 | Using keys only, go from the first list to the note, the toolbar and Print, then back | Tab, Shift+Tab, F6 and Shift+F6 reach every part; focus is always visible; the note is not a trap | Widget test |
| ST1-4 | Select text; apply bold, italic, underline and a numbered list, by toolbar and then by keyboard; remove each | Both ways give the same note. Each toolbar button has a name and an on/off state that follows the cursor | Widget test, Ctrl and Cmd |
| ST1-5 | Convert a note to ADR 0012's format, back to the editor, and again | The second result is byte for byte the first. Only the allowed attributes, in alphabetical order; pieces joined; one final line end; an empty note gives no note | Unit test, also with random notes |
| ST1-6 | Give the converter colours, headings, bullets, a picture, a `javascript:` link, and a typed web address | Unsupported formatting is dropped and the text kept; the bad link is dropped; the typed address is plain text | Unit test |
| ST1-7 | Make the PDF of Groceries | It has the list name, the tasks, steps and note; bold, italic, underline and numbers are kept; boxes are empty; black on white | PDF test, plus a look at the rendered page |
| ST1-8 | Make the PDF of a list with 100 tasks, a two-page note, "crèche" and an emoji | Several pages, nothing cut off or lost, no empty squares in place of letters, no crash | PDF test, plus a look at the rendered pages |
| ST1-9 | Show the screen at 200% text and at 360 px width | Nothing overflows; every control has a name and is large enough | Widget test |

## Proved only by hand

The owner or a helper follows these with the screen off or covered, on a build from CI. Write down the exact words heard, the system and screen-reader versions, and the date.
A row passes only if it passes on every system it names; note each result separately.

| Id | Where | Steps | Pass when | If it fails | Status |
|---|---|---|---|---|---|
| ST1-10 | Windows 11: NVDA, then Narrator. macOS 26: VoiceOver. Android 10 or later: TalkBack | Move by region or landmark, then by heading | All three regions are found and named; the list name is called a heading | Switch stack | not run |
| ST1-11 | Same four | Read a row; tick and star it | The title is heard as in ST1-2; checkbox and star are heard with name, role and state; the new state is heard | Switch stack | not run |
| ST1-12 | Same four; on Android with a hardware keyboard | Turn each of the four formats on and off with keys only, then type | Each change is heard with the format's name and on or off; typed text is heard | Other editor | not run |
| ST1-13 | Same four | Read a finished note line by line; land on each toolbar button | All the text is heard; each button is heard with its name and state | Other editor | not run |
| ST1-14 | Windows 11, macOS 26, keyboard only | Press Print, print one page on paper or a virtual printer, then press it again and cancel | The system print window opens and works by keyboard; the page matches ST1-7; after cancelling, focus is back on the button | Other printing package | not run |
| ST1-15 | Windows 11, macOS 26 | Save as PDF; open the file in another app (Edge or Adobe Reader; Preview) | It opens without a warning, looks like ST1-7, and its text can be selected and searched | Other printing package | not run |
| ST1-16 | Android 10 or later | Press Print; save as PDF through the system's print service; open it | Same as ST1-14 and ST1-15 | Not a failure: Android leaves printing out, and "Send a copy as text" is the way | not run |

**Stop point 1.** Go on when ST1-10 to ST1-15 pass. "Other editor" and "other printing package" mean one other package, two weeks at most, then the rows run again. "Switch stack" means ADR 0001's fallback, with no fix tried inside Flutter,
so first repeat the failed step on a second computer or after a restart, and rule out a mistake in our own code. The results go into ADR 0001 and the owner decides.

**Out of scope:** the probe (1.2d), a separate pull request; print options and preview; the final look; saving, sync, sharing and time zones, since the test app stores nothing.

## Results, 2026-12-28

**ST1-1 to ST1-9** pass in CI on Linux, except that no test measures the printed colours and boxes; those were looked at in the rendered pages.

**NVDA 2026.3.3 on Windows Server 2025**, run by [`windows-screen-reader.ps1`](../../scripts/st1/windows-screen-reader.ps1) in CI, which writes down each word NVDA says. It stands in for part of the hand pass on Windows 11, not for all of it.

| Id | Heard | Result |
|---|---|---|
| ST1-10 | "Lists, grouping", "Groceries, grouping", "Task details, grouping" when the focus enters. Headings are also "grouping", never "heading" | Regions yes, **headings no** |
| ST1-11 | "Oat milk, not completed, button"; "Completed: Oat milk, check box, not checked", then "checked"; the star likewise | Passes |
| ST1-12 | With keys only: "Bold on", "Italic on", "Underline on", "Numbered list on" and "off", each followed by "alert" | Passes, but after each typed letter NVDA reads the whole note again |
| ST1-13 | The whole note on entering it, and each button with its state. **Silence** when moving by letter, word or line, and when selecting | **Fails** |
| ST1-14 | "Print Setup, dialog"; after Esc "Print or save as PDF, button" and "Printing cancelled" | The window opens and closes; nothing was printed |

**Why.** Flutter's own text field, on the same screen, is just as silent and repeats itself in the same way, so another note editor can't help. Flutter 3.50.4 gives Windows only the old
accessibility interface (MSAA), which has no text cursor; the newer one (UI Automation) is in its source but switched off
([flutter_window.cc](https://github.com/flutter/flutter/blob/3.50.4/engine/src/flutter/shell/platform/windows/flutter_window.cc)). Windows and macOS both turn a heading into a plain group
([accessibility_bridge.cc](https://github.com/flutter/flutter/blob/3.50.4/engine/src/flutter/shell/platform/common/accessibility_bridge.cc), unchanged on the main branch on this day). Android does get headings.

**Decision (owner, 2026-12-28):** keep Flutter and accept both limits (PLAN.md Amendment 12). A failure of ST1-10 for headings, or of ST1-13 for moving through text, no longer means another editor or stack.

**By hand on a Mac (owner, 2026-12-29, release build of `main` on the owner's own Mac):**

- **Printing (ST1-14, ST1-15):** "printing worked". Whether that was paper or a saved PDF wasn't noted, so neither row counts as a full pass yet.
- **VoiceOver (ST1-10 to ST1-12):** "voice over worked". The words heard weren't written down.
- **Reading a note by arrow keys with VoiceOver (part of ST1-13):** not tried.

**Not run:** Narrator, TalkBack, a Windows 11 PC, and Android's print service. The owner has no Windows computer at the moment and will test there later.

**For the hand pass:** the note's text leaves out list numbers, so "1. Candles" is heard as "Candles". (The field "Plain text" that stood under the note, to compare with, went away with task 3.1a.)
For story 3.2: when a typed web address is edited in the middle, flutter_quill keeps a link to the old address.

## Open questions

1. Does "announced" include hearing that existing text is bold while reading it? ST1-13 doesn't require it; screen readers often leave that off by default. Note what is heard.
2. Does an Android-only failure of ST1-10 to ST1-13 also mean another editor or a stack switch? The build plan says "each screen reader", so these evals assume yes; accessibility.md names only the desktop ones for rows, headings and regions.
3. If the second editor or printing package also fails, what then? accessibility.md says fallback stack for the editor; nothing says it for printing.
4. No design doc sets the keys for formatting. The test app uses Ctrl/Cmd+B, I and U, and Ctrl/Cmd+Shift+O for the numbered list, flutter_quill's own key.
5. Are completed tasks printed? lists.md only says "empty boxes". ST1-7 judges open tasks only.
6. Must a saved PDF be readable by a screen reader (tagged)? No spec says so, so it isn't judged.
