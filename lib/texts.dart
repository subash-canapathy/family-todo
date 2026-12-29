import 'design/tokens.dart';

/// Every word the app shows or says, so another language can be added without touching screens
/// (ADR 0010). test/texts_test.dart finds words that a screen keeps for itself.
abstract final class Texts {
  static const appName = 'Family ToDo';

  // Every screen
  static const cancel = 'Cancel';
  static const important = 'Important';
  static const completed = 'Completed';
  static String completedTask(String title) => 'Completed: $title';
  static String importantTask(String title) => 'Important: $title';
  static String widthOf(String pane) => 'Width of $pane';
  static String pixels(int count) => '$count pixels';

  static String colour(ListColour colour) => switch (colour) {
    ListColour.spruce => 'Spruce',
    ListColour.ocean => 'Ocean',
    ListColour.plum => 'Plum',
    ListColour.brick => 'Brick',
    ListColour.ochre => 'Ochre',
    ListColour.leaf => 'Leaf',
    ListColour.slate => 'Slate',
    ListColour.rose => 'Rose',
  };

  // Lists and tasks
  static const lists = 'Lists';
  static const showLists = 'Show lists';
  static const backToLists = 'Back to lists';
  static String backTo(String list) => 'Back to $list';
  static const closeDetails = 'Close task details';
  static const taskDetails = 'Task details';
  static const taskDetailsPane = 'task details';
  static const note = 'Note';
  static String spokenList(String name, int open) =>
      '$name, $open open ${open == 1 ? 'task' : 'tasks'}';
  static String spokenCompleted(int count) =>
      '$count completed ${count == 1 ? 'task' : 'tasks'}';
  static String stepsDone(int done, int all) => '$done of $all';

  /// A task's row as one sentence, in the order navigation.md sets.
  static String spokenTask(
    String title, {
    required bool done,
    required bool important,
    required String? due,
    required (int done, int all)? steps,
    required bool hasNote,
  }) => [
    title,
    done ? 'completed' : 'not completed',
    if (important) 'important',
    ?due,
    if (steps case (final done, final all)) '$done of $all steps done',
    if (hasNote) 'has a note',
  ].join(', ');

  // Dates
  static const today = 'Today';
  static const tomorrow = 'Tomorrow';
  static const yesterday = 'Yesterday';
  static const overdueYesterday = 'Overdue, yesterday';
  static String overdueSince(DateTime date) => 'Overdue, ${_monthDay(date)}';
  static String spokenDue(DateTime date) => 'due ${weekdayDate(date)}';
  static String spokenOverdue(DateTime date) => 'overdue, ${weekdayDate(date)}';
  static String weekdayDate(DateTime date) =>
      '${_weekdays[date.weekday - 1]}, ${_monthDay(date)}';
  static String _monthDay(DateTime date) =>
      '${_months[date.month - 1]} ${date.day}';
  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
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

  // Notes
  static const formatting = 'Formatting';
  static const bold = 'Bold';
  static const italic = 'Italic';
  static const underline = 'Underline';
  static const numberedList = 'Numbered list';
  static const pictureNotSaved = '[picture, not saved]';
  static String formatNow(String format, {required bool on}) =>
      '$format ${on ? 'on' : 'off'}';
  static String withKeys(String name, String keys) => '$name ($keys)';
  static const cmdKey = 'Cmd';
  static const ctrlKey = 'Ctrl';
  static const shiftKey = 'Shift';

  // Printing
  static const print = 'Print or save as PDF';
  static const printSent = 'Sent to the print window';
  static const printCancelled = 'Printing cancelled';
  static String printFailed(Object error) => "Couldn't print: $error";
  static String page(int number, int count) => 'Page $number of $count';

  // The test app (lib/st1), until the real screens replace it
  static const testApp = 'Test app with made-up lists. Nothing is saved.';
  static const testBuild = 'Sample data only';
  static const systemChecks = 'System checks';
  static const designSystem = 'Design system';
}
