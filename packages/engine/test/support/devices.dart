import 'dart:convert';

import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:family_todo_engine/src/op_json.dart';

const listId = 'groceries';
const owner = 'priya';
const member = 'daniel';

/// 2027-01-06T17:45:00Z, the start of the mock-data scenarios.
const startMillis = 1799257500000;

/// One copy of the list, with a clock the test sets.
class Device {
  Device(this.name, this.actor, {this._newOpId});

  final String name;
  final String actor;
  final String Function()? _newOpId;
  final SharedDoc doc = SharedDoc(id: listId, ownerKey: owner);
  final List<Op> waiting = [];
  int millis = startMillis;
  late final clock = HlcClock(() => millis);
  int _seq = 0;

  /// Makes a change here. It isn't applied yet, so tests can also look at refused ones.
  Op make(
    String itemId, {
    Create? create,
    Map<String, Write> writes = const {},
    Life? life,
    String kind = 'edit',
    int format = 1,
    Map<String, Object?> marks = const {},
    Map<String, Object?> unknown = const {},
  }) {
    _seq++;
    return Op(
      id: _newOpId?.call() ?? '$name-$_seq',
      deviceId: name,
      seq: _seq,
      actor: actor,
      hlc: clock.next(),
      itemId: itemId,
      kind: kind,
      format: format,
      create: create,
      writes: writes,
      life: life,
      marks: marks,
      unknown: unknown,
    );
  }

  /// Makes and applies the changes that [make] returns.
  List<Op> run(List<Op> Function(NextChange next) make) {
    final ops = make(
      () => ChangeStart(
        id: '$name-${_seq + 1}',
        deviceId: name,
        seq: ++_seq,
        actor: actor,
        hlc: clock.next(),
      ),
    );
    ops.forEach(_do);
    return ops;
  }

  Op _do(Op op) {
    doc.apply(op);
    return op;
  }

  Op addTask(String id, {String? title, String? position}) => _do(
    make(
      id,
      create: const Create(ItemType.task, listId),
      writes: {
        'title': SetField(title ?? id),
        if (position != null) 'position': SetField(position),
      },
    ),
  );

  Op addStep(String id, String taskId) => _do(
    make(
      id,
      create: Create(ItemType.step, taskId),
      writes: {'title': SetField(id)},
    ),
  );

  Op set(String itemId, String field, Object? value) => _do(
    make(
      itemId,
      writes: {
        field: SetField(
          value,
          base: doc.items[itemId]?.fields[field]?.stamp.opId,
        ),
      },
    ),
  );

  Op add(String itemId, String set, Object? value) =>
      _do(make(itemId, writes: {set: AddEntry(value)}));

  /// Removes the entries with [value] this device has seen, or all entries.
  Op remove(String itemId, String set, [Object? value]) => _do(
    make(
      itemId,
      writes: {
        set: RemoveEntries([
          for (final entry
              in doc.items[itemId]?.sets[set]?.entries.entries ??
                  const <MapEntry<String, Object?>>[])
            if (value == null || entry.value == value) entry.key,
        ]),
      },
    ),
  );

  Op life(String itemId, Life life) => _do(make(itemId, life: life));

  /// Takes in changes from others, and tries those that had to wait again.
  void receive(Iterable<Op> ops) {
    for (final op in ops) {
      clock.observe(op.hlc);
    }
    final still = doc.applyAll([...waiting, ...ops]);
    waiting
      ..clear()
      ..addAll({for (final op in still) op.id: op}.values);
  }

  void join(SharedDoc other) {
    doc.joinFrom(other);
    clock.observe(doc.latest);
    receive(const []);
  }
}

SharedDoc copyOf(SharedDoc doc) =>
    SharedDoc(id: doc.id, ownerKey: doc.ownerKey)..joinFrom(doc);

/// [doc] after writing it to a file and reading that.
SharedDoc throughFile(SharedDoc doc) {
  final read = readListFile(
    writeListFile(doc, writtenBy: 'test'),
    ownerKey: doc.ownerKey,
  );
  return (read as FileContent<SharedDoc>).content;
}

/// Everything in [doc] as text that is equal only for equal documents.
String snapshot(SharedDoc doc) {
  Object? register(Register? r) =>
      r == null ? null : [r.value, '${r.stamp.hlc}', r.stamp.opId, r.by];
  Map<String, Object?> sorted(Map<String, Object?> map) => {
    for (final key in map.keys.toList()..sort()) key: map[key],
  };
  return const JsonEncoder.withIndent(' ').convert({
    'items': sorted({
      for (final MapEntry(key: id, value: item) in doc.items.entries)
        id: {
          'type': item.type,
          'parent': item.parentId,
          'created': '${item.created?.hlc} ${item.created?.opId}',
          'life': register(item.life),
          'forGood': register(item.forGood),
          'fields': sorted({
            for (final f in item.fields.entries) f.key: register(f.value),
          }),
          'sets': sorted({
            for (final s in item.sets.entries)
              s.key: {
                'entries': sorted(s.value.entries),
                'removed': s.value.removed.toList()..sort(),
              },
          }),
        },
    }),
    'removed': sorted({
      for (final MapEntry(key: id, value: gone) in doc.removedItems.entries)
        id: [gone.parents.toList()..sort(), register(gone.marker)],
    }),
    'seen': sorted({
      for (final device in doc.seen.devices)
        device: [doc.seen.upTo(device), ...doc.seen.beyond(device)],
    }),
    'latest': '${doc.latest}',
    'numbers': '${doc.numbers}',
    'header': sorted(doc.moreInHeader),
    'marks': sorted(doc.marks),
    'recentFrom': doc.recentFrom,
    'recent': sorted({
      for (final MapEntry(key: id, value: op) in doc.recentChanges.entries)
        id: opToJson(op),
    }),
  });
}

/// The manual order of the tasks that show.
List<String> taskOrder(SharedDoc doc) {
  final tasks = [
    for (final e in doc.items.entries)
      if (e.value.type == ItemType.task && !e.value.isDeleted) e,
  ];
  tasks.sort((a, b) {
    final byKey = (a.value['position']! as String).compareTo(
      b.value['position']! as String,
    );
    return byKey != 0 ? byKey : a.key.compareTo(b.key);
  });
  return [for (final t in tasks) t.key];
}
