import 'dart:io';

import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:family_todo_engine/mock_drive.dart';
import 'package:test/test.dart';

import 'support/drive_contract.dart';

const people = [
  MockPerson('priya', name: 'Priya Rao', address: 'priya@example.com'),
  MockPerson('daniel', name: 'Daniel Chen', address: 'daniel@example.com'),
];

/// Priya's list folder on a drive, with Daniel invited to read the folder and write the file.
class Setup {
  Setup(this.mode, [this.failed = const {}]);

  final MockDriveMode mode;
  final Set<FailedDriveTest> failed;
  DateTime time = DateTime.utc(2027, 1, 6, 12);
  late final drive = MockDrive.inMemory(
    mode: mode,
    people: people,
    clock: () => time,
    failedTests: failed,
  );
  late final owner = drive.signIn('priya');
  late final member = drive.signIn('daniel');
  late final String folder;
  late final String list;
  late final DriveGrant given;

  Future<Setup> share({bool pick = true}) async {
    folder = (await owner.createFolder('list')).id;
    list = (await owner.createFile(
      'list.json',
      bytesOf('one!'),
      folderId: folder,
    )).id;
    await owner.grant(folder, 'daniel@example.com', DriveRole.read);
    given = await owner.grant(list, 'daniel@example.com', DriveRole.write);
    if (pick) {
      await member.pick([folder]);
      await member.pick([list]);
    }
    return this;
  }
}

