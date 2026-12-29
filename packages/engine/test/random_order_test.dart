import 'dart:math';

import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:test/test.dart';

import 'support/devices.dart';

/// Eval SE-17 in docs/evals/sync-engine.md, build plan task 2.1c.
const seeds = 1000;

void main() {
  test('SE-17: any order, repetition and grouping gives the same list', () {
    final counts = <String, int>{};
    for (var seed = 0; seed < seeds; seed++) {
      _run(seed, counts);
    }
    // So that a mistake in the generator can't leave something untried.
    for (final what in ['waited', 'cleanedUp', 'forged', 'unknown', 'gone']) {
      expect(counts[what] ?? 0, greaterThan(seeds ~/ 20), reason: what);
    }
  });
}

void _run(int seed, Map<String, int> counts) {
  final random = Random(seed);
  void count(String what) => counts[what] = (counts[what] ?? 0) + 1;
  T pick<T>(Iterable<T> from) => from.elementAt(random.nextInt(from.length));
  String newOpId() => newId(random);

  final devices = [
    Device('priya-1', owner, newOpId: newOpId),
    Device('priya-2', owner, newOpId: newOpId),
    Device('daniel-1', member, newOpId: newOpId),
    Device('maya-1', 'maya', newOpId: newOpId),
  ];
  for (final d in devices) {
    // Up to a day off, and often exactly the same time as another device.
    d.millis += pick([0, 0, 1000, -86400000, 86400000]);
  }
  final log = <Op>[];
  final copies = <SharedDoc>[];
  final cleanedUp = <String>{};

  for (var turn = 0; turn < 60; turn++) {
    final d = pick(devices);
    d.millis += pick([0, 1, 1000]);
    String item() => pick(d.doc.items.keys);
    switch (random.nextInt(16)) {
      case 0 || 1:
        // Now and then two devices make the same item.
        final id = random.nextInt(4) == 0 ? 'shared-$turn' : 'task-$turn';
        log.add(d.addTask(id, position: orderKeyAt([], 0, random)));
        if (id.startsWith('shared')) log.add(pick(devices).addTask(id));
      case 2:
        final tasks = [
          for (final e in d.doc.items.entries)
            if (e.value.type == ItemType.task) e.key,
        ];
        if (tasks.isNotEmpty) {
          log.add(d.addStep('step-$turn', pick(tasks)));
          // Only a faulty app puts one step into two tasks.
          if (random.nextInt(8) == 0) {
            log.add(d.addStep('step-$turn', pick(tasks)));
          }
        }
      case 3 || 4 || 5:
        log.add(d.set(item(), pick(['title', 'note', 'due', 'new']), turn));
      case 6:
        log.add(d.add(item(), 'categories', pick(['a', 'b'])));
      case 7:
        log.add(d.remove(item(), 'categories'));
      case 8:
        final life = pick([Life.deleted, Life.restored, Life.deletedForGood]);
        log.add(d.life(item(), life));
        if (d.actor != owner && life == Life.deletedForGood) count('forged');
      case 9:
        log.add(d.set(listId, 'people', ['p$turn']));
      case 10:
        final op = d.make(item(), writes: {'votes': UnknownWrite(turn)});
        d.receive([op]);
        log.add(op);
        count('unknown');
      case 11 when d.actor == owner:
        final deleted = [
          for (final e in d.doc.items.entries)
            if (e.key != listId && e.value.isDeleted) e.key,
        ];
        if (deleted.isNotEmpty) {
          final stamp = Stamp(d.clock.next(), newOpId());
          final item = pick(deleted);
          d.doc.removeContent([item], stamp);
          cleanedUp.add(item);
          count('cleanedUp');
        }
      case 12:
        d.join(pick(devices).doc);
      default:
        if (log.isNotEmpty) {
          d.receive([for (var i = 0; i < 5; i++) pick(log)]);
          if (d.waiting.isNotEmpty) count('waited');
        }
    }
    if (random.nextInt(10) == 0) copies.add(throughFile(d.doc));
  }

  // Everyone gets everything, each in another way.
  final all = [for (final d in devices) copyOf(d.doc)];
  for (final d in devices) {
    d.receive([...log, ...log.take(10)]..shuffle(random));
    for (final doc in [...all, ...copies]..shuffle(random)) {
      d.join(doc);
    }
  }
  final expected = snapshot(devices.first.doc);
  void same(SharedDoc doc, String how) {
    // Not `expect(a, b)`: it is slow, and the texts are long.
    if (snapshot(doc) != expected) {
      expect(snapshot(doc), expected, reason: 'seed $seed, $how');
    }
  }

  for (final d in devices) {
    same(d.doc, d.name);
  }
  // A new device, one change at a time, with joined copies in between.
  final fresh = Device('new', member);
  final deliveries = <Object>[...log, ...all, ...log.take(10)]..shuffle(random);
  for (final delivery in deliveries) {
    delivery is Op
        ? fresh.receive([delivery])
        : fresh.join(delivery as SharedDoc);
  }
  same(fresh.doc, 'a new device');
  expect(
    {for (final op in fresh.waiting) op.id},
    {
      for (final op in log)
        if (op.hasUnknownShape) op.id,
    },
    reason: 'seed $seed, only unknown shapes still wait',
  );

  same(throughFile(fresh.doc), 'a file');

  // Joining copies: grouping and order don't matter, and twice is the same as once.
  final [a, b, c, ...] = all;
  final left = copyOf(a)
    ..joinFrom(b)
    ..joinFrom(c);
  final right = copyOf(c)..joinFrom(copyOf(b)..joinFrom(a));
  expect(snapshot(left), snapshot(right), reason: 'seed $seed, grouping');
  expect(snapshot(copyOf(left)..joinFrom(b)), snapshot(left));

  if (fresh.doc.removedItems.isNotEmpty) count('gone');
  _checkAgainstPlainReplay(seed, log, cleanedUp, fresh.doc);
}

