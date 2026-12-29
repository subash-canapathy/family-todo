import 'dart:convert';

import 'package:flutter/services.dart';

import '../design/tokens.dart';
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

  /// The row's title as one sentence, in the order navigation.md sets.
  String spoken(DateTime today) => [
    title,
    done ? 'completed' : 'not completed',
    if (important) 'important',
    if (due case final due?) dueText(due, today, done: done),
    if (steps.isNotEmpty)
      '${steps.where((step) => step.done).length} of ${steps.length} steps done',
    if (note != null) 'has a note',
  ].join(', ');
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// For the row as a sentence.
String dueText(DateTime due, DateTime today, {bool done = false}) =>
    due.isBefore(today) && !done
    ? 'overdue, ${_withWeekday(due)}'
    : 'due ${_withWeekday(due)}';

/// For the detail line (docs/design/design-system.md). What is done is never overdue.
String dueLabel(DateTime due, DateTime today, {bool done = false}) {
  int day(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  return switch (day(due) - day(today)) {
    -1 => done ? 'Yesterday' : 'Overdue, yesterday',
    < 0 when !done => 'Overdue, ${_months[due.month - 1]} ${due.day}',
    0 => 'Today',
    1 => 'Tomorrow',
    _ => _withWeekday(due),
  };
}

String _withWeekday(DateTime date) =>
    '${_weekdays[date.weekday - 1]}, ${_months[date.month - 1]} ${date.day}';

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
