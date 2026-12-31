import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:test/test.dart';

import 'support/devices.dart';

/// Three devices do random things to one repeating task and sometimes sync. A completion that nobody
/// undid must always show as finished, and the open occurrence must never be one that has a record.
void _randomRun(int seed) {
  final random = Random(seed);
  final all = [
    Device('A', owner)
      ..addTask(bins)
      ..due('2027-01-06')
      ..repeat(RepeatUnit.day)
      ..addStep(wash, bins),
    Device('B', member)..millis += 1000,
    Device('C', member)..millis += 2000,
  ];
  for (final device in all.skip(1)) {
    device.join(all.first.doc);
  }
  var today = DateTime.utc(2027, 1, 6);
  String date([int plus = 0]) =>
      today.add(Duration(days: plus)).toIso8601String().substring(0, 10);
  // Finished tasks, by the change that finished them.
  final finished = <Op>{};

  void check(Device device) {
    final task = device.task();
    if (!task.isHidden) {
      expect([
        for (final entry
            in device
                    .doc
                    .items[bins]!
                    .sets[Field.completions]
                    ?.entries
                    .values ??
                const <Object?>[])
          (entry! as Map)['of'],
      ], isNot(contains(task.occurrenceId)));
    }
    for (final op in finished) {
      if (!device.doc.seen.contains(op.deviceId, op.seq)) continue;
      expect(device.task(op.itemId).isCompleted, isTrue);
      expect(device.task(op.itemId).isHidden, isFalse);
    }
  }

  void reopened(Device device, List<Op> ops) => finished.removeWhere(
    (op) =>
        ops.any((o) => o.itemId == op.itemId) &&
        device.doc.seen.contains(op.deviceId, op.seq),
  );

  for (var step = 0; step < 16; step++) {
    final device = all[random.nextInt(3)]..millis += random.nextInt(100000);
    if (random.nextInt(4) == 0) today = today.add(const Duration(days: 1));
    final task = device.task();
    switch (random.nextInt(9)) {
      case 0 || 1 || 2:
        finished.addAll(
          device
              .complete(date())
              .where((op) => op.writes.containsKey(Field.finished)),
        );
      case 3 || 4:
        reopened(device, device.undo());
      case 5:
        final ids = [
          for (final op in finished)
            if (device.doc.seen.contains(op.deviceId, op.seq)) op.itemId,
        ];
        if (ids.isEmpty) continue;
        final id = ids[random.nextInt(ids.length)];
        reopened(
          device,
          device.run((next) => reopenTask(device.doc, id, next: next)),
        );
      case 6 when !task.isHidden:
        final unit = [null, ...RepeatUnit.values][random.nextInt(5)];
        if (unit != null || task.repeats) device.repeat(unit, today: date());
      case 7 when !task.isHidden:
        device.due(date(random.nextInt(9) - 2));
      default:
        device.join(all[random.nextInt(3)].doc);
    }
    check(device);
  }
  for (final device in [...all, ...all]) {
    for (final other in all) {
      if (other != device) device.join(other.doc);
    }
  }
  for (final device in all) {
    check(device);
    expect(snapshot(device.doc), snapshot(all.first.doc));
  }
}

typedef Json = Map<String, Object?>;

const bins = 'bins';
const wash = 'wash';
const everyFriday = {
  'unit': 'week',
  'interval': 1,
  'effective': '2027-01-08',
  'weekdays': ['fri'],
};

/// Priya's and Daniel's copies of a list with one task, every Friday, with two steps. The first is
/// ticked.
class Two {
  Two({Json repeat = everyFriday}) {
    priya
      ..addTask(bins, title: 'Put the bins out', position: 'a1')
      ..set(bins, Field.repeat, repeat)
      ..set(bins, Field.due, '2027-01-08')
      ..addStep(wash, bins)
      ..addStep('sort', bins)
      ..run((next) => [tickStep(priya.doc, wash, true, next: next)]);
    together();
  }

  final priya = Device('priya-phone', owner);
  final daniel = Device('daniel-phone', member)..millis += 1000;

  List<Device> get all => [priya, daniel];

  /// Both get all changes, and then agree.
  void together() {
    daniel.join(priya.doc);
    priya.join(daniel.doc);
    expect(snapshot(priya.doc), snapshot(daniel.doc));
  }
}

extension on Device {
  TaskState task([String id = bins]) => TaskState.of(doc, id);

  List<Op> complete(String on, [String id = bins]) =>
      run((next) => completeTask(doc, id, on: on, next: next));

  List<Op> undo() => run((next) => reopenLatest(doc, bins, next: next));

