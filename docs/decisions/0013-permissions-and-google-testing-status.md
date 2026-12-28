# 0013. Permissions the app asks for, and leaving Google's Testing status

- Status: proposed (the owner accepts it by merging the pull request that adds it)
- Gate: architecture (PLAN.md Part B section 9, settled in phase 0 of the build plan, task 0.3b)
- Spec references: PLAN.md Part B sections 4, 5, 7, 9; Amendments 2, 3, 7, 11; ADRs 0002, 0003, 0007, 0009; issue #76

## Context
Section 9 leaves two things open: one shared folder per list or one for the whole family, and the fewest permissions for owner and member.
ADR 0003 adds a third: while Google counts the app as "Testing", every Google user has to sign in again each week.

**V** = an official page says so. **U** = not proven, with the drive test that decides it. **C** = users report it. All read in December 2026.

- **Microsoft's own pages disagree about shared files.** One says that for personal accounts `Files.ReadWrite` also covers files shared with the person [1]. Another, about a list of shared items that Microsoft has since retired, says those can't
  be opened without a permission ending in `.All` [2]. Opening an invitation link needs only `Files.ReadWrite` [3]. (V, but contradictory; SY4)
- **Microsoft's app-folder permission** (`Files.ReadWrite.AppFolder`) covers one folder in the person's own drive [4] (V). Since August 2026 developers report that it fails for apps that are new to an account, while
  `Files.ReadWrite` works; no fix had been confirmed by October 30 [5] (C).
- **Google's `drive.file`** covers files the app made or the person picked. It is "non-sensitive"; every wider Drive permission that would do is "restricted" [6] (V). It is enough for inviting [7], for the change feed [8] and for the
  person's name and address [9] (V). Google's file window can't be combined with any other permission [10] (V).

## Options considered

**Folders**
1. **One folder per list.** A person is invited to exactly one list, and removing them touches only that list. It is already the layout in ADR 0002. **Chosen.**
2. One family folder. One invitation for everything, but every member would see every list in it, and sections 5 and 9 want each list shared by itself.

**Microsoft**
1. `Files.ReadWrite.AppFolder`. The narrowest, but it doesn't reach a list in someone else's drive, and new apps may not work with it.
2. **`Files.ReadWrite`, and `Files.ReadWrite.All` only if SY4 shows that members need it, asked when they join their first list.** **Chosen.**
3. `Files.ReadWrite.All` from the start. Certain to be enough, but asks everyone for more than most need.

**Google**
1. **`drive.file` alone.** **Chosen.**
2. `drive`. Members wouldn't have to pick files, but the app could read the whole Drive, and Google would have to verify it as a restricted app.

## Decision

### Permissions

| Who, when | Microsoft | Google |
|-----------|-----------|--------|
| Everyone, at sign-in | `Files.ReadWrite`, `offline_access`, `openid`, `profile` | `drive.file` |
| Owner, when inviting or removing people | Nothing more | Nothing more |
| Member, when joining a list | Nothing more. *To be confirmed by 12.2 (SY4)*; otherwise `Files.ReadWrite.All`, asked at the first Join | Nothing more; `drive.file` again, through Google's file window |
| Anyone, when an import from To Do starts | `Tasks.Read` | Signs in to Microsoft with `Tasks.Read`, `offline_access`, `openid` and `profile` only. No file permission |

- `offline_access` keeps the person signed in. `openid` and `profile` give the name and address of the account, so the app doesn't ask for `User.Read`. The ID used for `memberKey` comes from
  the owner field of the person's own drive. *To be confirmed by 12.2 (SY4)*; otherwise `User.Read` is added at sign-in (steps in ADR 0002).
- On Google the name, address and ID come from Drive itself, so no profile permission is asked for.
- The app never asks for a permission before the step that needs it, and never for mail, contacts, calendar or work accounts.
- **`Files.ReadWrite` would let the app reach every file in the person's OneDrive.** The app limits itself to its own folder and joined lists. `OneDriveStore` therefore only accepts
  file IDs from inside that folder or from a joined list, and the link of an invitation the person is opening. A test proves that it refuses all others. The sign-in screen and `PRIVACY.md` say both halves plainly: what Microsoft allows, and what the app does.
- Adding any permission later needs a new ADR.

