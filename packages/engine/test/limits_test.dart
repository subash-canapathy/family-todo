import 'dart:math';

import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:test/test.dart';

import 'support/devices.dart';

/// Evals SE-20 and SE-21 in docs/evals/sync-engine.md.
void main() {
  List<Object?> note(int length) => [
    {'insert': '${'x' * length}\n'},
  ];

  test('SE-20: each text limit, one below, at and one above', () {
    // The numbers of ADR 0012, written out so that a change to one is noticed.
    const limits = {
      Limit.taskTitle: 255,
      Limit.stepTitle: 255,
      Limit.listName: 100,
      Limit.groupName: 100,
      Limit.categoryName: 50,
      Limit.linkAddress: 2000,
    };
    limits.forEach((limit, most) {
      for (final letter in ['x', '🎂', 'ש']) {
        expect(checkText(limit, letter * (most - 1)), isNull);
        expect(checkText(limit, letter * most), isNull);
        final refused = checkText(limit, letter * (most + 1))!;
        expect([refused.actual, refused.most], [most + 1, most]);
      }
    });
    // A family emoji is one picture made of seven code points.
    expect(checkText(Limit.categoryName, '👨‍👩‍👧‍👦' * 8)!.actual, 56);
  });

  test('SE-20: a text that is too long already can only get shorter', () {
    LimitReached? change(int from, int to) =>
        checkText(Limit.taskTitle, 'x' * to, before: 'x' * from);
    expect(change(300, 299), isNull);
    expect(change(300, 300), isNull);
    expect(change(300, 301), isNotNull);
    expect(change(200, 256), isNotNull);
  });

  test('SE-20: notes, by text and by formatting', () {
    expect(checkNote(null), isNull);
    expect(checkNote(note(10000)), isNull);
    expect(checkNote(note(10001))!.actual, 10001);
    expect(checkNote(note(50000), before: note(50001)), isNull);
    // Four bytes each and still only text.
    expect(
      checkNote([
        {'insert': '${'🎂' * 10000}\n'},
      ]),
      isNull,
    );
    final formatted = [
      for (var i = 0; i < 2500; i++)
        {
          'insert': 'x',
          'attributes': {'bold': true, 'link': 'https://example.com/$i'},
        },
      {'insert': '\n'},
    ];
    expect(checkNote(formatted)!.limit, Limit.noteFormatting);
  });

  test('SE-20: places in a list, a task and an account', () {
    const limits = {
      Limit.stepsInTask: 100,
      Limit.tasksInList: 5000,
      Limit.categoriesInList: 50,
      Limit.peopleOnList: 20,
      Limit.listsInAccount: 200,
      Limit.groupsInAccount: 50,
    };
    limits.forEach((limit, most) {
      expect(checkRoom(limit, most - 1), isNull);
      expect(checkRoom(limit, most)!.actual, most + 1);
    });
    expect(checkRoom(Limit.pastedTasks, 0, adding: 200), isNull);
    expect(checkRoom(Limit.pastedTasks, 0, adding: 201), isNotNull);
  });

  test('SE-20: two people pass a limit offline: all stays, on both', () {
    final priya = Device('priya-phone', owner);
    final daniel = Device('daniel-phone', member);
    final shared = [
      for (var i = 0; i < 4999; i++) priya.addTask('t$i'),
      for (var i = 0; i < 99; i++) priya.addStep('s$i', 't0'),
    ];
    daniel.receive(shared);
    final mine = [priya.addTask('rice'), priya.addStep('s-rice', 't0')];
    final theirs = [
      daniel.addTask('beans'),
      daniel.addStep('s-beans', 't0'),
      daniel.set('beans', Field.title, 'b' * 300),
    ];
    priya.receive(theirs);
    daniel.receive(mine);
    expect(snapshot(throughFile(priya.doc)), snapshot(daniel.doc));

    var room = ListRoom.of(priya.doc);
    expect([room.tasks, stepsIn(priya.doc, 't0')], [5001, 101]);
    expect(priya.doc.items['beans']!['title'], 'b' * 300);
    expect(room.isNearlyFull, isTrue);
    expect(room.checkTasks()!.limit, Limit.tasksInList);

    // Deleting makes room at once.
    final bytes = room.bytes;
    priya
      ..life('t0', Life.deleted)
      ..life('t1', Life.deleted);
    room = ListRoom.of(priya.doc);
    expect(room.tasks, 4999);
    expect(room.checkTasks(), isNull);
    expect(room.checkTasks(adding: 2), isNotNull);
    expect(bytes - room.bytes, greaterThan(100 * 20), reason: 'its steps too');
  });

  test('SE-20: completed occurrences of a repeating task count', () {
    final priya = Device('priya-phone', owner)..addTask('bins');
    priya.set('bins', Field.repeat, {
      'unit': 'day',
      'interval': 1,
      'effective': '2027-01-01',
    });
    for (final on in ['2027-01-01', '2027-01-02']) {
      priya.run((next) => completeTask(priya.doc, 'bins', on: on, next: next));
    }
    expect(ListRoom.of(priya.doc).tasks, 3);
    priya.run((next) => reopenLatest(priya.doc, 'bins', next: next));
    expect(ListRoom.of(priya.doc).tasks, 2);
  });

  test('SE-20: a list can be full by size', () {
    final priya = Device('priya-phone', owner);
    for (var i = 0; i < 110; i++) {
      priya
        ..addTask('t$i')
        ..set('t$i', Field.note, note(90000));
    }
    expect(ListRoom.of(priya.doc).isNearlyFull, isTrue);
    expect(ListRoom.of(priya.doc).checkTasks(), isNull);
    for (var i = 110; i < 113; i++) {
      priya
        ..addTask('t$i')
        ..set('t$i', Field.note, note(90000));
    }
    expect(ListRoom.of(priya.doc).checkTasks()!.limit, Limit.listSize);
    for (var i = 0; i < 3; i++) {
      priya.life('t$i', Life.deleted);
    }
    expect(ListRoom.of(priya.doc).checkTasks(), isNull);
  });

  test('SE-21: 2,000 usual tasks and recent changes fit in 3 MB', () {
    final doc = usualList(2000);
    expect(doc.recentChanges, hasLength(2000));
    final watch = Stopwatch()..start();
    final file = writeListFile(doc, writtenBy: newId());
    final written = watch.elapsedMilliseconds;
    readListFile(file, ownerKey: owner);
    // ignore: avoid_print
    print(
      '2,000 tasks: ${(file.length / 1e6).toStringAsFixed(2)} MB, '
      'write $written ms, read ${watch.elapsedMilliseconds - written} ms',
    );
    expect(file.length, lessThan(3000000));
  });
}

