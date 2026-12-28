# 0007. Sharing roles

- Status: proposed (the owner has decided two parts on 2026-12-28: names saved in the list, and everyone invited can edit)
- Gate: design
- Spec references: PLAN.md Part B sections 5, 9; Amendments 2, 5d, 9; synchronization acceptance requirement 9

## Context
Section 9 leaves sharing roles open. The provider's file permissions are the only access list (Amendment 2), so a role can only be something the
provider enforces. Section 5 lists viewer/editor variants, owner transfer and finer permissions as optional, not parity.

## Options considered
1. Owner and members, where every member can edit. Matches To Do and what a family needs. **Proposed.**
2. Add "can view" to the invite window. Both providers offer it, but it adds a choice to every invitation.
3. Finer rights, such as "can add but not delete". The provider can't enforce them on one file, so the app would only pretend to.

## Decision (proposed)

| | Owner | Member |
|---|---|---|
| Add, change, complete, delete, restore and assign tasks | Yes | Yes |
| Change the list's name, colour, icon and background | Yes | Yes |
| Invite, cancel an invitation, remove people, stop sharing | Yes | No |
| Delete the list | Yes | No, can leave it |

- The owner is whoever's drive holds the list. Ownership can't be handed over in the first release; duplicating the list (ADR 0006) is the way round.
- If someone is given view-only access in the provider's website, the app respects it: the list is read-only for them and People shows "Can view". The
  app itself never offers that choice.
- If a member can re-share the file in the provider's website, those people appear in People like anyone else, and the owner can remove them. Where the provider
  lets the app switch re-sharing off, it does.
- The app stores no roles. The owner's app reads them from the provider each time People opens and at each sync.
- **What members can see (chosen by the owner, 2026-12-28; PLAN.md Amendment 9).** Graph [1] and Drive [2] give the full permission list only to the owner, or on Drive to people who can
  share, so a member's app can't read who else is in the list. So the owner's app writes a names-only copy (name, joined or not, "as of" date) into the
  list file. It is for display and assigning only; it is never read to decide access, so the provider stays the one access list (Amendment 2).
  A person without a name in the provider's data shows as the part of their address before the @.
- "Joined" and "left" come from a note that the member's app writes to its own inbox. They too are display only.

## Consequences and tests that prove it
- One less question when inviting. Any member can delete any task, so recovery (ADR 0008) matters more.
- Tests: editing the names-only copy by hand changes nobody's access; a member's app offers no owner action, and the mock drive refuses one if tried; view-only access gives a read-only list; people added or
  removed in the provider's website show up after the next sync.

## Sources
- [1] https://learn.microsoft.com/en-us/graph/api/driveitem-list-permissions
- [2] https://developers.google.com/workspace/drive/api/reference/rest/v3/files
