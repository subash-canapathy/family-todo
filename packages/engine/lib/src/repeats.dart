/// Completing, reopening and repeating tasks (ADR 0005).
///
/// A repeating task stays one item for good, its *series*. The occurrences aren't stored: which one
/// is open follows from the completion records. So a change made offline to the title, the note or
/// a step is never made to a task that others have finished meanwhile.
///
/// - **An occurrence's ID** comes from the series and the occurrence completed before it. The first
///   one has the ID of the series itself.
/// - **A completion record** in [Field.completions] is `{"of": occurrence, "d": rule date, "c": date
///   on the device}`.
/// - **What belongs to one occurrence** (a moved due date, the tick of a step, and every field a
///   newer app marks so) is in a field named after it, such as `due@3f…`. A plain name is for the
///   first one. A kind of item marked so names its occurrence in [Field.occurrence].
/// - **A completed occurrence** is also a task of its own, made when completing, with everything as
///   it was. [Field.occurrence] says where it came from, and [Field.finished] who completed it. It
///   needs nothing from the series, so it stays when that is gone. Its ID is calculated, so two
///   people who complete the same one make the same task.
/// - **After turning repeat off** the rule is `{"only": occurrence, "d": rule date}`: that one is
///   left. If someone else completes it meanwhile, it is done, and nothing is open.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'json_value.dart';
import 'op.dart';
import 'repeat_rule.dart';
import 'rules.dart';
import 'shared_doc.dart';

/// Makes a change ready to fill in, with a number and time of its own.
typedef NextChange = ChangeStart Function();

/// A task as it is now: for a repeating one, its open occurrence.
class TaskState {
  TaskState._(this._doc, this.id, this._item);

  /// Throws an [ArgumentError] if there is no such task.
  factory TaskState.of(SharedDoc doc, String taskId) {
    final item = doc.items[taskId];
    if (item == null || item.type != ItemType.task) {
      throw ArgumentError('no task $taskId');
    }
    return TaskState._(doc, taskId, item);
  }

  final SharedDoc _doc;
  final String id;
  final Item _item;

  late final _records = _Record.allOf(_item);
  late final _Record? _latest = _latestOf(_records);

  /// Null if it doesn't repeat, or if [isReadOnly].
  late final RepeatRule? rule = RepeatRule.tryParse(_item[Field.repeat]);

  /// The only occurrence that is left after turning repeat off.
  late final _Only? _only = _Only.tryParse(_item[Field.repeat]);

  bool get repeats => _hasRecords && _only == null;

  /// Whether it repeats, or did. Its completions are then in records.
  bool get _hasRecords => _item[Field.repeat] != null;

  /// Something in it comes from a newer app. The task can be deleted, but not changed.
  late final bool isReadOnly =
      (repeats && rule == null) ||
      _records.contains(null) ||
      !_isDateOrNull(_item[_own(Field.due)]) ||
      !(_item[Field.completed] == null || _plainCompletion != null);

  /// Names the open occurrence, together with [id], for My Day, snoozing and so on. For a task that
  /// never repeated, the task's ID.
  late final String occurrenceId = _hasRecords
      ? _only?.of ?? _openAfter(_records)
      : id;

  /// The first occurrence after the latest of [records] that has no record itself. It can have one
  /// if two people completed a different number of them on different days.
  String _openAfter(Iterable<_Record?> records) {
    final done = {for (final record in records) ?record?.of};
    var open = _latestOf(records)?.of;
    if (open == null) return id;
    while (done.contains(open)) {
      open = _hash([id, open!]);
    }
    return open!;
  }

  /// The rule's date for the open occurrence, whatever its [due] date was changed to. Null if it
  /// doesn't repeat.
  late final String? ruleDate = switch ((rule, _latest)) {
    (null, _) => _only?.ruleDate,
    (final rule?, null) => rule.firstFrom(rule.effective),
    (final rule?, final last?) => rule.nextAfter(last.ruleDate, last.on),
  };

  late final String? due = switch (_item[_own(Field.due)]) {
    final String date when isDate(date) => date,
    _ => rule == null ? null : ruleDate,
  };

  /// The name of a field that belongs to the open occurrence.
  String _own(String field) => _nameIn(field, occurrenceId, id);

  bool isTicked(String stepId) => _doc.items[stepId]?[_own(Field.done)] == true;

