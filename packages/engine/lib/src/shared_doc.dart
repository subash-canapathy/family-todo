import 'dart:collection';

import 'file_envelope.dart';
import 'format.dart';
import 'hlc.dart';
import 'json_value.dart';
import 'op.dart';
import 'op_json.dart';
import 'rules.dart';
import 'shapes.dart';
import 'version_vector.dart';

part 'shared_doc_json.dart';

/// What became of a change.
enum OpResult {
  /// It is in the document, now or already before.
  applied,

  /// Its shape is unknown or its item hasn't arrived. It isn't counted as seen: keep it and try
  /// again after other changes have arrived or the app was updated.
  waiting,

  /// Its item was deleted for good, or is inside one that was, so it will never show. Set it aside
  /// and tell the user.
  itemRemoved,

  /// Only the owner may make this change. It changes nothing, and is counted as seen so that it
  /// doesn't hold up the clean-up of later changes.
  notAllowed,
}

/// The state of one shared list, or of a user's personal data: items with fields and sets.
///
/// Devices reach the same state from the same changes, whether they arrive as changes
/// ([apply]) or inside another copy ([joinFrom]), in any order and any number of times.
class SharedDoc {
  SharedDoc({required this.id, required this.ownerKey})
    : _items = {id: Item._()};

  /// Also the ID of the first item: the list itself, which every other item is inside.
  final String id;

  /// The member whose drive holds the document. It comes from the provider, never from the file.
  final String ownerKey;

  final Map<String, Item> _items;
  final Map<String, RemovedItem> _removed = {};

  /// The changes this document contains.
  SeenChanges get seen => _seen;
  final _seen = VersionVector();

  /// The highest time of anything in the document, for [HlcClock.observe].
  Hlc get latest => _latest;
  Hlc _latest = Hlc.zero;

  /// The highest version numbers of any copy joined so far (ADR 0011).
  FormatNumbers get numbers => _numbers;
  FormatNumbers _numbers = const FormatNumbers();

  /// What a newer app put in the file's header, by name. Such a value never changes: a newer app that
  /// needs another one uses a new name, as of two values all devices keep the larger.
  Map<String, Object?> get moreInHeader => UnmodifiableMapView(_moreInHeader);
  final Map<String, Object?> _moreInHeader = {};

  /// What happens to newer fields and items in a move, a copy and a series. Use [Marks.of].
  Map<String, Object?> get marks => UnmodifiableMapView(_marks);
  final Map<String, Object?> _marks = {};

  /// The changes since [recentFrom], by ID, for telling what others did. A note's text isn't in
  /// them. The state doesn't depend on them.
  Map<String, Op> get recentChanges => UnmodifiableMapView(_recent);
  final Map<String, Op> _recent = {};

  /// Older changes aren't kept in [recentChanges]. Goes only up.
  int get recentFrom => _recentFrom;
  int _recentFrom = 0;

  Item get list => _items[id]!;

  /// All items with content, also deleted ones, by ID. See also [isGone].
  Map<String, Item> get items => UnmodifiableMapView(_items);

  /// Items whose content the clean-up removed. Only their IDs are left.
  Map<String, RemovedItem> get removedItems => UnmodifiableMapView(_removed);

  /// Takes in a change. If it is in [seen] already, nothing changes, and an [OpResult.itemRemoved]
  /// doesn't mean that it came too late: the item may have been deleted after it.
  OpResult apply(Op op) {
    if (op.hasUnknownShape) return OpResult.waiting;
    if (!_isAllowed(op)) return _done(op, .notAllowed);

    if (op.create case final create? when op.itemId != id) {
      final parentId = create.parentId;
      if (!_items.containsKey(parentId) && !_removed.containsKey(parentId)) {
        return .waiting;
      }
      if (_removed[op.itemId] case final gone?) {
        gone._parents.add(parentId);
      } else {
        (_items[op.itemId] ??= Item._())._origins.join(parentId, (
          created: op.stamp,
          type: create.type,
        ));
        if (_removed.containsKey(parentId)) _removeContentInside();
      }
    }
    if (_removed.containsKey(op.itemId)) return _done(op, .itemRemoved);
    final item = _items[op.itemId];
    if (item == null) return .waiting;

    if (op.life == .deletedForGood) {
      item._joinForGood(Register(true, op.stamp, by: op.actor));
      return _done(op, .applied);
    }
    // What follows also reaches an item deleted for good whose content is still there. It goes with
    // the rest at the clean-up, and the state doesn't depend on which change came first.
    if (op.life case final life?) {
      item._life = Register(
        life == .deleted,
        op.stamp,
        by: op.itemId == id ? op.actor : null,
      ).join(item._life);
    }
    op.writes.forEach((name, write) {
      switch (write) {
        case SetField():
          item._joinField(
            name,
            Register(
              write.value,
              op.stamp,
              by: _isOwnerOnlyField(op.itemId, name) ? op.actor : null,
            ),
          );
        case AddEntry():
          item._set(name).add(op.id, write.value);
        case RemoveEntries():
          item._set(name).remove(write.opIds);
        case UnknownWrite() || OmittedValue():
          throw StateError('handled above');
      }
    });
    return _done(op, isGone(op.itemId) ? .itemRemoved : .applied);
  }

