import 'dart:convert';

import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../texts.dart';
import 'note_format.dart';

/// The parts of a made-up list that the ST1 test app shows. Not the app's data model (epic E2).
class SampleList {
  SampleList({
    required this.name,
    required this.today,
    required this.tasks,
    this.colour = ListColour.spruce,
    this.emoji,
  });

  final String name;
  final ListColour colour;
  final String? emoji;
  final DateTime today;
  final List<SampleTask> tasks;
}

class SampleStep {
  SampleStep(this.title, {this.done = false});

  final String title;
  bool done;
}

class SampleTask {
  SampleTask({
    required this.title,
    this.done = false,
    this.important = false,
    this.due,
    this.steps = const [],
    this.note,
  });

  final String title;
  bool done;
  bool important;
  final DateTime? due;
  final List<SampleStep> steps;

  /// In the format of ADR 0012, or null when there is none.
  List<NoteOp>? note;

  String spoken(DateTime today) => Texts.spokenTask(
    title,
    done: done,
    important: important,
    due: due == null ? null : dueText(due!, today, done: done),
    steps: steps.isEmpty
        ? null
        : (steps.where((step) => step.done).length, steps.length),
    hasNote: note != null,
  );
}

/// For the row as a sentence.
String dueText(DateTime due, DateTime today, {bool done = false}) =>
    due.isBefore(today) && !done
    ? Texts.spokenOverdue(due)
    : Texts.spokenDue(due);

/// For the detail line (docs/design/design-system.md). What is done is never overdue.
String dueLabel(DateTime due, DateTime today, {bool done = false}) {
  int day(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  return switch (day(due) - day(today)) {
    -1 => done ? Texts.yesterday : Texts.overdueYesterday,
    < 0 when !done => Texts.overdueSince(due),
    0 => Texts.today,
    1 => Texts.tomorrow,
    _ => Texts.weekdayDate(due),
  };
}

Future<List<SampleList>> loadSampleLists() async => parseSampleLists(
  await rootBundle.loadString('docs/evals/mock-data/household.json'),
);

List<SampleList> parseSampleLists(String household) {
  final data = jsonDecode(household) as Map<String, dynamic>;
  final today = DateTime.parse(data['today'] as String);
  return [
    for (final list in _objects(data['lists']))
      SampleList(
        name: list['name'] as String,
        colour: ListColour.values.byName(
          (list['colour'] as String).toLowerCase(),
        ),
        emoji: list['icon'] as String?,
        today: today,
        tasks: [
          for (final task in _objects(list['tasks']))
            if (task['deleted'] == null) _task(task),
        ],
      ),
  ];
}

SampleTask _task(Map<String, dynamic> task) => SampleTask(
  title: task['title'] as String,
  done: task['completed'] != null,
  important: task['important'] == true,
  due: task['due'] == null ? null : DateTime.parse(task['due'] as String),
  steps: [
    for (final step in _objects(task['steps']))
      SampleStep(step['title'] as String, done: step['done'] == true),
  ],
  note: task['note'] == null
      ? null
      : cleanNote([
          {'insert': task['note']},
        ]),
);

Iterable<Map<String, dynamic>> _objects(Object? list) =>
    ((list ?? const []) as List).cast<Map<String, dynamic>>();
