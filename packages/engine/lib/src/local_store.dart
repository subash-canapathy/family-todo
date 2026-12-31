import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import 'file_envelope.dart';
import 'format.dart';
import 'hlc.dart';
import 'ids.dart';
import 'list_file.dart';
import 'op.dart';
import 'op_json.dart';
import 'shared_doc.dart';

/// One account's data on this device: the last copy of each document, and the changes that aren't
/// safe on the drive yet.
///
/// What people see is a document's [StoredDocument.copy] with its [StoredDocument.waiting] changes
/// applied. An edit only adds a waiting change, so it takes the same time in a list of any size.
///
/// Several processes and isolates can have the same store open. Methods throw [StoreBusy] if
/// another one keeps the database for more than 5 seconds. They wait for the disk, so don't call
/// them where the screen is drawn.
///
/// Never open the files in any other way than with this class, also not to copy them: closing such
/// a file drops SQLite's locks on it (https://sqlite.org/howtocorrupt.html).
class LocalStore {
  LocalStore._(
    this._db,
    this._syncLock,
    this._version,
    this._nowMillis,
    this.memberKey,
  );

  /// Opens the store of [memberKey] at [provider] in [folder], and makes it if there is none. The
  /// folder has to be on this computer's own disk, where nothing syncs it: on Windows in the local,
  /// not the roaming, application data.
  ///
  /// Throws [StoreTooNew] if a newer app has upgraded it, [StoreOfOtherAccount] if the file belongs
  /// to someone else, and [StoreDamaged]. None of them changes the file. [nowMillis] is the device's
  /// clock, and [upgrades] is for tests.
  static LocalStore open(
    Directory folder, {
    required String provider,
    required String memberKey,
    int Function()? nowMillis,
    List<String> upgrades = storeUpgrades,
  }) {
    folder.createSync(recursive: true);
    final account = jsonEncode([provider, memberKey]);
    // Not the ID itself: it may have characters a file name can't have.
    final name = sha256
        .convert(utf8.encode(account))
        .toString()
        .substring(0, 32);
    final path = '${folder.path}/$name.db';
    return _guard(() {
      _checkBeforeOpening(path, account, upgrades.length);
      final db = sqlite3.open(path);
      try {
        db
          ..execute('PRAGMA busy_timeout = 5000')
          // Each change is on the disk before the app says so, also if the power fails.
          ..execute('PRAGMA synchronous = FULL')
          ..execute('PRAGMA fullfsync = ON')
          ..execute('PRAGMA foreign_keys = ON');
        _useWal(db);
        _inTransaction(db, () {
          _upgrade(db, upgrades);
          db.execute('INSERT OR IGNORE INTO device VALUES (1, ?, ?, 0, 0)', [
            account,
            newId(),
          ]);
          final row = db.select('SELECT account FROM device').single;
          if (row['account'] != account) throw const StoreOfOtherAccount();
        });
        return LocalStore._(
          db,
          '$path.sync',
          upgrades.length,
          nowMillis ?? () => DateTime.now().millisecondsSinceEpoch,
          memberKey,
        );
      } catch (_) {
        db.close();
        rethrow;
      }
    });
  }

  final Database _db;
  final String _syncLock;
  final int _version;
  final int Function() _nowMillis;

  /// The account's ID at the provider. Every change made here is by this person.
  final String memberKey;

  /// Names this device in the changes made here. Each account has another.
  String get deviceId => _guard(() => _transaction(_deviceId, isWrite: false));

  // Always read, never remembered: a sync can give this device a new ID.
  String _deviceId() =>
      _db.select('SELECT id FROM device').single['id'] as String;

  void close() => _db.close();

  /// The IDs of all documents: lists, and the person's own document.
  Set<String> get documentIds => _guard(
    () => _transaction(
      () => {
        for (final row in _db.select('SELECT id FROM documents'))
          row['id'] as String,
      },
      isWrite: false,
    ),
  );

  /// Null if there is no such document here.
  StoredDocument? read(String documentId) => _guard(
    () => _transaction(() {
      final rows = _db.select('SELECT * FROM documents WHERE id = ?', [
        documentId,
      ]);
      if (rows.isEmpty) return null;
      final row = rows.single;
      return StoredDocument._(
        id: documentId,
        ownerKey: row['owner_key'] as String,
        files: switch ((row['list_file'], row['inbox_file'])) {
          (final String list, final String inbox) => DriveFiles(
            list: list,
            inbox: inbox,
          ),
          _ => null,
        },
        copy: row['copy'] as Uint8List?,
        version: row['version'] as String?,
        copiedAt: row['copied_at'] as int?,
        numbers: FormatNumbers(
          format: row['format'] as int,
          minWriter: row['min_writer'] as int,
          minReader: row['min_reader'] as int,
        ),
        waiting: [
          for (final change in _db.select(
            'SELECT change, saved_at FROM waiting WHERE document_id = ? ORDER BY seq',
            [documentId],
          ))
            WaitingChange(
              opFromJson(
                jsonDecode(change['change'] as String) as Map<String, Object?>,
              ),
              change['saved_at'] as int?,
            ),
        ],
      );
    }, isWrite: false),
  );