  /// Whether the task itself is completed. Never true for a repeating one.
  bool get isCompleted => completion != null;

  /// Who completed it and on which date. Null if it is open.
  late final Completion? completion = _hasRecords
      ? null
      : _plainCompletion ?? _earliestFinish;

  Completion? get _plainCompletion =>
      Completion._tryParse(_item[Field.completed]);

  Completion? get _earliestFinish {
    final all = [
      for (final entry in _finishes.values) ?Completion._tryParse(entry),
    ];
    return all.isEmpty
        ? null
        : all.reduce((a, b) => a._compareTo(b) <= 0 ? a : b);
  }

  Map<String, Object?> get _finishes =>
      _item.sets[Field.finished]?.entries ?? const {};

  /// The occurrence this task is a completed one of. Null for any other task.
  late final _Origin? _origin = _hasRecords
      ? null
      : _Origin.tryParse(_item[Field.occurrence]);

  /// Whether it must not show anywhere, because another task shows the same:
  /// - what an undone completion left behind, until the series goes on without that occurrence
  /// - what repeated before, after the last occurrence was completed.
  late final bool isHidden = _isHidden();

  bool _isHidden() {
    if (_only case final only?) return _records.any((r) => r?.of == only.of);
    final origin = _origin;
    if (origin == null || isCompleted) return false;
    final item = _doc.items[origin.series];
    return item != null &&
        !TaskState._(_doc, origin.series, item)._isPast(origin.of);
  }

  /// Whether the series went on after [occurrence], so that it won't be open there again.
  bool _isPast(String occurrence) {
    if (occurrence == occurrenceId) return isHidden;
    var passed = id;
    // Each one that was completed has a task. The limit is for a damaged file, where the chain may
    // never get to the open one.
    final most = _doc.items.length + _doc.removedItems.length;
    for (var i = 0; i < most && passed != occurrenceId; i++) {
      if (passed == occurrence) return true;
      passed = _hash([id, passed]);
    }
    return false;
  }
}

bool _isDateOrNull(Object? value) =>
    value == null || value is String && isDate(value);

/// On which date a task was completed, and by whom.
class Completion {
  const Completion(this.on, this.by);

  static Completion? _tryParse(Object? json) => switch (json) {
    {'on': final String on, 'by': final String by} => Completion(on, by),
    _ => null,
  };

  final String on;
  final String by;

  /// The earliest counts. The rest only makes sure that all devices choose the same.
  int _compareTo(Completion other) {
    final byDate = on.compareTo(other.on);
    return byDate != 0 ? byDate : by.compareTo(other.by);
  }

  Map<String, Object?> toJson() => {'on': on, 'by': by};
}

/// Completes a task, or the open occurrence of a repeating one, on the date [on] of this device.
/// No changes if it is completed already.
List<Op> completeTask(
  SharedDoc doc,
  String taskId, {
  required String on,
  required NextChange next,
}) {
  final task = _writable(doc, taskId);
  if (task.isCompleted || task.isHidden) return const [];
  final change = next();
  if (!task._hasRecords) {
    return [
      change.edit(taskId, 'complete', {
        Field.completed: SetField(
          Completion(on, change.actor).toJson(),
          base: _base(task._item, Field.completed),
        ),
        ..._detached(task),
      }),
    ];
  }
  return [
    change.edit(taskId, 'complete', {
      Field.completions: AddEntry({
        'of': task.occurrenceId,
        'd': task.ruleDate,
        'c': on,
      }),
    }),
    ..._keepCompleted(task, Completion(on, change.actor), next),
  ];
}

/// Opens a completed task again. This is also how completing is undone.
///
/// The latest occurrence of a series is open again, instead of the one after it. An older one
/// becomes a task of its own, and the series still counts it as done.
List<Op> reopenTask(SharedDoc doc, String taskId, {required NextChange next}) {
  final task = _writable(doc, taskId);
  if (!task.isCompleted) return const [];
  final origin = task._origin;
  final back = origin == null ? null : _goBack(doc, origin, next);
  return [
    ?back,
    next().edit(taskId, 'reopen', {
      ..._notFinished(task),
      if (task._item[Field.completed] != null)
        Field.completed: SetField(
          null,
          base: _base(task._item, Field.completed),
        ),
      if (back == null) ..._detached(task),
    }),
  ];
}

