import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:test/test.dart';

import 'support/devices.dart';

/// Evals SE-1 to SE-16 in docs/evals/sync-engine.md.
void main() {
  late Device priya;
  late Device daniel;
  late List<Op> before;

  setUp(() {
    priya = Device('priya-phone', owner);
    daniel = Device('daniel-phone', member);
    before = [
      priya.addTask('milk', title: 'Oat milk', position: 'a1'),
      priya.addTask('cake', position: 'a2'),
      priya.addStep('candles', 'cake'),
      priya.addTask('bread', position: 'a3'),
    ];
    daniel.receive(before);
  });

  /// Brings [ops] to both devices and to new ones: in both orders and as joined copies. Checks that
  /// all agree, and returns the state.
  SharedDoc settle(List<Op> ops) {
    final copies = [copyOf(priya.doc), copyOf(daniel.doc)];
    priya.receive(ops);
    daniel.receive(ops.reversed);
    final fresh = Device('new', member)..receive([...before, ...ops].reversed);
    final joined = copyOf(copies[0])..joinFrom(copies[1]);
    final joinedOther = copyOf(copies[1])..joinFrom(copies[0]);
    for (final doc in [daniel.doc, fresh.doc, joined, joinedOther]) {
      expect(snapshot(doc), snapshot(priya.doc));
    }
    before.addAll(ops);
    return priya.doc;
  }

  test('SE-1: two people add different tasks: both stay', () {
    final doc = settle([priya.addTask('rice'), daniel.addTask('beans')]);
    expect(doc.items.keys, containsAll(['rice', 'beans']));
    expect(doc.items, hasLength(before.length + 1));
  });

  test('SE-2: different parts of one task: both changes stay', () {
    final doc = settle([
      priya.set('bread', 'title', 'Rye bread'),
      daniel.set('bread', 'due', '2027-01-10'),
    ]);
    expect(doc.items['bread']!['title'], 'Rye bread');
    expect(doc.items['bread']!['due'], '2027-01-10');
  });

  test('SE-3: the same part: the latest wins', () {
    priya.millis += 300000;
    final doc = settle([
      priya.set('milk', 'title', 'Almond milk'),
      daniel.set('milk', 'title', 'Soy milk'),
    ]);
    expect(doc.items['milk']!['title'], 'Almond milk');
  });

  test('SE-3: the same part at the same moment: the higher ID wins', () {
    priya.millis = daniel.millis += 1000;
    final ops = [
      priya.set('milk', 'title', 'Almond milk'),
      daniel.set('milk', 'title', 'Soy milk'),
    ];
    expect(ops[0].hlc, ops[1].hlc);
    expect(settle(ops).items['milk']!['title'], 'Almond milk');
  });

  test('SE-4: a slow clock does not lose an edit made after seeing', () {
    daniel.millis -= const Duration(days: 1).inMilliseconds;
    settle([priya.set('milk', 'title', 'Almond milk')]);
    final doc = settle([daniel.set('milk', 'title', 'Soy milk')]);
    expect(doc.items['milk']!['title'], 'Soy milk');
  });

  test('SE-5: adding a category wins over a removal that missed it', () {
    settle([priya.add('milk', 'categories', 'dairy')]);
    final doc = settle([
      daniel.add('milk', 'categories', 'dairy'),
      priya.remove('milk', 'categories', 'dairy'),
    ]);
    expect(doc.items['milk']!.sets['categories']!.entries.values, ['dairy']);
    settle([priya.remove('milk', 'categories', 'dairy')]);
    expect(doc.items['milk']!.sets['categories']!.entries, isEmpty);
  });

  test('SE-6: reopening removes only the completions it has seen', () {
    final seen = priya.add('milk', 'completions', {'d': 1, 'c': 1});
    final unseen = daniel.add('milk', 'completions', {'d': 1, 'c': 2});
    final reopened = priya.remove('milk', 'completions');
    final doc = settle([seen, unseen, reopened]);
    expect(doc.items['milk']!.sets['completions']!.entries.keys, [unseen.id]);
  });

  test('SE-7: deleting wins over later edits, which a restore shows', () {
    daniel.millis += 60000;
    final doc = settle([
      priya.life('cake', Life.deleted),
      daniel.set('cake', 'note', 'Two candles'),
      daniel.set('candles', 'done', true),
    ]);
    expect(doc.items['cake']!.isDeleted, isTrue);
    expect(doc.isGone('cake'), isFalse);
    settle([daniel.life('cake', Life.restored)]);
    expect(doc.items['cake']!.isDeleted, isFalse);
    expect(doc.items['cake']!['note'], 'Two candles');
    expect(doc.items['candles']!['done'], true);
  });

  group('SE-8: deleted for good', () {
    test('stays gone against an edit and a restore, earlier or later', () {
      final deleted = priya.life('cake', Life.deleted);
      daniel.receive([deleted]);
      final early = daniel.life('cake', Life.restored);
      priya.millis += 1000;
      final forGood = priya.life('cake', Life.deletedForGood);
      daniel.millis += 60000;
      final late = daniel.life('cake', Life.restored);
      final edit = daniel.set('cake', 'title', 'Lemon cake');
      final doc = settle([deleted, early, forGood, late, edit]);
      expect(doc.items['cake']!.isDeleted, isTrue);
      expect(doc.isGone('cake') && doc.isGone('candles'), isTrue);
      expect(doc.apply(edit), OpResult.itemRemoved);
    });

    test('has no content after the clean-up, whatever arrives later', () {
      final old = copyOf(daniel.doc);
      final edits = [
        daniel.set('cake', 'title', 'Lemon cake'),
        daniel.set('candles', 'done', true),
        daniel.life('cake', Life.restored),
      ];
      final forGood = priya.life('cake', Life.deletedForGood);
      priya.doc.removeContent(['cake'], Stamp(priya.clock.next(), 'clean-up'));
      final cleaned = snapshot(priya.doc);
      expect(cleaned, isNot(contains('"title": [\n    "cake"')));

      priya.join(old);
      expect(snapshot(priya.doc), cleaned);
      for (final op in edits) {
        expect(priya.doc.apply(op), OpResult.itemRemoved);
      }
      daniel
        ..receive([forGood])
        ..join(priya.doc);
      expect(snapshot(daniel.doc), snapshot(priya.doc));
      expect(priya.doc.items.keys, isNot(contains('cake')));
      expect(priya.doc.items.keys, isNot(contains('candles')));
      expect(priya.doc.isGone('cake') && priya.doc.isGone('candles'), isTrue);
    });

    test('a restore that races the clean-up never gives an empty task', () {
      final deleted = priya.life('cake', Life.deleted);
      daniel.receive([deleted]);
      priya.doc.removeContent(['cake'], Stamp(priya.clock.next(), 'clean-up'));
      daniel.millis += 60000;
      daniel.life('cake', Life.restored);
      daniel.join(priya.doc);
      expect(daniel.doc.items.keys, isNot(contains('cake')));
    });

    test('the clean-up refuses a task that is not deleted, and the list', () {
      final stamp = Stamp(priya.clock.next(), 'clean-up');
      expect(() => priya.doc.removeContent(['cake'], stamp), throwsStateError);
      expect(
        () => priya.doc.removeContent([listId], stamp),
        throwsArgumentError,
      );
    });
  });

  test('SE-9: a step added to a task deleted for good leaves no orphan', () {
    final step = daniel.addStep('icing', 'cake');
    final rename = daniel.set('icing', 'title', 'Lemon icing');
    final forGood = priya.life('cake', Life.deletedForGood);
    final late = copyOf(priya.doc)
      ..removeContent(['cake'], Stamp(priya.clock.next(), 'clean-up'));
    final doc = settle([step, rename, forGood]);
    expect(doc.isGone('icing'), isTrue);

    expect(late.apply(rename), OpResult.waiting);
    expect(late.apply(step), OpResult.itemRemoved);
    expect(late.apply(rename), OpResult.itemRemoved);
    expect(late.items.keys, isNot(contains('icing')));
    expect(
      snapshot(copyOf(doc)..joinFrom(late)),
      snapshot(late..joinFrom(doc)),
    );
  });

  group('SE-10: owner-only changes', () {
    List<Op> ownerOnly(Device by) => [
      for (final kind in ['rename', 'fromANewerApp']) ...[
        by.make('cake', life: Life.deletedForGood, kind: kind),
        by.make(listId, life: Life.deleted, kind: kind),
        by.make(listId, life: Life.restored, kind: kind),
        by.make(
          listId,
          writes: {
            'people': SetField(['sam']),
          },
          kind: kind,
        ),
      ],
    ];

    test('are ignored from a member, and leave no gap', () {
      final ops = ownerOnly(daniel);
      for (final op in ops) {
        expect(priya.doc.apply(op), OpResult.notAllowed);
      }
      expect(priya.doc.isGone('cake'), isFalse);
      expect(priya.doc.list.life, isNull);
      expect(priya.doc.list['people'], isNull);
      expect(priya.doc.seen.beyond(daniel.name), isEmpty);
      expect(priya.doc.seen.upTo(daniel.name), ops.last.seq);
    });

    test('a member can still rename the list', () {
      expect(settle([daniel.set(listId, 'name', 'Food')]).list['name'], 'Food');
    });

    test('work from the owner', () {
      for (final op in ownerOnly(priya)) {
        expect(priya.doc.apply(op), OpResult.applied);
      }
      expect(priya.doc.isGone('cake'), isTrue);
      expect(priya.doc.list.isDeleted, isFalse);
      expect(priya.doc.list['people'], ['sam']);
    });

    test('nobody deletes the whole list for good by a change', () {
      final op = priya.make(listId, life: Life.deletedForGood);
      expect(priya.doc.apply(op), OpResult.notAllowed);
    });
  });

  test('SE-11: owner-only values forged inside a copy are left out', () {
    // A document that takes the member for the owner writes what a faulty app would.
    final forged = SharedDoc(id: listId, ownerKey: member)..applyAll(before);
    final forger = Device('forger', member);
    for (final op in [
      forger.make('milk', life: Life.deletedForGood),
      forger.make('cake', life: Life.deletedForGood),
      forger.make(listId, life: Life.deleted),
      forger.make(
        listId,
        writes: {
          'people': SetField(['sam']),
        },
      ),
      forger.make('bread', writes: {'title': SetField('Rye bread')}),
    ]) {
      expect(forged.apply(op), OpResult.applied);
    }
    forged.removeContent(['cake'], Stamp(forger.clock.next(), 'clean-up'));

    final seen = priya.doc.seen.upTo('forger');
    expect(priya.doc.joinFrom(forged), isFalse);
    expect(priya.doc.seen.upTo('forger'), seen, reason: 'some are missing');
    expect(priya.doc.isGone('milk') || priya.doc.isGone('cake'), isFalse);
    expect(priya.doc.items.keys, containsAll(['cake', 'candles']));
    expect(priya.doc.list.isDeleted, isFalse);
    expect(priya.doc.list['people'], isNull);
    expect(priya.doc.items['bread']!['title'], 'Rye bread');
  });

  test('SE-12: two tasks at the same place: one order, and moves work', () {
    settle([
      priya.set('bread', 'position', 'a0V'),
      daniel.set('cake', 'position', 'a0V'),
    ]);
    for (final d in [priya, daniel]) {
      expect(taskOrder(d.doc), ['bread', 'cake', 'milk']);
    }
    String keyAt(int index, String moved) => orderKeyAt([
      for (final id in taskOrder(priya.doc))
        if (id != moved) priya.doc.items[id]!['position']! as String,
    ], index);

    // Nothing fits between equal keys, so the third task goes right after them.
    settle([priya.set('milk', 'position', keyAt(1, 'milk'))]);
    expect(taskOrder(priya.doc), ['bread', 'cake', 'milk']);
    settle([priya.set('cake', 'position', keyAt(0, 'cake'))]);
    expect(taskOrder(priya.doc), ['cake', 'bread', 'milk']);
    settle([priya.set('milk', 'position', keyAt(1, 'milk'))]);
    expect(taskOrder(priya.doc), ['cake', 'milk', 'bread']);
  });

  test('SE-13: repeated changes and old copies change nothing', () {
    final old = copyOf(priya.doc);
    final doc = settle([
      priya.set('milk', 'title', 'Almond milk'),
      priya.add('milk', 'categories', 'dairy'),
      daniel.life('bread', Life.deleted),
    ]);
    final once = snapshot(doc);
    for (final op in [...before.reversed, ...before]) {
      doc.apply(op);
    }
    doc
      ..joinFrom(old)
      ..joinFrom(copyOf(doc))
      ..joinFrom(doc);
    expect(snapshot(doc), once);
  });

  test('SE-14: unknown fields, items and kinds are applied and kept', () {
    final ops = [
      daniel.make(
        'milk',
        kind: 'setShop',
        format: 7,
        writes: {
          'shop': SetField({
            'name': 'Corner',
            'open': [9, 17.5, null],
          }),
          'tags': AddEntry('cheap'),
        },
      ),
      daniel.make(
        'poll-1',
        kind: 'startPoll',
        format: 7,
        create: const Create('poll', 'milk'),
        writes: {'question': SetField('Which one?')},
      ),
      priya.set('milk', 'title', 'Soy milk'),
    ];
    daniel.doc.applyAll(ops);
    final doc = settle(ops);
    expect(doc.items['milk']!['shop'], {
      'name': 'Corner',
      'open': [9, 17.5, null],
    });
    expect(doc.items['milk']!['title'], 'Soy milk');
    expect(doc.items['milk']!.sets['tags']!.entries.values, ['cheap']);
    expect(doc.items['poll-1']!.type, 'poll');
    expect(doc.seen.contains(daniel.name, ops[1].seq), isTrue);
  });

  test('SE-15: an unknown shape waits and is not counted as seen', () {
    final unknown = [
      daniel.make(
        'milk',
        writes: {
          'title': SetField('Half applied?'),
          'votes': UnknownWrite({'plus': 1}),
        },
      ),
      daniel.make('milk', life: Life.deleted, unknown: {'merge': 'bread'}),
    ];
    final later = daniel.set('milk', 'due', '2027-01-10');
    priya.receive([...unknown, later]);
    expect(priya.waiting, unknown);
    expect(priya.doc.items['milk']!['title'], 'Oat milk');
    expect(priya.doc.items['milk']!['due'], '2027-01-10');
    expect(priya.doc.seen.upTo(daniel.name), 0);
    expect(priya.doc.seen.beyond(daniel.name), [later.seq]);
  });

  test('SE-16: a change that arrives before its item waits, then applies', () {
    final task = daniel.addTask('rice');
    final step = daniel.addStep('rinse', 'rice');
    final edit = daniel.set('rinse', 'done', true);
    final empty = snapshot(priya.doc);
    priya.receive([edit, step]);
    expect(snapshot(priya.doc), empty);
    expect(priya.waiting, hasLength(2));
    priya.receive([task]);
    expect(priya.waiting, isEmpty);
    expect(snapshot(priya.doc), snapshot(daniel.doc));
  });

  test('making the same item twice makes one, and the earliest counts', () {
    daniel.millis += 5000;
    final first = priya.addTask('next-1');
    final second = daniel.addTask('next-1');
    expect(settle([first, second]).items['next-1']!.created, first.stamp);
  });

  test('values and views handed out cannot change the document', () {
    final list = [1];
    priya.set('milk', 'shop', list);
    list.add(2);
    expect(priya.doc.items['milk']!['shop'], [1]);
    expect(() => priya.doc.items.remove('milk'), throwsUnsupportedError);
    expect(
      () => priya.doc.items['milk']!.fields.clear(),
      throwsUnsupportedError,
    );
    expect(
      () => (priya.doc.items['milk']!['shop']! as List).add(3),
      throwsUnsupportedError,
    );
    expect(() => priya.set('milk', 'x', DateTime(2027)), throwsArgumentError);
  });

  test('SE-11: an owner-only name used for a set is left out too', () {
    final forged = SharedDoc(id: listId, ownerKey: member)
      ..apply(daniel.make(listId, writes: {'people': AddEntry('sam')}));
    expect(priya.doc.joinFrom(forged), isFalse);
    expect(priya.doc.list.sets, isEmpty);
  });

  test('an item made inside two others goes when either is removed', () {
    final inCake = daniel.make('x', create: const Create('step', 'cake'));
    final inMilk = daniel.make('x', create: const Create('step', 'milk'));
    daniel.doc.apply(inMilk);
    priya.receive([inCake, priya.life('milk', Life.deleted)]);
    expect(priya.doc.items['x']!.parentId, 'cake');
    priya.doc.removeContent(['milk'], Stamp(priya.clock.next(), 'clean-up'));
    expect(priya.doc.apply(inMilk), OpResult.itemRemoved);
    daniel.join(priya.doc);
    daniel.receive([inCake]);
    priya.join(daniel.doc);
    expect(snapshot(daniel.doc), snapshot(priya.doc));
    expect(priya.doc.items.keys, isNot(contains('x')));
  });

  test(
    'a removed item takes in where else it was, from changes and copies',
    () {
      priya
        ..addStep('x', 'cake')
        ..life('cake', Life.deleted);
      priya.doc.removeContent(['cake'], Stamp(priya.clock.next(), 'clean-up'));
      final inMilk = daniel.addStep('x', 'milk');
      final applied = copyOf(priya.doc)..apply(inMilk);
      final joined = copyOf(priya.doc)..joinFrom(daniel.doc);
      expect(joined.removedItems['x']!.parents, {'cake', 'milk'});
      expect(snapshot(joined), snapshot(applied));
    },
  );

  test('different lists are never joined', () {
    final other = SharedDoc(id: 'house', ownerKey: owner);
    expect(() => priya.doc.joinFrom(other), throwsArgumentError);
  });
}