  /// Starts keeping a document. No effect if it is here already with the same owner.
  void addDocument(String documentId, {required String ownerKey}) => _guard(
    () => _transaction(() {
      _db.execute(
        'INSERT OR IGNORE INTO documents (id, owner_key) VALUES (?, ?)',
        [documentId, ownerKey],
      );
      final known = _db.select('SELECT owner_key FROM documents WHERE id = ?', [
        documentId,
      ]);
      if (known.single['owner_key'] != ownerKey) {
        throw ArgumentError('$documentId belongs to someone else');
      }
    }),
  );

  /// Says where a document is on the drive. Until then it isn't synced.
  void setFiles(String documentId, DriveFiles files) => _guard(
    () => _transaction(() {
      _db.execute(
        // Another file has other versions.
        'UPDATE documents SET list_file = ?, inbox_file = ?, version = NULL WHERE id = ?',
        [files.list, files.inbox, documentId],
      );
      if (_db.updatedRows == 0) throw ArgumentError('no document $documentId');
    }),
  );

  /// Forgets a document. Throws a [StateError] if changes are waiting, unless [andWaiting]: then
  /// they are lost.
  void removeDocument(String documentId, {bool andWaiting = false}) => _guard(
    () => _transaction(() {
      if (andWaiting) {
        _db.execute('DELETE FROM waiting WHERE document_id = ?', [documentId]);
      } else if (_db.select(
        'SELECT 1 FROM waiting WHERE document_id = ? LIMIT 1',
        [documentId],
      ).isNotEmpty) {
        throw StateError('$documentId has waiting changes');
      }
      // Its line in `numbering` stays, in case the document comes back.
      _db.execute('DELETE FROM documents WHERE id = ?', [documentId]);
    }),
  );

  /// Saves the changes that [make] returns, all or none, as waiting for the drive. When this
  /// returns, they are safe on this device.
  ///
  /// [make] calls its argument once for each change, to get what tells the change apart from all
  /// others, and returns the changes in that order. It may not use the store.
  List<Op> edit(
    String documentId,
    List<Op> Function(ChangeStart Function() next) make,
  ) => _guard(
    () => _transaction(() {
      if (_db.select('SELECT 1 FROM documents WHERE id = ?', [
        documentId,
      ]).isEmpty) {
        throw ArgumentError('no document $documentId');
      }
      final numbering = _db.select(
        'SELECT last_seq FROM numbering WHERE document_id = ?',
        [documentId],
      );
      var seq = numbering.isEmpty ? 0 : numbering.single['last_seq'] as int;
      final clock = HlcClock(_nowMillis, last: _lastHlc());
      final starts = <ChangeStart>[];
      final deviceId = _deviceId();
      final ops = make(() {
        final start = ChangeStart(
          id: newId(),
          deviceId: deviceId,
          seq: ++seq,
          actor: memberKey,
          hlc: clock.next(),
        );
        starts.add(start);
        return start;
      });
      if (ops.length != starts.length ||
          ops.indexed.any((op) => !starts[op.$1].isOf(op.$2))) {
        throw ArgumentError('not the changes that were started');
      }
      for (final op in ops) {
        _db.execute(
          'INSERT INTO waiting (op_id, document_id, seq, change) VALUES (?, ?, ?, ?)',
          [op.id, documentId, op.seq, jsonEncode(opToJson(op))],
        );
      }
      _db.execute(
        'INSERT INTO numbering VALUES (?, ?) '
        'ON CONFLICT DO UPDATE SET last_seq = excluded.last_seq',
        [documentId, seq],
      );
      _setLastHlc(clock.last);
      return ops;
    }),
  );

  /// Changes made here to something that others had deleted for good meanwhile, by document. They
  /// will never show, so the person has to be told. They stay until [toldAbout] is called.
  Map<String, List<Op>> get setAside => _guard(
    () => _transaction(() {
      final all = <String, List<Op>>{};
      for (final row in _db.select(
        'SELECT * FROM set_aside WHERE told = 0 ORDER BY rowid',
      )) {
        (all[row['document_id'] as String] ??= []).add(
          opFromJson(
            jsonDecode(row['change'] as String) as Map<String, Object?>,
          ),
        );
      }
      return all;
    }, isWrite: false),
  );

