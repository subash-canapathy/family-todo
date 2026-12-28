# Design system

- Gate: design, issue #47. Status: **proposed**, for the owner to review.
- Spec: PLAN.md Part B sections 1, 2, 4. The owner approved the overall look and layout on 2026-12-28.
- Compared with captures d10, d17, d27 and m09 in the [reference walkthrough](reference-walkthrough.md).
- Values here are the source of truth. The [mock-up screens](screens/README.md#design-system) show them in use.

## Principles

1. **The list's colour is the place.** A list's header is a solid field of its colour, and tasks carry that colour on
   their list name in My Day and Planned. The rest of the app stays quiet.
2. **Squares are tasks, circles are people.** Checkboxes are rounded squares; circles are people's
   initials. Round ticks appear only while selecting several tasks, so selecting can't be mistaken for completing. It keeps shared lists readable at a glance.
3. **Say it in words.** Overdue, offline and shared are written out or have an icon. Colour never carries meaning alone.
4. **Calm by default.** One picture (the My Day header), no gradients, shadows only on things that float.

## Colours

| Token | Light | Dark | Used for |
|-------|-------|------|----------|
| `ground` | `#EDF2F1` | `#0E1716` | Behind the lists and tasks |
| `surface` | `#FFFFFF` | `#182422` | Task rows, details, menus |
| `text` | `#15211F` | `#E9F1EF` | Titles and body |
| `textQuiet` | `#4A5956` | `#A9BAB6` | Dates, counts, completed tasks |
| `line` | `#D5DDDB` | `#2F403C` | Dividers (decorative only) |
| `controlEdge` | `#6F7E7A` | `#80918D` | Checkbox and field borders, empty stars |
| `primary` | `#0B5D5B` | `#6FD0C8` | Main buttons, checked boxes, links, focus ring |
| `onPrimary` | `#FFFFFF` | `#06302E` | Text and ticks on `primary` |
| `selected` | `#D8EBE8` | `#1D403D` | Selected row |
| `star` | `#A86400` | `#FFC24B` | Important |
| `overdue` | `#B3261E` | `#FF9C8F` | Overdue dates, delete, errors |
| `notice` / `onNotice` | `#FFF0CC` / `#4A3500` | `#3D3110` / `#FFE3A0` | Offline and missed-reminder notices |

### List colours

Eight to choose from. White text goes on the field colour in both themes; the dark-theme value is for the list's
name and square on dark surfaces.

| Name | Field, and text on light | Text on dark |
|------|--------------------------|--------------|
| Spruce (default) | `#0B5D5B` | `#6FD0C8` |
| Ocean | `#1F5A94` | `#8FC1F5` |
| Plum | `#7A2E63` | `#E9A3D2` |
| Brick | `#A13B22` | `#FFAB94` |
| Ochre | `#855600` | `#F0BE62` |
| Leaf | `#3B6B1E` | `#A5D385` |
| Slate | `#45525E` | `#B5C3CF` |
| Rose | `#A3245A` | `#FF9FC4` |

The spec
also asks for background images on lists (section 2); those are designed in `lists.md`, with a dark layer behind the text so it
stays readable. Categories, if the owner keeps them, use the same eight colours as a small square plus the category's name.

### Contrast

Measured with the WCAG 2.2 formula. Targets: 4.5:1 for text, 3:1 for icons and control borders.

| Pair (worst background) | Light | Dark | Target |
|------|------|------|------|
| `text` on `selected` | 13.4 | 9.9 | 4.5 |
| `textQuiet` on `selected` | 5.9 | 5.6 | 4.5 |
| `primary` on `selected` | 6.2 | 6.2 | 4.5 |
| `onPrimary` on `primary` | 7.7 | 7.9 | 4.5 |
| `overdue` on `selected` | 5.3 | 5.6 | 4.5 |
| `onNotice` on `notice` | 10.3 | 10.2 | 4.5 |
| `star` on `selected` | 3.8 | 7.1 | 3 |
| `controlEdge` on `selected` | 3.4 | 3.4 | 3 |
| List names on `selected`, lowest (Ochre light, Plum dark) | 5.1 | 5.7 | 4.5 |
| White on list fields, lowest (Ochre) | 6.3 | 6.3 | 4.5 |

## Type

**Atkinson Hyperlegible Next**, from the Braille Institute, drawn to keep similar letters and digits apart (I, l, 1;
O, 0). It is under the SIL Open Font License, so it can ship inside the app on all three systems. Characters it lacks
fall back to the system font.

| Style | Size / weight | Used for |
|-------|---------------|----------|
| List title | 32 / 700 (30 on phones) | Header |
| Task title in details | 21 / 700 | Details, pane titles |
| Body | 16 / 400 (17 for task titles on phones) | Tasks, notes, menus |
| Label | 15 / 600 | Sidebar, buttons, group headings |
| Detail line | 14 / 400 | Date, reminder, steps, list name |
| Smallest | 13 / 400 | Sync status, shortcut hints |

Sizes follow the system text-size setting up to 200%. Rows grow taller and the detail line wraps; task titles wrap and are never
cut off in the task list. Sidebar names, headers and
buttons wrap too, and the layout steps down to fewer panes when text needs the room. Settings also has its own text-size
control, because Flutter does not report the macOS text size.

## Space, shape and touch

- Spacing steps: 4, 8, 12, 16, 20, 28. Corners: 7 on checkboxes, 10 on buttons, 12 on cards and fields, full on people.
- Task row: at least 56 px high, 1 px divider, rows of a group in one card.
- Touch targets: 48 x 48 on Android, 44 x 44 for icon buttons on desktop, 40 px high sidebar rows.
- Focus: a 3 px `primary` ring inside the element's edge; white on coloured headers, `onPrimary` on filled buttons and
  checked boxes. Always visible when using the keyboard.
- Motion: 150 ms for panes and completing a task. With the system's reduce-motion setting on, changes are immediate. Whether
  Flutter reports that setting on Windows and macOS is unconfirmed; if not, a small native check or a setting in the app covers it.
- People: initials on a list colour, with the full name as tooltip and screen-reader name. Two people with the same initial
  get two letters. Each person's colour stays the same everywhere in the app.

## Icons

[Lucide](https://lucide.dev), ISC license, 1.75 px stroke, 20 px (14 px in the detail line). A filled star means important; every
other icon stays outlined. Icon-only buttons always have a tooltip and a screen-reader name.

## Task row states

| State | Look |
|-------|------|
| Normal | `surface`, title in `text`, detail line in `textQuiet` |
| Hover (desktop) | `ground` tint; no hidden actions appear, so nothing depends on hover |
| Selected | `selected` background |
| Keyboard focus | Focus ring |
| Overdue | "Overdue, Dec 3" or "Overdue, yesterday", in `overdue` |
| Not synced yet | Upload icon and "Waiting to sync" |
| Completed | Checked box, title struck through in `textQuiet`, moved to Completed |
| Disabled (read-only list) | Controls in `textQuiet` with no fill; a notice says why |

Detail line order: list name (smart views only), My Day, date with repeat, reminder, steps, note, category (if kept), then
"Waiting to sync". The assignee's initials sit beside the star. Items that are not set take no space.

With Windows contrast themes on, the app uses the system's colours instead of these tokens, and list colours show only
as outlined squares.

## Buttons and wording

- One filled `primary` button per dialog, named after what it does ("Share list", "Delete list"), never "OK".
- Destructive buttons are outlined in `overdue` colour and are never the default on Enter.
- Notices say what happened, whether work is safe, and what to do: "You're offline. Your changes are safe on this
  device and will sync when you're back."

## Open questions for the owner

1. Follow the system's light or dark setting by default (proposed), with a manual choice in Settings?