/// Tasks as in spikes/75-list-size: 45-character titles, one in four with 3 steps, one in three
/// with a 100-character note. Every field was changed after the task was made, which takes most
/// room. The record holds as many recent changes as there are tasks.
SharedDoc usualList(int tasks) {
  final random = Random(1);
  final device = Device(
    newId(random),
    '12345678901234567890',
    newOpId: () => newId(random),
  );
  String text(int length) => [
    for (var i = 0; i < length; i++)
      i % 6 == 5 ? ' ' : String.fromCharCode(97 + random.nextInt(26)),
  ].join();
  final ids = <String>[];
  String? position;
  for (var i = 0; i < tasks; i++) {
    device.millis += 60000;
    final id = newId(random);
    ids.add(id);
    position = orderKeyBetween(position, null, random);
    device.addTask(id, title: text(45), position: position);
    device
      ..set(id, Field.addedBy, device.actor)
      ..set(id, Field.important, random.nextInt(5) == 0)
      ..set(id, Field.due, '2027-01-06')
      ..set(id, Field.assignee, device.actor)
      ..set(id, Field.completed, {'on': '2027-01-06', 'by': device.actor});
    if (random.nextInt(3) == 0) {
      device.set(id, Field.note, [
        {'insert': '${text(100)}\n'},
      ]);
    }
    if (random.nextInt(4) == 0) {
      for (var s = 0; s < 3; s++) {
        final step = newId(random);
        device
          ..addStep(step, id)
          ..set(step, Field.title, text(25))
          ..set(step, Field.position, 'a$s')
          ..set(step, Field.done, true);
      }
    }
  }
  device.doc.dropRecentBefore(device.millis + 1);
  device.millis += 60000;
  for (var i = 0; i < tasks; i++) {
    device.set(ids[i], Field.title, text(45));
  }
  return device.doc;
}
