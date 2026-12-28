# First run and import

- Gate: design, issue #54. Status: **approved** by the owner, 2026-12-28.
- Spec: PLAN.md Part B sections 4, 6, 7; Amendments 3, 4, 6. Decision: [ADR 0009](../decisions/0009-import-from-microsoft-to-do.md) (proposed).
- Builds on section 6 of [reminders-design.md](../architecture/reminders-design.md). There is no capture of To Do's own first run to compare with.
- [Mock-ups](../../design/README.md#first-run-and-import): "Welcome", "Setting up reminders", "Choosing what to import", "Import finished", and their phone versions.
- **Not proven yet:** the real sign-in pages, permissions and import run only at the release gate (Amendment 7). Each system screen we link to is
  checked by spike RM11 (Amendment 8).

## The path

1. **Welcome:** choose Microsoft or Google.
2. **Sign in** in the browser, and allow the app to keep its own files in your drive.
3. **Reminders:** a short list of what this device needs.
4. **Bring your tasks:** import from Microsoft To Do, join a shared list, or start fresh.
5. My Day.

- Only signing in is required. Steps 3 and 4 have "Not now" and stay available in Settings.
- On a second device, or after a reinstall, step 4 is left out when the drive already holds lists: they simply appear.
- Closing the app part way continues at the same step. Back works at every step.
- There is no tour. Empty views explain themselves (`smart-views.md`).

## 1. Welcome

One sentence, two equal buttons, and what the choice means:

> **Your lists live in your own drive.** Sign in with the account your family uses. Lists are kept in that account's OneDrive or Google Drive, and can be
> shared with people who use the same kind of account.

- Continue with Microsoft (OneDrive); Continue with Google (Google Drive). No account of our own, no password of ours.
- "Which one should I choose?" opens three lines: choose the one your family already uses; Microsoft lists can't be shared with Google accounts, or the
  other way round; you can add a second account later. It also says that children's accounts can't be used, before anyone moves a family over.
- A link to the privacy policy.

## 2. Signing in

- Opens the system browser. The app shows "Finish signing in, in your browser", with Open the browser again and Cancel. When it is done the app comes to the front.
- Before the browser opens, one line says what will be asked. Microsoft: "Microsoft will ask for access to your OneDrive files. Family ToDo uses only its own folder and the
  lists you join." Google: "Google will ask to let Family ToDo keep its own files in your Drive. It can't see anything else, except lists you join." The final wording must match the
  permissions each provider really shows (spike SY4 may change Microsoft's).

| Problem | What it says | Button |
|---------|--------------|--------|
| Browser closed or cancelled | Returns to Welcome, nothing said | |
| Drive permission refused, or its box left unticked (Google) | "Without that permission there is nowhere to keep your lists." | Try again |
| No connection | "Connect to the internet to sign in." | Try again |
| Work or school account | "Family ToDo works with personal accounts. Sign in with one of those." | Choose another account |
| Supervised child account (Amendment 3a) | The provider's own message, then "Children's accounts aren't supported." | Choose another account |
| The account has no OneDrive yet, or it is full | "Your OneDrive isn't ready" or "is full", and what to do | Open OneDrive; Try again |
| Already signed in on this device | Switches to that account | |

Whether the app can tell a child or work account from any other failed sign-in is unknown until the release-gate tests. If not, one message covers them.

## 3. Reminders

"Let reminders reach you": each row says what it is for, whether it is on, and has a button to the right system screen. Rows update by themselves on
return. Nothing is asked before its button is pressed.

| System | Rows |
|--------|------|
| Windows | Start when I sign in (on, can be turned off); Notifications; Keep the icon in view (how to drag it out of the hidden icons). Notes: closing the window keeps reminders on, quitting stops them; Do not disturb and focus hold reminders back |
| macOS | Open at login; Notifications ("Alerts" stay until you close them). Note: closing the window keeps reminders on, quitting stops them |
| Android | Notifications (asked on Android 13 and newer); Alarms and reminders (shown on Android 12 and newer; older ones need no permission) ("on time, to the minute"); Battery: unrestricted ("so the phone doesn't stop them"); on makers known to stop apps, one more row with steps for that phone |

- When something is off, the row says what happens without it: "Reminders may come late, and much later when the phone has been lying still." "No reminders on this phone. You will see missed ones
  when you open the app."
- macOS asks about notifications once, Android a limited number of times. After that the button opens the system settings.
- The main button reads Continue, whatever is on or off.
- If something is switched off later, the first reminder it affects shows a notice in the task (`tasks.md`); Settings shows it too.

## 4. Bring your tasks

Three choices: **Import from Microsoft To Do**, **Join a shared list** (`sharing.md`), **Start with an empty list**.

## Importing from Microsoft To Do

What comes over is decided in ADR 0009. Also in Settings, Your data.

1. **Start.** "We read your To Do lists and copy them here. Nothing in To Do changes." The Microsoft permission page follows. Google users sign in to
   Microsoft here only for the import.
2. **Choose.** Every list with its number of tasks and a tick box. Yours are ticked. Lists others shared with you are in their own group, not
   ticked: "Let the owner import these and invite you, so your family doesn't end up with several copies." One switch: Include completed tasks (on).
   Below, it names what can't come: "These stay behind: attached files, who shares a list and who has which task, groups, My Day, your own order, list colours."
   A list imported before shows the date and is not ticked.
3. **Copying.** Progress by list, "Groceries, 34 of 120". The rest of the app can be used meanwhile, and the status line shows it too. Cancel keeps the lists that are
   complete and removes what was copied of the unfinished one, never tasks of your own (ADR 0009).
4. **Report.** What arrived, in numbers, then what needs a look, each with the reason and a link to the task: "2 tasks had files. Save them from To Do before it closes", with the To Do list and
   task names; "1 repeat isn't supported"; "3 old reminders were left out".
   Lists that were shared offer **Invite people**. The report can be saved as text and stays in Settings for 30 days.

- A list with the name of an existing one keeps its name; both are shown in the report.
- "Imported" means saved in the user's drive. Until then the report says "Copied to this device, still saving".

| Problem | What happens |
|---------|--------------|
| Connection lost, app closed, Microsoft asks to slow down | Pauses and continues by itself, without doubles |
| Permission refused | "To import, Microsoft needs your OK to read your tasks." Try again, or Not now |
| The drive fills up | Pauses, keeps what is saved, says how many are left. Buttons: Open OneDrive (or Google Drive); Continue import |
| One task can't be read | Skipped and named in the report; the rest goes on |
| Microsoft has ended the service | "Microsoft no longer lets apps read To Do." Import a file, if we support the file by then (ADR 0009) |
| No tasks found | "There is nothing in this account's To Do. Did you use another account?" |

## Adding a second account

From the account menu: the same steps 1 and 2, then straight to that account's My Day. Reminders are already set up on this device.

## Signing out

Says what stays and what goes: "Your lists stay in your OneDrive. They are removed from this device, and reminders stop here." With unsaved changes it says how
many, and offers Wait, Export and Sign out anyway (`navigation.md`).

## Keyboard and screen readers

- Each step is a page with a heading that takes focus, and "Step 3 of 4" is read with it.
- A permission row reads as "Notifications, off, needed for reminders", then its button "Open notification settings". A change on return is announced once.
- Import progress is announced at the start, at each finished list and at the end, not on every number.
- Coming back from the browser puts focus on the new step's heading.

## Open questions for the owner

1. Start at sign-in: on, with a switch right there (proposed), or off until chosen? (Answered by the design approval, 2026-12-28: on.)
2. Lists shared with you start unticked in the import, so a family doesn't get several copies. OK?
3. Bring completed tasks over by default (proposed), or leave them behind?
