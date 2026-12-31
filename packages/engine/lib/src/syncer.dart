import 'dart:async';
import 'dart:typed_data';

import 'drive_store.dart';
import 'file_envelope.dart';
import 'format.dart';
import 'inbox.dart';
import 'list_file.dart';
import 'local_store.dart';
import 'op.dart';
import 'shared_doc.dart';

/// Why a document isn't fully in sync. Waiting changes stay on the device in every case.
enum SyncProblem {
  /// No answer from the drive.
  offline,

  /// This file took too long.
  slow,
  signInExpired,

  /// The provider asks to slow down.
  slowDown,

  /// The owner's drive is full.
  driveFull,

  /// The file isn't there, or this person has no access any more.
  notFound,
  forbidden,

  /// This person may only look, and changes are waiting.
  viewOnly,

  /// A file isn't what an app wrote. Only the owner's app repairs it.
  damaged,

  /// Only a newer app can write the file, or show it.
  appTooOld,

  /// Others kept writing at the same moment. The next sync tries again.
  busy;

  /// Whether the other documents would have the same problem.
  bool get isForAll => switch (this) {
    offline || signInExpired || slowDown => true,
    _ => false,
  };
}

/// What came of syncing one document.
class SyncResult {
  const SyncResult({this.problem, this.retryAfter});

  /// Null if the device and the drive have the same.
  final SyncProblem? problem;

  /// With [SyncProblem.slowDown], if the provider said how long.
  final Duration? retryAfter;
}

/// Brings this account's documents in step with the drive (sync-design.md, Algorithms).
///
/// A change goes to the person's inbox first, which is what the owner's app repairs a list from. Then
/// it goes into `list.json`. It counts as saved once a later read shows it there, and has to stay
/// here until it is still there [confirmAfter] later: on Google Drive two devices can overwrite each
/// other without noticing.
class Syncer {
  Syncer(
    this._store,
    this._drive, {
    required this.writtenBy,
    this.requestLimit = const Duration(minutes: 1),
    this.transferLimit = const Duration(minutes: 5),
    this.readsCanBeOld = false,
    int Function()? nowMillis,
  }) : _nowMillis = nowMillis ?? (() => DateTime.now().millisecondsSinceEpoch) {
    if (_store.memberKey != _drive.memberKey) {
      throw ArgumentError('the store and the drive are of different accounts');
    }
  }

  static const confirmAfter = Duration(minutes: 10);

  /// What was read longer ago isn't good enough to write on, such as when the computer slept in
  /// between. From the end of the read: a slow connection must not stop it.
  static const _oldRead = Duration(seconds: 30);

  /// How far apart two reads have to be if [readsCanBeOld].
  static const _apart = Duration(minutes: 1);

  static const _tries = 5;

  final LocalStore _store;
  final DriveStore _drive;

  /// The app and its version, for people who look inside a file.
  final String writtenBy;

  /// A request without an answer after this time counts as [DriveUnreachable].
  final Duration requestLimit;

  /// The same for reading or writing a file, which counts as [SyncProblem.slow]. A write may still
  /// arrive.
  final Duration transferLimit;

  /// Whether the drive sometimes answers with what a file held before (spike SY2). Then a change
  /// counts as saved only after two reads, at least a minute apart, show it.
  final bool readsCanBeOld;

  final int Function() _nowMillis;

  /// With [readsCanBeOld]: when a change was first seen on the drive.
  final Map<String, int> _firstSeen = {};

  /// With [readsCanBeOld]: the version last read of a document, and when it was first read.
  final Map<String, (String, int)> _firstRead = {};

  /// What was the matter with a list that nobody has changed since. It isn't read again until then.
  final Map<String, (_Look, SyncResult)> _stuck = {};

  /// Syncs [documentIds], or all documents, one after the other. Null if another window or process
  /// is syncing this account.
  Future<Map<String, SyncResult>?> sync([Iterable<String>? documentIds]) =>
      _store.sync((session) async {
        final results = <String, SyncResult>{};
        SyncResult? forAll;
        for (final id in documentIds ?? _store.documentIds) {
          if (_store.read(id)?.files == null) continue;
          final result = forAll ?? await _syncOne(session, id);
          if (result == null) continue;
          results[id] = result;
          if (result.problem?.isForAll ?? false) forAll = result;
        }
        return results;
      });