/// Undoes completing a repeating task [seriesId]: reopens its latest completed occurrence. No
/// changes if there is none, or if that was reopened as a task of its own.
List<Op> reopenLatest(
  SharedDoc doc,
  String seriesId, {
  required NextChange next,
}) {
  final last = _writable(doc, seriesId)._latest;
  if (last == null) return const [];
  final origin = _Origin(seriesId, last.of);
  final keptId = _keptId(doc, last.of);
  if (doc.items.containsKey(keptId)) {
    final kept = TaskState.of(doc, keptId);
    if (kept._origin?.of != last.of) return const [];
    if (kept.isCompleted) return reopenTask(doc, keptId, next: next);
  }
  return [?_goBack(doc, origin, next)];
}

/// Makes an occurrence the open one of its series again. Null if that isn't possible, because a
/// later one was completed or the series was deleted.
Op? _goBack(SharedDoc doc, _Origin origin, NextChange next) {
  final item = doc.items[origin.series];
  if (item == null || item.isDeleted || doc.isGone(origin.series)) return null;
  final series = TaskState.of(doc, origin.series);
  if (series.isReadOnly || !series._hasRecords) return null;
  final others = series._records.where((r) => r!.of != origin.of);
  final open = series._only?.of ?? series._openAfter(others);
  if (open != origin.of) return null;
  return next().edit(origin.series, 'reopen', {
    Field.completions: RemoveEntries([
      for (final MapEntry(:key, :value)
          in item.sets[Field.completions]?.entries.entries ??
              const <MapEntry<String, Object?>>[])
        if (_Record.tryParse(value)?.of == origin.of) key,
    ]),
  });
}

Map<String, Write> _notFinished(TaskState task) => {
  if (task._finishes.isNotEmpty)
    Field.finished: RemoveEntries(task._finishes.keys),
};

/// Makes a completed occurrence a task that has nothing to do with the series any more.
Map<String, Write> _detached(TaskState task) => {
  if (task._item[Field.occurrence] != null)
    Field.occurrence: SetField(null, base: _base(task._item, Field.occurrence)),
};

/// Moves the due date. For a repeating task only this occurrence moves. Without a date a task can't
/// repeat, so null also turns that off.
Op setDue(
  SharedDoc doc,
  String taskId,
  String? due, {
  required NextChange next,
}) {
  final task = _writable(doc, taskId);
  if (due != null && !isDate(due)) throw ArgumentError.value(due, 'due');
  return next().edit(taskId, 'due', {
    ..._setOwn(task, task._item, Field.due, due),
    if (due == null && task.repeats) Field.repeat: _setRule(task, null),
  });
}

/// What a new or changed rule of a task will be. [today] is this device's date.
///
/// Turning repeat on starts at the first matching date on or after the due date, or today if there
/// is none. Changing the rule starts today, so the next date is never overdue already; a monthly or
/// yearly rule keeps the day it has. In both cases the next date is after that of the last completed
/// occurrence.
RepeatRule ruleFor(
  TaskState task,
  RepeatUnit unit, {
  required String today,
  int interval = 1,
  Set<String> weekdays = const {},
}) {
  final old = task.rule;
  final from = old == null ? task.due ?? today : today;
  final days = weekdays.isEmpty && unit == RepeatUnit.week
      ? {weekdayNames[_weekday(task.due ?? today)]}
      : weekdays;
  if (old == null) {
    final every = RepeatRule(unit, effective: from, weekdays: days);
    return RepeatRule(
      unit,
      interval: interval,
      effective: every.firstFrom(from),
      weekdays: days,
    );
  }
  final byMonth = unit == RepeatUnit.month || unit == RepeatUnit.year;
  final date = task.ruleDate!;
  final day =
      old.day ??
      (old.unit == RepeatUnit.month || old.unit == RepeatUnit.year
          ? _dayOf(old.effective)
          : _dayOf(date));
  final month = _monthOf(date);
  return RepeatRule(
    unit,
    interval: interval,
    effective: today,
    weekdays: days,
    day: byMonth && day != _dayOf(today) ? day : null,
    month: unit == RepeatUnit.year && month != _monthOf(today) ? month : null,
  );
}

