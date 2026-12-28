# 0012. Limits, note format and speed targets

- Status: proposed
- Gate: implementation (build plan task 0.2a, issue #75)
- Spec references: PLAN.md Part B sections 1, 2, 4, 5, 7, 9; synchronization acceptance requirements 1, 3, 10, 12

## Context
Section 9 leaves the limits, the format of formatted notes and the speed targets open. The list file format (2.1b), the note editor (3.2b), search (6.1a) and
the speed checks (2.4d, 13.3c) need them. What we know:
- Every change rewrites the whole `list.json`, and each member's app downloads it again (ADR 0002). Size is therefore waiting time and mobile data.
  A usual task takes about 1 KB ([measured on made-up lists](../../spikes/75-list-size/README.md)).
- Google recommends its simple upload up to 5 MB [1]; Microsoft recommends resumable transfer above 10 MiB [2]. Google Drive shares a file with up to
  600 addresses [3]. People report that a personal OneDrive reaches 10 people per invitation [4] (a forum answer, not documentation).
- To Do allows 255 characters in a task [5] (a forum answer). We found no published limit for its notes, steps, tasks or lists.
- To Do's notes reach us as plain text or HTML [6].

## Part 1: limits

### Options considered
1. **No limits.** A list grows until syncing gets slow or fails, with no explanation.
2. **Limits that every app enforces on what it reads.** Two people adding offline could then lose work, and a limit raised later would make older apps cut data.
3. **Limits on typing and adding only.** What is already there is always kept. **Chosen.**

### Decision

| What | Most |
|------|------|
| Task title, step | 255 characters each |
| Note | 10,000 characters, about four printed pages |
| List name, group name | 100 characters |
| Category name | 50 characters |
| Link address | 2,000 characters |
| Steps in a task | 100 |
| Tasks in a list | 5,000, completed ones included, recently deleted ones not; or a list file of 10 MB if that comes first |
| Categories in a list | 50. A task can have any of them |
| People on a shared list | 20, with the owner and open invitations |
| Lists in an account | 200, own and joined, recently deleted ones not |
| Groups in an account | 50 |
| Lines pasted as separate tasks | 200 at once |

A character is a Unicode code point, so Dart and Kotlin count the same. Some emoji count as several. A note's formatting doesn't count, but a note
whose stored form passes 100 KB is also full. A repeating task's completed occurrences count as completed tasks.

**How a limit behaves**
- **It stops typing and adding, never reading or joining.** If two people together go over a limit, everything is kept, on every device. The app then refuses
  further additions until there is room. Shortening, completing, reopening, restoring, undoing and deleting always work, and so does the next date of a
  repeating task.
- **Nothing is cut silently.** Typing stops at the limit. Pasted text that doesn't fit is refused whole, with both numbers: "That text has 312 characters.
  A title can have 255." In the add bar the message offers to put the text in the note instead.
- A counter appears for the last tenth of the space, and screen readers announce it once when it appears and once at the limit.
- **A list nearly full** (4,500 tasks or 9 MB) shows one notice that suggests deleting old completed tasks and opens Completed. The app never deletes them itself (ADR 0008).
  A move or copy into a list without room is refused before it starts.
- **Import from To Do and from a backup** keeps text that is longer than a limit, up to 100,000 characters in a note. Such text can be shortened but not lengthened. A list of more
  than 5,000 tasks is split into "Name" and "Name (2)", open tasks first. The report names whatever was split or, beyond 100,000 characters, cut. Lists that
  would go past 200 can't be ticked.
- **People added on the provider's website** beyond 20 have access, because the provider decides that (Amendment 2). They get an inbox and can work; the app only stops inviting.

## Part 2: how notes are stored

### Options considered

| | Good | Bad |
|---|---|---|
| HTML | To Do can send it | Many ways to write the same note; must be cleaned on every read; hard to compare |
| Markdown | Readable in the raw file | No underline, which the spec asks for; ordinary `*` and `_` need escaping |
| Our own JSON | Exactly what we need | A converter to write and test for every editor |
| **Quill Delta, a small part of it** | Documented JSON [7][8]; the format of the Flutter editor we try first [9], of the main alternative, super_editor [10], and of a web editor if we switch stack | Has to be limited and tidied before saving |

**Chosen: a small part of Quill Delta.**

### Decision
A note is one value: text and formatting together, saved as a JSON array. The latest change wins as a whole (Amendment 5c).

```json
[{"insert": "Bring "}, {"insert": "both", "attributes": {"bold": true}}, {"insert": " forms\n"},
 {"insert": "School office"}, {"insert": "\n", "attributes": {"list": "ordered"}}]
```

- **Allowed:** text with `bold`, `italic`, `underline` (only `true`) and `link`; line ends with `list: "ordered"`. Nothing else: no pictures, colours, sizes,
  headings or nested lists.
- **One way to write each note.** Before saving, neighbouring pieces with the same formatting are joined, attributes are in alphabetical order, line ends are `\n`, other
  control characters except tab are removed, and the note ends with one `\n`. An empty note is stored as no note. If the result equals the saved note, nothing is sent.
- **Links** may be `http`, `https`, `mailto` or `tel`. Any other kind is shown as plain text and never opened, also when it comes from someone else's file. An address typed as
  plain text can be clicked, but isn't stored as a link. The real address is shown before opening when the text differs from it.
- **Formatting this version doesn't know** (from a newer app) makes the note read-only, shown as its text with "Update the app to edit this note". The
  rest of the task still works, and moves and copies carry the note unchanged. Version rules as a whole are in ADR 0011.
- **The editor's own format never reaches the file.** One small converter sits between them, so the editor chosen in 1.2 can be replaced.
- **While typing**, the text is saved on the device at once. It becomes one change for the drive when the user leaves the note, stops typing for 30 seconds or
  leaves the app; until then the status says it is waiting. `recentOps` in `list.json` records only that a note changed, not its text. Otherwise a long note
  being edited would be stored many times over.

**As plain text**

| Use | Result |
|-----|--------|
| Send a copy as text, copy to another app, export as text | Text without bold, italic and underline. Numbered lines get "1. ", "2. ", starting again after any other line. A link whose text differs from its address becomes `text (address)`. The last line end is dropped |
| Search and hashtags | The text as typed, also across a change of formatting, plus link addresses. No list numbers |
| Print and PDF | Formatting is kept |

**From HTML** (import, paste): bold, italic, underline, numbered lists and links are kept. Bullets become lines that start with "• ". Everything else becomes its text; pictures, scripts and
styles are dropped, and the import report counts pictures. **From plain text:** each line becomes a line, and nothing is guessed.

## Part 3: speed and size targets

### Options considered
1. **Only "it should feel fast".** Can't be tested.
2. **Numbers at one size.** Hides that big lists are slower.
3. **Numbers at three sizes, checked by tests and again on real devices.** **Chosen.**

### Decision

| Size | Lists | Tasks in all | Biggest list | Shared lists |
|------|-------|--------------|--------------|--------------|
| **Usual** | 20 | 1,000 | 200 | 5, with 4 people |
| **Large** | 50 | 10,000 | 2,000 | 10, with 5 people |
| **Full** | 200 | 20,000 | 5,000 | 20, one with 20 people |

There is no limit on tasks in all; 20,000 is the most we test. Lists come from a fixed seed, with tasks as in the spike above.

**What the user feels.** 19 of 20 tries must meet the number.

| | Usual | Large | Full |
|---|---|---|---|
| Tick, star or add a task: shown and safe on the device | 0.1 s | 0.1 s | 0.3 s |
| Open a list | 0.3 s | 0.3 s | 1 s |
| Search, from the last key to the first results | 0.1 s | 0.2 s | 0.5 s |
| Start the app until the cached list can be used, computer / phone | 2 s / 3 s | 2 s / 3 s | 4 s / 5 s |
| Scrolling: frames later than 1/60 s | under 1% | under 1% | under 5% |

**Syncing**, with 10 Mbit/s each way and 0.3 s per request.

| | Usual | Large | Full |
|---|---|---|---|
| One change until "All changes saved", in the biggest list | 4 s | 12 s | 45 s |
| The same change on another device with that list open | 40 s | 50 s | 90 s |
| Full sync at start, nothing new | 5 s | 10 s | 30 s |
| First download of everything. Each list can be used as it arrives | 10 s | 45 s | 120 s |

**Size**

| | Most |
|---|---|
| `list.json` with 2,000 usual tasks and 2,000 recent changes | 2.5 MB |
| Memory, large size: window open / hidden in the tray or menu bar | 500 MB / 250 MB |
| Data in an hour with one list open, large size, nothing changing | 2 MB |
| Download: Android APK / Windows zip / Mac app | 80 MB / 100 MB / 120 MB |

Under 0.1 s feels immediate, and up to 1 s doesn't break someone's train of thought [11]. Android calls a cold start of 5 s excessive [12]. The rest are our own
targets, not measurements. If a phase misses one, it is fixed or the owner changes the number here; a test is never loosened quietly.

**How they are checked**
- On pull requests, engine tests on the mock drive measure the merge, search and sync rows at the usual and large sizes. CI computers vary, so a pull request fails only at twice the
  number. Syncing is measured with the mock drive's simulated delays.
- In 13.3c, all rows at all sizes on release builds, on the oldest phone and computer the family uses (0.4a), at the number itself. The sync rows also on real drives, at the
  usual size and without the mock's fixed speeds; the result is written down.
- Merging and reading files never happen on the thread that draws the screen.

## Consequences and tests that prove it
- A busy shopping list can fill up: at ten ticked tasks a day it takes about 16 months. Raising the 5,000 later needs a list split over several files, which would be its own ADR.
- Someone with more than 200 lists, or a longer note, meets a limit To Do may not have. Import keeps the text either way.
- `GoogleDriveStore` uses Google's resumable upload for files over 5 MB (12.5b).
- Limit tests: each limit at one below, at, and one above, by typing and by pasting, with emoji and right-to-left text; two devices offline that together pass a limit, where both keep everything and agree;
  a full list where completing, undoing, restoring and a repeating task still work; an import with a long title, a 50,000-character note and 6,000 tasks.
- Note tests: a note saved, opened and saved again is byte for byte the same; random notes through the editor and back; each row of the plain-text table; HTML samples with nested lists, scripts and
  a `javascript:` link; an unknown attribute, which survives while the rest of the task is edited.
- Speed tests: the tables above.
- If the editor chosen in 1.2 can't meet the note tests, only the converter changes, not the format.

## Sources (read December 2026)
- [1] https://developers.google.com/workspace/drive/api/guides/manage-uploads
- [2] https://learn.microsoft.com/en-us/graph/api/driveitem-createuploadsession
- [3] https://support.google.com/drive/answer/2494822
- [4] https://techcommunity.microsoft.com/discussions/microsoft-365/ms-365-personal---cant-share-folder-with-more-than-10-external-users/4290733
- [5] https://learn.microsoft.com/en-us/answers/a/1670895
- [6] https://learn.microsoft.com/en-us/graph/api/resources/itembody
- [7] https://quilljs.com/docs/delta/
- [8] https://quilljs.com/docs/guides/designing-the-delta-format
- [9] https://pub.dev/documentation/flutter_quill/latest/
- [10] https://pub.dev/documentation/super_editor_quill/latest (its page says this code has moved into super_editor)
- [11] https://www.nngroup.com/articles/response-times-3-important-limits/
- [12] https://developer.android.com/google/play/vitals/launch-time