  /// Null if the document isn't here or isn't on the drive yet.
  Future<SyncResult?> _syncOne(SyncSession session, String id) async {
    final sending = _Sending();
    try {
      for (var i = 0; i < _tries; i++) {
        final stored = _store.read(id);
        final files = stored?.files;
        if (files == null) return null;
        final result = await _try(session, stored!, files, sending);
        if (result != null) return result;
      }
      return const SyncResult(problem: SyncProblem.busy);
    } on DriveException catch (e) {
      return _problem(e);
    } on _TooSlow {
      return const SyncResult(problem: SyncProblem.slow);
    }
  }

  static SyncResult _problem(DriveException e) => SyncResult(
    problem: switch (e) {
      DriveUnreachable() => SyncProblem.offline,
      DriveSignInExpired() => SyncProblem.signInExpired,
      DriveThrottled() => SyncProblem.slowDown,
      DriveFull() => SyncProblem.driveFull,
      DriveNotFound() => SyncProblem.notFound,
      DriveForbidden() => SyncProblem.forbidden,
      DriveVersionChanged() => SyncProblem.busy,
      DriveNameTaken() || DriveAddressRefused() => throw StateError('$e'),
    },
    retryAfter: e is DriveThrottled ? e.retryAfter : null,
  );

  /// Null if [write] worked. What was read before still counts if it didn't.
  Future<SyncResult?> _failure(Future<void> Function() write) async {
    try {
      await write();
      return null;
    } on DriveVersionChanged {
      rethrow;
    } on DriveForbidden {
      // Some drives say only now that this person may just look.
      return const SyncResult(problem: SyncProblem.viewOnly);
    } on DriveException catch (e) {
      return _problem(e);
    } on _TooSlow {
      return const SyncResult(problem: SyncProblem.slow);
    }
  }

