import 'dart:convert';

/// A deep copy of [value] that can't be changed, with object keys sorted. Throws an
/// [ArgumentError] if it isn't JSON.
Object? freezeJson(Object? value) => switch (value) {
  null || bool() || String() || int() => value,
  double() when value.isFinite => value,
  List() => List<Object?>.unmodifiable(value.map(freezeJson)),
  Map() => Map<String, Object?>.unmodifiable({
    for (final key in value.keys.map(_stringKey).toList()..sort())
      key: freezeJson(value[key]),
  }),
  _ => throw ArgumentError.value(value, 'value', 'not a JSON value'),
};

String _stringKey(Object? key) => key is String
    ? key
    : throw ArgumentError.value(key, 'key', 'not a JSON object key');

/// Orders two frozen values. Only used to break a tie that a correct app never causes (one change
/// with two contents, after a hand edit), so that every device still picks the same one.
int compareJson(Object? a, Object? b) =>
    identical(a, b) ? 0 : jsonEncode(a).compareTo(jsonEncode(b));

bool sameJson(Object? a, Object? b) =>
    compareJson(freezeJson(a), freezeJson(b)) == 0;