  /// The person knows about these [setAside] changes.
  void toldAbout(Iterable<Op> changes) => _guard(
    () => _transaction(() {
      for (final op in changes) {
        _db.execute('UPDATE set_aside SET told = 1 WHERE op_id = ?', [op.id]);
      }
      _forgetTold();
    }),
  );

  /// Not while the change is waiting: the next sync would find it again.
  void _forgetTold() => _db.execute(
    'DELETE FROM set_aside WHERE told = 1 '
    'AND op_id NOT IN (SELECT op_id FROM waiting)',
  );

  /// Runs [body] unless a sync of this account is running already, here or in any other process or
  /// isolate: then returns null at once. If the app is killed, the way is free again.
  Future<T?> sync<T>(Future<T> Function(SyncSession session) body) async {
    // An open transaction in a database of its own. Unlike a lock on a file, it also works between
    // two isolates of one process, such as the app and its background work on Android.
    final lock = _guard(() => sqlite3.open(_syncLock));
    final session = SyncSession._(this);
    try {
      try {
        // Not EXCLUSIVE: then two that start together can stop each other.
        _guard(() => lock.execute('BEGIN IMMEDIATE'));
      } on StoreBusy {
        return null;
      }
      return await body(session);
    } finally {
      session._isOver = true;
      lock.close();
    }
  }

  Hlc _lastHlc() {
    final row = _db.select('SELECT millis, counter FROM device').single;
    return Hlc(row['millis'] as int, row['counter'] as int);
  }

  void _setLastHlc(Hlc last) => _db.execute(
    'UPDATE device SET millis = ?, counter = ?',
    [last.millis, last.counter],
  );

  T _transaction<T>(T Function() body, {bool isWrite = true}) =>
      _inTransaction(_db, () {
        // Another window may have been updated and restarted meanwhile.
        if (_db.userVersion != _version) throw const StoreTooNew();
        return body();
      }, isWrite: isWrite);
}

/// What only a running [LocalStore.sync] may do.
class SyncSession {
  SyncSession._(this._store);

  final LocalStore _store;
  bool _isOver = false;

  /// Says how far the waiting changes of a document got, and replaces its last copy with [copy] if
  /// there is one, all in one step.
  ///
  /// [savedAt] gives, by the ID of a change, when it was seen to be on the drive
  /// ([WaitingChange.savedAt]), or null if it no longer is. [done] are changes that don't have to
  /// be sent again.
  /// [setAside] adds to [LocalStore.setAside].
  ///
  /// With [from], saves nothing and returns false if the document is no longer here or has other
  /// files now.
  ///
  /// [numbers] are the highest valid ones seen for the document, for when there is no copy this app
  /// can read.
  bool save(
    String documentId, {
    DriveFiles? from,
    NewCopy? copy,
    FormatNumbers? numbers,
    Map<String, int?> savedAt = const {},
    Set<String> done = const {},
    List<Op> setAside = const [],
  }) {
    if (_isOver) throw StateError('the sync is over');
    final db = _store._db;
    return _guard(
      () => _store._transaction(() {
        final document = db.select('SELECT * FROM documents WHERE id = ?', [
          documentId,
        ]).firstOrNull;
        if (from != null &&
            (document?['list_file'] != from.list ||
                document?['inbox_file'] != from.inbox)) {
          return false;
        }
        if (document == null) throw ArgumentError('no document $documentId');
        if (copy != null) {
          db.execute(
            'UPDATE documents SET copy = ?, version = ?, copied_at = ? WHERE id = ?',
            [copy.bytes, copy.version, copy.at, documentId],
          );
          if (copy.latest > _store._lastHlc()) _store._setLastHlc(copy.latest);
        }
        if (copy?.numbers ?? numbers case final numbers?) {
          db.execute(
            'UPDATE documents SET format = ?, min_writer = ?, min_reader = ? '
            'WHERE id = ?',
            [numbers.format, numbers.minWriter, numbers.minReader, documentId],
          );
        }
        savedAt.forEach(
          (opId, at) => db.execute(
            'UPDATE waiting SET saved_at = ? WHERE op_id = ? AND document_id = ?',
            [at, opId, documentId],
          ),
        );
        for (final opId in done) {
          db.execute(
            'DELETE FROM waiting WHERE op_id = ? AND document_id = ?',
            [opId, documentId],
          );
        }
        for (final op in setAside) {
          db.execute(
            'INSERT OR IGNORE INTO set_aside (op_id, document_id, change) VALUES (?, ?, ?)',
            [op.id, documentId, jsonEncode(opToJson(op))],
          );
        }
        _store._forgetTold();
        return true;
      }),
    );
  }