/// Sets the rule, or turns repeating off with null. The task then keeps the date it has.
Op setRepeat(
  SharedDoc doc,
  String taskId,
  RepeatRule? rule, {
  required NextChange next,
}) {
  final task = _writable(doc, taskId);
  if (task.isCompleted) throw StateError('$taskId is completed');
  if (rule == null && !task.repeats) {
    throw StateError('$taskId is not repeating');
  }
  return next().edit(taskId, 'repeat', {
    Field.repeat: _setRule(task, rule),
    // The rule gives the date.
    ..._setOwn(task, task._item, Field.due, rule == null ? task.due : null),
  });
}

/// Ticks a step, or takes the tick away. For a repeating task it counts for this occurrence only.
Op tickStep(
  SharedDoc doc,
  String stepId,
  bool done, {
  required NextChange next,
}) {
  final step = doc.items[stepId];
  if (step == null || step.type != ItemType.step) {
    throw ArgumentError('no step $stepId');
  }
  final task = _writable(doc, step.parentId!);
  return next().edit(stepId, 'tick', _setOwn(task, step, Field.done, done));
}

TaskState _writable(SharedDoc doc, String taskId) {
  final task = TaskState.of(doc, taskId);
  if (task.isReadOnly) throw StateError('$taskId needs a newer app');
  return task;
}

String? _base(Item item, String field) => item.fields[field]?.stamp.opId;

SetField _setRule(TaskState task, RepeatRule? rule) => SetField(
  rule?.toJson() ?? _Only(task.occurrenceId, task.ruleDate!).toJson(),
  base: _base(task._item, Field.repeat),
);

/// Sets a field of the task or a step for the open occurrence.
Map<String, Write> _setOwn(
  TaskState task,
  Item item,
  String field,
  Object? value,
) {
  final name = task._own(field);
  return {name: SetField(value, base: _base(item, name))};
}

String _nameIn(String field, String occurrenceId, String seriesId) =>
    occurrenceId == seriesId ? field : '$field@$occurrenceId';

class _Record {
  const _Record(this.of, this.ruleDate, this.on);

  static _Record? tryParse(Object? json) => switch (json) {
    {'of': final String of, 'd': final String d, 'c': final String c}
        when isDate(d) && isDate(c) =>
      _Record(of, d, c),
    _ => null,
  };

  /// Null for each one this app can't read.
  static List<_Record?> allOf(Item series) => [
    ...?series.sets[Field.completions]?.entries.values.map(tryParse),
  ];

  final String of;
  final String ruleDate;
  final String on;

  /// The latest rule date, then the earliest day it was completed. The rest only makes sure that
  /// all devices choose the same.
  bool isBetterThan(_Record other) {
    for (final order in [
      ruleDate.compareTo(other.ruleDate),
      other.on.compareTo(on),
      other.of.compareTo(of),
    ]) {
      if (order != 0) return order > 0;
    }
    return false;
  }
}

_Record? _latestOf(Iterable<_Record?> records) {
  _Record? best;
  for (final record in records.nonNulls) {
    if (best == null || record.isBetterThan(best)) best = record;
  }
  return best;
}

/// What is stored instead of a rule after turning repeat off.
class _Only {
  const _Only(this.of, this.ruleDate);

  static _Only? tryParse(Object? json) => switch (json) {
    {'only': final String of, 'd': final String d}
        when json.length == 2 && isDate(d) =>
      _Only(of, d),
    _ => null,
  };

  final String of;
  final String ruleDate;

  Map<String, Object?> toJson() => {'only': of, 'd': ruleDate};
}

/// Which occurrence of which series a task was.
class _Origin {
  const _Origin(this.series, this.of);

  static _Origin? tryParse(Object? json) => switch (json) {
    {'series': final String series, 'of': final String of} => _Origin(
      series,
      of,
    ),
    _ => null,
  };

  final String series;
  final String of;

  Map<String, Object?> toJson() => {'series': series, 'of': of};
}

/// An ID like the random ones, but the same on every device.
String _hash(List<String> parts) =>
    sha256.convert(utf8.encode(jsonEncode(parts))).toString().substring(0, 32);

/// The ID of the task that keeps a completed occurrence. If the clean-up removed that task, nothing
/// can have its ID any more, so it is the next one.
String _keptId(SharedDoc doc, String occurrenceId) {
  var id = _hash(['done', occurrenceId]);
  while (doc.removedItems.containsKey(id)) {
    id = _hash(['done', id]);
  }
  return id;
}