  /// Whether [itemId] was deleted for good, or is inside an item that was.
  bool isGone(String itemId) => _withParents(itemId).any(
    (i) => _removed.containsKey(i) || (_items[i]?.isDeletedForGood ?? false),
  );

  /// The clean-up: removes the content of deleted items and of everything inside them, and leaves
  /// markers so that no late change or old copy brings it back.
  ///
  /// Only for the owner's devices, after they have read all inboxes (sync-design.md, Deletion).
  void removeContent(Iterable<String> itemIds, Stamp stamp) {
    final ids = itemIds.toSet();
    for (final itemId in ids) {
      final item = _items[itemId];
      if (itemId == id || item == null) {
        throw ArgumentError.value(
          itemId,
          'itemIds',
          'has no content to remove',
        );
      }
      if (!item.isDeleted && !isGone(itemId)) {
        throw StateError('$itemId is not deleted');
      }
    }
    for (final itemId in ids) {
      _remove(itemId)._joinMarker(Register(true, stamp, by: ownerKey));
    }
    _removeContentInside();
    if (stamp.hlc > _latest) _latest = stamp.hlc;
  }

  /// Drops [recentChanges] before [millis]. Only for the owner's devices.
  void dropRecentBefore(int millis) {
    if (millis <= _recentFrom) return;
    _recentFrom = millis;
    _recent.removeWhere((_, op) => op.hlc.millis < millis);
  }

  void _addRecent(Op op) {
    if (op.hlc.millis < _recentFrom) return;
    final mine = _recent[op.id];
    _recent[op.id] = mine == null ? op : sameOp(mine, op);
  }

  /// Applies [ops] in whatever order works, and returns those that still have to wait.
  List<Op> applyAll(Iterable<Op> ops) {
    var waiting = ops.toList();
    while (true) {
      final still = [
        for (final op in waiting)
          if (apply(op) == .waiting) op,
      ];
      if (still.length == waiting.length) return still;
      waiting = still;
    }
  }

  /// Takes in everything another copy contains.
  ///
  /// Returns false if something was left out, because it is for the owner only and names someone
  /// else as its writer. The changes the copy says it contains are then not counted as [seen], as
  /// some may be missing from it.
  bool joinFrom(SharedDoc other) {
    if (other.id != id) throw ArgumentError('$id joined with ${other.id}');
    var complete = true;
    bool mayTake(bool ownerOnly, String? by) {
      final allowed = !ownerOnly || by == ownerKey;
      if (!allowed) complete = false;
      return allowed;
    }

    other._removed.forEach((itemId, theirs) {
      // Without the owner's marker, on it or on something it is inside, it isn't really removed.
      final isRemoved = other
          ._withParents(itemId)
          .any((i) => other._removed[i]?.marker?.by == ownerKey);
      if (itemId == id || !isRemoved) {
        complete = false;
        return;
      }
      final mine = _remove(itemId);
      mine._parents.addAll(theirs._parents);
      if (theirs.marker case final marker? when mayTake(true, marker.by)) {
        mine._joinMarker(marker);
      }
    });
    other._items.forEach((itemId, theirs) {
      if (_removed[itemId] case final gone?) {
        gone._parents.addAll(theirs._origins.keys);
        return;
      }
      final mine = _items[itemId] ??= Item._();
      theirs._origins.forEach(mine._origins.join);
      theirs._fields.forEach((name, field) {
        if (mayTake(_isOwnerOnlyField(itemId, name), field.by)) {
          mine._joinField(name, field);
        }
      });
      theirs._sets.forEach((name, set) {
        // Sets don't say who wrote them, so an owner-only name can't be one.
        if (mayTake(_isOwnerOnlyField(itemId, name), null)) {
          mine._set(name).joinFrom(set);
        }
      });
      if (theirs._life case final life? when mayTake(itemId == id, life.by)) {
        mine._life = life.join(mine._life);
      }
      if (theirs._forGood case final marker? when mayTake(true, marker.by)) {
        if (itemId != id) mine._joinForGood(marker);
      }
    });
    _removeContentInside();
    _numbers = _numbers.join(other._numbers);
    _joinLarger(_moreInHeader, other._moreInHeader);
    _joinLarger(_marks, other._marks);
    dropRecentBefore(other._recentFrom);
    other._recent.values.where(_isAllowed).forEach(_addRecent);
    if (complete) _seen.joinFrom(other._seen);
    if (other._latest > _latest) _latest = other._latest;
    return complete;
  }

  OpResult _done(Op op, OpResult result) {
    _seen.add(op.deviceId, op.seq);
    if (op.hlc > _latest) _latest = op.hlc;
    if (result != .notAllowed) {
      _addRecent(op.forRecentChanges());
      _joinLarger(_marks, op.marks);
      _numbers = _numbers.join(FormatNumbers(format: op.format));
    }
    return result;
  }