/// The rules once more, written as simply as possible: sort all changes by time and look at the
/// last one. Finds mistakes that every copy makes in the same way.
void _checkAgainstPlainReplay(
  int seed,
  List<Op> log,
  Set<String> cleanedUp,
  SharedDoc doc,
) {
  final allowed = [
    for (final op in log)
      if (!op.hasUnknownShape &&
          !(op.itemId == listId && op.life == Life.deletedForGood) &&
          (op.actor == owner ||
              op.life != Life.deletedForGood &&
                  !(op.itemId == listId &&
                      (op.life != null || op.writes.containsKey('people')))))
        op,
  ]..sort((a, b) => a.stamp.compareTo(b.stamp));

  final made = {
    listId,
    for (final op in allowed)
      if (op.create != null) op.itemId,
  };
  final gone = {...cleanedUp};
  for (var size = -1; size != gone.length;) {
    size = gone.length;
    for (final op in allowed) {
      if (gone.contains(op.create?.parentId)) gone.add(op.itemId);
    }
  }
  expect(doc.removedItems.keys.toSet(), gone, reason: 'seed $seed');
  expect(doc.items.keys.toSet(), made.difference(gone), reason: 'seed $seed');

  final taken = {
    for (final op in allowed)
      for (final w in op.writes.values)
        if (w is RemoveEntries) ...w.opIds,
  };
  doc.items.forEach((id, item) {
    final ops = allowed.where((op) => op.itemId == id);
    final fields = <String, Object?>{};
    final categories = <String, Object?>{};
    var deleted = false;
    var forGood = false;
    for (final op in ops) {
      op.writes.forEach((name, w) {
        if (w is SetField) fields[name] = w.value;
        if (w is AddEntry && !taken.contains(op.id)) {
          categories[op.id] = w.value;
        }
      });
      if (op.life == Life.deletedForGood) {
        forGood = true;
      } else if (op.life != null) {
        deleted = op.life == Life.deleted;
      }
    }
    final reason = 'seed $seed, $id';
    expect(
      {for (final f in item.fields.keys) f: item[f]},
      fields,
      reason: reason,
    );
    expect(item.sets['categories']?.entries ?? {}, categories, reason: reason);
    expect(item.isDeleted, deleted || forGood, reason: reason);
  });
}
