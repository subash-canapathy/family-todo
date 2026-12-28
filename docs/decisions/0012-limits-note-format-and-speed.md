# 0012. Limits, note format and speed targets

- Status: accepted (owner, 2026-12-28), with the clean-up button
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
| Tasks in a list | 5,000, or 10 MB of list content if that comes first. Completed tasks count; deleted tasks and the record of recent changes don't, so deleting always makes room at once |
| Categories in a list | 50. A task can have any of them |
| People on a shared list | 20, with the owner and open invitations. Provisional for OneDrive until spike SY4 has tried it |
| Lists in an account | 200, own and joined, recently deleted ones not |
| Groups in an account | 50 |
| Lines pasted as separate tasks | 200 at once |

A character is a Unicode code point (`runes` in Dart, `codePointCount` in Kotlin). Some emoji count as several. A note's formatting doesn't count, but when
its stored form reaches 100 KB, more formatting is refused with "This note has too much formatting to add more"; a note without formatting never gets there. A repeating task's completed occurrences count as completed tasks.

**How a limit behaves**
- **It stops typing and adding, never reading or joining.** If two people together go over a limit, everything is kept, on every device. The app then refuses
  new tasks and steps and longer notes until there is room. Shortening, completing, reopening, restoring, undoing and deleting always work, and so does the next date of a
  repeating task.
- **Nothing is cut silently.** Typing stops at the limit. Pasted text that doesn't fit is refused whole, with both numbers: "That text has 312 characters.
  A title can have 255." In the add bar the message offers
  to keep its first 255 characters as the title and put the full text in the note. When several lines are pasted as tasks and there are too many, one is too long or the list has
  no room for all, none is added, the message says why, and the text stays in the add bar.
- A counter appears for the last tenth of the space, and screen readers announce it once when it appears and once at the limit.
- **Names the app makes itself** ("New list from this task", "... copy") may be longer than the limit, like imported ones.
- **A list nearly full** (4,500 tasks or 9 MB) shows one notice that offers the clean-up below. The app never deletes completed tasks by itself (ADR 0008).
  A move or copy into a list without room is refused before it starts.
- **Clean-up button (owner, 2026-12-28):** "Delete completed tasks older than 6 months", in the list's menu and in the notice. It first says how many tasks go, and on a shared list that
  they go for everyone. One Undo brings them all back, and they can be restored for 30 days like any deleted task. For a repeating task only its old completed occurrences go;
  the open one, its next dates and the latest completion stay. Anyone who can edit the list can use it.
- **Import from To Do and from a backup** keeps text that is longer than a limit, up to 100,000 characters in a note. Such text can be shortened but not lengthened. A list that
  is over 5,000 tasks or 10 MB is split into "Name", "Name (2)" and so on, open tasks first. What doesn't fit in the existing Tasks list goes to "Tasks (2)". Extra steps and categories are kept. The report names whatever was split or, beyond 100,000 characters, cut. Lists that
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
[{"insert": "Bring "}, {"insert": "both", "attributes": {"bold": true}}, {"insert": " forms\nSchool office"},
 {"insert": "\n", "attributes": {"list": "ordered"}}]