  /// For values that every correct app writes the same. If they differ, all devices pick the same.
  static void _joinLarger(
    Map<String, Object?> mine,
    Map<String, Object?> theirs,
  ) {
    theirs.forEach((key, value) {
      if (!mine.containsKey(key) || compareJson(value, mine[key]) > 0) {
        mine[key] = value;
      }
    });
  }

  /// Decided by what is written, never by the change's kind (ADR 0011).
  bool _isAllowed(Op op) {
    // A whole list is deleted by its folder (ADR 0008), so nothing may mark it.
    if (op.itemId == id && op.life == .deletedForGood) return false;
    if (op.actor == ownerKey) return true;
    return op.life != .deletedForGood &&
        !(op.itemId == id && op.life != null) &&
        !op.writes.keys.any((name) => _isOwnerOnlyField(op.itemId, name));
  }

  bool _isOwnerOnlyField(String itemId, String name) =>
      itemId == id && ownerOnlyListFields.contains(name);

  /// [itemId] and everything it is inside.
  Set<String> _withParents(String itemId) {
    final found = {itemId};
    final next = [itemId];
    while (next.isNotEmpty) {
      final current = next.removeLast();
      final parents =
          _items[current]?._origins.keys ?? _removed[current]?._parents;
      // A damaged file could hold a circle, so each is looked at once.
      next.addAll([...?parents?.where(found.add)]);
    }
    return found;
  }

  RemovedItem _remove(String itemId) {
    final gone = _removed[itemId] ??= RemovedItem._();
    if (_items.remove(itemId) case final item?) {
      gone._parents.addAll(item._origins.keys);
    }
    return gone;
  }

  void _removeContentInside() {
    if (_removed.isEmpty) return;
    [
      for (final itemId in _items.keys)
        if (_withParents(itemId).any(_removed.containsKey)) itemId,
    ].forEach(_remove);
  }
}

typedef _Origin = ({Stamp created, String type});

extension on Map<String, _Origin> {
  void join(String parentId, _Origin origin) {
    final mine = this[parentId];
    if (mine == null || _compare(origin, mine) < 0) this[parentId] = origin;
  }

  _Origin? get earliest =>
      isEmpty ? null : values.reduce((a, b) => _compare(a, b) <= 0 ? a : b);

  static int _compare(_Origin a, _Origin b) {
    final byTime = a.created.compareTo(b.created);
    return byTime != 0 ? byTime : a.type.compareTo(b.type);
  }
}

/// A list, task, step or category, or something a newer app knows.
class Item {
  Item._();

  /// How the item was made, by the item it is inside. Two devices can make the same item, such as
  /// the next occurrence of a repeating task, whose ID is calculated. They always put it inside the
  /// same item; if a faulty app doesn't, all are kept, so that every device decides the same.
  /// Empty only for the list itself.
  final Map<String, _Origin> _origins = {};
  final Map<String, Register> _fields = {};
  final Map<String, AddWinsSet> _sets = {};
  Register? _life;
  Register? _forGood;

  String get type => _origins.earliest?.type ?? ItemType.list;

  /// The change that made it first. Null only for the list itself.
  Stamp? get created => _origins.earliest?.created;

  /// The item it is inside. Null only for the list itself.
  String? get parentId {
    final earliest = _origins.earliest;
    if (earliest == null) return null;
    return (_origins.keys.where((p) => _origins[p] == earliest).toList()
          ..sort())
        .first;
  }

  Map<String, Register> get fields => UnmodifiableMapView(_fields);
  Map<String, AddWinsSet> get sets => UnmodifiableMapView(_sets);

  /// The latest deletion (true) or restore (false), if there was one.
  Register? get life => _life;

  /// Deleted, but it can be restored with everything in it. A step in a deleted task is not deleted
  /// itself.
  bool get isDeleted => _life?.value == true || isDeletedForGood;

  /// The owner's change that deleted it for good.
  Register? get forGood => _forGood;

  /// Can't be restored. Its content goes at the next clean-up.
  bool get isDeletedForGood => _forGood != null;

  Object? operator [](String field) => _fields[field]?.value;

  void _joinField(String name, Register value) =>
      _fields[name] = value.join(_fields[name]);

  void _joinForGood(Register marker) => _forGood = marker.join(_forGood);

  AddWinsSet _set(String name) => _sets[name] ??= AddWinsSet();
}

/// What is left of a deleted item after the clean-up.
class RemovedItem {
  RemovedItem._();

  final Set<String> _parents = {};
  Register? _marker;

  /// The item it was inside. More than one only if a faulty app put it in several.
  Set<String> get parents => UnmodifiableSetView(_parents);

  /// The clean-up that removed it, by an owner device. Null if it went with the item it was inside.
  Register? get marker => _marker;

  void _joinMarker(Register marker) => _marker = marker.join(_marker);
}
