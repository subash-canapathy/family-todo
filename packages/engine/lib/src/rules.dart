/// The kinds of items a document holds. A newer app may add others; they are kept and joined.
abstract final class ItemType {
  static const list = 'list';
  static const task = 'task';
  static const step = 'step';
  static const category = 'category';
}

/// The names of fields and sets in format 1.
abstract final class Field {
  /// Of a task or step.
  static const title = 'title';

  /// Of a list or category.
  static const name = 'name';

  /// Of a task, step or category: its [orderKeyAt] key.
  static const position = 'position';

  /// Of a step: true or false. In a repeating task each occurrence has its own, see repeats.dart.
  static const done = 'done';

  /// Of a task. The note's form is in ADR 0012; no note is null.
  static const note = 'note';
  static const important = 'important';

  /// Of a task: a date as "2027-01-06". For a repeating one only if it was moved, see repeats.dart.
  static const due = 'due';

  /// Of a task: its rule, see repeat_rule.dart, or what is left of it after turning repeat off.
  static const repeat = 'repeat';

  /// Of a task that never repeated: `{"on": date, "by": member}`, or null when open.
  static const completed = 'completed';

  /// Of a repeating task: the set of its completion records, see repeats.dart.
  static const completions = 'completions';

  /// Of a completed occurrence of a repeating task: the set of `{"on": date, "by": member}`, one for
  /// each person who completed it.
  static const finished = 'finished';

  /// Of a completed occurrence of a repeating task: `{"series": task, "of": occurrence}`.
  static const occurrence = 'occurrence';

  /// Of a task: the set of its categories' IDs.
  static const categories = 'categories';
  static const assignee = 'assignee';

  /// Of a task: the member who added it.
  static const addedBy = 'addedBy';

  /// Of a list or category.
  static const colour = 'colour';

  /// Of a list.
  static const icon = 'icon';
  static const background = 'background';

  /// Of a list: the names-only copy. For display, never to decide who has access (Amendment 9).
  static const people = 'people';
}

/// Fields of the list itself that only the owner's devices may write (ADRs 0007, 0008).
const ownerOnlyListFields = {Field.people};

/// What happens to a field, or to a kind of item inside a task (ADRs 0005, 0006, 0011).
class Marks {
  const Marks({this.move = true, this.copy = true, this.series = true});

  /// Kept when its task moves to another list.
  final bool move;

  /// Kept when its task or list is copied.
  final bool copy;

  /// Whether the next task of a repeating one gets it too. If not, its name says which occurrence it
  /// belongs to, see repeats.dart.
  final bool series;

  /// Format 1's fields that differ from the default, which is to keep them. These never change,
  /// so they aren't written into files. Titles, notes, steps, importance and categories are kept.
  static const _format1 = {
    '${ItemType.task}/${Field.due}': Marks(series: false),
    '${ItemType.task}/${Field.position}': Marks(move: false),
    '${ItemType.task}/${Field.completed}': Marks(copy: false, series: false),
    // A move takes only the latest completion (ADR 0006).
    '${ItemType.task}/${Field.completions}': Marks(copy: false),
    '${ItemType.task}/${Field.finished}': Marks(copy: false),
    '${ItemType.task}/${Field.occurrence}': Marks(move: false, copy: false),
    '${ItemType.task}/${Field.assignee}': Marks(move: false, copy: false),
    // Names someone who may have nothing to do with the other list.
    '${ItemType.task}/${Field.addedBy}': Marks(move: false, copy: false),
    '${ItemType.step}/${Field.done}': Marks(copy: false, series: false),
  };

  static const _format1Names = {
    ItemType.task: {
      Field.title,
      Field.position,
      Field.note,
      Field.important,
      Field.due,
      Field.repeat,
      Field.completed,
      Field.completions,
      Field.finished,
      Field.occurrence,
      Field.categories,
      Field.assignee,
      Field.addedBy,
    },
    ItemType.step: {Field.title, Field.position, Field.done},
    ItemType.category: {Field.name, Field.position, Field.colour},
    ItemType.list: {
      Field.name,
      Field.colour,
      Field.icon,
      Field.background,
      Field.people,
    },
  };

  /// The key in a file's table of marks: for a field of a kind of item, or for the kind itself.
  static String keyOf(String type, [String? field]) =>
      field == null ? type : '$type/$field';

  /// Whether format 1 has it, so that a file can't change what happens to it.
  static bool isFormat1(String key) {
    final [type, ...field] = key.split('/');
    final names = _format1Names[type];
    return names != null && (field.isEmpty || names.contains(field.join('/')));
  }

  /// The marks for [key], given the [table] of a document. Without any, everything is kept: too
  /// much is better than lost.
  static Marks of(String key, Map<String, Object?> table) {
    if (isFormat1(key)) return _format1[key] ?? const Marks();
    final marks = table[key];
    if (marks is! Map) return const Marks();
    return Marks(
      move: marks['move'] != false,
      copy: marks['copy'] != false,
      series: marks['series'] != false,
    );
  }

  Map<String, Object?> toJson() => {
    'move': move,
    'copy': copy,
    'series': series,
  };
}
