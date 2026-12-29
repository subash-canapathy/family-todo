import 'dart:convert';

import 'rules.dart';
import 'shared_doc.dart';

/// The most the app lets people type or add (ADR 0012).
///
/// Limits are checked when typing and adding, NEVER when reading, applying or joining: what is
/// there is always kept, whole.
enum Limit {
  taskTitle(255),
  stepTitle(255),

  /// Characters of text. Its formatting doesn't count, but see [noteFormatting].
  note(10000),

  /// Bytes of a note's stored form.
  noteFormatting(100000),
  listName(100),
  groupName(100),
  categoryName(50),
  linkAddress(2000),
  stepsInTask(100),
  tasksInList(5000),

  /// Bytes of a list's content, without what is deleted and the record of recent changes.
  listSize(10000000),
  categoriesInList(50),
  peopleOnList(20),
  listsInAccount(200),
  groupsInAccount(50),
  pastedTasks(200);

  const Limit(this.most);

  final int most;
}

/// Why something can't be typed or added, with both numbers for the message.
class LimitReached {
  const LimitReached(this.limit, this.actual);

  final Limit limit;

  /// How many it would be.
  final int actual;

  int get most => limit.most;
}

/// Checks a text before it is saved. [before] is the text it replaces: one that is too long
/// already, for example an imported one, can be shortened but not lengthened.
LimitReached? checkText(Limit limit, String text, {String before = ''}) =>
    _check(limit, lengthOf(text), lengthOf(before));

/// Checks a note in its stored form (ADR 0012, part 2); null is no note.
LimitReached? checkNote(List<Object?>? note, {List<Object?>? before}) =>
    _check(Limit.note, _noteLength(note), _noteLength(before)) ??
    _check(Limit.noteFormatting, _noteBytes(note), _noteBytes(before));

/// Checks whether there is room for [adding] more where there are [now].
LimitReached? checkRoom(Limit limit, int now, {int adding = 1}) =>
    now + adding > limit.most ? LimitReached(limit, now + adding) : null;

/// Characters as people are told: Unicode code points, so some emoji count as several.
int lengthOf(String text) => text.runes.length;

LimitReached? _check(Limit limit, int length, int before) =>
    length > limit.most && length > before ? LimitReached(limit, length) : null;

/// Without the line end every note ends with.
int _noteLength(List<Object?>? note) {
  if (note == null) return 0;
  final text = [
    for (final piece in note)
      if (piece case {'insert': final String text}) text,
  ].join();
  return lengthOf(text) - (text.endsWith('\n') ? 1 : 0);
}

/// Text alone never reaches this limit, so it only counts for a note with formatting.
int _noteBytes(List<Object?>? note) =>
    note == null || !note.any((p) => p is Map && p.containsKey('attributes'))
    ? 0
    : utf8.encode(jsonEncode(note)).length;

/// How full a list is. Working out [bytes] takes a while for a long list, so keep the result until
/// the list changes.
class ListRoom {
  ListRoom.of(SharedDoc doc) : this._(doc, countedItemsToJson(doc));

  ListRoom._(SharedDoc doc, Map<String, Object?> counted)
    : tasks =
          _count(doc, counted, ItemType.task) +
          _completedOccurrences(doc, counted),
      categories = _count(doc, counted, ItemType.category),
      bytes = utf8.encode(jsonEncode(counted)).length;

  /// Completed tasks count, also each completed occurrence of a repeating one; deleted ones don't.
  final int tasks;
  final int categories;
  final int bytes;

  /// Whether to show the notice that offers to clean up.
  bool get isNearlyFull =>
      tasks >= Limit.tasksInList.most * 9 ~/ 10 ||
      bytes >= Limit.listSize.most * 9 ~/ 10;

  LimitReached? checkTasks({int adding = 1}) =>
      checkRoom(Limit.tasksInList, tasks, adding: adding) ??
      checkRoom(Limit.listSize, bytes);

  /// Two people can complete the same occurrence, so records with one rule date count once.
  static int _completedOccurrences(SharedDoc doc, Map<String, Object?> ids) {
    var count = 0;
    for (final id in ids.keys) {
      final records = doc.items[id]!.sets[Field.completions]?.entries.values;
      count += {
        for (final record in records ?? const <Object?>[])
          if (record is Map) record['d'],
      }.length;
    }
    return count;
  }

  static int _count(SharedDoc doc, Map<String, Object?> ids, String type) =>
      ids.keys.where((id) => doc.items[id]!.type == type).length;
}

/// Steps of a task that aren't deleted.
int stepsIn(SharedDoc doc, String taskId) => doc.items.values
    .where(
      (i) => i.type == ItemType.step && i.parentId == taskId && !i.isDeleted,
    )
    .length;
