import 'mock_drive.dart';

/// Something that goes wrong for a while. Turn it on with [MockDrive.fail].
enum MockFault {
  /// Nothing reaches the drive.
  unreachable,

  /// The drive does what was asked, but its answer never arrives.
  answerLost,

  /// Everything is asked twice, as when a retry follows a request that did arrive. The app gets
  /// the second answer: on OneDrive that can say "outdated" about the app's own write.
  repeated,

  /// Asked to slow down, with [MockDrive.fail]'s `retryAfter` or without saying how long.
  throttled,

  /// Nothing can be written or made.
  full,

  /// Nothing works until the person signs in again.
  signInExpired,

  /// The connection drops in the middle of a write. The old content stays, unless
  /// [FailedDriveTest.partialWrites] is on.
  cutOffWrite,

  /// Half of the content arrives. The file itself is fine.
  damagedRead;

  bool affects(MockRequestKind kind) => switch (this) {
    full => switch (kind) {
      MockRequestKind.write ||
      MockRequestKind.createFile ||
      MockRequestKind.createFolder => true,
      _ => false,
    },
    cutOffWrite =>
      kind == MockRequestKind.write || kind == MockRequestKind.createFile,
    damagedRead => kind == MockRequestKind.read,
    _ => true,
  };
}

/// The methods of a drive.
enum MockRequestKind {
  now,
  info,
  children,
  read,
  write,
  createFile,
  createFolder,
  grants,
  grant,
  revoke,
  openInvitation,
  changes,
  trash,
  restore,
}

/// What a real drive may turn out to do, from "If a drive test fails" in ADR 0002. The name in
/// front of each comment is the drive test.
///
/// Results where that table says "owner decides" have no switch: they need a new ADR first. Nor
/// has what only a real sign-in can show, such as a permission that is too small for members.
enum FailedDriveTest {
  /// SY1: a write based on an old version is accepted.
  noConditionalWrites({MockDriveMode.graphLike}),

  /// SY2: version numbers can't be trusted, so there are none.
  noVersions({MockDriveMode.driveLike}),

  /// SY2: for 30 seconds after a write, the first read and then every second one gives the content
  /// before it.
  oldReads({MockDriveMode.driveLike}),

  /// SY3: only one file can be picked at a time.
  pickOneByOne({MockDriveMode.driveLike}),

  /// SY3: a pick counts only on the device it was made on.
  pickPerDevice({MockDriveMode.driveLike}),

  /// SY4: access given on a file has no effect if its folder is shared with the same person.
  noFileRightsInSharedFolder({MockDriveMode.graphLike}),

  /// SY4: access given on a file never has an effect, only access given on a folder.
  noFileRights({MockDriveMode.graphLike}),

  /// SY4: others see a person under another ID than the person's own app does.
  otherMemberKeys({MockDriveMode.graphLike}),

  /// SY4: others see a person under another ID until the person has accepted an invitation.
  memberKeysChange({MockDriveMode.graphLike}),

  /// SY4: the link of an invitation counts as accepting it, but doesn't lead to the file.
  linksDontOpen({MockDriveMode.graphLike}),

  /// SY5: a removed person keeps access for 40 minutes.
  slowRemoval({MockDriveMode.graphLike, MockDriveMode.driveLike}),

  /// SY5: a removed person keeps access.
  noRemoval({MockDriveMode.graphLike, MockDriveMode.driveLike}),

  /// SY6: there is no version on someone else's file.
  noVersionForMembers({MockDriveMode.graphLike, MockDriveMode.driveLike}),

  /// SY6: the list of changes leaves out what others changed.
  changesMissOthers({MockDriveMode.graphLike, MockDriveMode.driveLike}),

  /// SY7: a write that is cut off leaves half of the new content.
  partialWrites({MockDriveMode.graphLike, MockDriveMode.driveLike}),

  /// SY8: after coming back from the trash, a file must be picked again.
  restoreLosesPicks({MockDriveMode.driveLike}),

  /// SY9: only the website can bring something back, see [MockDriveStore.restoreOnWebsite].
  noRestore({MockDriveMode.graphLike}),

  /// SY9: what comes back is the same, but access given on it is gone.
  restoreLosesAccess({MockDriveMode.graphLike}),

  /// SY9: what comes back has new IDs, and access given on it is gone.
  restoreMakesCopy({MockDriveMode.graphLike});

  const FailedDriveTest(this.modes);

  /// The drives this can happen on.
  final Set<MockDriveMode> modes;
}