  /// Gives this device a new ID, and all its waiting changes new numbers. For when the database was
  /// restored from a backup or copied, so that another change may have the same number. The changes
  /// keep their own IDs, so one that did arrive before doesn't count twice.
  void renewDevice() {
    if (_isOver) throw StateError('the sync is over');
    final db = _store._db;
    _guard(
      () => _store._transaction(() {
        final deviceId = newId();
        db.execute('UPDATE device SET id = ?', [deviceId]);
        final rows = db.select('SELECT * FROM waiting ORDER BY seq');
        db
          ..execute('DELETE FROM waiting')
          ..execute('DELETE FROM numbering');
        final last = <String, int>{};
        for (final row in rows) {
          final documentId = row['document_id'] as String;
          final seq = last.update(documentId, (n) => n + 1, ifAbsent: () => 1);
          final change =
              jsonDecode(row['change'] as String) as Map<String, Object?>;
          db.execute(
            'INSERT INTO waiting (op_id, document_id, seq, change) VALUES (?, ?, ?, ?)',
            [
              row['op_id'],
              documentId,
              seq,
              jsonEncode({...change, 'device': deviceId, 'seq': seq}),
            ],
          );
        }
        last.forEach(
          (documentId, seq) => db.execute(
            'INSERT INTO numbering VALUES (?, ?)',
            [documentId, seq],
          ),
        );
      }),
    );
  }
}

/// A new last copy of a document.
class NewCopy {
  const NewCopy(
    this.bytes, {
    required this.numbers,
    required this.latest,
    required this.at,
    this.version,
  });

  /// A whole file as it goes to or came from the drive, not only what this app understands of it.
  /// So data from a newer app is still there after an update.
  final Uint8List bytes;

  /// The version of the file on the drive that is in it, if the drive gives one.
  final String? version;

  /// The highest valid numbers seen for the document (ADR 0011).
  final FormatNumbers numbers;

  /// The highest time in it. Changes made from now on come after it.
  final Hlc latest;

  /// When it was the same as on the drive, by the drive's clock in UTC milliseconds.
  final int at;
}

/// The two files of a document that this person's app writes, by their IDs on the drive.
class DriveFiles {
  const DriveFiles({required this.list, required this.inbox});

  /// `list.json`.
  final String list;

  /// This person's own inbox.
  final String inbox;
}

/// A document as it is in the [LocalStore].
class StoredDocument {
  const StoredDocument._({
    required this.id,
    required this.ownerKey,
    required this.files,
    required this.copy,
    required this.version,
    required this.copiedAt,
    required this.numbers,
    required this.waiting,
  });

  final String id;
  final String ownerKey;

  /// Null until it is known where the document is on the drive.
  final DriveFiles? files;

  /// The last copy, as a file. Null before the first one.
  final Uint8List? copy;

  /// See [NewCopy.version].
  final String? version;

  /// See [NewCopy.at].
  final int? copiedAt;

  /// The highest valid numbers seen for the document (ADR 0011).
  final FormatNumbers numbers;

  /// The changes made here that have to stay here, in the order they were made.
  final List<WaitingChange> waiting;

  /// What people see: the last copy with the waiting changes applied.
  SharedDoc view() {
    final doc = SharedDoc(id: id, ownerKey: ownerKey);
    if (copy case final copy?) {
      // Not with [numbers]: if the drive has something too new by now, this one still shows.
      if (readListFile(copy, ownerKey: ownerKey) case FileContent(
        :final content,
      )) {
        doc.joinFrom(content);
      }
    }
    doc.applyAll([for (final change in waiting) change.op]);
    return doc;
  }
}

class WaitingChange {
  const WaitingChange(this.op, this.savedAt);

  final Op op;

  /// When it was seen to be on the drive, by the drive's clock in UTC milliseconds. Null if it
  /// isn't there yet.
  final int? savedAt;
}

/// Why a [LocalStore] can't be used.
sealed class StoreException implements Exception {
  const StoreException();
}

/// A newer app has upgraded it. This app must not touch it and has to be updated.
class StoreTooNew extends StoreException {
  const StoreTooNew();
}

/// It holds another account's data.
class StoreOfOtherAccount extends StoreException {
  const StoreOfOtherAccount();
}

/// The file isn't a database any more, or parts of it are lost. An empty file counts as new.
class StoreDamaged extends StoreException {
  const StoreDamaged();
}

