import 'dart:convert';

import 'package:flutter/services.dart';

import 'note_format.dart';

/// The parts of a made-up list that the ST1 test app shows. Not the app's data model (epic E2).
class SampleList {
  SampleList({required this.name, required this.today, required this.tasks});

  final String name;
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
    if (due case final due?) dueText(due, today),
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

String dueText(DateTime due, DateTime today) {
  final date =
      '${_weekdays[due.weekday - 1]}, ${_months[due.month - 1]} ${due.day}';
  return due.isBefore(today) ? 'overdue, $date' : 'due $date';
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
