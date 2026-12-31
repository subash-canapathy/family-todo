import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:family_todo_engine/src/op_json.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

const list = 'groceries';

Op titled(ChangeStart start, String title) => Op(
  id: start.id,
  deviceId: start.deviceId,
  seq: start.seq,
  actor: start.actor,
  hlc: start.hlc,
  itemId: 'milk',
  kind: 'edit',
  writes: {'title': SetField(title)},
);

void main() {
  late Directory folder;
  late int now;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('local_store');
    now = 1000000;
  });
  tearDown(() => folder.delete(recursive: true));

  LocalStore open({
    String provider = 'mock',
    String memberKey = 'priya',
    List<String> upgrades = storeUpgrades,
    bool withList = true,
  }) {
    final store = LocalStore.open(
      folder,
      provider: provider,
      memberKey: memberKey,
      nowMillis: () => now,
      upgrades: upgrades,
    );
    addTearDown(store.close);
    if (withList) store.addDocument(list, ownerKey: 'priya');
    return store;
  }

  Op edit(LocalStore store, String title) =>
      store.edit(list, (next) => [titled(next(), title)]).single;

  List<String> titles(LocalStore store) => [
    for (final change in store.read(list)!.waiting)
      (change.op.writes['title']! as SetField).value! as String,
  ];

  List<File> databases() => [
    for (final file in folder.listSync().whereType<File>())
      if (file.path.endsWith('.db')) file,
  ];

  // A program of its own. Starting several with `dart run` at once doesn't work: they remove each
  // other's copy of SQLite.
  late Directory built;
  setUpAll(() async {
    built = await Directory.systemTemp.createTemp('store_window');
    final build = await Process.run(Platform.resolvedExecutable, [
      ...['build', 'cli', '--output', built.path],
      ...['--target', 'test/support/store_window.dart'],
    ]);
    expect(build.exitCode, 0, reason: '${build.stdout}${build.stderr}');
  });
  tearDownAll(() => built.delete(recursive: true));

  Future<Process> window(List<String> args) => Process.start(
    '${built.path}/bundle/bin/store_window${Platform.isWindows ? '.exe' : ''}',
    [args.first, folder.path, ...args.skip(1)],
  );

  Stream<String> linesOf(Process process) =>
      process.stdout.transform(utf8.decoder).transform(const LineSplitter());

  test('LS-1: each account has a store of its own', () {
    final stores = [open(), open(memberKey: 'daniel'), open(provider: 'other')];
    for (final (i, store) in stores.indexed) {
      edit(store, 'edit $i');
    }
    expect(databases(), hasLength(3));
    for (final (i, store) in stores.indexed) {
      expect(titles(store), ['edit $i']);
      expect(store.read(list)!.waiting.single.op.actor, store.memberKey);
    }
    expect(stores.map((s) => s.deviceId).toSet(), hasLength(3));
  });

  test("LS-1: another account's database is refused", () {
    open().close();
    final mine = databases().single;
    open(memberKey: 'daniel').close();
    final theirs = databases().singleWhere((f) => f.path != mine.path);
    mine.copySync(theirs.path);
    final before = theirs.readAsBytesSync();
    expect(
      () => open(memberKey: 'daniel'),
      throwsA(isA<StoreOfOtherAccount>()),
    );
    expect(theirs.readAsBytesSync(), before);
  });

  test('LS-2: an edit is there after a restart, exactly as made', () {
    final store = open();
    final made = edit(store, 'Milk 🥛');
    final id = store.deviceId;
    store.close();
    final again = open();
    final waiting = again.read(list)!.waiting.single;
    expect(waiting.savedAt, isNull);
    expect(opToJson(waiting.op), opToJson(made));
    expect(
      [waiting.op.deviceId, waiting.op.seq, waiting.op.actor],
      [id, 1, 'priya'],
    );
    expect(titles(again), ['Milk 🥛']);
    expect(edit(again, 'two').seq, 2);
  });

  test('LS-3: an app killed while saving loses nothing it reported', () async {
    final random = Random(3);
    var before = 0;
    for (var round = 0; round < 20; round++) {
      final app = await window(['edit', '100000']);
      final reported = <String>[];
      final started = Completer<void>();
      final done = linesOf(app).listen((line) {
        reported.add(line);
        if (!started.isCompleted) started.complete();
      }).asFuture<void>();
      await started.future;
      await Future<void>.delayed(Duration(microseconds: random.nextInt(20000)));
      app.kill(ProcessSignal.sigkill);
      await app.exitCode;
      await done;

      final store = open();
      final there = [
        for (final change in store.read(list)!.waiting.skip(before))
          '${change.op.seq} ${change.op.id}',
      ];
      // The last line can be cut off, and the last edit can be saved but not reported.
      final last = reported.removeLast();
      expect(there.take(reported.length), reported);
      expect(there[reported.length], startsWith(last));
      expect(there.length, lessThanOrEqualTo(reported.length + 2));
      before += there.length;
      expect(edit(store, 'next').seq, ++before);
    }
  });

  test('LS-3: an app killed while making the store can make it again', () {
    // What such a kill leaves behind: half a write, and the journal to undo it.
    final half = '${folder.path}/half';
    final db = sqlite3.open(half)
      ..execute('PRAGMA cache_size = 1')
      ..execute('BEGIN')
      ..execute('CREATE TABLE t (x)');
    for (var i = 0; i < 50; i++) {
      db.execute('INSERT INTO t VALUES (randomblob(4000))');
    }
    final path = '${folder.path}/${_nameOf('mock', 'priya')}';
    File(half).copySync(path);
    File('$half-journal').copySync('$path-journal');
    db.close();
    expect(File(path).lengthSync(), greaterThan(0));
    expect(edit(open(), 'one').seq, 1);
  });

  test('LS-4: three processes on a new store never repeat a number', () async {
    final apps = await Future.wait([
      for (var i = 0; i < 3; i++) window(['edit', '30']),
    ]);
    final errors = [
      for (final app in apps) app.stderr.transform(utf8.decoder).join(),
    ];
    for (final app in apps) {
      unawaited(app.stdout.drain<void>());
    }
    for (final (i, app) in apps.indexed) {
      expect(await app.exitCode, 0, reason: await errors[i]);
    }
    final ops = [for (final c in open().read(list)!.waiting) c.op];
    expect(ops.map((op) => op.seq), List.generate(90, (i) => i + 1));
    expect(ops.map((op) => op.deviceId).toSet(), hasLength(1));
    for (var i = 1; i < ops.length; i++) {
      expect(ops[i].hlc > ops[i - 1].hlc, isTrue);
    }
  });

  test('LS-5: an edit that goes wrong saves nothing', () {
    final store = open();
    expect(
      () => store.edit(list, (next) {
        titled(next(), 'one');
        throw const FormatException();
      }),
      throwsFormatException,
    );
    // Forgets the second change, or swaps the two.
    for (final keep in [
      (List<Op> ops) => ops.take(1).toList(),
      (List<Op> ops) => ops.reversed.toList(),
    ]) {
      expect(
        () => store.edit(
          list,
          (next) => keep([titled(next(), 'one'), titled(next(), 'two')]),
        ),
        throwsArgumentError,
      );
    }
    expect(() => store.edit('no list', (next) => []), throwsArgumentError);
    expect(store.read(list)!.waiting, isEmpty);
    expect(edit(store, 'one').seq, 1);
  });

  test('LS-5: removing a list asks about waiting changes first', () {
    final store = open();
    edit(store, 'one');
    expect(() => store.removeDocument(list), throwsStateError);
    expect(titles(store), ['one']);
    store.removeDocument(list, andWaiting: true);
    expect(store.read(list), isNull);
    expect(store.documentIds, isEmpty);
    // Others may have seen number 1, so it isn't used again.
    store.addDocument(list, ownerKey: 'priya');
    expect(edit(store, 'two').seq, 2);
    expect(
      () => store.addDocument(list, ownerKey: 'daniel'),
      throwsArgumentError,
    );
  });

  group('LS-6: only one sync at a time,', () {
    test('in one isolate and in two', () async {
      final store = open();
      final other = open();
      final ran = await store.sync((_) async {
        expect(await store.sync((_) async => 'second'), isNull);
        expect(await other.sync((_) async => 'second'), isNull);
        expect(await _syncInIsolate(folder.path), isNull);
        expect(
          await open(memberKey: 'daniel').sync((_) async => 'theirs'),
          'theirs',
        );
        // Editing goes on.
        edit(other, 'meanwhile');
        return 'first';
      });
      expect(ran, 'first');
      expect(await other.sync((_) async => 'second'), 'second');
    });

    test('and one runs when several start at the same moment', () async {
      open();
      final windows = [
        for (var i = 0; i < 3; i++) await _Window.start(folder.path),
      ];
      for (var round = 0; round < 100; round++) {
        // The next round waits for all of them: a slow one still holding the lock would fail it.
        final moment = DateTime.now().millisecondsSinceEpoch + 3;
        final ran = await Future.wait(windows.map((w) => w.syncAt(moment)));
        expect(ran, contains(true), reason: 'round $round');
      }
      for (final window in windows) {
        await window.stop();
      }
    });

    test('also after one that failed', () async {
      final store = open();
      await expectLater(
        store.sync((_) => throw const FormatException()),
        throwsFormatException,
      );
      expect(await store.sync((_) async => 1), 1);
    });

    test('in two processes, and after a kill', () async {
      final app = await window(['sync']);
      expect(await linesOf(app).first, 'syncing');
      final store = open();
      expect(await store.sync((_) async => 1), isNull);
      app.kill(ProcessSignal.sigkill);
      await app.exitCode;
      expect(await store.sync((_) async => 1), 1);
    });
  });

  test('LS-7: a sync saves the copy and what became of the changes', () async {
    final store = open();
    final [a, b, c] = [for (final t in 'abc'.split('')) edit(store, t)];
    final copy = NewCopy(
      Uint8List.fromList([0, 255, 13, 10, 7]),
      numbers: const FormatNumbers(format: 9, minWriter: 8, minReader: 3),
      latest: Hlc(now + 5000, 3),
      at: 88,
    );
    late SyncSession kept;
    await store.sync((session) async {
      kept = session;
      session.save(list, copy: copy, savedAt: {b.id: 77}, done: {a.id});
    });
    void check(LocalStore store) {
      final stored = store.read(list)!;
      expect(stored.copy, copy.bytes);
      expect(stored.copiedAt, 88);
      expect(stored.numbers, copy.numbers);
      expect(
        [for (final w in stored.waiting) (w.op.id, w.savedAt)],
        [(b.id, 77), (c.id, null)],
      );
    }

    check(store);
    check(open());

    // The last step of this one goes wrong.
    final other = sqlite3.open(databases().single.path)
      ..execute(
        'CREATE TRIGGER no BEFORE DELETE ON waiting '
        "BEGIN SELECT raise(ABORT, 'no'); END",
      );
    await store.sync((session) async {
      expect(
        () => session.save(
          list,
          copy: NewCopy(
            Uint8List(1),
            numbers: const FormatNumbers(),
            latest: Hlc(now + 9000),
            at: 99,
          ),
          savedAt: {b.id: 78, c.id: 78},
          done: {b.id},
        ),
        throwsA(isA<SqliteException>()),
      );
    });
    other
      ..execute('DROP TRIGGER no')
      ..close();
    check(store);
    expect(edit(store, 'd').hlc, Hlc(now + 5000, 4));

    // Overwritten by someone: it isn't on the drive any more.
    await store.sync((session) async {
      session.save(list, savedAt: {b.id: null});
      expect(() => session.save('no list', done: {c.id}), throwsArgumentError);
    });
    expect(store.read(list)!.copy, copy.bytes);
    expect(store.read(list)!.waiting.map((w) => w.savedAt), [null, null, null]);
    expect(() => kept.save(list, done: {c.id}), throwsStateError);
  });

  test('LS-12: other files have other versions', () async {
    final store = open()
      ..setFiles(list, const DriveFiles(list: 'l', inbox: 'i'));
    await store.sync(
      (session) async => session.save(
        list,
        copy: NewCopy(
          utf8.encode('a copy'),
          version: 'v1',
          numbers: const FormatNumbers(format: 1, minWriter: 1, minReader: 1),
          latest: const Hlc(1, 0),
          at: 5,
        ),
      ),
    );
    expect(store.read(list)!.version, 'v1');
    store.setFiles(list, const DriveFiles(list: 'l2', inbox: 'i2'));
    final read = store.read(list)!;
    expect([read.files!.list, read.files!.inbox], ['l2', 'i2']);
    expect(read.version, isNull);
    expect(read.copy, utf8.encode('a copy'));
    expect(
      () => store.setFiles('none', const DriveFiles(list: 'l', inbox: 'i')),
      throwsArgumentError,
    );
  });

  test('LS-12: people see the last copy with their waiting changes', () async {
    final daniel = open(memberKey: 'daniel');
    final made = daniel.edit(
      list,
      (next) => [
        next().edit('milk', 'add', {
          'title': SetField('Milk'),
        }, create: const Create(ItemType.task, list)),
      ],
    );
    final other = SharedDoc(id: list, ownerKey: 'priya')..applyAll(made);
    final store = open();
    expect(store.read(list)!.view().items['milk'], isNull);
    await store.sync(
      (session) async => session.save(
        list,
        copy: NewCopy(
          writeListFile(other, writtenBy: 'test'),
          numbers: const FormatNumbers(format: 1, minWriter: 1, minReader: 1),
          latest: other.latest,
          at: 5,
        ),
        // Something newer on the drive doesn't hide the copy.
        numbers: const FormatNumbers(format: 9, minWriter: 9, minReader: 9),
      ),
    );
    expect(store.read(list)!.view().items['milk']!['title'], 'Milk');
    edit(store, 'Oat milk');
    expect(store.read(list)!.view().items['milk']!['title'], 'Oat milk');
  });

  test('LS-12: changes to tell the person about', () async {
    final store = open();
    final [a, b] = [edit(store, 'a'), edit(store, 'b')];
    List<String> ids() => [
      for (final op in store.setAside[list] ?? const <Op>[]) op.id,
    ];
    await store.sync((session) async {
      session.save(list, setAside: [a, b]);
      expect(ids(), [a.id, b.id]);
      store.toldAbout([a]);
      expect(ids(), [b.id]);
      // Found again, as long as it is waiting.
      session.save(list, setAside: [a, b]);
      expect(ids(), [b.id]);
      session.save(list, done: {a.id, b.id});
      expect(ids(), [b.id]);
    });
    store.toldAbout([b]);
    expect(store.setAside, isEmpty);
    final db = sqlite3.open(databases().single.path);
    expect(db.select('SELECT * FROM set_aside'), isEmpty);
    db.close();
  });

  test('LS-12: a renewed device keeps its changes, with new numbers', () async {
    final store = open()..addDocument('trip', ownerKey: 'priya');
    final made = [
      for (final t in ['one', 'two', 'three']) edit(store, t),
    ];
    final trip = store.edit('trip', (next) => [titled(next(), 'Tent')]).single;
    final before = store.deviceId;
    SyncSession? ended;
    await store.sync((session) async {
      ended = session;
      session
        ..save(list, done: {made.first.id}, savedAt: {made[1].id: 7})
        ..renewDevice();
    });
    expect(() => ended!.renewDevice(), throwsStateError);
    final waiting = store.read(list)!.waiting;
    expect(store.deviceId, isNot(before));
    expect(titles(store), ['two', 'three']);
    expect(waiting.map((w) => w.op.id), [made[1].id, made[2].id]);
    expect(waiting.map((w) => w.op.seq), [1, 2]);
    expect(waiting.map((w) => w.op.hlc), [made[1].hlc, made[2].hlc]);
    // Under its new number none of them is on the drive.
    expect(waiting.map((w) => w.savedAt), [null, null]);
    expect(
      [...waiting, ...store.read('trip')!.waiting].map((w) => w.op.deviceId),
      everyElement(store.deviceId),
    );
    expect(store.read('trip')!.waiting.single.op.id, trip.id);
    expect(edit(store, 'four').seq, 3);
  });

  group('LS-8: upgrades:', () {
    const next = [
      ...storeUpgrades,
      'ALTER TABLE documents ADD COLUMN extra TEXT; '
          "UPDATE documents SET extra = 'new';",
    ];

    test('a version 1 store made by the first app still opens', () {
      // Made with version 1. Never changes once an app with a store has been released.
      File('test/fixtures/store_v1.db')
          .copySync('${folder.path}/${_nameOf('mock', 'priya')}');
      final store = open();
      expect(titles(store), ['Oat milk']);
      expect(store.read(list)!.copy, utf8.encode('a copy'));
      expect(edit(store, 'two').seq, 2);
      expect(store.read(list)!.files, isNull);
      store.setFiles(list, const DriveFiles(list: 'l', inbox: 'i'));
      expect(store.read(list)!.files!.inbox, 'i');
    });

    test('data is kept, and an older app leaves it alone', () {
      final old = open();
      edit(old, 'one');
      final updated = open(upgrades: next);
      expect(titles(updated), ['one']);
      expect(edit(updated, 'two').seq, 2);

      // The old app that is still running, and one that starts.
      expect(() => edit(old, 'three'), throwsA(isA<StoreTooNew>()));
      old.close();
      updated.close();
      final before = databases().single.readAsBytesSync();
      expect(open, throwsA(isA<StoreTooNew>()));
      expect(databases().single.readAsBytesSync(), before);
      expect(titles(open(upgrades: next)), ['one', 'two']);
    });

    test('one that fails halfway changes nothing', () {
      edit(open(), 'one');
      expect(
        () => open(upgrades: [...next, 'DROP TABLE waiting; SELECT nonsense;']),
        throwsA(isA<SqliteException>()),
      );
      expect(titles(open()), ['one']);
    });
  });

  test('LS-9: Android neither backs the app up nor moves its data', () {
    final app = Directory('../../android/app/src/main');
    final manifest = File('${app.path}/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:allowBackup="false"'));
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
    final rules = File('${app.path}/res/xml/data_extraction_rules.xml')
        .readAsStringSync();
    for (final part in ['cloud-backup', 'device-transfer']) {
      final body = RegExp(
        '<$part>(.*?)</$part>',
        dotAll: true,
      ).firstMatch(rules)!.group(1)!;
      for (final domain in [
        for (final own in ['root', 'file', 'database', 'sharedpref']) ...[
          own,
          'device_$own',
        ],
        'external',
      ]) {
        expect(body, contains('<exclude domain="$domain" path="."'));
      }
    }
  });

  test('LS-11: a busy database and a full disk are told apart', () {
    final store = open();
    final other = sqlite3.open(databases().single.path)
      ..execute('BEGIN IMMEDIATE');
    expect(() => edit(store, 'one'), throwsA(isA<StoreBusy>()));
    other
      ..execute('ROLLBACK')
      ..close();
    edit(store, 'one');
    store.close();

    // For this connection the disk is as big as the database.
    final full = open(
      upgrades: [...storeUpgrades, 'PRAGMA max_page_count = 1'],
    );
    expect(() => edit(full, 'x' * 100000), throwsA(isA<StoreFull>()));
    expect(edit(full, 'two').seq, 2);
    expect(titles(full), ['one', 'two']);
  });

  test('LS-10: a file that is no database is reported and left alone', () {
    open().close();
    final file = databases().single..writeAsStringSync('not a database' * 99);
    expect(open, throwsA(isA<StoreDamaged>()));
    expect(file.readAsStringSync(), startsWith('not a database'));
  });
}