/// The device's disk is full. Nothing was saved.
class StoreFull extends StoreException {
  const StoreFull();
}

/// Another process kept it too long. Nothing was saved.
class StoreBusy extends StoreException {
  const StoreBusy();
}

/// What makes a database of each version from the one before it. Once a version has been
/// released to anyone, its text never changes: add another.
const storeUpgrades = [_version1, _version2];

const _version1 = '''
CREATE TABLE device (
  one INTEGER PRIMARY KEY CHECK (one = 1),
  account TEXT NOT NULL,
  id TEXT NOT NULL,
  -- All times are UTC milliseconds. This is the highest time given to a change or seen in one.
  millis INTEGER NOT NULL,
  counter INTEGER NOT NULL
) STRICT;
CREATE TABLE documents (
  id TEXT PRIMARY KEY,
  owner_key TEXT NOT NULL,
  copy BLOB,
  copied_at INTEGER,
  format INTEGER NOT NULL DEFAULT 1,
  min_writer INTEGER NOT NULL DEFAULT 1,
  min_reader INTEGER NOT NULL DEFAULT 1
) STRICT;
-- The number of the last change made here, also for documents that are gone.
CREATE TABLE numbering (
  document_id TEXT PRIMARY KEY,
  last_seq INTEGER NOT NULL
) STRICT;
CREATE TABLE waiting (
  op_id TEXT PRIMARY KEY,
  document_id TEXT NOT NULL REFERENCES documents (id),
  seq INTEGER NOT NULL,
  change TEXT NOT NULL,
  saved_at INTEGER,
  UNIQUE (document_id, seq)
) STRICT;
''';

const _version2 = '''
ALTER TABLE documents ADD COLUMN list_file TEXT;
ALTER TABLE documents ADD COLUMN inbox_file TEXT;
-- Of the file on the drive that is in the copy.
ALTER TABLE documents ADD COLUMN version TEXT;
-- Changes the person has to be told about, see LocalStore.setAside.
CREATE TABLE set_aside (
  op_id TEXT PRIMARY KEY,
  document_id TEXT NOT NULL,
  change TEXT NOT NULL,
  told INTEGER NOT NULL DEFAULT 0
) STRICT;
''';

/// Looks at an existing file without changing it.
void _checkBeforeOpening(String path, String account, int newest) {
  if (!File(path).existsSync()) return;
  final db = sqlite3.open(path, mode: OpenMode.readOnly);
  try {
    db.execute('PRAGMA busy_timeout = 5000');
    if (db.userVersion > newest) throw const StoreTooNew();
    if (db.userVersion == 0) return; // The app was killed while making it.
    if (db.select('SELECT account FROM device').firstOrNull case final row?
        when row['account'] != account) {
      throw const StoreOfOtherAccount();
    }
  } on SqliteException catch (e) {
    // The app was killed while making it, and only opening it for writing can clean up. That checks
    // the same things again.
    if (e.resultCode != SqlError.SQLITE_READONLY) rethrow;
  } finally {
    db.close();
  }
}

/// While another process does the same to a new file, SQLite says busy without waiting.
void _useWal(Database db) {
  final waited = Stopwatch()..start();
  while (true) {
    try {
      db.execute('PRAGMA journal_mode = WAL');
      return;
    } on SqliteException catch (e) {
      if (e.resultCode != SqlError.SQLITE_BUSY ||
          waited.elapsed > const Duration(seconds: 5)) {
        rethrow;
      }
      sleep(const Duration(milliseconds: 5));
    }
  }
}

void _upgrade(Database db, List<String> upgrades) {
  final from = db.userVersion;
  if (from > upgrades.length) throw const StoreTooNew();
  for (final upgrade in upgrades.skip(from)) {
    db.execute(upgrade);
  }
  if (from < upgrades.length) db.userVersion = upgrades.length;
}

T _inTransaction<T>(Database db, T Function() body, {bool isWrite = true}) {
  db.execute(isWrite ? 'BEGIN IMMEDIATE' : 'BEGIN');
  try {
    final result = body();
    db.execute('COMMIT');
    return result;
  } catch (_) {
    // Some errors have ended the transaction already.
    if (!db.autocommit) db.execute('ROLLBACK');
    rethrow;
  }
}

T _guard<T>(T Function() body) {
  try {
    return body();
  } on SqliteException catch (e) {
    throw switch (e.resultCode) {
      SqlError.SQLITE_CORRUPT || SqlError.SQLITE_NOTADB => const StoreDamaged(),
      SqlError.SQLITE_FULL => const StoreFull(),
      SqlError.SQLITE_BUSY => const StoreBusy(),
      _ => e,
    };
  }
}
