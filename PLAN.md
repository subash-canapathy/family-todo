# Family ToDo — PLAN

The single plan for this repository. It holds:

- **Part A — Software factory spec:** how this repo is built and maintained with GitHub + Claude Code.
- **Part B — Product spec:** what the app must do (functionality gate).
- **Part C — Roadmap:** gates, work items and how they are tracked.

Changes to this file go through a PR that the owner merges. Gate status is in [`docs/gates.md`](docs/gates.md).

---

# Part A — Software factory spec

## A1. Goal
A lightweight "software factory": any committer, not only the author, can clone the repo, run one
init script, and use Claude Code to plan, build and ship changes as pull requests. Every PR is
checked by CI and reviewed by a Claude review bot, and only the owner merges.

## A2. Dogfooding rule (the harness is tested by building the app with it)
**Every change after the bootstrap PR, infrastructure or app, goes through the harness flow:**
GitHub issue → Claude Code skill (`/chore`, `/gate-work`, `/feature` or `/fix`) → `/review-local` → `/ship`
→ CI + Claude review bot → the owner squash-merges.

- No direct pushes, no hand-made PRs that skip the skills, no exceptions for "small" infra changes.
- When the harness gets in the way or misses something, the fix is itself an issue and a PR through
  the same flow, labelled `harness`. The friction log is those issues.
- The only exception is the bootstrap PR that introduces the harness (it cannot review itself).
- Success measure: the app is built end to end this way, and each harness gap found along the way is
  captured as a `harness` issue and fixed.

## A3. Flow
```
issue (Planning / Feature / Bug template)
   │  committer: scripts/init.sh once, then `claude`
   ▼
/chore #n (harness, any stage) · /gate-work #n (planning stages) · /feature #n · /fix #n (implementation)
   │  planner → write/implement → test-writer → /review-local (reviewer)
   ▼
/ship → branch pushed, PR opened from the template
   ▼
CI: check · harness · gates · mock-tests      Claude review bot comments      @claude for follow-ups
   ▼
owner squash-merges once the checks are green
```

## A4. Components
| Piece | Where | Purpose |
|---|---|---|
| Project brief | `CLAUDE.md` | Rules every Claude session loads |
| Plan | `PLAN.md` | Factory spec, product spec, roadmap |
| Gates | `docs/gates.md`, `scripts/check-gates.sh` | Owner-approved stages; CI blocks out-of-stage changes and non-owner approvals |
| Decisions | `docs/decisions/` | ADRs for architecture/design choices and Part B section 9 details |
| Skills | `.claude/skills/` | `/chore`, `/gate-work`, `/feature`, `/fix`, `/review-local`, `/ship` |
| Subagents | `.claude/agents/` | planner, test-writer, reviewer, architect (M365/OneDrive, Google Drive and cross-platform expert for architecture decisions), eval-expert (success-criteria evals, customer-hat acceptance) |
| Evals | `docs/evals/` | Eval specs per feature area, traced to Part B; allowed at every gate |
| Hooks | `.claude/hooks/` | Block pushes to main, force pushes, merges, `--no-verify`; format edited Dart files |
| Permissions | `.claude/settings.json` | Pre-approved safe commands; denies merge/force-push and reading `.env` |
| CI | `.github/workflows/ci.yml` | `check` (app checks once an app exists), `harness`, `gates`, `mock-tests` |
| Mock-data tests | `docs/evals/mock-data/`, `scripts/test-mock-data.sh` | Made-up household and scenarios; CI job `mock-tests` checks them and, once the app exists, runs its tests on them |
| Release | `.github/workflows/package.yml`, `.github/workflows/release.yml`, `scripts/release/` | Windows zip, signed Android APK and macOS zip; a `v*` tag on `main` gives a draft GitHub Release (ADR 0003, [release-pipeline.md](docs/architecture/release-pipeline.md)) |
| macOS checks | `.github/workflows/macos.yml` | Hook and release scripts on a Mac, after a merge that changes them. No Mac job runs on PRs, since GitHub is often short of Mac runners; `package.yml` builds the Mac app after the merge too |
| Security | `.github/workflows/codeql.yml`, `.github/workflows/codeql-kotlin.yml`, `.github/workflows/pr-title.yml`, `.github/dependabot.yml`, `.github/SECURITY.md` | CodeQL on workflows (`codeql`) and, when the Android app can change, on Kotlin, Conventional Commit PR titles (`pr-title`), SHA-pinned actions, Dart packages and the Android build kept current by Dependabot, secret-handling policy |
| PR bot | `.github/workflows/claude-review.yml` | Claude code-review plugin comments on every PR |
| @claude | `.github/workflows/claude.yml` | Owner-only: the owner mentions `@claude` on issues/PRs for fixes; anyone else is ignored so they can't spend the owner's Claude usage |
| Ownership | `.github/CODEOWNERS`, `scripts/protect-main.sh` | A PR and green CI required to merge; no approval, since the owner can't approve PRs pushed under their own account |
| Onboarding | `scripts/init.sh`, `scripts/init.ps1` | Checks tools, signs in to GitHub, configures git, installs deps |