  /// One attempt. Null if it has to start again, because someone else was faster.
  Future<SyncResult?> _try(
    SyncSession session,
    StoredDocument stored,
    DriveFiles files,
    _Sending sending,
  ) async {
    final id = stored.id;
    final waiting = stored.waiting;
    final item = await _ask(_drive.info(files.list));
    if (item.version != null &&
        item.version == stored.version &&
        !await _hasWork(waiting)) {
      return const SyncResult();
    }
    final look = (
      file: files.list,
      version: item.version,
      mayWrite: item.mayWrite,
      waiting: waiting.length,
      last: waiting.lastOrNull?.op.id,
    );
    if (_stuck[id] case (final before, final result) when before == look) {
      return result;
    }
    _stuck.remove(id);

    final readFrom = _nowMillis();
    final file = await _transfer(_drive.read(files.list));
    final readAt = _nowMillis();
    if (file.version == null &&
        waiting.isEmpty &&
        _sameBytes(file.bytes, stored.copy)) {
      return const SyncResult();
    }
    final read = _readList(file.bytes, stored);
    final mayWrite = item.mayWrite != false;

    SyncResult? failure;
    if (waiting.isNotEmpty && mayWrite) {
      var isAgain = false;
      try {
        failure =
            await _failure(() async {
              final problem = await _send(
                stored,
                files,
                sending,
                switch (read) {
                  FileContent(:final content) => content,
                  _ => null,
                },
              );
              if (problem != null) failure = SyncResult(problem: problem);
            }) ??
            failure;
      } on DriveVersionChanged {
        isAgain = true;
      } on _CopiedDevice {
        session.renewDevice();
        _firstSeen.clear();
        isAgain = true;
      }
      if (isAgain) return null;
    }

    /// Doesn't ask again until something changes.
    SyncResult stuck(SyncProblem problem) {
      final result = SyncResult(problem: problem);
      if (failure != null) return result;
      if (look.version == null || look.mayWrite == null || readsCanBeOld) {
        return result;
      }
      _stuck[id] = (look, result);
      return result;
    }

    switch (read) {
      case FileDamaged():
        return stuck(SyncProblem.damaged);
      case FileTooNew():
        final isThere = session.save(
          id,
          from: files,
          numbers: stored.numbers.join(read.header.numbers),
        );
        return isThere ? stuck(SyncProblem.appTooOld) : null;
      case FileContent():
    }

    /// The last copy may hold what someone overwrote on the drive meanwhile.
    SharedDoc withLastCopy() {
      final doc = SharedDoc(id: id, ownerKey: stored.ownerKey);
      if (stored.copy case final copy?) {
        if (_readList(copy, stored) case FileContent(:final content)) {
          doc.joinFrom(content);
        }
      }
      return doc..joinFrom(read.content);
    }

    // Without a copy in the inbox a change isn't safe in the list, so then nothing is written.
    var canPublish = mayWrite && read.mayWrite && failure == null;
    var merged = withLastCopy();
    var last = (file: file, header: read.header, content: read.content);
    final setAside = <Op>[];
    if (canPublish) {
      final ops = [for (final change in waiting) change.op];
      // Before anything else of this person: what they deleted themselves is no surprise.
      for (final WaitingChange(:op, :savedAt) in waiting) {
        if (merged.apply(op) == OpResult.itemRemoved && savedAt == null) {
          setAside.add(op);
        }
      }
      merged.applyAll([
        // Also changes this person made on another device, which may be gone.
        for (final op in sending.inbox?.ops.values ?? const <Op>[])
          if (!merged.seen.contains(op.deviceId, op.seq)) op,
      ]);
      // Those that needed one from the inbox first.
      merged.applyAll(ops);
    }
    if (canPublish && !_isSame(merged, last.header, last.content)) {
      final now = _nowMillis();
      if ((now - readAt).abs() > _oldRead.inMilliseconds ||
          (now - readFrom).abs() > (transferLimit + _oldRead).inMilliseconds) {
        return null;
      }
      try {
        failure = await _failure(
          () => _transfer(
            _drive.write(
              files.list,
              writeListFile(merged, writtenBy: writtenBy),
              ifVersion: file.version,
            ),
          ),
        );
      } on DriveVersionChanged {
        return null;
      }
      if (failure == null) {
        final back = await _transfer(_drive.read(files.list));
        final backRead = _readList(back.bytes, stored);
        // Also if a newer app has just made it a file this app may not write.
        if (backRead is! FileContent<SharedDoc> || !backRead.mayWrite) {
          return null;
        }
        final arrived = _Arrived(backRead.content);
        final wanted = _Arrived(merged);
        if (waiting.any((w) => wanted.has(w.op) && !arrived.has(w.op))) {
          return null;
        }
        last = (file: back, header: backRead.header, content: backRead.content);
        merged.joinFrom(last.content);
      } else {
        canPublish = false;
        merged = withLastCopy();
        setAside.clear();
      }
    }

    final now = (await _ask(_drive.now())).millisecondsSinceEpoch;
    final savedTimes = <String, int?>{};
    final done = <String>{};
    var isAllThere = true;
    final wasThere = _Arrived(read.content);
    final isThere = _Arrived(last.content);
    for (final WaitingChange(:op, :savedAt) in waiting) {
      // Overwritten meanwhile and written again just now: the 10 minutes start again.
      final before = wasThere.has(op) ? savedAt : null;
      if (!wasThere.has(op)) _firstSeen.remove(op.id);
      if (!isThere.has(op)) {
        savedTimes[op.id] = null;
        isAllThere = false;
      } else if (before == null) {
        // Whoever may only look can't have sent it. If their database was restored, the number may
        // be of another change.
        final isSure = mayWrite || isThere.hasItself(op);
        isAllThere &= isSure;
        savedTimes[op.id] = isSure && _countsAsSaved(op, now) ? now : null;
      } else if (now - before >= confirmAfter.inMilliseconds &&
          (sending.found.contains(op.id) || !mayWrite)) {
        done.add(op.id);
      }
    }
    // What this app can't read or write has to stay as it is.
    final isSame = !read.mayWrite || _isSame(merged, last.header, last.content);
    final isSaved = session.save(
      id,
      from: files,
      copy: NewCopy(
        isSame ? last.file.bytes : writeListFile(merged, writtenBy: writtenBy),
        // If something is missing there, the next sync has to write, also if nobody else does.
        version: isSame || !canPublish
            ? _settledVersion(id, last.file.version, now)
            : null,
        numbers: merged.numbers,
        latest: merged.latest,
        at: now,
      ),
      savedAt: savedTimes,
      done: done,
      setAside: setAside,
    );
    // Forgotten here meanwhile, or it is another file now.
    if (!isSaved) return null;
    done.forEach(_firstSeen.remove);
    if (failure != null) return failure;
    if (canPublish || isAllThere) return const SyncResult();
    return stuck(mayWrite ? SyncProblem.appTooOld : SyncProblem.viewOnly);
  }

