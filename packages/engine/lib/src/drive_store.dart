import 'dart:typed_data';

/// What the engine needs from OneDrive or Google Drive, and no more (ADR 0002).
///
/// One object is one signed-in person on one device. Every method can throw a [DriveException].
/// All backends pass the tests in `test/support/drive_contract.dart`; where the two real drives
/// differ, the comments here say so and the engine must cope with both.
abstract interface class DriveStore {
  /// The provider's stable ID of the signed-in person.
  String get memberKey;

  /// Whether [write] refuses a write based on an old version. If not (Google Drive), two people
  /// writing at once can overwrite each other, and only reading back shows it.
  bool get hasConditionalWrites;

  /// The drive's own clock. Deadlines such as the 30 days for deleted things use it, as a
  /// device's clock can be wrong.
  Future<DateTime> now();

  /// A cheap look at one file or folder, to see whether it changed.
  Future<DriveItem> info(String id);

  /// What is in [folderId], or in the app's own folder. Only files this person's app may see: on
  /// Google those it made and those the person picked.
  Future<List<DriveItem>> children([String? folderId]);

  Future<DriveContent> read(String id);

  /// Replaces the whole content and returns its new [DriveItem.version]. A reader sees the old or
  /// the new content, never a mix.
  ///
  /// With [hasConditionalWrites] and [ifVersion], throws [DriveVersionChanged] if the file no
  /// longer has that version. Otherwise nothing is checked, so also without a version to pass, the
  /// write can overwrite someone else's and has to be read back.
  Future<String?> write(String id, Uint8List bytes, {String? ifVersion});

  /// Makes a file in [folderId], or in the app's own folder. Never replaces one: if the name is
  /// taken, OneDrive throws [DriveNameTaken] and Google Drive makes a second file with that name.
  /// Before a retry, look with [children].
  Future<DriveItem> createFile(
    String name,
    Uint8List bytes, {
    String? folderId,
  });

  /// Like [createFile].
  Future<DriveItem> createFolder(String name, {String? folderId});

  /// Who has access besides the owner, given on [id] itself, also open invitations and access given
  /// on the provider's website. Only the owner may ask: a OneDrive member would get only their own
  /// access back, so the store checks whose drive it is.
  Future<List<DriveGrant>> grants(String id);

  /// Gives the person with [address] access to [id] and to what is in it, or changes their role.
  /// They can't share it further where the provider allows switching that off (ADR 0007).
  Future<DriveGrant> grant(String id, String address, DriveRole role);

  /// Ends the access or open invitation [grantId], given on [id] itself. No error if there is none.
  /// The provider can take minutes to refuse the person (spike SY5).
  Future<void> revoke(String id, String grantId);

  /// Opens an invitation's [DriveGrant.link] and returns the shared file or folder. On Google the
  /// person has to pick the file as well; until then this throws [DriveNotFound].
  Future<DriveItem> openInvitation(String link);

  /// Files in this person's own drive that changed since [cursor], whoever changed them. Without a
  /// cursor there are no changes, only a cursor to start from. A change can show up late.
  Future<DriveChanges> changes([String? cursor]);

  /// Moves an own file or folder to the drive's recycle bin. Until [restore] nobody can find it.
  /// Google still opens such files, so its store has to check.
  Future<void> trash(String id);

  /// Brings it back with the same ID, content and access. Throws [DriveNotFound] if it is gone for
  /// good. No error if it isn't in the recycle bin.
  ///
  /// Not proven for either drive: spikes SY8 (Google) and SY9 (OneDrive, which may also need a
  /// permission the app doesn't ask for, and then throws [DriveForbidden]).
  Future<void> restore(String id);
}

enum DriveRole { read, write }

class DriveItem {
  const DriveItem({
    required this.id,
    required this.name,
    required this.isFolder,
    required this.version,
    required this.mayWrite,
    this.changedBy,
  });

  final String id;
  final String name;
  final bool isFolder;

  /// Differs whenever the content does, and sometimes when it doesn't. Only good for comparing.
  ///
  /// Null if the drive gives none that can be trusted (spikes SY2, SY6). Then only the content
  /// tells whether it changed, and a write can't be made to depend on it.
  final String? version;

  /// Whether this person may change the content. Null if the drive doesn't say without another
  /// request: then a refused [DriveStore.write] tells.
  final bool? mayWrite;

  /// The provider's ID of who last changed the content: the [DriveStore.memberKey], if spike SY4
  /// confirms it for OneDrive. Null if the drive doesn't say.
  final String? changedBy;
}

class DriveContent {
  const DriveContent(this.bytes, this.version);

  final Uint8List bytes;

  /// See [DriveItem.version]. Never newer than [bytes]: a change would then be missed for good. A
  /// store that needs two requests asks for the version first.
  final String? version;
}

/// Access to a file or folder for one person, or for anyone who has a link.
class DriveGrant {
  const DriveGrant({
    required this.id,
    required this.role,
    this.memberKey,
    this.address,
    this.name,
    this.link,
    this.isForAnyone = false,
  });

  /// The provider's ID of this access, for [DriveStore.revoke].
  final String id;
  final DriveRole role;

  /// Null while the provider doesn't know who it is: some invitations before they are accepted, and
  /// access for anyone.
  final String? memberKey;

  /// Null if the provider doesn't give it.
  final String? address;

  /// As the provider gives it, if it does.
  final String? name;

  /// The invitation to send to the person, if there is one.
  final String? link;

  /// Whether everyone with the link has access. The app never gives this, but the owner can on the
  /// provider's website, and has to be told that the list isn't private.
  final bool isForAnyone;
}

class DriveChanges {
  const DriveChanges({
    required this.ids,
    required this.cursor,
    this.lookAtEverything = false,
  });

  /// Files and folders that were made, written, moved to the recycle bin or brought back. There can
  /// be more, such as the folder of a changed file.
  final Set<String> ids;

  /// To pass in the next time.
  final String cursor;

  /// The old cursor is no longer any good, so [ids] says nothing.
  final bool lookAtEverything;
}

/// Everything that can go wrong, the same for all drives.
sealed class DriveException implements Exception {
  const DriveException();
}

/// It isn't there, or this person has no access (any more): Google doesn't say which, and OneDrive
/// can answer with either this or [DriveForbidden].
class DriveNotFound extends DriveException {
  const DriveNotFound();
}

/// This person may not do this: their access was removed, or is for reading only.
class DriveForbidden extends DriveException {
  const DriveForbidden();
}

/// Someone else wrote the file first. Nothing was changed.
class DriveVersionChanged extends DriveException {
  const DriveVersionChanged();
}

class DriveNameTaken extends DriveException {
  const DriveNameTaken();
}

/// The provider won't share with this address.
class DriveAddressRefused extends DriveException {
  const DriveAddressRefused();
}

/// The owner's drive is full. Nothing was changed.
class DriveFull extends DriveException {
  const DriveFull();
}

/// The provider asks to slow down.
class DriveThrottled extends DriveException {
  const DriveThrottled({this.retryAfter});

  /// Null if it doesn't say how long: then wait longer each time.
  final Duration? retryAfter;
}

/// The person has to sign in again.
class DriveSignInExpired extends DriveException {
  const DriveSignInExpired();
}

/// No answer, or an error on the provider's side: offline, cut off, or an answer like 502. A write
/// may or may not have happened.
class DriveUnreachable extends DriveException {
  const DriveUnreachable();
}
