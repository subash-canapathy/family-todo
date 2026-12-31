import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:family_todo_engine/src/file_envelope.dart';
import 'package:family_todo_engine/src/mock_drive.dart';
import 'package:family_todo_engine/src/mock_faults.dart';
import 'package:test/test.dart';

import 'support/devices.dart' show snapshot;
import 'support/sync_device.dart';

const groceries = 'groceries';

void main() {
  for (final mode in MockDriveMode.values) {
    group(mode.name, () => _tests(mode));
  }

  test('SC-9: a change is saved only after two reads a minute apart, if reads can be old', () async {
    final world = await _loadOne(
      MockDriveMode.driveLike,
      failedTests: {FailedDriveTest.oldReads},
    );
    final maya = world.device('maya', 'maya', readsCanBeOld: true)
      ..addTask(groceries, 'rice');
    addTearDown(() => maya.store.close());
    await maya.sync();
    await maya.sync();
    expect(maya.pending(groceries), 1);
    world.pass(const Duration(seconds: 59));
    await maya.sync();
    expect(maya.pending(groceries), 1);
    world.pass(const Duration(seconds: 2));
    await maya.sync();
    expect(maya.pending(groceries), 0);

    // Overwritten: it is waiting again, and one look isn't enough again.
    final place = world.list(groceries);
    Future<void> overwrite() async {
      final doc = SharedDoc(id: groceries, ownerKey: 'priya');
      await world.drive
          .signIn('priya')
          .write(place.listFileId, writeListFile(doc, writtenBy: ''));
    }

    await overwrite();
    // The mock drive's first answer is the old one.
    for (var i = 0; i < 3; i++) {
      await maya.sync();
    }
    expect((await world.onDrive(groceries)).items, contains('rice'));
    expect(maya.pending(groceries), 1);
    world.pass(const Duration(seconds: 58));
    await maya.sync();
    await overwrite();
    for (var i = 0; i < 3; i++) {
      world.pass(const Duration(seconds: 5));
      await maya.sync();
    }
    expect(maya.pending(groceries), 1);
    world.pass(const Duration(seconds: 61));
    await maya.sync();
    expect(maya.pending(groceries), 0);
    world.pass(const Duration(minutes: 9));
    await maya.sync();
    expect(maya.store.read(groceries)!.waiting, hasLength(1));
  });

  test('SC-9: the first look counts again after it was overwritten', () async {
    final world = await _loadOne(MockDriveMode.driveLike);
    final maya = world.device('maya', 'maya', readsCanBeOld: true);
    addTearDown(() => maya.store.close());
    final file = world.list(groceries).listFileId;
    final old = (await maya.drive.read(file)).bytes;
    maya.addTask(groceries, 'rice');
    await maya.sync();
    world.pass(const Duration(seconds: 50));
    await world.drive.signIn('priya').write(file, old);
    await maya.sync();
    world.pass(const Duration(seconds: 20));
    await maya.sync();
    expect(maya.pending(groceries), 1);
    world.pass(const Duration(seconds: 40));
    await maya.sync();
    expect(maya.pending(groceries), 0);
  });

  test(
    'SC-9: an unchanged list is read again after a minute, if reads can be old',
    () async {
      final world = await _loadOne(MockDriveMode.driveLike);
      final maya = world.device('maya', 'maya', readsCanBeOld: true);
      addTearDown(() => maya.store.close());
      Future<int> reads() async {
        world.requests.clear();
        await maya.sync(only: [groceries]);
        return world.requests
            .where((r) => r.kind == MockRequestKind.read)
            .length;
      }

      expect([await reads(), await reads()], [1, 1]);
      world.pass(const Duration(minutes: 1));
      expect([await reads(), await reads()], [1, 0]);
    },
  );

  test('a store and a drive of different accounts', () async {
    final world = await _loadOne(MockDriveMode.graphLike);
    final maya = world.device('maya', 'maya');
    addTearDown(() => maya.store.close());
    expect(
      () => Syncer(maya.store, world.drive.signIn('daniel'), writtenBy: ''),
      throwsArgumentError,
    );
  });
}

Future<SyncWorld> _loadOne(
  MockDriveMode mode, {
  Set<FailedDriveTest> failedTests = const {},
}) async {
  final world = await SyncWorld.load(mode, failedTests: failedTests);
  addTearDown(() => world.folder.deleteSync(recursive: true));
  return world;
}