  /// [version], unless it may have come with what the file held before. Then the file is read again.
  String? _settledVersion(String id, String? version, int now) {
    if (!readsCanBeOld || version == null) return version;
    final first = _firstRead[id];
    if (first == null || first.$1 != version) {
      _firstRead[id] = (version, now);
      return null;
    }
    return now - first.$2 < _apart.inMilliseconds ? null : version;
  }

  /// Whether a change isn't saved yet, or it is time to check that it still is.
  Future<bool> _hasWork(List<WaitingChange> waiting) async {
    if (waiting.isEmpty) return false;
    if (waiting.any((w) => w.savedAt == null)) return true;
    final now = (await _ask(_drive.now())).millisecondsSinceEpoch;
    return waiting.any((w) => now - w.savedAt! >= confirmAfter.inMilliseconds);
  }

  bool _countsAsSaved(Op op, int now) {
    if (!readsCanBeOld) return true;
    final first = _firstSeen.putIfAbsent(op.id, () => now);
    if (now - first < _apart.inMilliseconds) return false;
    _firstSeen.remove(op.id);
    return true;
  }

  /// Puts the waiting changes into this person's inbox. Throws [DriveVersionChanged] if it has to
  /// start again, because another device of this person was faster.
  Future<SyncProblem?> _send(
    StoredDocument stored,
    DriveFiles files,
    _Sending sending,
    SharedDoc? onDrive,
  ) async {
    List<Op> missingIn(Inbox inbox) => [
      for (final WaitingChange(:op) in stored.waiting)
        if (!inbox.ops.containsKey(op.id)) op,
    ];
    if (sending.inbox case final inbox?) {
      // Sent in an earlier attempt of this sync.
      if (_isCopiedDevice(stored, inbox, onDrive)) throw const _CopiedDevice();
      if (missingIn(inbox).isEmpty) return null;
    }
    final file = await _transfer(_drive.read(files.inbox));
    final Inbox inbox;
    switch (_readInbox(file.bytes, stored.id)) {
      case FileDamaged():
        return SyncProblem.damaged;
      case FileTooNew() || FileContent(mayWrite: false):
        return SyncProblem.appTooOld;
      case FileContent(:final content):
        inbox = content;
    }
    if (_isCopiedDevice(stored, inbox, onDrive)) throw const _CopiedDevice();
    sending.found = {...inbox.ops.keys};
    final missing = missingIn(inbox);
    if (missing.isEmpty) {
      sending.inbox = inbox;
      return null;
    }
    missing.forEach(inbox.add);
    final now = await _ask(_drive.now());
    inbox.setDevice(
      missing.first.deviceId,
      DeviceFormat(format: currentFormat, asOf: now.millisecondsSinceEpoch),
    );
    await _transfer(
      _drive.write(
        files.inbox,
        writeInboxFile(inbox, writtenBy: writtenBy),
        ifVersion: file.version,
      ),
    );
    if (_drive.hasConditionalWrites && file.version != null) {
      sending.inbox = inbox;
      return null;
    }
    // Another device of this person may have written at the same moment.
    final back = await _transfer(_drive.read(files.inbox));
    if (_readInbox(back.bytes, stored.id) case FileContent(:final content)
        when missing.every((op) => content.ops.containsKey(op.id))) {
      sending.inbox = content;
      return null;
    }
    throw const DriveVersionChanged();
  }

