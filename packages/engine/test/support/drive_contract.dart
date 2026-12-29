import 'dart:convert';
import 'dart:typed_data';

import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:test/test.dart';

/// Two people's stores on one drive, and how the member gets to see files shared with them.
class DriveUnderTest {
  DriveUnderTest({
    required this.owner,
    required this.member,
    required this.memberAddress,
    required this.join,
    this.patience = Duration.zero,
  });

  final DriveStore owner;
  final DriveStore member;
  final String memberAddress;

  /// The person's own step on the provider's page: opening the invitation, or picking the files.
  final Future<void> Function(List<String> ids) join;

  /// How long this drive may take to refuse someone and to list a change. None for the mock; the
  /// real drives have limits in ADR 0002 (SY5, SY6).
  final Duration patience;

  Future<void> eventually(Future<void> Function() check) async {
    final watch = Stopwatch()..start();
    while (true) {
      try {
        return await check();
      } on TestFailure {
        if (watch.elapsed >= patience) rethrow;
        await Future<void>.delayed(const Duration(seconds: 5));
      }
    }
  }
}

/// What came of [request]: false if it was refused for lack of access.
Future<bool> isAllowed(Future<Object?> request) async {
  try {
    await request;
    return true;
  } on DriveNotFound {
    return false;
  } on DriveForbidden {
    return false;
  }
}

Uint8List bytesOf(String text) => utf8.encode(text);

Future<String> textOf(DriveStore store, String id) async =>
    utf8.decode((await store.read(id)).bytes);

/// The answers of a drive to someone without access.
final noAccess = throwsA(anyOf(isA<DriveNotFound>(), isA<DriveForbidden>()));

