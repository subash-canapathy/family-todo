# Sharing

- Gate: design (in progress), issue #52. Status: **proposed**, for the owner to review.
- Spec: PLAN.md Part B section 5; Amendments 2, 3, 5d, 6. Decision: [ADR 0007](../decisions/0007-sharing-roles.md) (proposed).
- Compared with captures d18, d22, m14 in the [reference walkthrough](reference-walkthrough.md).
- Mock-ups: "Sharing a list", "Joining a list", "Changes while you were away", "Access removed".
- **Not proven yet:** how each provider's invitations, links and permissions behave for real is checked by spikes SY3 to SY5 before release (Amendment 7).
  Steps that depend on them are marked †.

To Do shares through a link that anyone with an account can use. We invite named people instead, and the drive decides who gets in (Amendment 2).

## Inviting

1. The owner chooses Share in the list's header. The window says in one sentence what people will be able to do, and that they see nothing else in the drive.
2. Type an email address and choose Invite. It has to be an account of the same kind: Microsoft for lists in OneDrive, Google for lists in Google Drive. The
   window says which.
3. The provider emails the invitation. The person appears at once as "Invited, has not joined yet".

- The first time only, a short note explains that Outlook.com and Gmail addresses are typical, but other addresses work if they belong to such an account.
- "Copy invitation" gives a short text with the link and what to do, to send in any messaging app. The link works only for the invited person's account †.
- Inviting needs a connection. Offline, the button is off and says why.
- The built-in Tasks list can't be shared; Share isn't shown there.

| Problem | What it says |
|---------|--------------|
| Not an email address | "Check the address" beside the field |
| Already in the list | "Daniel is already in this list" |
| The provider refuses the address | "OneDrive couldn't invite this address. It needs to be a Microsoft account" |
| Sharing limit or block by the provider | The provider's reason in plain words, and "Try again later" |

## Joining

Neither provider lets the app find out by itself what others have shared, so joining takes one step per list.

| | OneDrive | Google Drive |
|---|---|---|
| The step | Copy the link from the invitation and paste it in **Join a list** † | Choose the list in Google's own file window, opened from **Join a list** † |
| Then | The app shows the list's name, who shared it and how many tasks, and a Join button | Same |

- **Join a list** is in the New list menu, in the Lists page on phones, and on the first-run screens. If the app opens with an invitation link just copied, it offers to use it
  after asking; it never reads the clipboard unasked.
- After joining on one device, the list appears on the person's other devices by itself.
- Signed in with a different account from the invited one: "This list was shared with another account", with Switch account and Add account.
- A link that no longer works: "This invitation was cancelled or the list was deleted. Ask Maya to invite you again", using the name only if it is known.

## People

Share becomes **People** for members. It shows the owner first, then members, then invitations. The list is read from the drive each time, so changes made in the OneDrive or Google
Drive website show here too.

- "Invited" turns into a normal entry once that person's app has joined. A person added in the drive's website also shows as invited until then.
- Names and pictures come from the provider. If there is no name, the email address is used.
- Offline, the last known people are shown with "May be out of date".

## Assigning

- From the details, the task menu, several selected tasks, or by typing @ while adding. One person per task, including yourself. Only people who have joined can be chosen.
- The person's initials show on the row. The task appears in their Assigned to me, and they get a notification.
- Assigning does not set a reminder for them; reminders are personal (Amendment 6c).

## Leaving, removing, stopping

| Action | Who | Question asked | Result |
|--------|-----|----------------|--------|
| Cancel an invitation | Owner | None; can invite again | The link stops working |
| Remove a person | Owner | "Remove Daniel? They keep any copy already on their devices. Their changes stay in the list." | They lose access as soon as the provider applies it, usually within minutes † |
| Stop sharing with everyone | Owner | Names everyone who loses the list | The list becomes private; all invitations end |
| Leave the list | Member | "Leave Groceries? You'll need a new invitation to come back." | It leaves their app at once, and their access ends where the provider lets a member do that †; otherwise People shows the owner "Daniel left" with Remove |

- Tasks assigned to someone who has gone show "Former member" until reassigned.
- Someone removed while the app is open sees "Groceries is no longer shared with you". If changes were not saved, it says how many and offers to copy them as text
  before they are deleted from the device. Their own reminders on that list stop.

## Notifications about others' changes

- What: someone joined, added, completed, reopened or deleted a task, or assigned one to you. Never your own changes. More than three at once become one: "Daniel
  made 5 changes in New Year dinner".
- Desktop shows them while the app runs, also from the tray or menu bar. Android does its best in the background, which can be late (Amendment 6). Settings says so.
- Settings has one switch for all of them, and each shared list has its own Mute in its menu. "Assigned to you" is separate, so a muted list can still tell you about your own tasks.
- Opening the app after a break shows **While you were away** once: changes grouped by list, newest first, then never again. It is left out if there is nothing to say, and stays
  reachable from a shared list's menu as "Recent changes" for 30 days.

## Keyboard and screen readers

The window keeps focus inside and starts in the email field; Enter invites. After inviting, the result is announced ("Sam invited") and the field clears for the next address. Each Remove
button is read with the name: "Remove Daniel". The dashed ring around invited people is backed by the words "has not joined yet".

## Open questions for the owner

1. Everyone you invite can edit, with no view-only choice (proposed in ADR 0007). Fine for your family?
2. Should activity notifications start switched on (proposed), or only "Assigned to you"?
