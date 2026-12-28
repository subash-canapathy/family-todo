# Design gate

Status: pending sign-off (issue #44). The design gate turns the approved functionality (PLAN.md Part B) and
architecture (ADRs 0001-0004) into workflows, screens, an accessibility target and conflict/recovery UX.
Approving it does not approve implementation.

## Inputs

1. **PLAN.md Part B**: what the app must do. Every design doc traces its screens and flows to Part B sections.
2. **ADRs 0001-0004** (the architecture gate's record; each still shows `Status: proposed` until the owner updates it): Flutter on macOS, Windows and Android; owner-drive sync with last-writer-wins by UTC
   timestamp; GitHub Release distribution; reminders with a tray/menu-bar background part and a first-run
   permissions screen.
3. **Microsoft To Do reference walkthrough** ([reference-walkthrough.md](reference-walkthrough.md)): what the
   existing app shows on each screen, at desktop and phone widths, captured on 2026-12-18. Screenshots of
   Microsoft's UI are kept in the project's private shared folder, not in this public repo.

## How the reference is used

- **Use it for:** the inventory of screens, controls, menus and states we must cover for parity; the
  information architecture (sidebar of smart views and lists, list pane, task detail pane); responsive
  behaviour (what collapses at phone width); and the behaviours users already expect (important moves to top,
  completed section, My Day suggestions).
- **Don't use it for:** visual identity. Our colours, type, icons, illustrations and wording are our own.
  Familiar structure lowers the cost of switching from To Do; copying its look is neither needed nor wanted.
- **Where our spec differs**, the spec wins and the doc says so: sharing only with named people through the drive's own
  permissions, never "anyone with an account" (section 5, Amendment 2; the OneDrive flow may still use a one-time
  invitation link, see `docs/architecture/sync-design.md`), no Outlook/Planner/flagged-email views (section 8), no attachments in
  the first release (Amendment 5e), per-user reminders on shared tasks (Amendment 6c), sync state and conflict
  UX that To Do does not show.

## Planned documents

Each document lists, per screen or flow: the Part B sections it covers, the reference captures it was compared
with, desktop and phone layouts, keyboard and screen-reader behaviour, empty, loading and error states, and
open questions for the owner. Where a design needs an answer to an unresolved Part B section 9 detail
(recurrence semantics, sharing roles, conflict visibility and recovery, migration coverage and so on), the answer
is recorded as an ADR in `docs/decisions/` and the design doc links it; design docs never settle those silently.

| Doc | Covers | Part B |
|-----|--------|--------|
| [`navigation.md`](navigation.md) (proposed) | App shell: sidebar (smart views, lists, groups), list pane, detail pane, desktop vs phone layout, tray/menu-bar presence | 2, 3, 6 |
| [`tasks.md`](tasks.md) (proposed) | Add task, task row, detail pane (steps, My Day, reminder, due, repeat, notes; categories only if the owner keeps them, question 4), complete/reopen, context menu, multi-select, move, delete | 1 |
| [`lists.md`](lists.md) (proposed) | Create, rename, theme, icon, reorder, group, duplicate, print, delete; sort and group by | 2 |
| [`smart-views.md`](smart-views.md) (proposed) | My Day and suggestions, Important, Planned buckets, All, Completed, Assigned to me, Tasks inbox; smart-list settings | 3 |
| [`search-settings.md`](search-settings.md) (proposed) | Search and results, settings (including natural-language recognition), accounts and switching, appearance | 4 |
| [`sharing.md`](sharing.md) (proposed) | Invite by email, accept, members from the drive's permission list, assign, leave, remove, stop sharing, activity notifications | 5 |
| [`sync-and-recovery.md`](sync-and-recovery.md) (proposed) | Sync indicator, offline edits, conflicts under last-writer-wins, revoked access, quota, missing files, missed reminders | 7, Synchronization acceptance requirements, Amendments 5c, 6d |
| [`onboarding.md`](onboarding.md) (proposed) | Sign-in, account setup, first-run permissions screen, Microsoft To Do import | 4, 6, 7, Amendments 3b, 6b |
| [`accessibility.md`](accessibility.md) (proposed) | Accessibility target (proposed: WCAG 2.2 AA equivalent on each OS), keyboard map, screen-reader labels, test matrix | 4 |
| [`design-system.md`](design-system.md) (proposed) | Our own tokens and components: colour (light and dark), type, spacing, icons, states | all |

The `eval-expert` subagent walks each doc through the evals as a customer; the `architect` subagent reviews
anything that depends on provider or OS behaviour. After the owner approves this gate, the design views and
design system are exported as PNGs to `/design` (issue #45).

## Signing off

All planned documents are written, and every screen is in [screens](screens/README.md), so the gate is `pending-signoff`. Each doc ends with
open questions, and most carry a proposed answer. Signing off without changing an answer accepts the proposed one, and with it ADRs 0005 to 0010.
Two questions need your own knowledge and don't block the gate: whether you know someone who could test with a screen
reader, and which system versions the family uses.

## Open questions for the owner

Question 1 is answered: on 2026-12-28 the owner chose to build on To Do's structure with our own colours, type and square
checkboxes. The rest are not answered yet. So that work can go on, the docs written so far assume: 2, not for now; 3, the
order below, except that a first design system came with navigation so screens could be shown; 4, keep categories as our
own labels, with no Outlook link. These are assumptions, not owner decisions, and the owner's answer replaces them.

1. Is "same structure, our own look" the right line for visual design? (Answered: yes.)
2. Should we also walk the native To Do apps (Windows, Mac, Android) before designing those platforms? The
   reference so far is the web app, and our targets are native apps.
3. Order of the design docs. Proposed: navigation, tasks, lists, smart views, then sharing, sync and recovery,
   onboarding, accessibility, design system.
4. Keep colour categories? To Do's categories come from Outlook, which section 8 puts out of scope, and Part B
   section 1 doesn't list them. Options: drop them, or keep them as our own task labels.