/// What every [DriveStore] must do (build plan task 2.2a). The mock runs it in both modes; the real
/// drives will run it on test accounts (12.5).
void driveContract(String name, Future<DriveUnderTest> Function() open) {
  group('$name:', () {
    late DriveStore owner;
    late DriveStore member;
    late DriveUnderTest drive;

    setUp(() async {
      drive = await open();
      owner = drive.owner;
      member = drive.member;
    });

    test('a file keeps its content, and its version follows it', () async {
      final file = await owner.createFile('list.json', bytesOf('one'));
      expect(await textOf(owner, file.id), 'one');
      final before = (await owner.info(file.id)).version;

      final version = await owner.write(file.id, bytesOf('two 🥛'));
      expect(version, isNot(before));
      expect(await textOf(owner, file.id), 'two 🥛');
      final info = await owner.info(file.id);
      expect(info.version, isNot(before));
      expect(info.changedBy, owner.memberKey);
      expect(
        [info.name, info.isFolder, info.mayWrite],
        ['list.json', false, true],
      );
    });

    test('a write based on an old version', () async {
      final file = await owner.createFile('list.json', bytesOf('one'));
      final old = (await owner.read(file.id)).version;
      await owner.write(file.id, bytesOf('two'), ifVersion: old);
      final late = owner.write(file.id, bytesOf('three'), ifVersion: old);
      if (owner.hasConditionalWrites) {
        await expectLater(late, throwsA(isA<DriveVersionChanged>()));
        expect(await textOf(owner, file.id), 'two');
      } else {
        await late;
        expect(await textOf(owner, file.id), 'three');
      }
    });

    test('folders hold files, and making one never replaces another', () async {
      final folder = await owner.createFolder('lists');
      final file = await owner.createFile(
        'list.json',
        bytesOf('one'),
        folderId: folder.id,
      );
      expect(
        [for (final c in await owner.children(folder.id)) c.id],
        [file.id],
      );
      expect([for (final c in await owner.children()) c.id], [folder.id]);
      try {
        final second = await owner.createFile(
          'list.json',
          bytesOf('two'),
          folderId: folder.id,
        );
        expect(second.id, isNot(file.id));
      } on DriveNameTaken {
        expect(await owner.children(folder.id), hasLength(1));
      }
      expect(await textOf(owner, file.id), 'one');
    });

    test('nobody else gets in without being invited', () async {
      final file = await owner.createFile('list.json', bytesOf('one'));
      await expectLater(member.info(file.id), noAccess);
      await expectLater(member.read(file.id), noAccess);
      await expectLater(member.write(file.id, bytesOf('x')), noAccess);
      expect(await member.children(), isEmpty);
    });

    test(
      'rights are per file: read the list folder, write one inbox',
      () async {
        final folder = await owner.createFolder('list');
        Future<String> make(String name) async => (await owner.createFile(
          name,
          bytesOf(name),
          folderId: folder.id,
        )).id;
        final mine = await make('inbox-member');
        final theirs = await make('inbox-owner');
        await owner.grant(folder.id, drive.memberAddress, DriveRole.read);
        final given = await owner.grant(
          mine,
          drive.memberAddress,
          DriveRole.write,
        );
        expect(given.memberKey, member.memberKey);
        await drive.join([folder.id, mine, theirs]);

        expect(await textOf(member, theirs), 'inbox-owner');
        expect((await member.info(theirs)).mayWrite, isNot(true));
        expect((await member.info(mine)).mayWrite, isNot(false));
        await member.write(mine, bytesOf('changes'));
        expect(await textOf(owner, mine), 'changes');
        await expectLater(member.write(theirs, bytesOf('x')), noAccess);
        await expectLater(
          member.createFile('extra', bytesOf('x'), folderId: folder.id),
          noAccess,
        );
        // Only the owner decides who has access, and sees it.
        await expectLater(member.grants(mine), noAccess);
        await expectLater(
          member.grant(theirs, drive.memberAddress, DriveRole.write),
          noAccess,
        );
        await expectLater(member.trash(mine), noAccess);
      },
    );

    test('who has access can be read, changed and ended', () async {
      final file = await owner.createFile('list.json', bytesOf('one'));
      expect(await owner.grants(file.id), isEmpty);
      final given = await owner.grant(
        file.id,
        drive.memberAddress,
        DriveRole.write,
      );
      await drive.join([file.id]);
      expect((await member.openInvitation(given.link!)).id, file.id);
      await member.write(file.id, bytesOf('two'));

      await owner.grant(file.id, drive.memberAddress, DriveRole.read);
      final only = (await owner.grants(file.id)).single;
      expect(only.memberKey, member.memberKey);
      expect([only.role, only.isForAnyone], [DriveRole.read, false]);
      Future<void> writeIsRefused() async => expect(
        await isAllowed(member.write(file.id, bytesOf('two'))),
        isFalse,
      );
      await drive.eventually(writeIsRefused);
      expect(await textOf(member, file.id), 'two');

      await owner.revoke(file.id, only.id);
      await owner.revoke(file.id, only.id);
      expect(await owner.grants(file.id), isEmpty);
      await drive.eventually(writeIsRefused);
      await drive.eventually(
        () async => expect(await isAllowed(member.read(file.id)), isFalse),
      );
      expect(await textOf(owner, file.id), 'two');
    });

    test('changes to own files are listed once, whoever made them', () async {
      final file = await owner.createFile('list.json', bytesOf('one'));
      final other = await owner.createFile('other.json', bytesOf('one'));
      await owner.grant(file.id, drive.memberAddress, DriveRole.write);
      await drive.join([file.id]);
      final start = await owner.changes();
      expect(start.ids, isEmpty);
      final made = await owner.createFile('new.json', bytesOf('one'));

      await member.write(file.id, bytesOf('two'));
      final own = await member.createFile('mine.json', bytesOf('one'));
      var cursor = start.cursor;
      final changed = <String>{};
      Future<void> look() async {
        final next = await owner.changes(cursor);
        expect(next.lookAtEverything, isFalse);
        cursor = next.cursor;
        changed.addAll(next.ids);
      }

      await drive.eventually(() async {
        await look();
        expect(changed, containsAll([file.id, made.id]));
      });
      expect(changed, isNot(contains(own.id)));
      expect(changed, isNot(contains(other.id)));

      changed.clear();
      await owner.trash(other.id);
      await drive.eventually(() async {
        await look();
        expect(changed, contains(other.id));
      });
      expect(changed, isNot(contains(file.id)));

      changed.clear();
      await owner.restore(other.id);
      await drive.eventually(() async {
        await look();
        expect(changed, contains(other.id));
      });
      expect((await owner.changes('no cursor')).lookAtEverything, isTrue);
    });

    test('the recycle bin hides a folder and gives all of it back', () async {
      final folder = await owner.createFolder('list');
      final file = await owner.createFile(
        'list.json',
        bytesOf('one'),
        folderId: folder.id,
      );
      await owner.grant(file.id, drive.memberAddress, DriveRole.write);
      await drive.join([file.id]);
      await owner.trash(folder.id);
      for (final store in [owner, member]) {
        await expectLater(store.read(file.id), noAccess);
        await expectLater(store.write(file.id, bytesOf('x')), noAccess);
      }
      expect(await owner.children(), isEmpty);

      await owner.restore(folder.id);
      await owner.restore(folder.id);
      expect(await textOf(member, file.id), 'one');
      await member.write(file.id, bytesOf('two'));
      await expectLater(
        owner.restore('no such file'),
        throwsA(isA<DriveNotFound>()),
      );
    });

    test('what is not there is not found', () async {
      await expectLater(owner.info('x'), throwsA(isA<DriveNotFound>()));
      await expectLater(owner.read('x'), throwsA(isA<DriveNotFound>()));
      await expectLater(
        owner.write('x', bytesOf('x')),
        throwsA(isA<DriveNotFound>()),
      );
    });

    test('the drive has its own clock, in UTC', () async {
      expect((await owner.now()).isUtc, isTrue);
    });
  });
}
