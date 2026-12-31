import 'dart:io';

import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:family_todo_engine/src/mock_drive.dart';
import 'package:family_todo_engine/src/mock_faults.dart';
import 'package:family_todo_engine/src/sample_household.dart';

/// Stands for the app being killed. No [DriveException], so nothing handles it.
class Killed implements Exception {
  const Killed();
}

/// The sample household on a pretend drive, with a clock the test moves.
class SyncWorld {
  SyncWorld._(this.drive, this.lists, this.folder, this._now);

  static Future<SyncWorld> load(
    MockDriveMode mode, {
    Set<FailedDriveTest> failedTests = const {},
  }) async {
    final now = _Now();
    final household = SampleHousehold.fromJson(
      File('../../docs/evals/mock-data/household.json').readAsStringSync(),
    );
    final drive = MockDrive.inMemory(
      mode: mode,
      people: household.people,
      clock: () => DateTime.fromMillisecondsSinceEpoch(now.millis, isUtc: true),
      failedTests: failedTests,
    );
    return SyncWorld._(
      drive,
      await household.loadInto(drive),
      Directory.systemTemp.createTempSync('sync'),
      now,
    );
  }

  final MockDrive drive;
  final List<SampleList> lists;
  final Directory folder;
  final _Now _now;

  int get millis => _now.millis;
  void pass(Duration time) => _now.millis += time.inMilliseconds;

  /// What the drive was asked for, since a test last emptied it.
  final List<MockRequest> requests = [];

  SampleList list(String id) => lists.singleWhere((l) => l.id == id);

  /// Everything devices do goes through here, for [requests] and for killing one.
  Future<void> Function(MockRequest request)? before;

  SyncDevice device(String name, String person, {bool readsCanBeOld = false}) {
    drive.beforeRequest ??= (request) async {
      requests.add(request);
      await before?.call(request);
    };
    return SyncDevice(this, name, person, readsCanBeOld: readsCanBeOld);
  }

  /// What `list.json` holds.
  Future<SharedDoc> onDrive(String listId) async {
    final place = list(listId);
    final faults = drive.beforeRequest;
    drive.beforeRequest = null;
    final file = await drive.signIn(place.ownerKey).read(place.listFileId);
    drive.beforeRequest = faults;
    final read = readListFile(file.bytes, ownerKey: place.ownerKey);
    return (read as FileContent<SharedDoc>).content;
  }

  /// Syncs [devices] until nobody writes any more.
  Future<void> syncUntilQuiet(Iterable<SyncDevice> devices) async {
    for (var round = 0; round < 20; round++) {
      final before = requests.length;
      for (final device in devices) {
        if (!device.drive.isOffline) await device.sync();
      }
      final writes = requests
          .skip(before)
          .where((r) => r.kind == MockRequestKind.write);
      if (writes.isEmpty) return;
      pass(const Duration(seconds: 40));
    }
    throw StateError('never quiet');
  }
}

class _Now {
  /// 2027-01-06T17:45:00Z.
  int millis = 1799257500000;
}

/// One device of one person, with a database of its own.
class SyncDevice {
  SyncDevice(this.world, this.name, this.person, {this.readsCanBeOld = false})
    : drive = world.drive.signIn(person, device: name) {
    open();
    for (final list in world.lists) {
      if (list.ownerKey == person || list.memberKeys.contains(person)) {
        store
          ..addDocument(list.id, ownerKey: list.ownerKey)
          ..setFiles(
            list.id,
            DriveFiles(
              list: list.listFileId,
              inbox: list.inboxFileIds[person]!,
            ),
          );
      }
    }
  }

  final SyncWorld world;
  final String name;
  final String person;
  final MockDriveStore drive;
  final bool readsCanBeOld;

  /// How far this device's clock is off.
  Duration clockOffset = Duration.zero;

  late LocalStore store;
  late Syncer syncer;

  Directory get folder => Directory('${world.folder.path}/$name');

  int _millis() => world.millis + clockOffset.inMilliseconds;

  void open() {
    store = LocalStore.open(
      folder,
      provider: 'mock',
      memberKey: person,
      nowMillis: _millis,
    );
    syncer = Syncer(
      store,
      drive,
      writtenBy: name,
      nowMillis: _millis,
      readsCanBeOld: readsCanBeOld,
      requestLimit: const Duration(seconds: 1),
      transferLimit: const Duration(seconds: 1),
    );
  }

  void restart() {
    store.close();
    open();
  }

  /// Syncs once, or gives up like an app that is killed before its request number [killedBefore].
  /// Returns whether it got to the end.
  Future<bool> sync({int? killedBefore, Iterable<String>? only}) async {
    if (killedBefore != null) {
      var asked = 0;
      world.before = (request) async {
        if (request.from == drive && ++asked >= killedBefore) {
          throw const Killed();
        }
      };
    }
    try {
      last = (await syncer.sync(only))!;
      return true;
    } on Killed {
      return false;
    } finally {
      if (killedBefore != null) world.before = null;
    }
  }

  /// What the last sync said.
  Map<String, SyncResult> last = const {};

  SharedDoc doc(String listId) => store.read(listId)!.view();

  List<Op> edit(
    String listId,
    List<Op> Function(SharedDoc doc, NextChange next) make,
  ) {
    final now = doc(listId);
    return store.edit(listId, (next) => make(now, next));
  }

  void addTask(String listId, String id, {String? title}) => edit(
    listId,
    (doc, next) => [
      next().edit(id, 'add', {
        Field.title: SetField(title ?? id),
        Field.position: SetField(positionAtTop(doc)),
      }, create: Create(ItemType.task, listId)),
    ],
  );

  void set(String listId, String itemId, String field, Object? value) => edit(
    listId,
    (doc, next) => [
      next().edit(itemId, 'edit', {
        field: SetField(
          value,
          base: doc.items[itemId]?.fields[field]?.stamp.opId,
        ),
      }),
    ],
  );

  /// Changes that aren't known to be saved.
  int pending(String listId) =>
      store.read(listId)!.waiting.where((w) => w.savedAt == null).length;
}

/// An order key before those of all tasks.
String positionAtTop(SharedDoc doc) {
  final keys = [
    for (final item in doc.items.values)
      if (item.type == ItemType.task) ?item[Field.position] as String?,
  ]..sort();
  return orderKeyAt(keys, 0);
}
