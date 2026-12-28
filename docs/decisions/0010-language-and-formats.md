# 0010. Language, dates and times in the first release

- Status: proposed (the owner has decided one part: English only, 2026-12-28)
- Gate: design
- Spec references: PLAN.md Part B sections 1, 4, 9

## Context
Section 4 asks for language, date and time preferences and leaves the amount of translation open. Section 9 lists localization as undecided.

## Options considered
1. English app, English formats. Simplest, but "12/1" reads as two different days depending on the reader.
2. English app, with dates, times and week start from the system. **Proposed.**
3. Several languages from the start. Every text, screen and date phrase needs translating and testing before the first release.

## Decision (proposed)
- The app's own text is English. All of it is kept in one place, so a language can be added without touching screens.
- Dates, 12 or 24 hours and the first day of the week follow the system. Settings can override the time format and the week start.
- Dates are written with the month's name ("Thu, Dec 31"), never as numbers alone.
- Lists and tasks can be written in any language, including right-to-left ones, whose text runs in its own direction inside the row.
- Search ignores case and accents. Dates typed in plain words are English only.
- A date typed as numbers ("5/6") is read in the system's order, and the chip shows the month's name, so a wrong guess is seen before saving.

## Consequences and tests that prove it
- Someone who doesn't read English can't comfortably use the first release.
- Tests: "5/6" typed under US and UK settings; the same task shown under US, UK, German and Japanese system settings; Arabic and Hebrew titles; search for "creme" finds "crème".
