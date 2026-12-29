import 'dart:convert';
import 'dart:io';

import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:family_todo_engine/mock_drive.dart';
import 'package:test/test.dart';

import 'support/drive_contract.dart';

const people = [
  MockPerson('priya', name: 'Priya Rao', address: 'priya@example.com'),
  MockPerson('daniel', name: 'Daniel Chen', address: 'daniel@example.com'),
];

void main() {
  Future<Directory> newFolder() async {
    final folder = await Directory.systemTemp.createTemp('mock_drive');
    addTearDown(() => folder.delete(recursive: true));
    return folder;
  }

  DriveUnderTest underTest(MockDrive drive, [MockDrive? membersDrive]) {
    final member = (membersDrive ?? drive).signIn('daniel');
    return DriveUnderTest(
      owner: drive.signIn('priya'),
      member: member,
      memberAddress: 'daniel@example.com',
      join: member.pick,
    );
  }

  for (final mode in MockDriveMode.values) {
    driveContract(
      '${mode.name} in memory',
      () async => underTest(MockDrive.inMemory(mode: mode, people: people)),
    );
    driveContract('${mode.name} in a folder, two windows', () async {
      final folder = await newFolder();
      Future<MockDrive> open() =>
          MockDrive.inFolder(folder, mode: mode, people: people);
      return underTest(await open(), await open());
    });
  }

  test('equal names: graphLike refuses them, driveLike allows them', () async {
    for (final mode in MockDriveMode.values) {
      final drive = MockDrive.inMemory(mode: mode, people: people);
      final owner = drive.signIn('priya');
      await owner.createFile('list.json', bytesOf('one'));
      final second = owner.createFile('List.json', bytesOf('two'));
      if (mode == MockDriveMode.graphLike) {
        await expectLater(second, throwsA(isA<DriveNameTaken>()));
      } else {
        await second;
        expect(await owner.children(), hasLength(2));
      }
    }
  });

  test(
    'driveLike: a file a member makes in a shared folder is theirs',
    () async {
      final drive = MockDrive.inMemory(
        mode: MockDriveMode.driveLike,
        people: people,
      );
      final owner = drive.signIn('priya');
      final member = drive.signIn('daniel');
      final folder = await owner.createFolder('list');
      final given = await owner.grant(
        folder.id,
        'daniel@example.com',
        DriveRole.write,
      );
      await member.pick([folder.id]);
      final file = await member.createFile(
        'mine',
        bytesOf('one'),
        folderId: folder.id,
      );
      expect(await owner.children(folder.id), isEmpty);
      await owner.revoke(folder.id, given.id);
      await member.write(file.id, bytesOf('still editable'));
    },
  );

  test('driveLike: a shared file must be picked first', () async {
    final drive = MockDrive.inMemory(
      mode: MockDriveMode.driveLike,
      people: people,
    );
    final owner = drive.signIn('priya');
    final folder = await owner.createFolder('list');
    final list = await owner.createFile(
      'list.json',
      bytesOf('one'),
      folderId: folder.id,
    );
    final late = await owner.createFile(
      'late.json',
      bytesOf('one'),
      folderId: folder.id,
    );
    await owner.grant(folder.id, 'daniel@example.com', DriveRole.write);
    final member = drive.signIn('daniel');
    await expectLater(member.read(list.id), throwsA(isA<DriveNotFound>()));
    await member.pick([folder.id, list.id]);
    expect(await textOf(member, list.id), 'one');
    // Picking a folder doesn't show what is in it (SY3).
    await expectLater(member.read(late.id), throwsA(isA<DriveNotFound>()));
    // On the person's other devices the pick counts too.
    expect(await textOf(drive.signIn('daniel'), list.id), 'one');
  });

  test('graphLike: who has no access is told so', () async {
    final drive = MockDrive.inMemory(
      mode: MockDriveMode.graphLike,
      people: people,
    );
    final file = await drive.signIn('priya').createFile('a', bytesOf('one'));
    final member = drive.signIn('daniel');
    await expectLater(member.read(file.id), throwsA(isA<DriveForbidden>()));
    await expectLater(member.pick([file.id]), throwsA(isA<DriveNotFound>()));
  });

  test('an unknown address and an unknown person are refused', () async {
    final drive = MockDrive.inMemory(
      mode: MockDriveMode.graphLike,
      people: people,
    );
    final owner = drive.signIn('priya');
    final file = await owner.createFile('a', bytesOf('one'));
    for (final address in ['sam@example.com', 'priya@example.com']) {
      await expectLater(
        owner.grant(file.id, address, DriveRole.read),
        throwsA(isA<DriveAddressRefused>()),
      );
    }
    await expectLater(
      drive.signIn('sam').now(),
      throwsA(isA<DriveSignInExpired>()),
    );
  });

  test('an open invitation can be cancelled, and names nobody yet', () async {
    final drive = MockDrive.inMemory(
      mode: MockDriveMode.graphLike,
      people: [
        ...people,
        const MockPerson(
          'sam',
          name: 'Sam Okoye',
          address: 'sam@example.com',
          isKnown: false,
        ),
      ],
    );
    final owner = drive.signIn('priya');
    final sam = drive.signIn('sam');
    final file = await owner.createFile('a', bytesOf('one'));
    var given = await owner.grant(file.id, 'sam@example.com', DriveRole.read);
    expect([given.memberKey, given.address], [null, 'sam@example.com']);
    expect(await isAllowed(sam.read(file.id)), isFalse);
    await owner.revoke(file.id, given.id);
    expect(await owner.grants(file.id), isEmpty);
    expect(await isAllowed(sam.openInvitation(given.link!)), isFalse);

    given = await owner.grant(file.id, 'sam@example.com', DriveRole.read);
    expect((await sam.openInvitation(given.link!)).id, file.id);
    expect((await owner.grants(file.id)).single.memberKey, 'sam');
  });

  test('access for anyone, given on the website, shows and can end', () async {
    final drive = MockDrive.inMemory(
      mode: MockDriveMode.graphLike,
      people: people,
    );
    final owner = drive.signIn('priya');
    final file = await owner.createFile('a', bytesOf('one'));
    await owner.shareWithAnyone(file.id, DriveRole.read);
    final open = (await owner.grants(file.id)).single;
    expect(
      [open.isForAnyone, open.memberKey, open.address],
      [true, null, null],
    );
    expect(await textOf(drive.signIn('daniel'), file.id), 'one');
    await owner.revoke(file.id, open.id);
    expect(await isAllowed(drive.signIn('daniel').read(file.id)), isFalse);
  });

  test('picking something not shared picks nothing', () async {
    final drive = MockDrive.inMemory(
      mode: MockDriveMode.driveLike,
      people: people,
    );
    final owner = drive.signIn('priya');
    final shared = await owner.createFile('a', bytesOf('one'));
    final secret = await owner.createFile('b', bytesOf('one'));
    await owner.grant(shared.id, 'daniel@example.com', DriveRole.read);
    final member = drive.signIn('daniel');
    await expectLater(
      member.pick([shared.id, secret.id]),
      throwsA(isA<DriveNotFound>()),
    );
    expect(await isAllowed(member.read(shared.id)), isFalse);
  });

  test('the clock of the drive can be set', () async {
    final drive = MockDrive.inMemory(
      mode: MockDriveMode.graphLike,
      people: people,
      clock: () => DateTime.utc(2027, 1, 6),
    );
    expect(await drive.signIn('priya').now(), DateTime.utc(2027, 1, 6));
  });

  test('a caller that reuses its bytes changes nothing in the drive', () async {
    final drive = MockDrive.inMemory(
      mode: MockDriveMode.graphLike,
      people: people,
    );
    final owner = drive.signIn('priya');
    final bytes = bytesOf('one');
    final file = await owner.createFile('a', bytes);
    bytes[0] = 0;
    (await owner.read(file.id)).bytes[0] = 0;
    expect(await textOf(owner, file.id), 'one');
  });

  group('in a folder:', () {
    Future<MockDrive> open(
      Directory folder, [
      MockDriveMode mode = MockDriveMode.graphLike,
      List<MockPerson> more = people,
    ]) => MockDrive.inFolder(folder, mode: mode, people: more);

    test('everything is still there after a restart', () async {
      final folder = await newFolder();
      final owner = (await open(folder)).signIn('priya');
      final file = await owner.createFile('list.json', bytesOf('one'));
      await owner.write(file.id, bytesOf('two'));
      await owner.grant(file.id, 'daniel@example.com', DriveRole.read);

      final again = await open(folder, MockDriveMode.graphLike, const []);
      expect(await textOf(again.signIn('daniel'), file.id), 'two');
      await expectLater(
        open(folder, MockDriveMode.driveLike),
        throwsStateError,
      );
      // Only the newest content is kept.
      expect(folder.listSync().map((f) => f.uri.pathSegments.last).toSet(), {
        'lock',
        'index.json',
        '${file.id}.2',
      });
    });

    test('an app killed while writing leaves the old content', () async {
      final folder = await newFolder();
      final owner = (await open(folder)).signIn('priya');
      final file = await owner.createFile('list.json', bytesOf('one'));
      // As far as a write gets before the new index is in place.
      File('${folder.path}/${file.id}.2').writeAsStringSync('tw');
      File('${folder.path}/index.json.new').writeAsStringSync('{"mode');
      final again = (await open(folder)).signIn('priya');
      expect(await textOf(again, file.id), 'one');
      await again.write(file.id, bytesOf('two'));
      expect(await textOf(owner, file.id), 'two');
    });

    test('requests that overlap in one process never lose a write', () async {
      final folder = await newFolder();
      final owner = (await open(folder)).signIn('priya');
      final file = await owner.createFile('list.json', bytesOf(''));
      Future<void> window(String name) async {
        final store = (await open(folder)).signIn('priya');
        for (var i = 0; i < 15; i++) {
          while (true) {
            final now = await store.read(file.id);
            try {
              await store.write(
                file.id,
                bytesOf('${utf8.decode(now.bytes)}$name $i\n'),
                ifVersion: now.version,
              );
              break;
            } on DriveVersionChanged {
              continue;
            }
          }
        }
      }

      await Future.wait(['a', 'b', 'c'].map(window));
      final lines = const LineSplitter().convert(await textOf(owner, file.id));
      expect(lines.toSet(), hasLength(45));
      expect(lines, hasLength(45));
    });

    test('a broken folder answers like an unreachable drive', () async {
      final folder = await newFolder();
      final owner = (await open(folder)).signIn('priya');
      final file = await owner.createFile('list.json', bytesOf('one'));
      File('${folder.path}/${file.id}.1').deleteSync();
      await expectLater(owner.read(file.id), throwsA(isA<DriveUnreachable>()));
    });

    test('windows in separate processes never lose a write', () async {
      final folder = await newFolder();
      final owner = (await open(folder)).signIn('priya');
      final file = await owner.createFile('list.json', bytesOf(''));
      const writes = 15;
      final windows = await Future.wait([
        for (final name in ['a', 'b', 'c'])
          Process.run(Platform.resolvedExecutable, [
            'run',
            'test/support/mock_drive_window.dart',
            folder.path,
            file.id,
            name,
            '$writes',
          ]),
      ]);
      for (final window in windows) {
        expect(window.exitCode, 0, reason: '${window.stderr}');
      }
      final lines = const LineSplitter().convert(await textOf(owner, file.id));
      expect(lines.toSet(), {
        for (final name in ['a', 'b', 'c'])
          for (var i = 0; i < writes; i++) '$name $i',
      });
      expect(lines, hasLength(3 * writes));
    });
  });
}