  void tick(String step, {bool done = true}) =>
      run((next) => [tickStep(doc, step, done, next: next)]);

  void due(String? date, [String id = bins]) =>
      run((next) => [setDue(doc, id, date, next: next)]);

  void repeat(
    RepeatUnit? unit, {
    String id = bins,
    String today = '2027-01-06',
    int interval = 1,
    Set<String> weekdays = const {},
  }) => run(
    (next) => [
      setRepeat(
        doc,
        id,
        unit == null
            ? null
            : ruleFor(
                task(id),
                unit,
                today: today,
                interval: interval,
                weekdays: weekdays,
              ),
        next: next,
      ),
    ],
  );

  /// Completed tasks that show, by their due date.
  Map<String?, String> get finished {
    final all = [
      for (final MapEntry(key: id, value: item) in doc.items.entries)
        if (item.type == ItemType.task &&
            !item.isDeleted &&
            task(id).isCompleted)
          id,
    ];
    final byDate = {for (final id in all) task(id).due: id};
    expect(byDate, hasLength(all.length), reason: 'one for each date');
    return byDate;
  }

  /// The due dates of open tasks that show.
  List<String?> get open => [
    for (final MapEntry(key: id, value: item) in doc.items.entries)
      if (item.type == ItemType.task &&
          !item.isDeleted &&
          !task(id).isCompleted &&
          !task(id).isHidden)
        task(id).due,
  ];

  /// The task that keeps, or kept, the first occurrence.
  String get kept => doc.items.entries.singleWhere((e) {
    final origin = e.value[Field.occurrence];
    return origin is Map && origin['of'] == bins;
  }).key;

  /// The titles of a task's steps, and whether they are ticked.
  Map<Object?, bool> steps([String id = bins]) => {
    for (final MapEntry(key: step, value: item) in doc.items.entries)
      if (item.parentId == id && item.type == ItemType.step && !item.isDeleted)
        item[Field.title]: task(id).isTicked(step),
  };
}

