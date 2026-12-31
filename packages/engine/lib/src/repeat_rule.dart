import 'dart:math';

/// The days of the week in a rule, Monday first.
const weekdayNames = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

enum RepeatUnit { day, week, month, year }

/// When a task comes back (ADR 0005). Dates are texts like "2027-01-06", with no time zone.
class RepeatRule {
  /// [effective] is the date it starts to count: no date of the rule is before it, and "every 2
  /// weeks" counts from its week. Without [day] and [month] it also gives the day of the month and
  /// the month of a yearly rule.
  RepeatRule(
    this.unit, {
    this.interval = 1,
    required this.effective,
    Set<String> weekdays = const {},
    this.day,
    this.month,
  }) : weekdays = Set.unmodifiable(weekdays) {
    if (!_isValid) throw ArgumentError('not a rule: ${toJson()}');
  }

  RepeatRule._(
    this.unit,
    this.interval,
    this.effective,
    this.weekdays,
    this.day,
    this.month,
  );

  final RepeatUnit unit;

  /// Every so many units, from 1 to 999.
  final int interval;
  final String effective;

  /// For weeks only, by [weekdayNames]: at least one.
  final Set<String> weekdays;

  /// The day of the month, if [effective] is on another day. In a month without it, the last day
  /// counts.
  final int? day;

  /// The month of a yearly rule, if [effective] is in another month.
  final int? month;

  bool get _isValid =>
      interval >= 1 &&
      interval <= 999 &&
      isDate(effective) &&
      weekdays.isNotEmpty == (unit == RepeatUnit.week) &&
      weekdays.every(weekdayNames.contains) &&
      (day == null ||
          (unit == RepeatUnit.month || unit == RepeatUnit.year) &&
              day! >= 1 &&
              day! <= 31) &&
      (month == null || unit == RepeatUnit.year && month! >= 1 && month! <= 12);

  /// Null if this app doesn't fully understand it. Then the task is read-only (ADR 0011).
  static RepeatRule? tryParse(Object? json) {
    if (json is! Map<String, Object?>) return null;
    const known = {'unit', 'interval', 'effective', 'weekdays', 'day', 'month'};
    if (!known.containsAll(json.keys)) return null;
    final unit = RepeatUnit.values.asNameMap()[json['unit']];
    final days = json['weekdays'] ?? const <Object?>[];
    if (unit == null || days is! List || days.any((d) => d is! String)) {
      return null;
    }
    if ((json['interval'], json['effective'], json['day'], json['month']) case (
      final int interval,
      final String effective,
      final int? day,
      final int? month,
    )) {
      final rule = RepeatRule._(
        unit,
        interval,
        effective,
        Set.unmodifiable(days.cast<String>()),
        day,
        month,
      );
      return rule._isValid ? rule : null;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'unit': unit.name,
    'interval': interval,
    'effective': effective,
    if (weekdays.isNotEmpty)
      'weekdays': [
        for (final day in weekdayNames)
          if (weekdays.contains(day)) day,
      ],
    'day': ?day,
    'month': ?month,
  };

  /// The first date of the rule that is not before [from].
  String firstFrom(String from) {
    final start = _parse(effective);
    var date = _parse(from);
    if (date.isBefore(start)) date = start;
    switch (unit) {
      case RepeatUnit.day:
        final passed = _days(start, date);
        return _text(_plusDays(start, _roundUp(passed, interval)));
      case RepeatUnit.week:
        final firstMonday = _plusDays(start, 1 - start.weekday);
        while (true) {
          final week = _days(firstMonday, date) ~/ 7;
          if (week % interval == 0 &&
              weekdays.contains(weekdayNames[date.weekday - 1])) {
            return _text(date);
          }
          date = week % interval == 0
              ? _plusDays(date, 1)
              : _plusDays(firstMonday, _roundUp(week, interval) * 7);
        }
      case RepeatUnit.month || RepeatUnit.year:
        final step = unit == RepeatUnit.year ? interval * 12 : interval;
        final first = start.year * 12 + (month ?? start.month) - 1;
        final passed = date.year * 12 + date.month - 1 - first;
        var months = passed <= 0 ? 0 : _roundUp(passed, step);
        while (true) {
          final found = _inMonth(first + months, day ?? start.day);
          if (!found.isBefore(date)) return _text(found);
          months += step;
        }
    }
  }

  /// The date after [ruleDate], when that one was completed on [completedOn]. Missed dates in
  /// between are skipped.
  String nextAfter(String ruleDate, String completedOn) {
    final after = _text(_plusDays(_parse(ruleDate), 1));
    return firstFrom(after.compareTo(completedOn) > 0 ? after : completedOn);
  }
}

/// Whether [text] is a date such as "2027-01-06".
bool isDate(String text) =>
    RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(text) && _text(_parse(text)) == text;

DateTime _parse(String date) => DateTime.utc(
  int.parse(date.substring(0, 4)),
  int.parse(date.substring(5, 7)),
  int.parse(date.substring(8, 10)),
);

String _text(DateTime date) => date.toIso8601String().substring(0, 10);

DateTime _plusDays(DateTime date, int days) =>
    DateTime.utc(date.year, date.month, date.day + days);

int _days(DateTime from, DateTime to) => to.difference(from).inDays;

/// The smallest multiple of [step] that isn't below [number].
int _roundUp(int number, int step) => (number + step - 1) ~/ step * step;

/// [day] in a month counted from year 0, or its last day.
DateTime _inMonth(int month, int day) {
  final lastDay = DateTime.utc(month ~/ 12, month % 12 + 2, 0).day;
  return DateTime.utc(month ~/ 12, month % 12 + 1, min(day, lastDay));
}