  /// Whether this device's ID and numbers were used for other changes than the ones made here: its
  /// database was restored from a backup, or copied to another computer.
  bool _isCopiedDevice(StoredDocument stored, Inbox inbox, SharedDoc? onDrive) {
    final deviceId = _store.deviceId;
    final seen = onDrive?.seen;
    final recent = onDrive?.recentChanges ?? const <String, Op>{};
    final known = [...recent.values, ...inbox.ops.values];
    final ids = {for (final op in known) op.id};
    return stored.waiting.any(
      (w) =>
          known.any(
            (op) =>
                op.deviceId == deviceId &&
                op.seq == w.op.seq &&
                op.id != w.op.id,
          ) ||
          // On the drive, but not this change: it was another one, so long ago that only its
          // number is left.
          w.savedAt == null &&
              !ids.contains(w.op.id) &&
              (seen?.contains(deviceId, w.op.seq) ?? false),
    );
  }

  FileRead<SharedDoc> _readList(Uint8List bytes, StoredDocument stored) {
    final read = readListFile(
      bytes,
      ownerKey: stored.ownerKey,
      remembered: stored.numbers,
    );
    return read is FileContent<SharedDoc> && read.content.id != stored.id
        ? FileDamaged('another list', header: read.header)
        : read;
  }

  FileRead<Inbox> _readInbox(Uint8List bytes, String documentId) {
    final read = readInboxFile(bytes, memberKey: _drive.memberKey);
    return read is FileContent<Inbox> && read.content.listId != documentId
        ? FileDamaged('the inbox of another list', header: read.header)
        : read;
  }

  Future<T> _ask<T>(Future<T> request) => request.timeout(
    requestLimit,
    onTimeout: () => throw const DriveUnreachable(),
  );

  Future<T> _transfer<T>(Future<T> request) =>
      request.timeout(transferLimit, onTimeout: () => throw const _TooSlow());
}

typedef _Look = ({
  String file,
  String? version,
  bool? mayWrite,
  int waiting,
  String? last,
});

/// What the attempts of one sync have in common.
class _Sending {
  /// This person's inbox, once all waiting changes are in it.
  Inbox? inbox;

  /// The changes that were in it before this sync wrote it.
  Set<String> found = const {};
}

class _TooSlow implements Exception {
  const _TooSlow();
}

/// See [Syncer._isCopiedDevice].
class _CopiedDevice implements Exception {
  const _CopiedDevice();
}

/// Tells which changes are in a document.
class _Arrived {
  _Arrived(this._doc)
    : _ids = {
        for (final op in _doc.recentChanges.values)
          (op.deviceId, op.seq): op.id,
      };

  final SharedDoc _doc;
  final Map<(String, int), String> _ids;

  /// By its number, unless that is of another change: a copied database gives the same ones.
  bool has(Op op) =>
      _doc.seen.contains(op.deviceId, op.seq) &&
      (_ids[(op.deviceId, op.seq)] ?? op.id) == op.id;

  bool hasItself(Op op) => _doc.recentChanges.containsKey(op.id);
}

/// Whether [doc] is what a file with [header] and [content] holds. The numbers in the header count
/// too: [content] also has the ones this device remembers.
bool _isSame(SharedDoc doc, FileHeader header, SharedDoc content) =>
    doc.numbers == header.numbers && _sameContent(doc, content);

/// The same state always gives the same bytes.
bool _sameContent(SharedDoc a, SharedDoc b) => _sameBytes(
  writeListFile(a, writtenBy: ''),
  writeListFile(b, writtenBy: ''),
);

bool _sameBytes(Uint8List a, Uint8List? b) {
  if (b == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