## A5. Gates
Work moves through owner-approved stages: **functionality → architecture → design → implementation**.
Approving one gate never approves the next. `scripts/check-gates.sh` (CI job `gates`) enforces:
gate order; only the owner can flip a gate to `approved`; and which paths may change at each stage
(e.g. no app code before the implementation gate; throwaway `spikes/` allowed from the architecture gate).

## A6. Rules the harness enforces
- No stack, framework or package manifest until an accepted ADR chooses one (implementation gate).
- No server or hosted service without an accepted ADR, and never a second authoritative task store.
- Unresolved product details (Part B section 9) become ADRs, never silent code decisions.
- No secrets in the repo; Claude cannot read `.env` files; GitHub secret scanning with push protection (enabled by `scripts/protect-main.sh`) blocks known credential formats.
- Every action in a workflow is pinned to a full commit SHA (`harness` check); Dependabot bumps the pins.
- PR titles are Conventional Commits (`pr-title` check), since the squash-merge commit on `main` takes the PR title.
- A scenario marked `active` in `docs/evals/mock-data/` needs a passing test on every PR, and can't go back to `planned` (`mock-tests` check). A release needs all of them built.
- Stack-neutral CI until the stack is chosen; the first implementation PR wires real lint/test/build into `scripts/check.sh`.

## A7. One-time owner setup
1. Add repo secret `CLAUDE_CODE_OAUTH_TOKEN` (`claude setup-token`), or switch workflows to `ANTHROPIC_API_KEY`.
2. Install the Claude GitHub App on the repo: https://github.com/apps/claude
3. Run `scripts/protect-main.sh` (branch protection on a private personal repo needs GitHub Pro). It requires the `check`, `harness`, `gates`, `codeql`, `pr-title` and `mock-tests` checks and turns on secret scanning, push protection, Dependabot alerts and security updates, and private vulnerability reporting. CodeQL and secret scanning are free on public repos; a private repo needs GitHub Advanced Security, or drop `codeql` from the required checks.
4. Before the first release, run `scripts/release/setup-release.sh` on your own computer and back up the Android signing key it creates.
5. To add committers as collaborators with Write access, first turn the approval rule back on in `scripts/protect-main.sh` and run it again. Without it, anyone with Write access can merge.

## A8. For committers
```
git clone https://github.com/subash-canapathy/family-todo && cd family-todo
scripts/init.sh          # or scripts/init.ps1 on Windows
claude                   # then /gate-work <issue#>
```

---

# Part B — Product spec