void main() {
  const graph = MockDriveMode.graphLike;
  const google = MockDriveMode.driveLike;

  group('MD-13 fault:', () {
    /// Turns [fault] on for one request and off again.
    void faultTest(
      MockFault fault,
      Future<void> Function(Setup on) check, {
      List<MockDriveMode> modes = MockDriveMode.values,
    }) {
      for (final mode in modes) {
        test('${fault.name}, ${mode.name}', () async {
          final on = await Setup(mode).share();
          on.drive.fail(fault, times: 1);
          await check(on);
          // It happened once and is over.
          await on.owner.write(on.list, bytesOf('after'));
          expect(await textOf(on.owner, on.list), 'after');
        });
      }
    }

    faultTest(MockFault.unreachable, (on) async {
      await expectLater(
        on.owner.write(on.list, bytesOf('two')),
        throwsA(isA<DriveUnreachable>()),
      );
      expect(await textOf(on.owner, on.list), 'one!');
    });

    faultTest(MockFault.answerLost, (on) async {
      await expectLater(
        on.owner.write(on.list, bytesOf('two')),
        throwsA(isA<DriveUnreachable>()),
      );
      expect(await textOf(on.owner, on.list), 'two');
    });

    faultTest(MockFault.repeated, modes: [graph], (on) async {
      final before = (await on.member.info(on.list)).version;
      on.drive
        ..clearFaults()
        ..fail(MockFault.repeated, times: 1);
      await expectLater(
        on.owner.write(on.list, bytesOf('two'), ifVersion: before),
        throwsA(isA<DriveVersionChanged>()),
      );
      expect(await textOf(on.owner, on.list), 'two');
    });

    faultTest(MockFault.repeated, modes: [google], (on) async {
      await on.owner.createFile('new', bytesOf('x'), folderId: on.folder);
      final names = [
        for (final item in await on.owner.children(on.folder)) item.name,
      ];
      expect(names, ['list.json', 'new', 'new']);
    });

    faultTest(MockFault.throttled, (on) async {
      await expectLater(
        on.owner.now(),
        throwsA(
          isA<DriveThrottled>().having((e) => e.retryAfter, 'wait', null),
        ),
      );
      const wait = Duration(seconds: 30);
      on.drive.fail(MockFault.throttled, times: 1, retryAfter: wait);
      await expectLater(
        on.owner.now(),
        throwsA(
          isA<DriveThrottled>().having((e) => e.retryAfter, 'wait', wait),
        ),
      );
    });

    faultTest(MockFault.full, (on) async {
      expect(await textOf(on.owner, on.list), 'one!', reason: 'can be read');
      await expectLater(
        on.member.write(on.list, bytesOf('two')),
        throwsA(isA<DriveFull>()),
      );
      expect(await textOf(on.owner, on.list), 'one!');
      on.drive.fail(MockFault.full, times: 2);
      await expectLater(
        on.owner.createFile('new', bytesOf('x')),
        throwsA(isA<DriveFull>()),
      );
      await expectLater(
        on.owner.createFolder('new'),
        throwsA(isA<DriveFull>()),
      );
    });

    faultTest(MockFault.signInExpired, (on) async {
      await expectLater(
        on.owner.read(on.list),
        throwsA(isA<DriveSignInExpired>()),
      );
    });

    faultTest(MockFault.cutOffWrite, (on) async {
      await expectLater(
        on.owner.write(on.list, bytesOf('two')),
        throwsA(isA<DriveUnreachable>()),
      );
      expect(await textOf(on.owner, on.list), 'one!');
      on.drive.fail(MockFault.cutOffWrite, times: 1);
      await expectLater(
        on.owner.createFile('new', bytesOf('x'), folderId: on.folder),
        throwsA(isA<DriveUnreachable>()),
      );
      expect(await on.owner.children(on.folder), hasLength(1));
    });

    faultTest(MockFault.damagedRead, (on) async {
      expect(await textOf(on.owner, on.list), 'on');
      expect(await textOf(on.owner, on.list), 'one!');
    });

    test('lasts until cleared, and for one device only if asked', () async {
      final on = await Setup(graph).share();
      on.drive.fail(MockFault.unreachable, only: on.member);
      for (var i = 0; i < 3; i++) {
        await expectLater(on.member.now(), throwsA(isA<DriveUnreachable>()));
        await on.owner.now();
      }
      on.drive.clearFaults();
      await on.member.now();
    });

    test('faults come one at a time, in the order they were set', () async {
      final on = await Setup(graph).share();
      on.drive
        ..fail(MockFault.full, times: 1)
        ..fail(MockFault.unreachable, times: 1);
      final write = on.owner.write(on.list, bytesOf('two'));
      await expectLater(write, throwsA(isA<DriveFull>()));
      await expectLater(on.owner.now(), throwsA(isA<DriveUnreachable>()));
      await on.owner.now();
    });

    test('a device without a connection leaves the others alone', () async {
      final on = await Setup(graph).share();
      on.member.isOffline = true;
      await expectLater(
        on.member.read(on.list),
        throwsA(isA<DriveUnreachable>()),
      );
      expect(await textOf(on.owner, on.list), 'one!');
      on.member.isOffline = false;
      expect(await textOf(on.member, on.list), 'one!');
    });

    test('someone else can write between reading and writing', () async {
      for (final mode in MockDriveMode.values) {
        final on = await Setup(mode).share();
        final base = await on.owner.read(on.list);
        final seen = <MockRequestKind>[];
        on.drive.beforeRequest = (request) async {
          seen.add(request.kind);
          if (request.from == on.owner &&
              request.kind == MockRequestKind.write) {
            await on.member.write(on.list, bytesOf('theirs'));
          }
        };
        final write = on.owner.write(
          on.list,
          bytesOf('mine'),
          ifVersion: base.version,
        );
        if (mode == graph) {
          await expectLater(write, throwsA(isA<DriveVersionChanged>()));
        } else {
          await write;
        }
        expect(
          await textOf(on.owner, on.list),
          mode == graph ? 'theirs' : 'mine',
        );
        expect(seen, [
          MockRequestKind.write,
          MockRequestKind.write,
          MockRequestKind.read,
        ]);
      }
    });
  });

  group('MD-13 failed drive test:', () {
    final checked = <FailedDriveTest>{};

    /// Runs [check] on a drive as designed and on one where [failed] is on, for each mode it can
    /// happen in. Whatever [check] returns must be [asDesigned] and [whenFailed].
    void failedTest(
      FailedDriveTest failed,
      Future<Object?> Function(Setup on) check, {
      required Object? asDesigned,
      required Object? whenFailed,
      bool pick = true,
    }) {
      checked.add(failed);
      for (final mode in failed.modes) {
        test('${failed.name}, ${mode.name}', () async {
          final good = await Setup(mode).share(pick: pick);
          expect(await check(good), asDesigned, reason: 'as designed');
          final bad = await Setup(mode, {failed}).share(pick: pick);
          expect(await check(bad), whenFailed, reason: 'failed');
        });
      }
    }

    failedTest(
      FailedDriveTest.noConditionalWrites,
      (on) async {
        final old = (await on.member.read(on.list)).version;
        await on.owner.write(on.list, bytesOf('two'));
        try {
          await on.member.write(on.list, bytesOf('three'), ifVersion: old);
        } on DriveVersionChanged {
          // Refused.
        }
        return [
          on.member.hasConditionalWrites,
          await textOf(on.owner, on.list),
        ];
      },
      asDesigned: [true, 'two'],
      whenFailed: [false, 'three'],
    );

    failedTest(
      FailedDriveTest.noVersions,
      (on) async => [
        for (final store in [on.owner, on.member])
          ...[
            (await store.info(on.list)).version,
            (await store.read(on.list)).version,
            await store.write(on.list, bytesOf('two')),
          ].map((version) => version != null),
      ],
      asDesigned: List.filled(6, true),
      whenFailed: List.filled(6, false),
    );

    failedTest(
      FailedDriveTest.oldReads,
      (on) async {
        await on.member.write(on.list, bytesOf('two'));
        final texts = [
          for (var i = 0; i < 4; i++) await textOf(on.owner, on.list),
        ];
        on.time = on.time.add(const Duration(seconds: 30));
        for (var i = 0; i < 2; i++) {
          texts.add(await textOf(on.owner, on.list));
        }
        return texts;
      },
      asDesigned: List.filled(6, 'two'),
      whenFailed: ['one!', 'two', 'one!', 'two', 'two', 'two'],
    );

    test('oldReads can hide that a write was overwritten', () async {
      final on = await Setup(google, {FailedDriveTest.oldReads}).share();
      final version = await on.member.write(on.list, bytesOf('mine'));
      await on.owner.write(on.list, bytesOf('theirs'));
      final back = await on.member.read(on.list);
      expect(
        [String.fromCharCodes(back.bytes), back.version],
        ['mine', version],
      );
      expect(await textOf(on.member, on.list), 'theirs');
    });

    failedTest(
      FailedDriveTest.pickOneByOne,
      (on) async {
        try {
          await on.member.pick([on.folder, on.list]);
        } on ArgumentError {
          await on.member.pick([on.folder]);
          await on.member.pick([on.list]);
          return 'one by one';
        }
        return 'together';
      },
      pick: false,
      asDesigned: 'together',
      whenFailed: 'one by one',
    );

    failedTest(
      FailedDriveTest.pickPerDevice,
      (on) async {
        final phone = on.drive.signIn('daniel', device: 'phone');
        final counts = await isAllowed(phone.read(on.list));
        await phone.pick([on.list]);
        return [counts, await isAllowed(phone.read(on.list))];
      },
      asDesigned: [true, true],
      whenFailed: [false, true],
    );

    // Whether the member can write a file in the shared folder, a file shared by itself, and a
    // file in a folder shared for writing.
    Future<List<bool>> rights(Setup on) async {
      const address = 'daniel@example.com';
      final alone = await on.owner.createFile('alone', bytesOf('one'));
      await on.owner.grant(alone.id, address, DriveRole.write);
      final open = await on.owner.createFolder('open');
      final inside = await on.owner.createFile(
        'inside',
        bytesOf('one'),
        folderId: open.id,
      );
      await on.owner.grant(open.id, address, DriveRole.write);
      return [
        for (final id in [on.list, alone.id, inside.id])
          await isAllowed(on.member.write(id, bytesOf('two'))),
      ];
    }

    failedTest(
      FailedDriveTest.noFileRightsInSharedFolder,
      rights,
      asDesigned: [true, true, true],
      whenFailed: [false, true, true],
    );
    failedTest(
      FailedDriveTest.noFileRights,
      rights,
      asDesigned: [true, true, true],
      whenFailed: [false, false, true],
    );

    failedTest(
      FailedDriveTest.otherMemberKeys,
      (on) async {
        await on.member.write(on.list, bytesOf('two'));
        return [
          (await on.owner.grants(on.list)).single.memberKey,
          (await on.owner.info(on.list)).changedBy,
        ];
      },
      asDesigned: ['daniel', 'daniel'],
      whenFailed: ['other-daniel', 'other-daniel'],
    );

    failedTest(
      FailedDriveTest.memberKeysChange,
      pick: false,
      (on) async {
        final before = (await on.owner.grants(on.list)).single.memberKey;
        await on.member.openInvitation(on.given.link!);
        return [before, (await on.owner.grants(on.list)).single.memberKey];
      },
      asDesigned: ['daniel', 'daniel'],
      whenFailed: ['invited-daniel', 'daniel'],
    );

    failedTest(
      FailedDriveTest.linksDontOpen,
      (on) async => [
        await isAllowed(on.member.openInvitation(on.given.link!)),
        await isAllowed(on.member.info(on.list)),
      ],
      asDesigned: [true, true],
      whenFailed: [false, true],
    );

    // Whether the member can still write 0 and 39 minutes, 40 minutes, and a year after removal.
    Future<List<bool>> afterRemoval(Setup on) async {
      await on.owner.revoke(on.list, on.given.id);
      expect(await on.owner.grants(on.list), isEmpty);
      final allowed = <bool>[];
      for (final wait in const [
        Duration.zero,
        Duration(minutes: 39),
        Duration(minutes: 1),
        Duration(days: 365),
      ]) {
        on.time = on.time.add(wait);
        allowed.add(await isAllowed(on.member.write(on.list, bytesOf('two'))));
      }
      return allowed;
    }

    failedTest(
      FailedDriveTest.slowRemoval,
      afterRemoval,
      asDesigned: [false, false, false, false],
      whenFailed: [true, true, false, false],
    );
    failedTest(
      FailedDriveTest.noRemoval,
      afterRemoval,
      asDesigned: [false, false, false, false],
      whenFailed: [true, true, true, true],
    );

    failedTest(
      FailedDriveTest.noVersionForMembers,
      (on) async => [
        for (final store in [on.owner, on.member]) ...[
          (await store.info(on.list)).version != null,
          (await store.read(on.list)).version != null,
        ],
      ],
      asDesigned: [true, true, true, true],
      whenFailed: [true, true, false, false],
    );

    failedTest(
      FailedDriveTest.changesMissOthers,
      (on) async {
        final start = await on.owner.changes();
        await on.member.write(on.list, bytesOf('two'));
        final theirs = await on.owner.changes(start.cursor);
        await on.owner.write(on.list, bytesOf('three'));
        final own = await on.owner.changes(theirs.cursor);
        return [theirs.ids.length, own.ids.length];
      },
      asDesigned: [1, 1],
      whenFailed: [0, 1],
    );

    failedTest(
      FailedDriveTest.partialWrites,
      (on) async {
        on.drive.fail(MockFault.cutOffWrite, times: 1);
        await expectLater(
          on.member.write(on.list, bytesOf('two2')),
          throwsA(isA<DriveUnreachable>()),
        );
        return textOf(on.owner, on.list);
      },
      asDesigned: 'one!',
      whenFailed: 'tw',
    );

    failedTest(
      FailedDriveTest.restoreLosesPicks,
      (on) async {
        await on.owner.trash(on.folder);
        await on.owner.restore(on.folder);
        final kept = await isAllowed(on.member.read(on.list));
        await on.member.pick([on.list]);
        return [kept, await isAllowed(on.member.read(on.list))];
      },
      asDesigned: [true, true],
      whenFailed: [false, true],
    );

    failedTest(
      FailedDriveTest.noRestore,
      (on) async {
        await on.owner.trash(on.folder);
        final byApp = await isAllowed(on.owner.restore(on.folder));
        await on.owner.restoreOnWebsite(on.folder);
        return [byApp, await textOf(on.member, on.list)];
      },
      asDesigned: [true, 'one!'],
      whenFailed: [false, 'one!'],
    );

    failedTest(
      FailedDriveTest.restoreMakesCopy,
      (on) async {
        final start = await on.owner.changes();
        await on.owner.trash(on.folder);
        await on.owner.restore(on.folder);
        final folder = (await on.owner.children()).single;
        final list = (await on.owner.children(folder.id)).single;
        final changed = await on.owner.changes(start.cursor);
        return [
          folder.id == on.folder,
          list.id == on.list,
          await isAllowed(on.owner.info(on.list)),
          await textOf(on.owner, list.id),
          await isAllowed(on.member.read(list.id)),
          changed.ids.contains(folder.id),
          changed.ids.contains(on.folder),
          await isAllowed(on.owner.restore(on.folder)),
        ];
      },
      asDesigned: [true, true, true, 'one!', true, true, true, true],
      whenFailed: [false, false, false, 'one!', false, true, true, false],
    );

    failedTest(
      FailedDriveTest.restoreLosesAccess,
      (on) async {
        await on.owner.trash(on.folder);
        await on.owner.restore(on.folder);
        return [
          await textOf(on.owner, on.list),
          (await on.owner.grants(on.list)).length,
          await isAllowed(on.member.read(on.list)),
        ];
      },
      asDesigned: ['one!', 1, true],
      whenFailed: ['one!', 0, false],
    );

    test('a copy leaves out what was in the bin by itself', () async {
      final on = await Setup(graph, {FailedDriveTest.restoreMakesCopy}).share();
      await on.owner.trash(on.list);
      await on.owner.trash(on.folder);
      await on.owner.restore(on.folder);
      final folder = (await on.owner.children()).single;
      expect(await on.owner.children(folder.id), isEmpty);
    });

    test('a link that does not open still counts as accepting', () async {
      final drive = MockDrive.inMemory(
        mode: graph,
        people: const [
          ...people,
          MockPerson(
            'sam',
            name: 'Sam Okoye',
            address: 'sam@example.com',
            isKnown: false,
          ),
        ],
        failedTests: const {FailedDriveTest.linksDontOpen},
      );
      final owner = drive.signIn('priya');
      final sam = drive.signIn('sam');
      final file = await owner.createFile('a', bytesOf('one'));
      final given = await owner.grant(
        file.id,
        'sam@example.com',
        DriveRole.read,
      );
      expect(await isAllowed(sam.read(file.id)), isFalse);
      expect(await isAllowed(sam.openInvitation(given.link!)), isFalse);
      expect(await isAllowed(sam.read(file.id)), isTrue);
    });

    test('a removal from a folder can be slow too', () async {
      final on = await Setup(graph, {FailedDriveTest.slowRemoval}).share();
      final given = (await on.owner.grants(on.folder)).single;
      await on.owner.revoke(on.folder, given.id);
      expect(await isAllowed(on.member.info(on.folder)), isTrue);
      on.time = on.time.add(const Duration(minutes: 40));
      expect(await isAllowed(on.member.info(on.folder)), isFalse);
    });

    test('each one has a test', () {
      expect(checked, FailedDriveTest.values.toSet());
    });

    test('one that belongs to the other drive is refused', () {
      expect(
        () => Setup(google, {FailedDriveTest.noRestore}).drive,
        throwsArgumentError,
      );
    });

    test('a slow removal is the same for all windows on a folder', () async {
      final folder = await Directory.systemTemp.createTemp('mock_faults');
      addTearDown(() => folder.delete(recursive: true));
      Future<MockDrive> open() => MockDrive.inFolder(
        folder,
        mode: graph,
        people: people,
        failedTests: const {FailedDriveTest.slowRemoval},
      );
      final owner = (await open()).signIn('priya');
      final file = await owner.createFile('a', bytesOf('one'));
      final given = await owner.grant(
        file.id,
        'daniel@example.com',
        DriveRole.write,
      );
      await owner.revoke(file.id, given.id);
      final member = (await open()).signIn('daniel');
      await member.write(file.id, bytesOf('two'));
      expect((await owner.info(file.id)).changedBy, 'daniel');
    });
  });
}
