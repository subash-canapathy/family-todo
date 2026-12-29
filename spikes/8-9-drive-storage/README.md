# Spike 8-9: shared lists on real OneDrive and Google Drive

- Issues: #8 (OneDrive / Microsoft Graph), #9 (Google Drive)
- Informs: [ADR 0002](../../docs/decisions/0002-sync-mechanism.md) (sync and storage backends), [ADR 0001](../../docs/decisions/0001-cross-platform-stack.md) (ST2, real-account legs)
- Status: **not run; deferred to the release gate** (PLAN.md Amendment 7, 2026-12-18). App work proceeds on `MockDriveStore` until these pass.

## Questions
The spike IDs are in [sync-design.md](../../docs/architecture/sync-design.md#spikes-fold-into-8-onedrive-and-9-drive). The pass rules and fallbacks are in [ADR 0002](../../docs/decisions/0002-sync-mechanism.md#if-a-drive-test-fails).

| Spike | Provider | Question in one line |
|---|---|---|
| SY1 | OneDrive | Does a stale `if-match` get 412 on simple `PUT /content` and on upload sessions? |
| SY2 | Drive | Is `If-Match` ignored on `files.update`, and do `version` / `headRevisionId` reveal interleaved writes? |
| SY3 | Drive | Under `drive.file`: does a folder pick expose its children; can a member pick `list.json` and their inbox in one Picker session; who owns a file a member creates in the owner's folder? |
| SY4 | OneDrive | Folder shared read and one child shared write: does personal OneDrive enforce both? Which stable user ID matches the permission, and is it the one in `lastModifiedBy`? Does the invitation link open through `/shares`? Is `Files.ReadWrite` enough for the member, or is `.All` needed ([ADR 0013](../../docs/decisions/0013-permissions-and-google-testing-status.md))? |
| SY5 | both | After the owner removes a member, how long until the member's writes get 403/404? |
| SY6 | both | Poll cost and coverage: Graph item GET on another user's drive, delta on a shared folder, Drive `changes.list` on picked files. |
| SY7 | both | Is a content write cut off mid-upload always old or new, never partial? |
| SY8 | Drive | After trash and restore, does `list.json` keep its ID and the member's Picker grant? |
| SY9 | OneDrive | With `Files.ReadWrite` alone, can the app bring a list's folder back from the recycle bin, with the same ID and the member's access? |
| ST2 (part) | both | Desktop loopback PKCE with two accounts per provider; refresh tokens survive a restart in the OS keychain. Android and Windows legs run with the app at the implementation gate. |

## Method (planned)
A small throwaway Dart command-line tool in this folder, run on the owner's Mac. It uses only `dart:` libraries, so it needs no package manifest.
- Sign-in: interactive OAuth in the system browser, auth code + PKCE with a loopback redirect. Microsoft uses the `consumers` authority; Google uses a Desktop client.
- Tokens: refresh tokens only in the macOS Keychain, never in files or logs.
- One process holds both the owner and member tokens, so revocation (SY5) and polling (SY6) can be timed without people in the loop.
- **Safety on real drives:** everything is created inside one `FamilyToDo-Spike` folder. The tool records the IDs it creates and only ever modifies or deletes those. `cleanup` deletes the folder and the member-created files, then removes the Keychain entries.
- Raw logs stay local and ignored by git (they contain email addresses). Only redacted results are written back to this README.

## Setup needed before the run (owner)
Deferred by the owner on 2026-12-18; nothing below exists yet.
1. **Accounts.** Owner side: the owner's personal Microsoft and Google accounts. Member side: one more account per provider, ideally fresh test accounts. No addresses are committed here.
2. **Microsoft Entra app.** New app registrations must live in a directory since June 2024 ([Microsoft Q&A](https://learn.microsoft.com/en-us/answers/questions/1663127/question-regarding-notification-about-being-requir)), so a personal account needs a free Azure sign-up first.
   - Entra ID > App registrations > New registration: name `Family ToDo (dev)`, account type **Personal Microsoft accounts only**, redirect **Public client/native** `http://localhost`.
   - API permissions (Microsoft Graph, delegated): `Files.ReadWrite`, `offline_access`, `openid`, `profile`. Sign in with these alone first, on an account that has never used the app. Add `Files.ReadWrite.All` or `User.Read` only if SY4 fails without them (ADR 0013). `Tasks.Read` is asked separately, by the import tool (build plan 10.3a). No client secret.
   - The Application (client) ID may be committed; it is a public client.
3. **Google Cloud project.** Enable Google Drive API and Google Picker API. Google Auth Platform: External, Testing, both Gmail accounts as test users, scope `drive.file`. Create a **Desktop app** OAuth client and an API key restricted to the Picker API; note the project number. Keep the client secret and API key in a local, git-ignored config file.

## Result
Not run yet.
