import 'dart:async';

import 'local_store.dart';
import 'syncer.dart';

/// Syncs while the app is running: everything when it starts, then again and again, and soon after a
/// change made here. After [stop], or when the app quits, nothing runs (Amendment 6).
class SyncLoop {
  SyncLoop(
    this._syncer, {
    this.onResult,
    required this.onError,
    this.openEvery = const Duration(seconds: 30),
    this.allEvery = const Duration(minutes: 3),
  });

  /// Changes made shortly after each other go together.
  static const _afterChange = Duration(seconds: 1);

  /// Another window of the app is syncing. It may not know about the latest change here.
  static const _whileTaken = Duration(seconds: 5);

  final Syncer _syncer;

  /// Told after each sync, by document.
  final void Function(Map<String, SyncResult> results)? onResult;

  /// Told if a sync breaks off, such as with [StoreFull]. The next one tries again.
  final void Function(Object error, StackTrace stack) onError;

  /// How often to look at the document that is open, and at all.
  final Duration openEvery;
  final Duration allEvery;

  /// The document people are looking at. It is looked at more often.
  String? get openDocument => _openDocument;
  String? _openDocument;
  set openDocument(String? id) {
    if (id == _openDocument) return;
    _openDocument = id;
    _openTimer?.cancel();
    if (id == null || !_isOn) return;
    _want({id});
    _openTimer = Timer.periodic(openEvery, (_) => _want({id}));
  }

  bool _isOn = false;
  Timer? _openTimer;
  Timer? _allTimer;
  Timer? _soon;
  bool get _hasSoon => _soon?.isActive ?? false;
  Future<void>? _running;

  bool _wantsAll = false;
  final Set<String> _wanted = {};

  void start() {
    if (_isOn) return;
    _isOn = true;
    _wantsAll = true;
    _allTimer = Timer.periodic(allEvery, (_) {
      _wantsAll = true;
      _run();
    });
    if (_openDocument case final id?) {
      _openTimer = Timer.periodic(openEvery, (_) => _want({id}));
    }
    _run();
  }

  /// Call after a change was made here to [documentId].
  void changed(String documentId) {
    _wanted.add(documentId);
    // Not later because of another change: someone may go on for a long time.
    if (_isOn && !_hasSoon) _runIn(_afterChange);
  }

  /// Syncs everything now, such as when the connection is back or the person asks. Nothing happens
  /// before [start] or after [stop]. If another window is syncing, this one does it later.
  Future<void> syncNow() async {
    _wantsAll = true;
    await _running;
    if (_isOn) await _run();
  }

  /// Completes when a sync that is running has ended.
  Future<void> stop() async {
    _isOn = false;
    _openTimer?.cancel();
    _allTimer?.cancel();
    _soon?.cancel();
    await _running;
  }

  void _want(Set<String> ids) {
    _wanted.addAll(ids);
    _run();
  }

  void _runIn(Duration time) {
    _soon?.cancel();
    _soon = Timer(time, _run);
  }

  Future<void> _run() => _running ??= _runNow().whenComplete(() {
    _running = null;
    // Asked for while it was running.
    if (_isOn && (_wantsAll || _wanted.isNotEmpty) && !_hasSoon) {
      _runIn(_afterChange);
    }
  });

  Future<void> _runNow() async {
    final all = _wantsAll;
    final wanted = {..._wanted};
    if (!all && wanted.isEmpty) return;
    _wantsAll = false;
    _wanted.clear();
    Map<String, SyncResult>? results;
    try {
      results = await _syncer.sync(all ? null : wanted);
    } on StoreBusy {
      // Handled like a sync in another window.
    } catch (e, stack) {
      // Everything goes with the next full sync, not at once: it would fail again.
      onError(e, stack);
      return;
    }
    if (results == null) {
      _wantsAll |= all;
      _wanted.addAll(wanted);
      if (_isOn) _runIn(_whileTaken);
      return;
    }
    onResult?.call(results);
  }
}