/// The changes that make the task which keeps the open occurrence as it is now. If there is one
/// already, from a completion that was undone, only what differs is changed.
List<Op> _keepCompleted(
  TaskState task,
  Completion completion,
  NextChange next,
) {
  final doc = task._doc;
  final ops = <Op>[];
  final keptId = _keptId(doc, task.occurrenceId);
  // A damaged file could hold a circle.
  final done = <String>{};

  /// What [stored] fields or sets look like for this occurrence alone, by their plain names.
  Map<String, T> own<T>(Item item, Map<String, T> stored) {
    final first = task.occurrenceId == task.id;
    return {
      for (final MapEntry(key: name, :value) in stored.entries)
        if (!name.contains('@') &&
            (first || Marks.of(Marks.keyOf(item.type, name), doc.marks).series))
          name: value,
      if (!first)
        for (final MapEntry(key: name, :value) in stored.entries)
          if (name.endsWith('@${task.occurrenceId}'))
            name.substring(0, name.indexOf('@')): value,
    };
  }

  /// Whether a kind of item that isn't for the whole series is for this occurrence.
  bool belongs(Item item) =>
      Marks.of(Marks.keyOf(item.type), doc.marks).series ||
      (_Origin.tryParse(item[Field.occurrence])?.of ?? task.id) ==
          task.occurrenceId;

  void keep(String fromId, String toId, String parentId) {
    if (!done.add(fromId)) return;
    final from = doc.items[fromId]!;
    final there = doc.items[toId];
    final isTask = fromId == task.id;
    final fields = own(from, from.fields).map((k, v) => MapEntry(k, v.value))
      ..remove(Field.occurrence);
    if (isTask) {
      fields
        ..remove(Field.repeat)
        ..remove(Field.completed)
        ..[Field.due] = task.due
        ..[Field.occurrence] = _Origin(task.id, task.occurrenceId).toJson();
    }
    final writes = <String, Write>{
      for (final name in {...fields.keys, ...?there?.fields.keys})
        if (!sameJson(fields[name], there?[name]))
          name: SetField(
            fields[name],
            base: there == null ? null : _base(there, name),
          ),
      if (isTask) Field.finished: AddEntry(completion.toJson()),
    };
    if (there == null || writes.isNotEmpty || there.isDeleted) {
      ops.add(
        next().edit(
          toId,
          'keep',
          writes,
          create: there == null ? Create(from.type, parentId) : null,
          life: there?.isDeleted ?? false ? Life.restored : null,
        ),
      );
    }

    final sets = own(from, from.sets)
      ..remove(Field.completions)
      ..remove(Field.finished);
    for (final name in {...sets.keys, ...?there?.sets.keys}) {
      if (name == Field.finished) continue;
      final wanted = sets[name]?.entries.values ?? const [];
      final has = there?.sets[name]?.entries ?? const <String, Object?>{};
      final extra = [
        for (final MapEntry(:key, :value) in has.entries)
          if (!wanted.any((w) => sameJson(w, value))) key,
      ];
      if (extra.isNotEmpty) {
        ops.add(next().edit(toId, 'keep', {name: RemoveEntries(extra)}));
      }
      final missing = <Object?>[];
      for (final value in wanted) {
        if (![...has.values, ...missing].any((h) => sameJson(h, value))) {
          missing.add(value);
          ops.add(next().edit(toId, 'keep', {name: AddEntry(value)}));
        }
      }
    }

    final kept = <String>{};
    for (final MapEntry(key: id, value: item) in doc.items.entries) {
      if (item.parentId != fromId || item.isDeleted || !belongs(item)) continue;
      final childId = _hash([id, keptId]);
      kept.add(childId);
      keep(id, childId, toId);
    }
    for (final MapEntry(key: id, value: item) in doc.items.entries) {
      if (item.parentId == toId && !item.isDeleted && !kept.contains(id)) {
        ops.add(next().edit(id, 'keep', const {}, life: Life.deleted));
      }
    }
  }

  keep(task.id, keptId, task._item.parentId!);
  return ops;
}

int _weekday(String date) => DateTime.parse('${date}T00:00:00Z').weekday - 1;
int _dayOf(String date) => int.parse(date.substring(8));
int _monthOf(String date) => int.parse(date.substring(5, 7));