```

- **Allowed:** text with `bold`, `italic`, `underline` (only `true`) and `link`; line ends with `list: "ordered"`. Nothing else: no pictures, colours, sizes,
  headings or nested lists.
- **One way to write each note.** Before saving, neighbouring pieces with the same formatting are joined, attributes are in alphabetical order, `list` is only on `\n` and the others never are, line ends are `\n`, other
  control characters except tab are removed, and the note ends with one `\n`. An empty note is stored as no note. If the result equals the saved note, nothing is sent.
- **Links** may be `http`, `https`, `mailto` or `tel`. Any other kind is shown as plain text and never opened, also when it comes from someone else's file, and is dropped
  the next time the note is edited. An address typed as
  plain text can be clicked, but isn't stored as a link, so a link whose text equals its address is saved as plain text (flutter_quill adds such links by itself). The real address is shown before opening when the text differs from it.
- **Formatting we don't support** from the editor or a paste is removed before saving. **Formatting this version doesn't know in a saved note** (from a newer app) makes the note read-only, shown as its text with "Update the app to edit this note". The
  rest of the task still works, and moves and copies carry the note unchanged. [ADR 0011](0011-mixed-app-versions.md) settles the version rules as a whole.
- **The editor's own format never reaches the file.** One small converter sits between them, so the editor chosen in 1.2 can be replaced.
- **While typing**, the text is saved on the device at once. It becomes one change for the drive when the user leaves the note, stops typing for 30 seconds or
  leaves the app; until then the status says "Saving...".
  - The draft keeps the time of the last keystroke and the `base` seen when editing began. If the app is killed, the draft becomes a change with those values before the next sync,
    so an old draft never beats a newer edit. Until then it counts as unsaved, also for signing out and losing access.
- **`recentOps` in `list.json` says that a note changed, without its text**, so long notes aren't stored there once per edit. The entry keeps its ID, device, number, time and `base`, and is never
  applied as a value. Healing still works, because the outbox and the inbox hold the full text.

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

There is no limit on tasks in all; 20,000 is the most we test. Lists come from a fixed seed, with tasks as in [the spike](../../spikes/75-list-size/README.md).

**What the user feels.** Of 100 tries, 95 must meet the number.

| | Usual | Large | Full |
|---|---|---|---|
| Tick, star or add a task: shown and safe on the device | 0.1 s | 0.1 s | 0.3 s |
| Open a list | 0.3 s | 0.3 s | 1 s |
| Search, from the last key to the first results | 0.1 s | 0.2 s | 0.5 s |
| Start the app until the cached list can be used, computer / phone | 2 s / 3 s | 2 s / 3 s | 4 s / 5 s |
| Scrolling: frames later than 1/60 s | under 1% | under 1% | under 5% |

**Syncing**, with 10 Mbit/s each way, 0.3 s per request and up to 6 requests at once. The clock starts when the change is made, for a note after its 30-second pause, and leaves out the
owner check. The user's own lists are checked through one change feed, joined lists one by one (sync-design.md); if spike SY6 finds that isn't possible, these rows are set again. Large and full
assume 10 joined lists.

| | Usual | Large | Full |
|---|---|---|---|
| One change until "All changes saved", in the biggest list | 4 s | 15 s | 45 s |
| The same change on another device with that list open | 40 s | 55 s | 90 s |
| Full sync at start, nothing new | 5 s | 10 s | 30 s |
| First download of everything. Each list can be used as it arrives | 10 s | 45 s | 120 s |

**Size**

| | Most |
|---|---|
| `list.json` with 2,000 usual tasks and 2,000 recent changes | 3 MB |
| Memory, large size: computer with the window open / hidden in the tray or menu bar / Android (private memory in Task Manager, "Memory" in Activity Monitor, total PSS on Android) | 500 MB / 250 MB / 350 MB |
| Data in an hour with one list open, large size, nothing changing | 2 MB |
| Download: Android APK / Windows zip / Mac app | 80 MB / 100 MB / 120 MB |

Under 0.1 s feels immediate, and up to 1 s doesn't break someone's train of thought [11]. Android calls a cold start of 5 s excessive [12]. The rest are our own
targets, not measurements. If a phase misses one, it is fixed or the owner changes the number here; a test is never loosened quietly.

**How they are checked**
- On pull requests, engine tests on the mock drive measure the merge, search and sync rows at the usual and large sizes. CI computers vary, so a pull request fails only at twice the
  number. Syncing is measured with the mock drive's simulated delays.
- In 13.3c, all rows at all sizes on release builds, on the oldest phone and computer the family uses (0.4a), at the number itself. The sync rows also run on real drives at the
  usual size, where a miss goes to the owner to accept or fix before release.
- Merging and reading files never happen on the thread that draws the screen.

## Consequences and tests that prove it
- A busy shopping list can fill up: at ten ticked tasks a day it takes about 16 months. Raising the 5,000 later needs a list split over several files, which would be its own ADR.
  Until then the clean-up button makes room. A list with 5,000 tasks from the last 6 months has to be emptied by hand.
- Someone with more than 200 lists, or a very long note, meets a limit To Do may not have. Import keeps up to 100,000 characters of a note and reports what it cut.
- An inbox still holds every saved version of a note for 30 days. The 30-second pause keeps that small.
- `GoogleDriveStore` uses Google's resumable upload for files over 5 MB (12.5b).
- Limit tests: each limit at one below, at, and one above, by typing and by pasting, with emoji and right-to-left text; two devices offline that together pass a limit, where both keep everything and agree;
  a full list where completing, undoing, restoring and a repeating task still work; an import with a long title, a 50,000-character note and 12,000 tasks, and one into a Tasks list that is nearly full; a list full by size, where deleting makes room at once; each way a paste
  of several lines can fail; a heavily formatted note.
- Clean-up tests: tasks completed one day before and after the 6 months; the count; Undo; a repeating task keeps its next date; a task reopened offline on another device at the same time follows
  "delete wins" and can be restored.
- Note tests: the app killed while typing, then a newer edit from someone else, which wins; `recentOps` entries never blank a note; a typed address followed by a space; a note saved, opened and saved again is byte for byte the same; random notes through the editor and back; each row of the plain-text table; HTML samples with nested lists, scripts and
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