void main() {
  final scenarios =
      ((jsonDecode(
                File('../../docs/evals/mock-data/scenarios/repeats.json')
                    .readAsStringSync(),
              ) as Json)['scenarios']!
              as List<Object?>)
          .cast<Json>();

  for (final scenario in scenarios) {
    test('[${scenario['id']}] RE-1: ${scenario['title']}', () {
      final device = Device('priya-phone', owner)
        ..addTask(bins)
        ..set(bins, Field.repeat, scenario['rule']);
      final records = (scenario['completions']! as List<Object?>).cast<Json>();
      for (final record in records) {
        device.add(bins, Field.completions, {
          'of': 'occurrence of ${record['ruleDate']}',
          'd': record['ruleDate'],
          'c': record['completedOn'],
        });
      }
      expect(device.task().due, (scenario['expect']! as Json)['next']);
    });
  }

  test('RE-2: the same next date as a day-by-day calculation', () {
    final random = Random(5);
    String text(DateTime date) => date.toIso8601String().substring(0, 10);
    DateTime plus(DateTime date, int days) =>
        DateTime.utc(date.year, date.month, date.day + days);
    int monday(DateTime date) =>
        date.difference(DateTime.utc(1999, 1, 4)).inDays ~/ 7;

    for (var i = 0; i < 3000; i++) {
      final start = plus(DateTime.utc(2023, 1, 1), random.nextInt(2000));
      final unit = RepeatUnit.values[random.nextInt(4)];
      final interval = 1 + random.nextInt(unit == RepeatUnit.year ? 3 : 5);
      final days = {
        for (final day in weekdayNames)
          if (random.nextInt(3) == 0) day,
      };
      final monthly = unit == RepeatUnit.month || unit == RepeatUnit.year;
      final day = monthly && random.nextBool() ? 1 + random.nextInt(31) : null;
      final month = unit == RepeatUnit.year && random.nextBool()
          ? 1 + random.nextInt(12)
          : null;
      final rule = RepeatRule(
        unit,
        interval: interval,
        effective: text(start),
        weekdays: unit == RepeatUnit.week
            ? (days.isEmpty ? {'sun'} : days)
            : const {},
        day: day,
        month: month,
      );
      expect(
        RepeatRule.tryParse(jsonDecode(jsonEncode(rule)))!.toJson(),
        rule.toJson(),
      );
      bool isIn(DateTime date) {
        final lastDay = DateTime.utc(date.year, date.month + 1, 0).day;
        final months =
            (date.year - start.year) * 12 + date.month - (month ?? start.month);
        return switch (unit) {
          RepeatUnit.day => date.difference(start).inDays % interval == 0,
          RepeatUnit.week =>
            rule.weekdays.contains(weekdayNames[date.weekday - 1]) &&
                (monday(date) - monday(start)) % interval == 0,
          RepeatUnit.month || RepeatUnit.year =>
            months % (interval * (unit == RepeatUnit.year ? 12 : 1)) == 0 &&
                date.day == min(day ?? start.day, lastDay),
        };
      }

      final from = plus(start, random.nextInt(900) - 100);
      var expected = from.isBefore(start) ? start : from;
      while (!isIn(expected)) {
        expected = plus(expected, 1);
      }
      expect(
        rule.firstFrom(text(from)),
        text(expected),
        reason: '${rule.toJson()} from ${text(from)}',
      );
    }
  });

  test(
    'RE-3: the next one has everything, the finished one stays as it was',
    () {
      final priya = Two().priya
        ..set(bins, Field.note, [
          {'insert': 'Blue one too\n'},
        ])
        ..set(bins, Field.important, true)
        ..set(bins, Field.assignee, member)
        ..add(bins, Field.categories, 'home')
        ..add(bins, Field.categories, 'street');
      final first = priya.task();
      expect([first.occurrenceId, first.due], [bins, '2027-01-08']);
      priya.complete('2027-01-09');

      final next = priya.task();
      expect(next.due, '2027-01-15');
      expect(next.occurrenceId, isNot(bins));
      expect(next.isCompleted, isFalse);
      expect(priya.steps(), {wash: false, 'sort': false});

      final done = priya.finished['2027-01-08']!;
      expect(priya.finished, hasLength(1));
      expect(priya.steps(done), {wash: true, 'sort': false});
      final completion = priya.task(done).completion!;
      expect([completion.on, completion.by], ['2027-01-09', owner]);
      expect(priya.task(done).repeats, isFalse);
      for (final id in [bins, done]) {
        final item = priya.doc.items[id]!;
        expect(item[Field.title], 'Put the bins out');
        expect(item[Field.note], [
          {'insert': 'Blue one too\n'},
        ]);
        expect([item[Field.important], item[Field.assignee]], [true, member]);
        expect(item.sets[Field.categories]!.entries.values.toSet(), {
          'home',
          'street',
        });
      }

      // Finishing a finished one changes nothing.
      expect(priya.complete('2027-01-09', done), isEmpty);
      // Changing the next one doesn't change it.
      priya
        ..tick('sort')
        ..set(bins, Field.title, 'Bins');
      expect(priya.steps(), {wash: false, 'sort': true});
      expect(priya.steps(done), {wash: true, 'sort': false});
      expect(priya.doc.items[done]![Field.title], 'Put the bins out');
    },
  );

  test('RE-4: two people finish the same one', () {
    final two = Two();
    two.priya.complete('2027-01-10');
    two.daniel.complete('2027-01-08');
    two.together();
    for (final device in two.all) {
      expect(device.finished.keys, ['2027-01-08']);
      final done = device.task(device.finished.values.single);
      expect(
        [done.completion!.on, done.completion!.by],
        ['2027-01-08', member],
      );
      expect(device.task().due, '2027-01-15');
    }
  });

  test('RE-4: one of them goes on to finish several more', () {
    final two = Two();
    two.priya.complete('2027-01-28');
    for (final on in ['2027-01-08', '2027-01-15', '2027-01-22']) {
      two.daniel.complete(on);
    }
    two.together();
    for (final device in two.all) {
      expect(device.finished.keys.toSet(), {
        '2027-01-08',
        '2027-01-15',
        '2027-01-22',
      });
      expect(device.task().due, '2027-01-29');
    }
  });

  test('RE-4: both go on, one of them more often', () {
    final two = Two();
    for (final on in ['2027-01-28', '2027-01-29']) {
      two.priya.complete(on);
    }
    for (final on in ['2027-01-08', '2027-01-15', '2027-01-22']) {
      two.daniel
        ..complete(on)
        ..tick('sort');
    }
    two.together();
    for (final device in two.all) {
      expect(device.task().due, '2027-02-05');
      // It was open for Daniel already, with this tick.
      expect(device.steps(), {wash: false, 'sort': true});
      device.complete('2027-02-05');
      expect(device.finished, hasLength(4));
      expect(device.finished.keys, contains('2027-01-22'));
      expect(device.task().due, '2027-02-12');
    }
  });

  test('RE-4, RE-5, RE-6, RE-10: random steps on three devices', () {
    for (var seed = 0; seed < 1500; seed++) {
      try {
        _randomRun(seed);
      } on Object {
        printOnFailure('seed $seed');
        rethrow;
      }
    }
  });

  test('RE-5: undo, and finishing it again', () {
    final priya = Two().priya..complete('2027-01-08');
    final done = priya.finished.values.single;
    // On the way back it also gets rid of what the next one had.
    priya
      ..tick('sort')
      ..undo();
    expect(priya.task().occurrenceId, bins);
    expect(priya.task().due, '2027-01-08');
    expect(priya.steps()[wash], isTrue);
    expect(priya.finished, isEmpty);
    expect(priya.task(done).isHidden, isTrue);

    // Another step is ticked, one is gone, one is new.
    priya
      ..tick(wash, done: false)
      ..life('sort', Life.deleted)
      ..addStep('rinse', bins)
      ..complete('2027-01-09');
    expect(priya.finished, {'2027-01-08': done});
    expect(priya.steps(done), {wash: false, 'rinse': false});
    expect(priya.task(done).completion!.on, '2027-01-09');
    expect(priya.task().due, '2027-01-15');

    // The second undo in a row opens the one before.
    priya
      ..complete('2027-01-15')
      ..complete('2027-01-22')
      ..undo()
      ..undo();
    expect(priya.open, ['2027-01-15']);
    priya.undo();
    expect(priya.open, ['2027-01-08']);
    expect(ListRoom.of(priya.doc).tasks, 1);
    expect(priya.undo(), isEmpty);
  });

  test('RE-5: undo while someone else finishes it', () {
    for (final undoIsLater in [true, false]) {
      final two = Two();
      two.priya.complete('2027-01-08');
      two.daniel.millis += undoIsLater ? 0 : 60000;
      two.priya.millis += undoIsLater ? 60000 : 0;
      two.priya.undo();
      two.daniel.complete('2027-01-08');
      two.together();
      for (final device in two.all) {
        expect(device.finished.keys, ['2027-01-08']);
        expect(device.task().due, '2027-01-15');
        final done = device.task(device.finished.values.single);
        expect(done.completion!.by, member);
      }
    }
  });

  test('RE-5: undo brings back the old ticks and date', () {
    final priya = Two().priya
      ..due('2027-01-10')
      ..complete('2027-01-09')
      ..tick(wash)
      ..tick(wash, done: false)
      ..due('2027-01-20')
      ..undo();
    expect(priya.task().due, '2027-01-10');
    expect(priya.steps(), {wash: true, 'sort': false});
  });

  test('RE-5: undo while someone else finishes the next one', () {
    final two = Two()..priya.complete('2027-01-08');
    two.together();
    two.priya.undo();
    two.daniel.complete('2027-01-15');
    two.together();
    for (final device in two.all) {
      expect(device.finished.keys, ['2027-01-15']);
      expect(device.task().due, '2027-01-22');
      // The reopened one is a task of its own.
      final own = device.kept;
      expect(
        [device.task(own).isHidden, device.task(own).due],
        [false, '2027-01-08'],
      );
      // It stays that, whatever happens to the series.
      final gone = SharedDoc(id: device.doc.id, ownerKey: owner)
        ..joinFrom(device.doc);
      gone
        ..apply(two.priya.make(bins, life: Life.deletedForGood))
        ..removeContent([bins], Stamp(two.priya.clock.next(), 'clean-up'));
      expect(TaskState.of(gone, own).isHidden, isFalse);
      device
        ..complete('2027-01-16', own)
        ..undo();
      expect(device.doc.items[own]![Field.occurrence], isNull);
      expect(device.task(own).isCompleted, isTrue);
      expect(device.task().isHidden, isFalse);
    }
  });

  test('RE-5: undo without the finished task', () {
    // Deleted for good, and its ID can't be used again.
    final priya = Two().priya..complete('2027-01-08');
    final done = priya.finished.values.single;
    priya
      ..life(done, Life.deletedForGood)
      ..doc.removeContent([done], Stamp(priya.clock.next(), 'clean-up'))
      ..undo();
    expect(priya.task().due, '2027-01-08');
    priya.complete('2027-01-09');
    expect(priya.finished.keys, ['2027-01-08']);
    expect(priya.finished.values.single, isNot(done));

    // Only the first part of the completion has arrived.
    final two = Two();
    two.daniel.doc.apply(two.priya.complete('2027-01-08').first);
    expect(two.daniel.task().due, '2027-01-15');
    two.daniel.undo();
    expect(two.daniel.task().due, '2027-01-08');
    two.together();
    expect(two.daniel.task().due, '2027-01-08');

    // Only the second part has arrived: finished ones need nothing from the series.
    final late = Two();
    late.priya.complete('2027-01-08').skip(1).forEach(late.daniel.doc.apply);
    expect(
      late.daniel.task(late.daniel.finished.values.single).isHidden,
      isFalse,
    );

    // Deleted, but not yet cleaned up.
    final back = Two().priya..complete('2027-01-08');
    back
      ..life(back.finished.values.single, Life.deleted)
      ..undo()
      ..complete('2027-01-08');
    expect(back.finished.keys, ['2027-01-08']);
  });

  test('RE-5: finishing again with other categories', () {
    final priya = Two().priya
      ..add(bins, Field.categories, 'home')
      ..complete('2027-01-08')
      ..undo()
      ..remove(bins, Field.categories)
      ..add(bins, Field.categories, 'street')
      ..complete('2027-01-08');
    final done = priya.doc.items[priya.finished.values.single]!;
    expect(done.sets[Field.categories]!.entries.values, ['street']);
  });

  test('RE-6: undo leaves a task of its own alone', () {
    final priya = Two().priya
      ..complete('2027-01-08')
      ..complete('2027-01-15');
    final older = priya.finished['2027-01-08']!;
    priya
      ..run((next) => reopenTask(priya.doc, older, next: next))
      ..undo()
      ..complete('2027-01-16', older);
    expect(priya.undo(), isEmpty);
    expect(priya.task(older).isCompleted, isTrue);
    expect(priya.task().due, '2027-01-15');
  });

  test('RE-6: an older finished one becomes a task of its own', () {
    final priya = Two().priya
      ..complete('2027-01-08')
      ..complete('2027-01-15');
    final older = priya.finished['2027-01-08']!;
    priya.run((next) => reopenTask(priya.doc, older, next: next));
    expect(priya.finished.keys, ['2027-01-15']);
    final own = priya.task(older);
    expect(
      [own.due, own.isCompleted, own.isHidden],
      ['2027-01-08', false, false],
    );
    expect(priya.task().due, '2027-01-22');
    // It is finished and opened like any task.
    priya.complete('2027-01-20', older);
    expect(priya.finished.keys.toSet(), {'2027-01-08', '2027-01-15'});
    expect(priya.task().due, '2027-01-22');
    priya.run((next) => reopenTask(priya.doc, older, next: next));
    expect(priya.task(older).isCompleted, isFalse);
  });

  test('RE-7: moving the date moves only this one', () {
    final priya = Two().priya
      ..complete('2027-01-08')
      ..due('2027-01-27');
    expect(
      [priya.task().due, priya.task().ruleDate],
      ['2027-01-27', '2027-01-15'],
    );
    priya.complete('2027-01-16');
    expect(priya.finished.keys.toSet(), {'2027-01-08', '2027-01-27'});
    expect(priya.task().due, '2027-01-22');
    // After an undo the moved date is back.
    priya.undo();
    expect(priya.task().due, '2027-01-27');
  });

  test('RE-8: a changed rule starts today', () {
    final priya = Two().priya
      ..complete('2027-01-08')
      ..due('2027-01-20')
      ..repeat(
        RepeatUnit.week,
        interval: 2,
        weekdays: {'mon'},
        today: '2027-01-19',
      );
    expect(priya.task().due, '2027-02-01');
    expect(priya.finished.keys, ['2027-01-08']);
  });

  test('RE-8: a changed rule keeps the day of the month', () {
    final priya = Device('priya-phone', owner)
      ..addTask(bins)
      ..due('2027-01-31')
      ..repeat(RepeatUnit.month)
      ..complete('2027-01-31')
      ..repeat(RepeatUnit.month, interval: 2, today: '2027-02-10');
    expect(priya.task().due, '2027-02-28');
    priya.complete('2027-02-28');
    expect(priya.task().due, '2027-04-30');
    // Again, and to years: the 31st isn't forgotten.
    priya.repeat(RepeatUnit.month, today: '2027-04-01');
    priya.complete('2027-04-30');
    expect(priya.task().due, '2027-05-31');
    priya.repeat(RepeatUnit.year, today: '2027-05-02');
    expect(priya.task().due, '2027-05-31');
    priya.complete('2027-05-31');
    expect(priya.task().due, '2028-05-31');
  });

  test('RE-8: a changed rule never starts before today', () {
    final priya = Two().priya
      ..repeat(RepeatUnit.day, interval: 3, today: '2027-03-02');
    expect(priya.task().due, '2027-03-02');
    // A yearly rule keeps its month, also from another month.
    final yearly = Device('priya-phone', owner)
      ..addTask(bins)
      ..due('2027-05-31')
      ..repeat(RepeatUnit.year)
      ..repeat(RepeatUnit.year, interval: 2, today: '2027-02-01');
    expect(yearly.task().due, '2027-05-31');
    yearly.complete('2027-05-31');
    expect(yearly.task().due, '2029-05-31');
  });

  test('RE-8: the rule changes while someone else finishes it', () {
    final two = Two(repeat: {...everyFriday, 'interval': 2});
    two.priya.repeat(RepeatUnit.week, weekdays: {'fri'});
    two.daniel.complete('2027-01-08');
    two.together();
    for (final device in two.all) {
      expect(device.task().due, '2027-01-15');
      expect(device.finished.keys, ['2027-01-08']);
    }
  });

  test('RE-9: edits made offline land on the next one', () {
    final two = Two();
    two.daniel.complete('2027-01-08');
    two.priya
      ..set(bins, Field.title, 'Bins and bottles')
      ..set(bins, Field.note, 'Blue one too')
      ..addStep('rinse', bins)
      ..tick('sort');
    two.together();
    for (final device in two.all) {
      expect(device.task().due, '2027-01-15');
      expect(device.doc.items[bins]![Field.title], 'Bins and bottles');
      expect(device.doc.items[bins]![Field.note], 'Blue one too');
      expect(device.steps(), {wash: false, 'sort': false, 'rinse': false});
    }
  });

  test('RE-9: an old tick or date does not reach the next one', () {
    final two = Two();
    two.daniel
      ..complete('2027-01-08')
      ..tick(wash)
      ..due('2027-01-20');
    two.priya
      ..millis += 60000
      ..tick(wash, done: false)
      ..due('2027-01-09');
    two.together();
    for (final device in two.all) {
      expect(device.task().due, '2027-01-20');
      expect(device.steps(), {wash: true, 'sort': false});
    }
  });

  test('RE-10: turning repeat on', () {
    final priya = Device('priya-phone', owner)
      ..addTask('dated')
      ..due('2027-01-09', 'dated')
      ..addTask('undated')
      ..repeat(RepeatUnit.week, id: 'dated', weekdays: {'mon', 'tue'})
      ..repeat(RepeatUnit.day, id: 'undated', interval: 3);
    expect(priya.task('dated').due, '2027-01-11');
    expect(priya.task('undated').due, '2027-01-06');
    priya.complete('2027-01-06', 'undated');
    expect(priya.task('undated').due, '2027-01-09');

    // Every other week counts from the first date, not from the week before it.
    priya
      ..addTask('biweekly')
      ..due('2027-01-09', 'biweekly')
      ..repeat(RepeatUnit.week, id: 'biweekly', interval: 2, weekdays: {'fri'});
    expect(priya.task('biweekly').due, '2027-01-15');
    // Without a day it takes that of the due date.
    priya
      ..addTask('plain')
      ..due('2027-01-09', 'plain')
      ..repeat(RepeatUnit.week, id: 'plain');
    expect(priya.task('plain').rule!.weekdays, {'sat'});
  });

  test('RE-10: turning repeat off', () {
    final off = Two().priya
      ..complete('2027-01-08')
      ..repeat(null);
    expect([off.task().repeats, off.task().due], [false, '2027-01-15']);
    off.complete('2027-01-15');
    expect(off.task().isHidden, isTrue);
    expect(off.complete('2027-01-15'), isEmpty);
    expect(off.finished.keys.toSet(), {'2027-01-08', '2027-01-15'});
    off.run(
      (next) => reopenTask(off.doc, off.finished['2027-01-15']!, next: next),
    );
    expect([off.task().isHidden, off.task().due], [false, '2027-01-15']);
    // And on again: from its date on.
    off.repeat(RepeatUnit.day);
    expect(off.task().due, '2027-01-15');

    final undated = Two().priya
      ..complete('2027-01-08')
      ..due(null);
    expect([undated.task().repeats, undated.task().due], [false, null]);
    undated.complete('2027-01-11');
    expect(undated.finished.keys.toSet(), {'2027-01-08', null});
  });

  test('RE-10: turning repeat off while someone else finishes it', () {
    for (final bothFinish in [false, true]) {
      final two = Two();
      two.priya.repeat(null);
      if (bothFinish) two.priya.complete('2027-01-09');
      two.daniel.complete('2027-01-08');
      two.together();
      for (final device in two.all) {
        expect(device.task().isHidden, isTrue);
        expect(device.finished.keys, ['2027-01-08']);
      }
      two.daniel.undo();
      expect(two.daniel.task().isHidden, isFalse);
      expect(two.daniel.task().due, '2027-01-08');
    }
  });

  test('RE-10: turning repeat off while someone else finishes two', () {
    final two = Two();
    two.priya.repeat(null);
    two.daniel
      ..complete('2027-01-08')
      ..complete('2027-01-15')
      ..undo();
    two.together();
    for (final device in two.all) {
      expect(device.finished.keys, ['2027-01-08']);
      expect(device.open, isEmpty);
    }
  });

  test('RE-10: an occurrence is not hidden together with its series', () {
    final two = Two();
    two.priya
      ..complete('2027-01-08')
      ..complete('2027-01-15')
      ..run(
        (next) => reopenTask(
          two.priya.doc,
          two.priya.finished['2027-01-08']!,
          next: next,
        ),
      );
    two.daniel
      ..millis += 60000
      ..repeat(null)
      ..complete('2027-01-08')
      ..undo();
    two.together();
    for (final device in two.all) {
      expect(device.finished.keys, ['2027-01-15']);
      expect(device.open, ['2027-01-08']);
    }
  });

  test('RE-10: turning repeat on wins from finishing it, and stays so', () {
    final two = Two();
    for (final device in two.all) {
      device.addTask('plain-${device.name}');
    }
    two.together();
    const id = 'plain-priya-phone';
    two.priya.complete('2027-01-06', id);
    two.daniel.repeat(RepeatUnit.day, id: id);
    two.together();
    for (final device in two.all) {
      expect(
        [device.task(id).isCompleted, device.task(id).due],
        [false, '2027-01-06'],
      );
      device
        ..complete('2027-01-06', id)
        ..repeat(null, id: id);
      expect(device.task(id).isCompleted, isFalse);
      expect(device.task(id).due, '2027-01-07');
    }
  });

  test('RE-11: finished ones outlive the repeating task', () {
    final priya = Two().priya..complete('2027-01-08');
    final done = priya.finished.values.single;
    priya.life(bins, Life.deleted);
    expect(priya.finished.values, [done]);
    priya
      ..life(bins, Life.deletedForGood)
      ..doc.removeContent([bins], Stamp(priya.clock.next(), 'clean-up'));
    expect(priya.doc.items.containsKey(bins), isFalse);
    expect(priya.finished.values, [done]);
    expect(priya.steps(done), {wash: true, 'sort': false});
    // There is no series to go back to, so it becomes a task of its own.
    priya.run((next) => reopenTask(priya.doc, done, next: next));
    expect(priya.task(done).isCompleted, isFalse);
    expect(priya.task(done).isHidden, isFalse);
  });

  test('RE-11: also one that another person had undone', () {
    final two = Two();
    two.daniel.complete('2027-01-08');
    two.priya
      ..complete('2027-01-09')
      ..millis += 60000
      ..undo();
    two.together();
    final priya = two.priya
      ..life(bins, Life.deletedForGood)
      ..doc.removeContent([bins], Stamp(two.priya.clock.next(), 'clean-up'));
    final done = priya.finished['2027-01-08']!;
    expect(priya.task(done).completion!.by, member);
  });

  test('RE-11: a deleted series is not opened again', () {
    for (final life in [Life.deleted, Life.deletedForGood]) {
      final priya = Two().priya..complete('2027-01-08');
      final done = priya.finished.values.single;
      priya
        ..life(bins, life)
        ..run((next) => reopenTask(priya.doc, done, next: next));
      expect(
        [priya.task(done).isCompleted, priya.task(done).isHidden],
        [false, false],
      );
    }
  });

  test('RE-12: other data this app can not read', () {
    for (final (field, value) in [
      (Field.due, 'soon'),
      (Field.due, {'week': 2}),
      (Field.completed, 'yes'),
    ]) {
      final priya = Device('priya-phone', owner)
        ..addTask(bins)
        ..set(bins, field, value);
      expect(priya.task().isReadOnly, isTrue);
      expect(priya.task().due, isNull);
      expect(() => priya.complete('2027-01-08'), throwsStateError);
    }
    final priya = Two().priya
      ..complete('2027-01-08')
      ..add(bins, Field.completions, {
        'of': 'x',
        'd': '2027-02-30',
        'c': '2027-02-28',
      });
    expect(priya.task().isReadOnly, isTrue);
    expect(() => priya.tick(wash), throwsStateError);
    // The finished one is not touched by that. It can only become a task of its own.
    final done = priya.finished['2027-01-08']!;
    expect(priya.task(done).isReadOnly, isFalse);
    priya.run((next) => reopenTask(priya.doc, done, next: next));
    expect(priya.task(done).isHidden, isFalse);
    expect(priya.doc.items[done]![Field.occurrence], isNull);
    expect(
      priya.doc.items[bins]!.sets[Field.completions]!.entries,
      hasLength(2),
    );
    // A finished one can't start repeating.
    final plain = Device('priya-phone', owner)
      ..addTask(bins)
      ..complete('2027-01-08');
    expect(() => plain.repeat(RepeatUnit.day), throwsStateError);
  });

  test('RE-12: a rule this app does not know makes the task read-only', () {
    for (final repeat in [
      {...everyFriday, 'unit': 'moon'},
      {...everyFriday, 'until': '2028-01-01'},
      {...everyFriday, 'interval': 0},
      {...everyFriday, 'weekdays': <String>[]},
      {...everyFriday, 'effective': '2027-02-30'},
      'every full moon',
    ]) {
      final priya = Device('priya-phone', owner)
        ..addTask(bins)
        ..set(bins, Field.repeat, repeat);
      final task = priya.task();
      expect([task.repeats, task.isReadOnly, task.due], [true, true, null]);
      expect(() => priya.complete('2027-01-08'), throwsStateError);
      expect(() => priya.due('2027-01-09'), throwsStateError);
      priya.life(bins, Life.deleted);
      expect(priya.doc.items[bins]!.isDeleted, isTrue);
    }
  });

  test('RE-12: what a newer app added goes along as it says', () {
    final priya = Two().priya;
    priya.doc.apply(
      priya.make(
        bins,
        writes: {'shop': SetField('Market'), 'mood': SetField('fine')},
        marks: {'task/mood': const Marks(series: false).toJson()},
      ),
    );
    priya.doc.apply(priya.make('poll', create: const Create('vote', bins)));
    priya.complete('2027-01-08');
    final done = priya.finished.values.single;
    expect(priya.doc.items[done]!['shop'], 'Market');
    expect(priya.doc.items[done]!['mood'], 'fine');
    expect(
      priya.doc.items.values.where(
        (i) => i.type == 'vote' && i.parentId == done,
      ),
      hasLength(1),
    );
    // It belonged to the first occurrence, so the second doesn't have it.
    priya.complete('2027-01-15');
    expect(priya.doc.items[priya.finished['2027-01-15']]!['mood'], isNull);
    expect(priya.doc.items[priya.finished['2027-01-15']]!['shop'], 'Market');
  });

  test("RE-12: a newer app's data of one occurrence stays with it", () {
    final priya = Two().priya;
    final series = const Marks(series: false).toJson();
    priya.complete('2027-01-08');
    final second = priya.task().occurrenceId;
    priya.doc
      ..apply(
        priya.make(
          bins,
          writes: {'mood@$second': SetField('good')},
          marks: {'task/mood': series, 'vote': series},
        ),
      )
      ..apply(priya.make('first', create: const Create('vote', bins)))
      ..apply(
        priya.make(
          'second',
          create: const Create('vote', bins),
          writes: {
            Field.occurrence: SetField({'series': bins, 'of': second}),
          },
        ),
      );
    priya
      ..complete('2027-01-15')
      ..complete('2027-01-22');
    int votes(String on) => priya.doc.items.values
        .where((i) => i.type == 'vote' && i.parentId == priya.finished[on])
        .length;
    expect([votes('2027-01-15'), votes('2027-01-22')], [1, 0]);
    Object? mood(String on) => priya.doc.items[priya.finished[on]]!['mood'];
    expect([mood('2027-01-15'), mood('2027-01-22')], ['good', null]);
  });

  test('RE-12: a finished task looks the same whichever app finished it', () {
    final two = Two();
    two.priya.complete('2027-01-08');
    two.daniel.complete('2027-01-08');
    final done = two.priya.finished.values.single;
    expect(two.daniel.finished.values, [done]);
    expect(two.priya.task().occurrenceId, two.daniel.task().occurrenceId);
    Object look(Device device) => {
      for (final MapEntry(key: id, value: item) in device.doc.items.entries)
        if (id == done || item.parentId == done)
          id: [
            item.type,
            for (final f in item.fields.entries) (f.key, f.value.value),
          ].toString(),
    };
    expect(look(two.priya), look(two.daniel));
    final before = look(two.priya);
    two.together();
    expect(look(two.priya), before);
  });
}