### Leaving Google's "Testing"
In Testing, a sign-in ends after seven days and only listed test users (100 at most) can sign in [11] (V). In production neither applies. Then a sign-in ends when it isn't used for six months or
the person takes it back, among other reasons [12] (V). Because `drive.file` is non-sensitive, neither the verification for sensitive permissions nor a security assessment is needed [6] (V).

1. The tests in March run in Testing. Signing in again each week is fine there.
2. Before the nightly tests and the family trial (task 13.1b), the app's page at Google gets a home page and a privacy policy, and the owner presses **Publish app**. Google says both links are required for a production
   app [13] (V), and developers report the button stays off without them [14] (C). First try: this repository's README and `PRIVACY.md` on GitHub, as the owner decided for ADR 0003.
3. Everyone signs in once more. *To be confirmed by 13.1b:* a sign-in made with the test tool from 12.2b still works after eight days.
4. The app's name appears on Google's sign-in page only after a "brand verification". Without it people see just a web address [13] (V). That check needs a web address we can prove is ours [15] (V), which github.com is not.
   **If Google refuses the GitHub links, or the sign-in page would confuse the family, the same two texts are published with GitHub Pages**, at the owner's own free `github.io` address. By accepting this ADR the
   owner allows GitHub Pages for these two fixed pages only. They hold no user data and the app never calls them. This replaces the sentence in ADR 0003 that no Pages site is needed now.
5. If Google still refuses to publish, the app stays in Testing for the trial: up to 100 listed people, a weekly sign-in, and nothing lost, because changes wait on the device. Task 13.1b then counts as done, the nightly Google tests need a
   new sign-in each week, and the owner decides whether 1.0 can ship like that.

### Microsoft has no such status
- Publisher verification isn't open to us: it needs a verified partner account [16] (V). The permission page may call the app unverified. SY4 records what a personal account sees, and the guide (13.2a) shows it.
- Microsoft's documented lifetime for a sign-in is 90 days [17]. The page doesn't mention personal accounts (U), so the app must handle an earlier end, as it does for any expired sign-in.

## Consequences and tests that prove it
- **On Google, sign-in and each Join are separate trips to the browser,** because the file window is part of Google's permission page and opens once per list.
- If SY4 needs the wider permission, one sentence before the first Join explains it, in `onboarding.md` and `sharing.md`. Someone who refuses keeps their own lists and can't join.
- 12.2 runs SY4 with `Files.ReadWrite` alone first, on an account that has never used the app, because the reported failures concern new apps only.
- Tests: the list of permissions requested at each step equals the table; the file-ID check above; permission refused at sign-in, at Join and at import; an ended sign-in keeps waiting changes (Req 5, Req 10).
- `PRIVACY.md` (13.1a) names each permission in the table and why it is asked.

## Sources (read December 2026)
- [1] https://learn.microsoft.com/en-us/onedrive/developer/rest-api/concepts/permissions_reference
- [2] https://learn.microsoft.com/en-us/graph/api/drive-sharedwithme
- [3] https://learn.microsoft.com/en-us/graph/api/shares-get
- [4] https://learn.microsoft.com/en-us/graph/onedrive-sharepoint-appfolder
- [5] (C) https://learn.microsoft.com/en-us/answers/questions/5983388/personal-onedrive-newly-consented-apps-get-403-acc
- [6] https://developers.google.com/workspace/drive/api/guides/api-specific-auth
- [7] https://developers.google.com/workspace/drive/api/reference/rest/v3/permissions/create
- [8] https://developers.google.com/workspace/drive/api/reference/rest/v3/changes/list
- [9] https://developers.google.com/workspace/drive/api/reference/rest/v3/about/get
- [10] https://developers.google.com/workspace/drive/picker/guides/desktop-mobile-picker
- [11] https://support.google.com/cloud/answer/15549945
- [12] https://developers.google.com/identity/protocols/oauth2
- [13] https://support.google.com/cloud/answer/15549049
- [14] (C) https://discuss.google.dev/t/oauth-drive-file-publish-app-disabled-despite-saved-required-branding-fields/414446
- [15] https://developers.google.com/identity/protocols/oauth2/production-readiness/brand-verification
- [16] https://learn.microsoft.com/en-us/entra/identity-platform/publisher-verification-overview
- [17] https://learn.microsoft.com/en-us/entra/identity-platform/refresh-tokens