> **Status:** draft, awaiting owner sign-off (functionality gate). Source: Subash, 2026-12-07.
>
> **Amendment 1 (Subash, 2026-12-07):** target platforms are **macOS, Windows and Android only**. No Web app, because it would need hosting. References below to Microsoft To Do's Web client describe existing To Do behaviour (parity evidence), not a delivery target.
>
> **Amendment 2 (Subash, 2026-12-07):** sharing uses the storage provider's own file sharing as the access control. Microsoft accounts share with Microsoft accounts through OneDrive; Google accounts share with Google accounts through Google Drive. Both providers are in the first release. The app keeps no access list, roster or membership store of its own. "Family only" means the owner invites only family members; the app does not verify family membership, because neither provider offers a supported family-membership API.
>
> **Amendment 3 (Subash, 2026-12-07):** (a) children's and other supervised accounts (Google Family Link, Microsoft child accounts) are not supported. (b) Aim to ship the first release before Microsoft To Do retires on June 30, 2027, if possible, and include an in-app import so people can migrate their To Do data. (c) Outlook, Planner and the other Microsoft ecosystem integrations in section 8 are out of scope permanently, not deferred.
>
> **Amendment 4 (Subash, 2026-12-07):** in the first release, reminders, activity notifications and sync with the drive happen **only while the app is running** (open, minimized or in the background while the OS keeps the process alive). There are no background agents, scheduled OS notifications or background sync jobs that run after the app is closed. On every cold start the app always runs a full sync first, then shows reminders that fell due while it was closed, as a list of missed reminders. Background delivery while the app is closed is a later release item, not a first-release requirement. *(Reminder, activity-notification and sync scope superseded by Amendment 6.)* The architecture comparison covers only Kotlin/Dart, Go and JavaScript/TypeScript stacks; .NET MAUI and Kotlin/Compose Multiplatform are dropped as impractical, and a single codebase across the three OSes is not required.
>
> **Amendment 5 (Subash, 2026-12-07):** (a) a family member's change may reach others only after both their apps have run since the change; acceptable for the first release. (b) Reminders always fire at the device's current local time (a 9:00 reminder fires at 9:00 wherever the phone or laptop is). (c) Conflicting edits to the same field: the change with the latest timestamp (compared in UTC) wins; the losing value is not kept. (d) Removing a member only stops sharing; changes they made before removal stay in the list. (e) **Attachments are deferred out of the first release** (backlog: issue #36): first-release lists hold plain tasks with no file attachments, because Google members could only open attachments in the browser without a restricted Drive scope.

> **Amendment 6 (Subash, 2026-12-08; wording drafted from the owner's answers, to be confirmed in PR review):** supersedes Amendment 4's "only while the app is running" for reminders, activity notifications and sync. (a) The first release ships a background part with the app so reminders keep firing after the window is closed or the app leaves the screen. On macOS and Windows the app keeps running after its window closes, with an icon in the macOS menu bar and the Windows notification area (taskbar tray), and can start at sign-in; Quit stops it. On Android, reminders are scheduled with the OS so they fire while the app is closed; activity notifications and sync in the background are best effort. (b) A first-time setup screen explains this and nudges the user to grant what each OS needs to run in the background (notification permission, exact alarms and unrestricted battery on Android, start at sign-in and notifications on desktop), and shows what is still missing. (c) Reminders are per user, not shared: a reminder set on a shared task reminds only the person who set it. (d) Still kept from Amendment 4: every cold start runs a full sync first, and reminders that could not fire (device off, permission denied) appear in a missed-reminders list. Still no server.
>
> **Amendment 7 (Subash, 2026-12-18):** the real-provider spikes do not block the architecture gate. (a) The owner may approve the architecture gate before spikes SY1-SY8 and the provider half of ST2 have run against real OneDrive and Google Drive accounts (issues #8 and #9). (b) Those spikes become a **release gate**: they must pass before the first release, and before the real OneDrive or Google Drive backend is relied on for shared lists. (c) Until then, app development uses a storage interface with a local mock drive backend (ADR 0002). (d) If a spike fails, the affected ADR's stated fallback applies, or a new ADR is written; the app above the storage interface should not need to change.
>
> **Amendment 8 (Subash, 2026-12-18):** the remaining architecture spikes (ST1 and ST3 in ADR 0001, RS4 in ADR 0003, RM1, RM3 and RM5-RM11 in ADR 0004) do not block the architecture gate either. (a) Each becomes automated functional tests that run against mock data (`MockDriveStore` and seeded sample lists, ADR 0002) during implementation, in CI on the OS runners where the platform allows. (b) The parts no automated test can prove (screen-reader announcements by a real screen reader, first-open security prompts on a clean machine, phone-maker battery settings, reminders in Doze on specific phones) become manual checks before the first release, next to the Amendment 7 drive tests. (c) ST1 (rich text, printing, accessibility) is the first implementation increment, because its fallback is a stack switch to Electron + Capacitor (ADR 0001) and that costs least early. (d) Parts that need a real account (sign-in in RS4, sync in RM8) move with the Amendment 7 drive tests.
>
> **Amendment 9 (Subash, 2026-12-28; wording drafted from the owner's answer, to be confirmed in PR review):** clarifies Amendment 2. The owner's app may save a names-only copy of who is in a shared list into the list file, so that members can see and assign each other. It is for display and assigning only and never decides access: the drive's own permissions stay the only access list.
>
> **Amendment 10 (Subash, 2026-12-28; wording drafted from the owner's answers, to be confirmed in PR review):** (a) Tasks can carry colour categories. They are the app's own labels with no link to Outlook, so section 8 still holds. (b) Everyone invited to a shared list can edit it; the app offers no view-only choice. (c) Of the shared-list notifications in section 5, only "a task was assigned to you" is on from the start; the others can be turned on in Settings. (d) The first release sends no usage data and no crash reports by itself. (e) The first release is in English, with dates and times in the device's format.
>
> **Amendment 11 (Subash, 2026-12-28; wording drafted from the owner's answer, to be confirmed in PR review):** (a) The owner approved the implementation gate with the build plan in `docs/architecture/build-plan.md`. (b) The real OneDrive and Google Drive tests and the account setup they need move forward from just before the release to March 2027 (March 29 at the latest). They stay a release gate, as Amendment 7 says. (c) The two stop points in the build plan apply: Flutter must pass ST1 before other app work starts, and the drive tests must pass before a real drive holds a real list.
>
> **Amendment 12 (Subash, 2026-12-28; wording drafted from the owner's answer, to be confirmed in PR review):** The app stays on Flutter, although the first test app (ST1) showed that screen readers get less from it than section 4 asks. Accepted for version 1.0: (a) on Windows, moving through typed text by letter, word or line is silent, and what is typed is read back whole after each letter; (b) on Windows, and by Flutter's source on macOS, headings are not announced as headings. Everything else in the accessibility target stays: names, roles, states, regions, note formatting and the keyboard. Each new Flutter version is checked for both. The rest of the hand pass (1.2c) is still done but no longer holds up other work. Evidence: `docs/evals/st1-test-app.md`.

### Problem and approach

Build a Microsoft To Do replacement for Mac, Windows, and Android with a deliberately simple stack, Microsoft-account or Google-account sign-in, and user-owned drive files as authoritative task storage. Preserve the complete standalone personal task experience rather than quietly narrowing the target to an MVP. Add family collaboration and demonstrably correct multi-device synchronization.

This is a staged planning exercise. No stack, architecture, deployment, operating-cost model, visual design, or implementation is approved yet. Public Microsoft To Do feature research is complete. This functionality specification is ready for user review, but remains unapproved until explicit sign-off. Functionality approval must not authorize implementation or skip the architecture and design gates.

Microsoft's current public notice schedules the To Do apps (including Web, Windows, and Android) for retirement on June 30, 2027, including for personal accounts. The underlying service/API retirement has a separate, unannounced timeline. Microsoft says existing tasks and lists will not migrate to Planner, and retirement-export details are not yet finalized. Source: https://support.microsoft.com/en-us/planner/to-do-to-planner

### Confirmed scope decisions

- Cover all standalone task features. Outlook, flagged-email, Planner, and other Microsoft ecosystem integrations are out of scope permanently (section 8).
- Target: first release before Microsoft To Do retires on June 30, 2027, if possible, including Microsoft To Do import (section 7). The date is a goal, not a reason to drop approved scope silently; any trade-off goes back to the owner.
- Children's and other supervised accounts are not supported.
- Deliver macOS, Windows, and Android apps. No Web app (it would require hosting). Native implementation versus a shared cross-platform codebase is a later decision.
- Sign in with a Microsoft account or a Google account; do not introduce a separate app-password account system.
- Microsoft-account private data is mastered in OneDrive; Google-account private data is mastered in Google Drive.
- Sharing is same-provider only: Microsoft accounts with Microsoft accounts on the owner's OneDrive, Google accounts with Google accounts on the owner's Google Drive. Mixed Microsoft/Google collaboration is out of scope until a later spec amendment.
- **The drive's file permissions are the access control list.** Inviting, listing members, changing access, removing members and stopping sharing all read or change the provider's permissions on the shared list's storage. The app never keeps a second access list, and nothing it stores locally can grant or extend access.
- Members are invited by email through the provider's sharing. Who is "family" is the owner's choice when inviting; the app does not check family membership. Automatic discovery of Google Family Link or Microsoft Family Safety members is optional and only through a supported API, of which none is known today.
- A shared list has one authoritative home in its owner's drive. All accepted collaborator changes must update that owner-hosted list. Copies or caches in collaborators' storage must never become independent authorities.

### Functionality proposed for sign-off

Classification:

- **Core parity:** documented standalone Microsoft To Do capabilities to retain, with documented platform differences identified.
- **Additional requirements:** requested Google authentication, owner-mastered drive storage, and proposed reliability/portability improvements. These are not claims about existing To Do behavior.
- **Optional evaluation:** conveniences that are not required for first-release standalone parity. Microsoft ecosystem integrations are out of scope (section 8).
- **Unresolved detail:** capability remains in scope, but its limits or exact semantics must be specified before implementation. Do not equate undocumented behavior with unlimited support.

#### 1. Task lifecycle and details — core parity

- Create and rename tasks; edit details; complete and reopen; delete with confirmation controls; move between lists; multi-select for supported bulk actions.
- Important/not-important star; ordered checklist steps, individual step completion, and completed/total step count. Preserve existing step state when the parent is completed or reopened.
- Notes, links, and hashtags. Search/select hashtags across tasks, notes, and steps.
- Rich-text notes with bold, italic, underline, and numbered lists are documented in To Do on Web. Equivalent macOS/Windows/Android editing is a parity goal whose implementation will be assessed later.
- **Deferred past the first release (Amendment 5e):** attach files from the device and open/download them; support multiple attachments. Microsoft currently documents all file types and a 25 MB total upload limit per task. Use that as the parity baseline, not an unlimited-storage promise. Validate current Android arbitrary-file and shared-list attachment behavior.
- Separate due date from reminder date/time; include quick choices such as today/tomorrow/next week and a custom picker.
- Recurrence presets: daily, weekdays, weekly, monthly, yearly, and custom. Exact custom intervals, missed occurrences, next-instance generation, reminder propagation, and checklist reset require explicit behavior decisions.
- Natural-language recognition of dates, reminders, and repeats when creating tasks; Windows and English-language support are documented. Include enable/disable, reject recognized content, and retain/remove recognized words from the title. Cross-platform/language expansion is a later consistency decision.
- Per-task duplication, multiple importance levels, detailed progress percentages, nested subtasks, and task start dates are not established standalone parity requirements.

#### 2. Lists and groups — core parity

- Create, rename, reorder, customize, and delete lists. Choose colors/background images; support emoji-based list icons.
- Create/rename groups; add/remove lists; reorder/group lists; ungroup without deleting contained lists.
- Manual task ordering and sorting by importance, due date, added to My Day, alphabetic title, and creation date. Define ordering when changing sort mode; existing To Do disables manual repositioning while auto-sort is active.
- Show completed tasks and support an explicit completed-item visibility control as a usability requirement; exact existing platform settings need confirmation.
- Duplicate lists for reusable templates. This is documented on Windows and Web in To Do. Specify exactly which task fields, completion state, attachments, recurrence, and permissions duplication preserves; never accidentally retain sharing credentials.
- Print lists, including configurable steps and notes; support saving printable output to PDF. Printing is documented on Windows and Web in To Do; deliver it on macOS and Windows, and assess Android.
- Email/text representation of a list: acknowledged by Microsoft's retirement comparison, but exact platform support and field coverage remain unresolved. Distinguish sending a readable list from granting collaborative access.

#### 3. Smart views and daily planning — core parity

- Tasks/default inbox, My Day, Important, Planned, All, Completed, and Assigned to me for shared-list assignments.
- Planned views group scheduled tasks; make today, overdue, tomorrow, and later work easy to find. A separate Due Today view is documented in Outlook-hosted To Do, not uniformly verified in every standalone client; include due-today visibility without prematurely choosing duplicate navigation.
- Add existing/new tasks to My Day without moving or duplicating the original task. Tasks created directly in smart views have a real home in Tasks/default inbox.
- Midnight/day-boundary reset removes daily selection, not unfinished tasks. Keep unfinished work discoverable and offer suggestions.
- Include due-today auto-population in My Day, documented in Microsoft's later product announcement; do not promise an unconditionally empty morning view based on older onboarding docs.
- Provide suggestions, Important stars, smart-list visibility settings, and cross-list assignment views.
- Define timezone/day-boundary behavior and whether each preference/flag/reminder is personal or shared. My Day selection must remain personal even for a shared task.

#### 4. Search and settings — core parity plus consistency requirements

- Search task titles, notes, steps, and hashtags across lists and navigate from results to the matching task/detail.
- Light/dark/system appearance where supported, per-list themes, smart-view visibility, deletion confirmation, context menus, reminder notifications, shared-activity notifications, and natural-language-recognition settings.
- Account addition/switching on Windows and Android is documented; provide it on macOS too. Preserve data isolation and prevent writes under the wrong identity. Provider linking is a separate design decision; no automatic merged cross-account task view is implied.
- Accessible keyboard navigation and screen-reader workflows on macOS, Windows, and Android. Define an accessibility target and test matrix during design; documentation is not evidence of a specific existing WCAG certification.
- Language/date/time display preferences and a clear sync/pending/error indicator are proposed usability requirements. Full localization coverage is undecided.

#### 5. Family/shared lists — core parity and confirmed ownership requirements

- Invite named people by email and accept invitations into a shared list. A sign-in invitation is not an anonymous public-editing link; invitations always require the invitee to sign in with the invited provider account.
- Same-provider only: Microsoft members on owner OneDrive; Google members on owner Google Drive (Amendment 2).
- The member list shown in the app is the provider's permission list for the shared list. Changes made in the OneDrive or Google Drive web UI (adding or removing people) take effect in the app too.
- Accepting an invitation may need one explicit step per list from the invitee, such as opening the invitation link in the app or picking the list in the provider's file picker (see feasibility evidence). This is acceptable if the design gate keeps it to one step.
- Display owner and members; permit collaborators to add/edit/complete/reopen/delete tasks within granted permissions; assign/unassign a task to a list member, including oneself; show Assigned to me.
- Windows task entry supports @member assignment as documented To Do convenience. Moving an assigned task between lists removes assignment in To Do; specify equivalent safety behavior when changing list membership.
- Stop new joins, leave a list, remove members, and stop sharing. Explicit member removal and leaving are desired product requirements even where the reviewed public instructions did not settle exact To Do controls.
- Activity notifications for joins, task additions, completions, reopening, deletion, and assignment. Windows/Android shared-list notifications are documented; provide them on macOS too. In the first release, activity notifications are raised while the app runs, including hidden in the tray or menu bar on desktop, and best effort in the background on Android; changes not yet seen are shown after the cold-start sync (Amendments 4, 6).
- Every accepted write updates the one canonical list in the owner's drive. Collaborator caches, offline queues, and exports cannot become competing canonical copies.
- Automatic Family Link/Family Safety discovery is optional. Family subscription membership does not implicitly authorize access. Personal lists remain private, including from family organizers unless explicitly shared.
- Viewer/editor variants, owner transfer, granular permissions, multiple assignees, comments, detailed audit history, and notification digests are optional evaluation rather than presumed parity.
- Children's and supervised accounts (Google Family Link supervised accounts, Microsoft child accounts) are not supported (Amendment 3). Shared lists are for adult family members' accounts.
- Revocation must prevent future cloud access/accepted writes after provider authorization changes propagate. Already downloaded data cannot be guaranteed remotely erased.

#### 6. Platform experiences

- **macOS:** installable app with the same capabilities as Windows where the platform allows: keyboard shortcuts (Cmd equivalents), manual sync, notifications, natural-language task entry, account switching, list duplication/printing, rich-text notes, task assignment, offline access/editing, and clear sync/error state. Microsoft To Do's Mac app is a reference for platform conventions.
- **Web:** out of scope (Amendment 1). A Web client would require hosting.
- **Windows:** installable experience, keyboard shortcuts, manual sync, notifications, natural-language task entry, account switching, list duplication/printing, and task assignment. Documented shortcuts include Ctrl+N add task, Ctrl+L create list, Ctrl+T add to My Day, Ctrl+D complete, Ctrl+F search, Ctrl+R sync, and Ctrl+1 toggle compact sidebar. Assess current Windows widget integration. Windows 10 Live Tiles are a legacy surface, not a mandatory Windows 11 implementation requirement.
- **Android:** installable experience, offline task access/editing, account switching, multi-select/move/delete, reminders that fire while the app is closed and best-effort background shared-list notifications (Amendment 6), and a home-screen widget for My Day task entry/viewing and opening lists. Additional widget editing actions, share-sheet capture, launcher shortcuts, and quick-add notifications are desirable evaluation items, not verified current To Do parity.
- Native versus shared cross-platform packaging is not selected. The final packaging must meet approved OS integration, offline, and reminder requirements; a simple stack does not justify silently dropping those features.

#### 7. Portability, recovery, and privacy — additional requirements

- **First-release requirement (Amendment 3):** an in-app import from Microsoft To Do, so people can migrate before the To Do apps retire. Use supported interfaces while available; preserve supported lists/tasks/steps/notes/dates/recurrence/attachments and report exact imported, skipped, or unsupported fields.
- Do not promise full-fidelity migration of sharing links, members, assignments, group structures, ordering, or attachments before verifying the source mechanism. Microsoft's forthcoming retirement export is not yet specified and is not a migration guarantee.
- Portable structured export/import, readable list output, and backup/recovery. Exact formats and retention are architecture decisions.
- Deleted-item recovery independent of Outlook is a proposed improvement. Existing To Do restoration instructions rely on desktop Outlook Deleted Items, not a verified standalone recycle bin.
- Handle drive quota exhaustion, missing/externally edited files, revoked authorization, expired sessions, device loss, and offline pending changes with understandable recovery steps.
- Preserve user-owned canonical data and schema compatibility. Do not collect task contents in analytics/logs by default; detailed privacy/telemetry policy remains a later approval item.

#### 8. Microsoft ecosystem integrations — out of scope

Out of scope permanently (Amendment 3), not deferred: Outlook Tasks synchronization, flagged-email tasks, Outlook categories, email-to-task capture, Outlook calendar drag-and-drop, Planner-assigned tasks, Teams entry points, Microsoft Graph automation and Power Automate connectors, and Google-mail equivalents of any of these. Retired features (Cortana, Wunderlist migration, Windows 10 Live Tiles, classic Outlook-only task fields) are excluded too. The Microsoft To Do import in section 7 is not an ecosystem integration: it is a one-way migration into owner-drive storage.

#### 9. Unresolved product details — settle before implementation

Sharing granularity (one shared folder per list, or one family folder holding all shared lists) and the least OAuth scopes for owner and collaborator; recurrence semantics and custom repeat limits; date/timezone rules; title/note/step/list/member/attachment-count limits; duplicate-list field preservation; rich-text format interchange; offline attachment availability; reminder delivery and deduplication; sharing roles and propagation; conflict visibility/recovery; migration coverage; localization; and scale/performance targets. Capability sign-off is not approval to invent these answers. Retain them as explicit architecture/design decisions rather than quietly omitting the associated functionality.

### Selected official feature references

- Retirement and export: https://support.microsoft.com/en-us/planner/to-do-to-planner
- Task lifecycle/recovery: https://support.microsoft.com/en-us/todo/create-edit-delete-and-restore-tasks
- Steps/notes/tags: https://support.microsoft.com/en-us/todo/add-steps-importance-notes-tags-and-categories-to-your-tasks
- Attachments: https://support.microsoft.com/en-us/todo/add-files-to-your-tasks
- Dates/recurrence: https://support.microsoft.com/en-us/todo/add-due-dates-and-reminders-in-microsoft-to-do
- Natural-language capture: https://support.microsoft.com/en-us/todo/smart-due-date-reminder-recognition-in-microsoft-to-do
- My Day/suggestions: https://support.microsoft.com/en-us/todo/my-day-and-suggestions
- Due-today auto-population: https://techcommunity.microsoft.com/blog/to-doblog/microsoft-to-do-now-supports-auto-population-of-tasks-due-today-in-the-my-day-li/3690551
- Smart views: https://support.microsoft.com/en-us/outlook/calendar/manage-tasks-with-to-do-in-outlook
- Sort/search: https://support.microsoft.com/en-us/todo/sort-and-search-in-lists
- Groups: https://support.microsoft.com/en-us/todo/organize-your-lists
- Appearance: https://support.microsoft.com/en-us/todo/customize-your-lists
- Moves: https://support.microsoft.com/en-us/todo/move-tasks-between-or-within-lists
- Duplication: https://support.microsoft.com/en-us/todo/duplicating-lists-on-windows-and-web
- Printing: https://support.microsoft.com/en-us/todo/printing-lists-in-microsoft-to-do
- Sharing: https://support.microsoft.com/en-us/todo/create-and-share-lists
- Assignment: https://support.microsoft.com/en-us/todo/assign-tasks-in-shared-lists
- Shared notifications: https://support.microsoft.com/en-us/todo/get-notifications-for-shared-lists
- Account switching: https://support.microsoft.com/en-us/todo/using-multiple-accounts-with-microsoft-to-do
- Android widget: https://support.microsoft.com/en-us/todo/using-the-android-widget-with-microsoft-to-do
- Keyboard shortcuts: https://support.microsoft.com/en-us/todo/using-keyboard-shortcuts-in-microsoft-to-do
- Accessibility: https://support.microsoft.com/en-us/accessibility/todo/screen-reader-support-for-microsoft-to-do
- Offline guidance: https://support.microsoft.com/en-us/todo/important-updates-are-available-for-microsoft-to-do-apps
- Flagged email: https://support.microsoft.com/en-us/todo/using-microsoft-to-do-with-flagged-email-from-outlook
- Planner: https://support.microsoft.com/en-us/planner/see-planner-tasks-in-microsoft-to-do
- Graph/PST export mappings: https://learn.microsoft.com/en-us/graph/todo-concept-overview

### Synchronization acceptance requirements

The implementation mechanism is deliberately undecided. These outcomes are mandatory:

1. Two sessions adding different tasks concurrently retain both additions.
2. Two sessions editing different fields of one task preserve both changes where semantically compatible.
3. Conflicting edits to one field follow an explicit policy and converge across devices. First-release policy (Amendment 5c): the change with the latest UTC timestamp wins and the losing value is discarded.
4. Editing a task concurrently with its deletion does not accidentally resurrect it; deletion conflict behavior is explicit.
5. Offline edits remain locally pending, reconnect safely, and are not reported as committed to the owner drive until accepted there.
6. Retried requests do not duplicate tasks, steps, recurrence occurrences, or completion operations.
7. Concurrent completion of a recurring task produces the correct next occurrence once.
8. Concurrent ordering, task moves and step edits preserve referential integrity (attachments deferred, Amendment 5e).
9. A removed collaborator cannot commit queued changes after authorization is revoked. Explain the boundary for already downloaded copies.
10. Interrupted uploads, token expiry, quota exhaustion, throttling, and corrupted or externally edited files do not silently lose work.
11. Clock skew, date-only deadlines, timezone travel, daylight-saving changes, and My Day reset have defined behavior.
12. All active clients eventually converge on the same accepted owner-hosted list state.

Online sync responsiveness, scale targets, background delivery details (in the first release by Amendment 6; mechanisms in ADR 0004), conflict-resolution UI, retention, attachment caps, and exact permission scopes require explicit later decisions and tests; no latency or operating-cost guarantees are promised now.

### Feasibility evidence already established

- Google Drive's hidden appDataFolder cannot share files or folders. A collaborative Google-backed list therefore needs a shareable storage location, not that hidden folder alone. Source: https://developers.google.com/workspace/drive/api/guides/appdata
- OneDrive's app-folder documentation describes app-scoped storage and sharing contained files. Collaborator access and required permission scopes still need practical validation. Source: https://learn.microsoft.com/en-us/graph/onedrive-sharepoint-appfolder
- Google One family storage sharing does not automatically share family members' files. Source: https://support.google.com/googleone/answer/9004015?hl=en
- Supervised Google accounts have parental controls for third-party application access. Do not guarantee child sign-in or drive access before testing the supported consent flows. Source: https://support.google.com/families/answer/9204736?hl=en
- OneDrive personal accounts support invite-by-email sharing of a file or folder with read or write roles and required sign-in (Graph `driveItem: invite`). The drive root itself cannot be shared. Source: https://learn.microsoft.com/en-us/graph/api/driveitem-invite
- Microsoft's `sharedWithMe` API is deprecated and stopped returning data after November 2026, with no named replacement. A collaborator's app therefore cannot list lists shared with them; it needs the sharing link or item reference from the invitation (resolved with `GET /shares/{id}`). Source: https://learn.microsoft.com/graph/api/drive-sharedwithme
- Google Drive supports invite-by-email sharing (`permissions.create`). Under the non-sensitive `drive.file` scope, a file shared by someone else is visible to the collaborator's app only after they pick it once in the Google Picker; broader scopes are restricted and need Google verification and possibly a paid security assessment. Source: https://developers.google.com/workspace/drive/api/guides/api-specific-auth
- Neither provider offers server-free push change notifications (Graph webhooks and Drive watch channels need a public HTTPS endpoint). Without a server, clients detect changes by polling. Source: https://learn.microsoft.com/en-us/graph/change-notifications-delivery-webhooks
- A supported public third-party family-membership API has not been verified for either family product. Do not treat an indexed permission name or reverse-engineered endpoint as evidence of a supported integration.
- Microsoft's public notice confirms To Do app retirement on June 30, 2027, including personal accounts. The service/API has a separate retirement timeline, not yet announced. Classic Outlook Tasks is a separate continuing experience; it is not the standalone To Do app. Source: https://support.microsoft.com/en-us/planner/to-do-to-planner

### Todos and approval gates

1. Research and consolidate the official Microsoft To Do capability inventory, platform differences, legacy features, and retirement evidence.
2. Review the complete functionality specification with the user and record sign-off or requested amendments.
3. After functionality sign-off, compare stack, architecture, OAuth permissions, owner-hosted sharing, synchronization mechanisms, deployment, and operating costs. Validate high-risk provider assumptions before architecture sign-off (real-provider storage spikes may run later, before the first release; Amendment 7).
4. After architecture sign-off, design workflows, screens, accessibility, platform interactions, and conflict/recovery experiences for user approval.
5. Only after explicit implementation approval, build in coherent increments toward the full approved scope and verify behavior with targeted tests and cross-device/provider acceptance scenarios.

### Notes

Minimal infrastructure is a design goal, not a preselected architecture. Do not assume a single mutable JSON file, a file lock, or drive version history alone solves concurrency. Any auxiliary service must be discussed explicitly; it must not become a second authoritative task database. Reminders while an app is closed and reliable collaborative notification delivery would materially affect architecture and operating cost; Amendment 6 brings reminders and best-effort background notifications into the first release without a server, and server-based push stays out.

---

# Part C — Roadmap

Every item below is a GitHub issue worked through the harness (Part A2). Labels: `harness`,
`planning`, `feature`, `bug`, plus `gate:<name>`.

1. **Bootstrap (done in the first PR):** harness, gates, this plan.
2. **Factory setup and dogfood check:** owner setup (A7), then prove the loop on real issues: CI, review bot, `@claude`, gate checks, Windows onboarding, security scanning.
3. **Functionality gate:** owner reviews Part B; amendments land as PRs; owner flips the gate.
4. **Architecture gate:** stack and packaging comparison (macOS, Windows, Android), OAuth scopes, owner-hosted sharing on OneDrive and Google Drive, sync mechanism against the synchronization acceptance requirements, reminders while closed, distribution and signing, operating cost. High-risk provider assumptions validated with spikes; the real OneDrive/Drive storage spikes may run after this gate but before the first release (Amendment 7). Decisions as ADRs.
5. **Design gate:** workflows, screens, accessibility target, platform interactions, conflict/recovery UX.
6. **Implementation gate:** CI wired to the chosen stack, release pipelines per platform, then features in increments with tests and cross-device/provider acceptance scenarios. Epics, stories, tasks and their order are in [`docs/architecture/build-plan.md`](docs/architecture/build-plan.md).
