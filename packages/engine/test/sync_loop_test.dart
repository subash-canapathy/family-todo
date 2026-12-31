import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:test/test.dart';

/// Stands in for a [Syncer]: writes down when it was asked for what.
class _Fake implements Syncer {
  _Fake(this._time);

  final FakeAsync _time;
  final List<String> asked = [];

  /// How long a sync takes.
  Duration takes = Duration.zero;

  /// Whether another window is syncing.
  bool isTaken = false;
  bool isBusy = false;
  Object? error;

  int _running = 0;

  @override
  Future<Map<String, SyncResult>?> sync([Iterable<String>? ids]) async {
    expect(_running, 0, reason: 'never two at once');
    asked.add('${_time.elapsed.inSeconds}: ${ids?.join(' ') ?? 'all'}');
    if (isBusy) throw const StoreBusy();
    if (error case final error?) throw error;
    if (isTaken) return null;
    _running++;
    await Future<void>.delayed(takes);
    _running--;
    return {
      for (final id in ids ?? ['list']) id: const SyncResult(),
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void _fail(Object error, StackTrace stack) => fail('$error');

void main() {
  void inTime(
    void Function(FakeAsync time, _Fake syncer, SyncLoop loop) body,
  ) => fakeAsync((time) {
    final syncer = _Fake(time);
    final loop = SyncLoop(syncer, onError: _fail);
    body(time, syncer, loop);
    loop.stop();
    syncer.asked.clear();
    time.elapse(const Duration(hours: 1));
    expect(syncer.asked, isEmpty, reason: 'nothing after quitting');
    expect(time.pendingTimers, isEmpty);
  });

  test('SC-11: everything at the start, then every 3 minutes', () {
    inTime((time, syncer, loop) {
      time.elapse(const Duration(minutes: 5));
      expect(syncer.asked, isEmpty);
      loop
        ..start()
        ..start();
      time.elapse(const Duration(minutes: 7));
      expect(syncer.asked, ['300: all', '480: all', '660: all']);
    });
  });

  test('SC-11: the open list every 30 seconds', () {
    inTime((time, syncer, loop) {
      loop.openDocument = 'a';
      loop.start();
      time.elapse(const Duration(seconds: 70));
      expect(syncer.asked, ['0: all', '30: a', '60: a']);
      syncer.asked.clear();
      loop.openDocument = 'b';
      time.elapse(const Duration(seconds: 35));
      expect(syncer.asked, ['70: b', '100: b']);
      syncer.asked.clear();
      loop.openDocument = null;
      time.elapse(const Duration(seconds: 60));
      expect(syncer.asked, isEmpty);
    });
  });

  test('SC-11: a change goes out after a second, several together', () {
    inTime((time, syncer, loop) {
      // Made before it starts: goes with the first sync.
      loop
        ..changed('a')
        ..start();
      time.elapse(const Duration(seconds: 5));
      expect(syncer.asked, ['0: all']);
      loop.changed('a');
      time.elapse(const Duration(milliseconds: 500));
      loop.changed('b');
      time.elapse(const Duration(seconds: 10));
      expect(syncer.asked, ['0: all', '6: a b']);
      syncer.asked.clear();
      // Someone who goes on and on doesn't hold it up.
      for (var i = 0; i < 10; i++) {
        loop.changed('a');
        time.elapse(const Duration(milliseconds: 500));
      }
      expect(syncer.asked, hasLength(5));
    });
  });

  test('SC-11: what is asked for during a sync comes after it', () {
    inTime((time, syncer, loop) {
      syncer.takes = const Duration(seconds: 20);
      final results = <Map<String, SyncResult>>[];
      final told = SyncLoop(syncer, onResult: results.add, onError: _fail)
        ..start();
      time.elapse(const Duration(seconds: 2));
      told.changed('a');
      time.elapse(const Duration(seconds: 10));
      expect(syncer.asked, ['0: all']);
      expect(results, isEmpty);
      time.elapse(const Duration(seconds: 30));
      expect(syncer.asked, ['0: all', '21: a']);
      expect(results.map((r) => r.keys.single), ['list', 'a']);
      // Asking for everything now waits for the one that runs, and says when it is done.
      told.changed('b');
      time.elapse(const Duration(seconds: 2));
      var isDone = false;
      told.syncNow().then((_) => isDone = true);
      time.elapse(const Duration(seconds: 25));
      expect(isDone, isFalse);
      time.elapse(const Duration(seconds: 20));
      expect(isDone, isTrue);
      expect(syncer.asked.last, endsWith('all'));
      told.stop();
      time.flushTimers();
    });
  });

  test('SC-11: goes on after an error', () {
    for (final error in [const StoreFull(), StateError('a mistake')]) {
      inTime((time, syncer, _) {
        syncer.error = error;
        final errors = <Object>[];
        final loop = SyncLoop(syncer, onError: (e, _) => errors.add(e))
          ..start();
        time.elapse(const Duration(minutes: 4));
        expect(errors, [error, error]);
        expect(syncer.asked, ['0: all', '180: all']);
        loop.syncNow();
        time.flushMicrotasks();
        expect(errors, hasLength(3));
        loop.stop();
      });
    }
  });

  test('SC-11: nothing starts after stopping', () {
    inTime((time, syncer, loop) {
      loop.syncNow();
      time.elapse(const Duration(seconds: 1));
      expect(syncer.asked, isEmpty);
      syncer.takes = const Duration(seconds: 5);
      loop.start();
      time.elapse(const Duration(seconds: 1));
      loop.changed('a');
      loop.syncNow();
      var isStopped = false;
      loop.stop().then((_) => isStopped = true);
      time.elapse(const Duration(seconds: 1));
      expect(isStopped, isFalse);
      time.elapse(const Duration(minutes: 10));
      expect(isStopped, isTrue);
      expect(syncer.asked, ['1: all']);
    });
  });

  test('SC-11: tries again soon if another window is syncing', () {
    for (final isBusy in [true, false]) {
      inTime((time, syncer, loop) {
        syncer
          ..isTaken = !isBusy
          ..isBusy = isBusy;
        loop.start();
        time.elapse(const Duration(seconds: 7));
        syncer
          ..isTaken = false
          ..isBusy = false;
        time.elapse(const Duration(seconds: 60));
        expect(syncer.asked, ['0: all', '5: all', '10: all']);
        syncer.asked.clear();
        syncer.isTaken = true;
        loop.changed('a');
        time.elapse(const Duration(seconds: 2));
        syncer.isTaken = false;
        time.elapse(const Duration(seconds: 10));
        expect(syncer.asked, ['68: a', '73: a']);
      });
    }
  });
}