/// Apart from the tests, so that nothing of them goes along to the isolate.
Future<String?> _syncInIsolate(String folder) => Isolate.run(() async {
  final store = LocalStore.open(
    Directory(folder),
    provider: 'mock',
    memberKey: 'priya',
  );
  final ran = await store.sync((_) async => 'second');
  store.close();
  return ran;
});

/// Another isolate with the same store, which starts a sync at the moment it is told.
class _Window {
  _Window._(this._moments, this._answers);

  static Future<_Window> start(String folder) async {
    final port = ReceivePort();
    await Isolate.spawn(_run, (folder, port.sendPort));
    final answers = StreamIterator<Object?>(port);
    await answers.moveNext();
    return _Window._(answers.current! as SendPort, answers);
  }

  final SendPort _moments;
  final StreamIterator<Object?> _answers;

  /// Whether the sync ran.
  Future<bool> syncAt(int moment) async {
    _moments.send(moment);
    await _answers.moveNext();
    return _answers.current! as bool;
  }

  /// Waits until its store is closed: Windows doesn't delete a file that is open.
  Future<void> stop() async {
    _moments.send(null);
    await _answers.moveNext();
    await _answers.cancel();
  }

  static Future<void> _run((String, SendPort) args) async {
    final (folder, answers) = args;
    final store = LocalStore.open(
      Directory(folder),
      provider: 'mock',
      memberKey: 'priya',
    );
    final moments = ReceivePort();
    answers.send(moments.sendPort);
    await for (final moment in moments) {
      if (moment == null) break;
      while (DateTime.now().millisecondsSinceEpoch < (moment as int)) {}
      final sync = await store.sync((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 2));
        return true;
      });
      answers.send(sync ?? false);
    }
    store.close();
    answers.send(null);
    moments.close();
  }
}

String _nameOf(String provider, String memberKey) {
  final folder = Directory.systemTemp.createTempSync('name');
  try {
    LocalStore.open(folder, provider: provider, memberKey: memberKey).close();
    return folder
        .listSync()
        .map((f) => f.uri.pathSegments.last)
        .singleWhere((name) => name.endsWith('.db'));
  } finally {
    folder.deleteSync(recursive: true);
  }
}