void _tests(MockDriveMode mode) {
  late SyncWorld world;

  Future<void> load([Set<FailedDriveTest> failed = const {}]) async {
    final loaded = world = await SyncWorld.load(mode, failedTests: failed);
    addTearDown(() => loaded.folder.deleteSync(recursive: true));
  }

  setUp(load);

  SyncDevice device(String name, String person, {bool readsCanBeOld = false}) {
    final device = world.device(name, person, readsCanBeOld: readsCanBeOld);
    addTearDown(() => device.store.close());
    return device;
  }

  Future<void> expectAgree(
    Iterable<SyncDevice> devices, [
    String list = groceries,
  ]) async {
    final onDrive = snapshot(await world.onDrive(list));
    for (final device in devices) {
      expect(snapshot(device.doc(list)), onDrive, reason: device.name);
    }
  }

  test('SC-1: nothing new costs one small request for each list', () async {
    final maya = device('maya', 'maya');
    await maya.sync();
    expect(maya.doc(groceries).items['milk']![Field.title], isNotNull);
    world.requests.clear();
    await maya.sync();
    expect(
      world.requests.map((r) => r.kind),
      List.filled(maya.store.documentIds.length, MockRequestKind.info),
    );
    expect(maya.last.values.every((r) => r.problem == null), isTrue);
  });

  test('SC-2: first in the inbox, then in the list, then saved', () async {
    final maya = device('maya', 'maya');
    await maya.sync();
    maya.addTask(groceries, 'rice');
    final id = maya.store.read(groceries)!.waiting.single.op.id;
    final place = world.list(groceries);
    var wasInList = false;
    world.before = (request) async {
      if (request.from != maya.drive) return;
      final inList = (await world.onDrive(groceries)).items.containsKey('rice');
      if (inList) {
        final before = world.before;
        world.before = null;
        final inbox = readInboxFile(
          (await maya.drive.read(place.inboxFileIds['maya']!)).bytes,
          memberKey: 'maya',
        );
        world.before = before;
        expect((inbox as FileContent<Inbox>).content.ops, contains(id));
      }
      expect(maya.pending(groceries), 1);
      wasInList |= inList;
    };
    await maya.sync(only: [groceries]);
    expect(wasInList, isTrue);
    expect(maya.pending(groceries), 0);
    // It is kept until it is confirmed.
    expect(maya.store.read(groceries)!.waiting, hasLength(1));
  });

  test('SC-3: killed before every request in turn', () async {
    // Each time from the start, and also going on after the kill before.
    for (final fresh in [true, false]) {
      await load();
      final maya = device('maya', 'maya');
      await maya.sync();
      var kill = 1;
      for (var ended = false; !ended; kill++) {
        if (fresh || kill == 1) maya.addTask(groceries, 'rice$kill');
        ended = await maya.sync(killedBefore: kill, only: [groceries]);
        maya.restart();
        final onDrive = await world.onDrive(groceries);
        for (final change in maya.store.read(groceries)!.waiting) {
          if (change.savedAt != null) {
            expect(onDrive.items, contains(change.op.itemId));
          }
        }
      }
      expect(kill, greaterThan(4));
      await maya.sync();
      expect(maya.pending(groceries), 0);
      final tasks = (await world.onDrive(groceries)).items.keys
          .where((id) => id.startsWith('rice'));
      expect(tasks, hasLength(fresh ? kill - 1 : 1));
      await expectAgree([maya]);
    }
  });

  test('SC-4: a saved change stays here for 10 minutes', () async {
    final maya = device('maya', 'maya')..addTask(groceries, 'rice');
    await maya.sync();
    world.pass(const Duration(minutes: 9, seconds: 59));
    await maya.sync();
    expect(maya.store.read(groceries)!.waiting, hasLength(1));
    world.pass(const Duration(seconds: 1));
    await maya.sync();
    expect(maya.store.read(groceries)!.waiting, isEmpty);
    expect(maya.doc(groceries).items, contains('rice'));
  });

  test('SC-4: what was overwritten is sent again', () async {
    final maya = device('maya', 'maya');
    final place = world.list(groceries);
    final before = await maya.drive.read(place.listFileId);
    maya.addTask(groceries, 'rice');
    await maya.sync();
    expect(maya.pending(groceries), 0);
    // Someone else read before, and writes now.
    await world.drive.signIn('priya').write(place.listFileId, before.bytes);
    expect((await world.onDrive(groceries)).items, isNot(contains('rice')));
    await maya.sync();
    expect((await world.onDrive(groceries)).items, contains('rice'));
    expect(maya.pending(groceries), 0);

    // Also a change of another device that is gone: it is in the copy here.
    world.pass(const Duration(minutes: 11));
    await maya.sync();
    expect(maya.store.read(groceries)!.waiting, isEmpty);
    await world.drive.signIn('priya').write(place.listFileId, before.bytes);
    await maya.sync();
    expect((await world.onDrive(groceries)).items, contains('rice'));
  });

  test('SC-4: two devices of one person overwrite their inbox', () async {
    final laptop = device('laptop', 'maya')..addTask(groceries, 'rice');
    final phone = device('phone', 'maya')..addTask(groceries, 'beans');
    final file = world.list(groceries).inboxFileIds['maya'];
    var isFirst = true;
    world.before = (request) async {
      if (request.from == laptop.drive &&
          request.kind == MockRequestKind.write &&
          request.id == file &&
          isFirst) {
        isFirst = false;
        await phone.sync(only: [groceries]);
      }
    };
    await laptop.sync(only: [groceries]);
    world.before = null;
    expect(isFirst, isFalse);
    // Nothing leaves a device before it is in the inbox, looked at 10 minutes later.
    for (var i = 0; i < 3; i++) {
      world.pass(const Duration(minutes: 11));
      await laptop.sync();
      await phone.sync();
    }
    final inbox = readInboxFile(
      (await laptop.drive.read(file!)).bytes,
      memberKey: 'maya',
    ) as FileContent<Inbox>;
    expect(
      inbox.content.ops.values.map((op) => op.itemId),
      containsAll(['rice', 'beans']),
    );
    await expectAgree([laptop, phone]);
  });

  group('SC-4: overwritten between writing and reading back:', () {
    late SyncDevice maya;

    setUp(() => maya = device('maya', 'maya'));

    /// Puts [old] back just after [maya] wrote it, one time.
    void overwrite(String file, Uint8List old) {
      var hasWritten = false;
      world.before = (request) async {
        if (request.from != maya.drive || request.id != file) return;
        if (request.kind == MockRequestKind.write) hasWritten = true;
        if (request.kind == MockRequestKind.read && hasWritten) {
          world.before = null;
          await world.drive
              .signIn(
                file == world.list(groceries).listFileId ? 'priya' : 'maya',
              )
              .write(file, old);
        }
      };
    }

    test('the list', () async {
      final file = world.list(groceries).listFileId;
      final old = (await maya.drive.read(file)).bytes;
      maya.addTask(groceries, 'rice');
      overwrite(file, old);
      await maya.sync(only: [groceries]);
      expect(world.before, isNull);
      expect(maya.last[groceries]!.problem, isNull);
      expect(maya.pending(groceries), 0);
      expect((await world.onDrive(groceries)).items, contains('rice'));
    });

    test('the list, with a change of someone else', () async {
      final file = world.list(groceries).listFileId;
      final old = (await maya.drive.read(file)).bytes;
      final daniel = device('daniel', 'daniel')..addTask(groceries, 'beans');
      await daniel.sync(only: [groceries]);
      await maya.sync(only: [groceries]);
      await world.drive.signIn('priya').write(file, old);
      overwrite(file, old);
      await maya.sync(only: [groceries]);
      expect(world.before, isNull);
      expect((await world.onDrive(groceries)).items, isNot(contains('beans')));
      // Nobody else writes, and still it comes back.
      await maya.sync(only: [groceries]);
      expect((await world.onDrive(groceries)).items, contains('beans'));
    });

    test('the inbox', () async {
      if (mode == MockDriveMode.graphLike) return; // The drive says so itself.
      final file = world.list(groceries).inboxFileIds['maya']!;
      final old = (await maya.drive.read(file)).bytes;
      maya.addTask(groceries, 'rice');
      overwrite(file, old);
      await maya.sync(only: [groceries]);
      expect(world.before, isNull);
      final inbox = readInboxFile(
        (await maya.drive.read(file)).bytes,
        memberKey: 'maya',
      ) as FileContent<Inbox>;
      expect(inbox.content.ops.values.map((op) => op.itemId), contains('rice'));
    });
  });

  test('SC-4: OneDrive: a newer version is never overwritten', () async {
    if (mode == MockDriveMode.driveLike) return; // It can't tell.
    final laptop = device('laptop', 'maya')..addTask(groceries, 'rice');
    final others = [
      device('phone', 'maya')..addTask(groceries, 'beans'),
      device('daniel', 'daniel')..addTask(groceries, 'lentils'),
    ];
    final place = world.list(groceries);
    for (final (i, file) in [
      place.inboxFileIds['maya']!,
      place.listFileId,
    ].indexed) {
      final name = ['beans', 'lentils'][i];
      var step = 0;
      world.before = (request) async {
        if (request.from != laptop.drive) return;
        if (step == 0 &&
            request.id == file &&
            request.kind == MockRequestKind.write) {
          step = 1;
          await others[i].sync(only: [groceries]);
        } else if (step == 1) {
          // Its write has come to an end.
          step = 2;
          final before = world.before;
          world.before = null;
          final bytes = (await laptop.drive.read(file)).bytes;
          world.before = before;
          final items = i == 0
              ? (readInboxFile(bytes, memberKey: 'maya') as FileContent<Inbox>)
                    .content
                    .ops
                    .values
                    .map((op) => op.itemId)
              : (await world.onDrive(groceries)).items.keys;
          expect(items, contains(name));
        }
      };
      laptop.addTask(groceries, 'rice$i');
      await laptop.sync(only: [groceries]);
      world.before = null;
      expect(step, 2);
      expect(laptop.pending(groceries), 0);
    }
  });

  test('SC-4: kept until it is in the inbox too', () async {
    final maya = device('maya', 'maya')..addTask(groceries, 'rice');
    final inbox = world.list(groceries).inboxFileIds['maya']!;
    final old = (await maya.drive.read(inbox)).bytes;
    await maya.sync();
    await maya.drive.write(inbox, old);
    world.pass(const Duration(minutes: 11));
    await maya.sync();
    expect(maya.store.read(groceries)!.waiting, hasLength(1));
    await maya.sync();
    expect(maya.store.read(groceries)!.waiting, isEmpty);
  });

  test('SC-4: the 10 minutes start when it was last seen there', () async {
    final maya = device('maya', 'maya')..addTask(groceries, 'rice');
    final file = world.list(groceries).listFileId;
    final old = (await maya.drive.read(file)).bytes;
    await maya.sync();
    world.pass(const Duration(minutes: 9));
    // Someone else's change is no reason to forget ours earlier.
    final daniel = device('daniel', 'daniel')..addTask(groceries, 'beans');
    await daniel.sync();
    await maya.sync();
    expect(maya.store.read(groceries)!.waiting, hasLength(1));

    await world.drive.signIn('priya').write(file, old);
    await maya.sync();
    expect((await world.onDrive(groceries)).items, contains('rice'));
    world.pass(const Duration(minutes: 5));
    await maya.sync();
    daniel.addTask(groceries, 'lentils');
    await daniel.sync();
    await maya.sync();
    expect(maya.store.read(groceries)!.waiting, hasLength(1));
    world.pass(const Duration(minutes: 5));
    await maya.sync();
    expect(maya.store.read(groceries)!.waiting, isEmpty);
  });

  test('SC-5: reads again after the computer slept', () async {
    final maya = device('maya', 'maya')..addTask(groceries, 'rice');
    final daniel = device('daniel', 'daniel')..addTask(groceries, 'beans');
    final list = world.list(groceries).listFileId;
    var slept = false;
    var readAfterSleep = false;
    world.before = (request) async {
      if (request.from != maya.drive) return;
      if (request.kind == MockRequestKind.now && !slept) {
        slept = true;
        world.pass(const Duration(hours: 8));
        await daniel.sync(only: [groceries]);
      } else if (request.id == list && slept) {
        if (request.kind == MockRequestKind.read) readAfterSleep = true;
        if (request.kind == MockRequestKind.write) {
          expect(readAfterSleep, isTrue);
        }
      }
    };
    await maya.sync(only: [groceries]);
    world.before = null;
    expect(slept, isTrue);
    expect((await world.onDrive(groceries)).items, contains('rice'));
    expect((await world.onDrive(groceries)).items, contains('beans'));
  });

  group('SC-6: a database', () {
    late SyncDevice laptop;
    late String oldId;
    late Directory backup;

    void copyTo(Directory from, Directory to) {
      if (to.existsSync()) to.deleteSync(recursive: true);
      to.createSync(recursive: true);
      for (final file in from.listSync().whereType<File>()) {
        file.copySync('${to.path}/${file.uri.pathSegments.last}');
      }
    }

    setUp(() async {
      laptop = device('laptop', 'maya')..addTask(groceries, 'rice');
      await laptop.sync();
      oldId = laptop.store.deviceId;
      backup = Directory('${world.folder.path}/backup');
      laptop.store.close();
      copyTo(laptop.folder, backup);
      laptop.open();
      laptop
        ..addTask(groceries, 'beans')
        ..addTask(groceries, 'flour');
      await laptop.sync();
    });

    void restore() {
      laptop.store.close();
      copyTo(backup, laptop.folder);
      laptop.open();
    }

    Future<void> expectAllOnce(Iterable<String> ids) async {
      await world.syncUntilQuiet([laptop]);
      final doc = await world.onDrive(groceries);
      expect(doc.items.keys, containsAll(ids));
      final seen = <String>{};
      for (final op in doc.recentChanges.values) {
        expect(seen.add('${op.deviceId} ${op.seq}'), isTrue);
      }
      expect(laptop.pending(groceries), 0);
      await expectAgree([laptop]);
    }

    for (final edits in [1, 2, 3, 5]) {
      test('restored from a backup, with $edits edits since', () async {
        restore();
        for (var i = 0; i < edits; i++) {
          laptop.addTask(groceries, 'new$i');
        }
        await laptop.sync();
        expect(laptop.store.deviceId, isNot(oldId));
        await expectAllOnce([
          ...['rice', 'beans', 'flour'],
          for (var i = 0; i < edits; i++) 'new$i',
        ]);
      });
    }

    test(
      'restored, when only the numbers of the old changes are left',
      () async {
        final place = world.list(groceries);
        Future<void> forget() async {
          final doc = await world.onDrive(groceries)
            ..dropRecentBefore(world.millis + 1);
          await world.drive
              .signIn('priya')
              .write(place.listFileId, writeListFile(doc, writtenBy: 'priya'));
          await laptop.drive.write(
            place.inboxFileIds['maya']!,
            writeInboxFile(
              Inbox(listId: groceries, memberKey: 'maya'),
              writtenBy: 'maya',
            ),
          );
        }

        for (final edits in [1, 5]) {
          restore();
          await forget();
          for (var i = 0; i < edits; i++) {
            laptop.addTask(groceries, 'new$i');
          }
          await laptop.sync();
          expect(laptop.store.deviceId, isNot(oldId));
          await world.syncUntilQuiet([laptop]);
          expect(
            (await world.onDrive(groceries)).items,
            contains('new${edits - 1}'),
          );
          await expectAgree([laptop]);
        }
      },
    );

    test('restored, when the old change got only to the inbox', () async {
      laptop.store.close();
      copyTo(laptop.folder, backup);
      laptop
        ..open()
        ..addTask(groceries, 'salt');
      final listFile = world.list(groceries).listFileId;
      world.before = (request) async {
        if (request.kind == MockRequestKind.write && request.id == listFile) {
          throw const Killed();
        }
      };
      await laptop.sync();
      world.before = null;
      expect((await world.onDrive(groceries)).items, isNot(contains('salt')));
      restore();
      // It gets the same number as the salt.
      laptop.addTask(groceries, 'new');
      await laptop.sync();
      expect(laptop.store.deviceId, isNot(oldId));
      await expectAllOnce(['rice', 'beans', 'flour', 'salt', 'new']);
    });

    test('that is not copied keeps its ID', () async {
      // Also if the drive no longer has a saved change itself, only its number.
      final place = world.list(groceries);
      final doc = await world.onDrive(groceries)
        ..dropRecentBefore(world.millis + 1);
      await world.drive
          .signIn('priya')
          .write(place.listFileId, writeListFile(doc, writtenBy: 'priya'));
      await laptop.drive.write(
        place.inboxFileIds['maya']!,
        writeInboxFile(
          Inbox(listId: groceries, memberKey: 'maya'),
          writtenBy: 'maya',
        ),
      );

      for (var i = 0; i < 3; i++) {
        laptop.addTask(groceries, 'more$i');
        await laptop.sync(killedBefore: 6 + i);
        await laptop.sync();
        world.pass(const Duration(minutes: 11));
      }
      expect(laptop.store.deviceId, oldId);
    });

    test('copied to a computer that also goes on', () async {
      final other = device('other', 'maya');
      other.store.close();
      copyTo(backup, other.folder);
      other.open();
      for (var i = 0; i < 4; i++) {
        other.addTask(groceries, 'other$i');
        laptop.addTask(groceries, 'laptop$i');
        if (i.isEven) await other.sync();
        await laptop.sync();
      }
      await world.syncUntilQuiet([other, laptop]);
      expect(other.store.deviceId, isNot(laptop.store.deviceId));
      await expectAllOnce([
        for (var i = 0; i < 4; i++) ...['other$i', 'laptop$i'],
      ]);
      await expectAgree([other, laptop]);
    });

    test('restored gives new numbers in all lists', () async {
      restore();
      laptop
        ..addTask('house', 'paint')
        ..addTask(groceries, 'new');
      await laptop.sync();
      await world.syncUntilQuiet([laptop]);
      expect((await world.onDrive('house')).items, contains('paint'));
      expect(laptop.pending('house'), 0);
      await expectAgree([laptop], 'house');
    });
  });

  test('SC-7: a request without an answer', () async {
    final maya = device('maya', 'maya');
    await maya.sync();
    maya.addTask(groceries, 'rice');
    bool isTransfer(MockRequestKind kind) =>
        kind == MockRequestKind.read || kind == MockRequestKind.write;
    for (final kind in [
      MockRequestKind.info,
      MockRequestKind.now,
      MockRequestKind.read,
      MockRequestKind.write,
    ]) {
      world.before = (request) => request.kind == kind
          ? Completer<void>().future
          : Future<void>.value();
      await maya.sync(only: [groceries]);
      expect(
        maya.last[groceries]!.problem,
        isTransfer(kind) ? SyncProblem.slow : SyncProblem.offline,
      );
      expect(maya.pending(groceries), 1);
    }
    world.before = null;
    await maya.sync();
    expect(maya.pending(groceries), 0);
  });

  test('SC-7: one list that takes too long does not stop the others', () async {
    final maya = device('maya', 'maya');
    await maya.sync();
    for (final list in world.lists) {
      if (list.id == 'house' || list.id == groceries) {
        maya.addTask(list.id, 'rice');
      }
    }
    final slow = maya.store.documentIds.firstWhere(
      (id) => id == 'house' || id == groceries,
    );
    final other = slow == 'house' ? groceries : 'house';
    world.before = (request) =>
        request.id == world.list(slow).listFileId &&
            request.kind == MockRequestKind.read
        ? Completer<void>().future
        : Future<void>.value();
    await maya.sync();
    world.before = null;
    expect(maya.last[slow]!.problem, SyncProblem.slow);
    expect(maya.last[other]!.problem, isNull);
    expect(maya.pending(other), 0);
  });

  test('SC-5: a slow connection does not stop a change', () async {
    final maya = device('maya', 'maya')..addTask(groceries, 'rice');
    world.before = (request) async {
      if (request.kind == MockRequestKind.read ||
          request.kind == MockRequestKind.write) {
        world.pass(const Duration(seconds: 20));
      }
    };
    await maya.sync(only: [groceries]);
    world.before = null;
    expect(maya.last[groceries]!.problem, isNull);
    expect(maya.pending(groceries), 0);
  });

  group('SC-13: what others did still arrives', () {
    late SyncDevice maya;

    setUp(() async {
      maya = device('maya', 'maya');
      await maya.sync();
      maya.addTask(groceries, 'rice');
      final daniel = device('daniel', 'daniel')..addTask(groceries, 'beans');
      await daniel.sync();
    });

    Future<void> expectReceived(SyncProblem problem) async {
      await maya.sync(only: [groceries]);
      expect(maya.last[groceries]!.problem, problem);
      expect(maya.pending(groceries), 1);
      expect(maya.doc(groceries).items.keys, containsAll(['rice', 'beans']));
      expect((await world.onDrive(groceries)).items, isNot(contains('rice')));
      final copy = readListFile(
        maya.store.read(groceries)!.copy!,
        ownerKey: 'priya',
      ) as FileContent<SharedDoc>;
      expect(copy.content.items, isNot(contains('rice')));
    }

    test('while the inbox is damaged', () async {
      await maya.drive.write(
        world.list(groceries).inboxFileIds['maya']!,
        Uint8List.fromList([1, 2, 3]),
      );
      await expectReceived(SyncProblem.damaged);
    });

    for (final (error, problem) in const [
      (DriveFull(), SyncProblem.driveFull),
      (DriveForbidden(), SyncProblem.viewOnly),
      (DriveThrottled(), SyncProblem.slowDown),
    ]) {
      for (final isInbox in [true, false]) {
        test(
          'while the drive answers ${problem.name} to writing the ${isInbox ? 'inbox' : 'list'}',
          () async {
            final place = world.list(groceries);
            final file = isInbox
                ? place.inboxFileIds['maya']!
                : place.listFileId;
            world.before = (request) async {
              if (request.id == file && request.kind == MockRequestKind.write) {
                throw error;
              }
            };
            await expectReceived(problem);
            world.before = null;
            await maya.sync();
            expect(maya.pending(groceries), 0);
            expect((await world.onDrive(groceries)).items, contains('rice'));
          },
        );
      }
    }
  });

  test('SC-12: a list that got other files in the middle of a sync', () async {
    final maya = device('maya', 'maya');
    final files = maya.store.read(groceries)!.files!;
    world.before = (request) async {
      if (request.kind == MockRequestKind.now) {
        world.before = null;
        maya.store.setFiles(
          groceries,
          DriveFiles(list: 'gone', inbox: files.inbox),
        );
      }
    };
    await maya.sync(only: [groceries]);
    expect(world.before, isNull);
    expect(maya.last[groceries]!.problem, SyncProblem.notFound);
    expect(maya.store.read(groceries)!.version, isNull);
  });

  group('SC-8:', () {
    late SyncDevice maya;
    late String file;

    setUp(() async {
      maya = device('maya', 'maya');
      await maya.sync();
      maya.addTask(groceries, 'rice');
      file = world.list(groceries).listFileId;
      world.requests.clear();
    });

    Future<Uint8List> now(String id) async =>
        (await world.drive.signIn('priya').read(id)).bytes;

    Future<void> expectProblem(
      SyncProblem problem, {
      Iterable<String>? unchanged,
    }) async {
      final before = [
        for (final id in unchanged ?? [file]) await now(id),
      ];
      await maya.sync();
      expect(maya.last[groceries]!.problem, problem);
      expect(maya.last['house']!.problem, isNull);
      expect([
        for (final id in unchanged ?? [file]) await now(id),
      ], before);
      expect(maya.pending(groceries), 1);
      expect(maya.doc(groceries).items.keys, containsAll(['rice', 'milk']));
    }

    /// Like a newer app.
    Future<void> raise(FormatNumbers numbers) async {
      final doc = (readEnvelope(
        await now(file),
        kind: 'list',
        understands: 99,
        parse: (header, body) => (header, body),
      ) as FileContent<(FileHeader, Map<String, Object?>)>).content;
      await world.drive
          .signIn('priya')
          .write(
            file,
            writeEnvelope(
              FileHeader(kind: 'list', numbers: numbers, more: doc.$1.more),
              doc.$2,
            ),
          );
    }

    Future<void> onlyLook() async {
      final priya = world.drive.signIn('priya');
      final grant = (await priya.grants(file))
          .singleWhere((g) => g.memberKey == 'maya');
      await priya.grant(file, grant.address!, DriveRole.read);
    }

    test('may only look', () async {
      final old = await now(file);
      await maya.sync();
      await onlyLook();
      // What is there is no problem.
      await maya.sync();
      expect(maya.last[groceries]!.problem, isNull);
      expect(maya.pending(groceries), 0);
      // Overwritten, and this device can't write it again.
      await world.drive.signIn('priya').write(file, old);
      await expectProblem(SyncProblem.viewOnly);
      // Looking again costs one small request.
      world.requests.clear();
      await maya.sync(only: [groceries]);
      expect(maya.last[groceries]!.problem, SyncProblem.viewOnly);
      expect(world.requests, hasLength(1));
      // And with nothing waiting, that is no problem.
      final phone = device('phone', 'maya');
      await phone.sync();
      expect(phone.last[groceries]!.problem, isNull);
      expect(phone.doc(groceries).items, contains('milk'));
    });

    test('may only look, and has sent everything', () async {
      await maya.sync();
      await onlyLook();
      world.pass(const Duration(minutes: 11));
      await maya.sync();
      expect(maya.store.read(groceries)!.waiting, isEmpty);
    });

    for (final isLongAgo in [false, true]) {
      test(
        'may only look, in a database that was restored${isLongAgo ? ' long after' : ''}',
        () async {
          final backup = Directory('${world.folder.path}/backup')..createSync();
          void copy(Directory from, Directory to) {
            for (final f in from.listSync().whereType<File>()) {
              f.copySync('${to.path}/${f.uri.pathSegments.last}');
            }
          }

          maya.store.close();
          copy(maya.folder, backup);
          maya
            ..open()
            ..addTask(groceries, 'beans');
          await maya.sync();
          if (isLongAgo) {
            final doc = await world.onDrive(groceries)
              ..dropRecentBefore(world.millis + 1);
            await world.drive
                .signIn('priya')
                .write(file, writeListFile(doc, writtenBy: 'priya'));
          }
          await onlyLook();
          maya.store.close();
          maya.folder
            ..deleteSync(recursive: true)
            ..createSync();
          copy(backup, maya.folder);
          maya
            ..open()
            // The same number as the beans.
            ..addTask(groceries, 'peas');
          await maya.sync(only: [groceries]);
          expect(maya.last[groceries]!.problem, SyncProblem.viewOnly);
          // The rice did arrive, but after so long only the number is left to tell.
          expect(maya.pending(groceries), isLongAgo ? 2 : 1);
        },
      );
    }

    test('damaged list: the change still reaches the inbox', () async {
      final bytes = await now(file);
      bytes[bytes.length ~/ 2] ^= 1;
      await world.drive.signIn('priya').write(file, bytes);
      await expectProblem(SyncProblem.damaged);
      // Looking again costs one small request, until something changes.
      world.requests.clear();
      await maya.sync(only: [groceries]);
      expect(world.requests, hasLength(1));
      expect(maya.last[groceries]!.problem, SyncProblem.damaged);
      final inbox = readInboxFile(
        await now(world.list(groceries).inboxFileIds['maya']!),
        memberKey: 'maya',
      );
      expect(
        (inbox as FileContent<Inbox>).content.ops.values.last.itemId,
        'rice',
      );
    });

    test('damaged inbox', () async {
      final inbox = world.list(groceries).inboxFileIds['maya']!;
      await maya.drive.write(inbox, Uint8List.fromList([1, 2, 3]));
      await expectProblem(SyncProblem.damaged, unchanged: [file, inbox]);
    });

    test('files of another list', () async {
      final other = await now(world.list('new-year-dinner').listFileId);
      await world.drive.signIn('priya').write(file, other);
      await expectProblem(SyncProblem.damaged);
    });

    test('the inbox of another list', () async {
      final inbox = world.list(groceries).inboxFileIds['maya']!;
      final other = writeInboxFile(
        Inbox(listId: 'house', memberKey: 'maya'),
        writtenBy: '',
      );
      await maya.drive.write(inbox, other);
      await expectProblem(SyncProblem.damaged, unchanged: [file, inbox]);
    });

    test('needs a newer app', () async {
      final old = await now(file);
      for (final numbers in const [
        FormatNumbers(format: 9, minWriter: 9),
        FormatNumbers(format: 9, minWriter: 9, minReader: 9),
      ]) {
        await raise(numbers);
        await expectProblem(SyncProblem.appTooOld);
      }
      expect(maya.store.read(groceries)!.numbers.minReader, 9);
      // Remembered, also if someone overwrites the numbers.
      await world.drive.signIn('priya').write(file, old);
      await expectProblem(SyncProblem.appTooOld);
    });

    test('needs a newer app since the moment it was written', () async {
      var hasWritten = false;
      world.before = (request) async {
        if (request.from != maya.drive || request.id != file) return;
        if (request.kind == MockRequestKind.write) hasWritten = true;
        if (request.kind == MockRequestKind.read && hasWritten) {
          world.before = null;
          await raise(const FormatNumbers(format: 9, minWriter: 9));
        }
      };
      await maya.sync();
      expect(world.before, isNull);
      expect(maya.last[groceries]!.problem, isNull);
      expect(maya.last['house']!.problem, isNull);
      expect(maya.store.read(groceries)!.numbers.minWriter, 9);
      expect(maya.pending(groceries), 0);
    });

    test('forgotten here while it is found to need a newer app', () async {
      await raise(const FormatNumbers(format: 9, minWriter: 9, minReader: 9));
      world.before = (request) async {
        if (request.from == maya.drive &&
            request.id == file &&
            request.kind == MockRequestKind.read) {
          world.before = null;
          maya.store.removeDocument(groceries, andWaiting: true);
        }
      };
      await maya.sync();
      expect(world.before, isNull);
      expect(maya.last, isNot(contains(groceries)));
      expect(maya.last['house']!.problem, isNull);
    });

    test('numbers that someone overwrote are put back', () async {
      await raise(const FormatNumbers(format: 9));
      await maya.sync();
      expect(maya.store.read(groceries)!.numbers.format, 9);
      await raise(const FormatNumbers());
      await maya.sync();
      final read = readListFile(await now(file), ownerKey: 'priya');
      expect((read as FileContent<SharedDoc>).header.numbers.format, 9);
    });

    test('the list is gone', () async {
      final priya = world.drive.signIn('priya');
      final bytes = await now(file);
      await priya.trash(file);
      await maya.sync();
      expect(maya.last[groceries]!.problem, SyncProblem.notFound);
      expect(maya.last['house']!.problem, isNull);
      expect(maya.pending(groceries), 1);
      expect(maya.doc(groceries).items, contains('milk'));
      await priya.restore(file);
      expect(await now(file), bytes);
      await maya.sync();
      expect(maya.pending(groceries), 0);
    });

    test('offline: the other lists are not tried', () async {
      maya.drive.isOffline = true;
      await maya.sync();
      expect(world.requests, hasLength(1));
      expect(maya.last, hasLength(maya.store.documentIds.length));
      expect(maya.last.values.map((r) => r.problem).toSet(), {
        SyncProblem.offline,
      });
    });

    test('a task that was deleted for good meanwhile', () async {
      final priya = device('priya', 'priya');
      await priya.sync();
      priya.edit(
        groceries,
        (doc, next) => [
          next().edit('milk', 'delete', const {}, life: Life.deletedForGood),
        ],
      );
      await priya.sync();
      maya.set(groceries, 'milk', Field.title, 'Soy milk');
      await maya.sync();
      List<String>? titles() => [
        for (final op in maya.store.setAside[groceries] ?? const <Op>[])
          op.itemId,
      ];
      expect(titles(), ['milk']);
      expect(maya.pending(groceries), 0);
      // Until the person knows, also after a restart and when it reads the list again.
      maya.restart();
      priya.addTask(groceries, 'beans');
      await priya.sync();
      await maya.sync();
      expect(maya.doc(groceries).items, contains('beans'));
      expect(titles(), ['milk']);
      maya.store.toldAbout(maya.store.setAside[groceries]!);
      expect(titles(), isEmpty);
      priya.addTask(groceries, 'peas');
      await priya.sync();
      await maya.sync();
      expect(titles(), isEmpty);

      // What was saved before someone deleted it is no surprise either.
      maya.set(groceries, 'eggs', Field.title, 'Brown eggs');
      await maya.sync();
      await priya.sync();
      priya.edit(
        groceries,
        (doc, next) => [
          next().edit('eggs', 'delete', const {}, life: Life.deletedForGood),
        ],
      );
      await priya.sync();
      await maya.sync();
      expect(maya.doc(groceries).items['eggs']!.isDeletedForGood, isTrue);
      expect(titles(), isEmpty);

      // What someone deletes themselves is no surprise.
      priya
        ..set(groceries, 'beans', Field.title, 'Beans')
        ..edit(
          groceries,
          (doc, next) => [
            next().edit('beans', 'delete', const {}, life: Life.deletedForGood),
          ],
        );
      await priya.sync();
      expect(priya.pending(groceries), 0);
      expect(priya.store.setAside, isEmpty);
    });
  });

  final failed = [
    for (final test in const [
      FailedDriveTest.noConditionalWrites,
      FailedDriveTest.noVersions,
      FailedDriveTest.oldReads,
      FailedDriveTest.noVersionForMembers,
    ])
      if (test.modes.contains(mode)) test,
  ];
  for (final (i, test_) in [null, ...failed].indexed) {
    test(
      test_ == null
          ? 'SC-10: random things on four devices'
          : 'SC-9: random things on four devices, with ${test_.name}',
      () async {
        for (var seed = 0; seed < 12; seed++) {
          await load({?test_});
          final random = Random(seed * 100 + i);
          final readsCanBeOld = test_ == FailedDriveTest.oldReads;
          final all = [
            for (final (name, person) in [
              ('laptop', 'maya'),
              ('phone', 'maya'),
              ('daniel', 'daniel'),
              ('priya', 'priya'),
            ])
              device(name, person, readsCanBeOld: readsCanBeOld),
          ];
          final made = <String>[];
          for (var step = 0; step < 40; step++) {
            final one = all[random.nextInt(4)];
            world.pass(Duration(seconds: random.nextInt(200)));
            switch (random.nextInt(8)) {
              case 0 || 1:
                one.addTask(groceries, 'new$step');
                made.add('new$step');
              case 2:
                one.set(groceries, 'milk', Field.title, 'Milk $step');
              case 3:
                one.drive.isOffline = !one.drive.isOffline;
              case 4:
                await one.sync(
                  killedBefore: 1 + random.nextInt(9),
                  only: [groceries],
                );
                one.restart();
              case 5:
                // Two at the same moment.
                final other = all[random.nextInt(4)];
                await Future.wait([
                  one.sync(only: [groceries]),
                  if (other != one) other.sync(only: [groceries]),
                ]);
              default:
                await one.sync(only: [groceries]);
            }
          }
          for (final one in all) {
            one.drive.isOffline = false;
          }
          await world.syncUntilQuiet(all);
          world.pass(const Duration(minutes: 11));
          await world.syncUntilQuiet(all);
          // Once more to confirm what was seen for the first time just now.
          world.pass(const Duration(minutes: 11));
          await world.syncUntilQuiet(all);
          expect(
            (await world.onDrive(groceries)).items.keys,
            containsAll(made),
          );
          await expectAgree(all);
          for (final one in all) {
            expect(one.store.read(groceries)!.waiting, isEmpty);
          }
        }
      },
    );
  }

  test('SC-12: a list that is forgotten in the middle of a sync', () async {
    final maya = device('maya', 'maya')..addTask(groceries, 'rice');
    world.before = (request) async {
      if (request.kind == MockRequestKind.write &&
          maya.store.documentIds.contains(groceries)) {
        maya.store.removeDocument(groceries, andWaiting: true);
      }
    };
    await maya.sync();
    world.before = null;
    expect(maya.last, isNot(contains(groceries)));
    expect(maya.last['house']!.problem, isNull);
  });
}
