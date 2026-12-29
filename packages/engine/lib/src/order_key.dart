/// Keys for the manual order. They sort as plain text, and there is always room for a new one
/// between two others, so moving one item changes only that item.
///
/// A key is a whole number followed by a fraction, in base 62. The first letter gives the
/// number's length ('a' = 1 digit, 'b' = 2, ...; 'Z' = 1 digit below zero, 'Y' = 2, ...), so adding
/// at either end hardly makes keys longer. The method is David Greenspan's "Implementing
/// Fractional Indexing". A few random digits at the end make it unlikely that two people who
/// insert at the same place get the same key.
library;

import 'dart:math';

const _digits =
    '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
const _randomDigits = 3;
final _form = RegExp(r'^[A-Za-z][0-9A-Za-z]*$');

/// A key for an item placed at [index] among items with [sortedKeys].
///
/// Items with equal keys are ordered by their ID, and nothing fits between them: the new item goes
/// after them. Keys this app can't read, for example after a hand edit, are skipped.
String orderKeyAt(List<String> sortedKeys, int index, [Random? random]) {
  RangeError.checkValueInInterval(index, 0, sortedKeys.length, 'index');
  String? lower;
  for (var i = index - 1; i >= 0 && lower == null; i--) {
    if (isOrderKey(sortedKeys[i])) lower = sortedKeys[i];
  }
  String? upper;
  for (var i = index; i < sortedKeys.length && upper == null; i++) {
    final key = sortedKeys[i];
    if (isOrderKey(key) && (lower == null || key.compareTo(lower) > 0)) {
      upper = key;
    }
  }
  return orderKeyBetween(lower, upper, random);
}

/// A key after [lower] and before [upper]; null means the start or the end of the list.
String orderKeyBetween(String? lower, String? upper, [Random? random]) {
  for (final key in [lower, upper]) {
    if (key != null && !isOrderKey(key)) {
      throw ArgumentError.value(key, 'key', 'not an order key');
    }
  }
  if (lower != null && upper != null && lower.compareTo(upper) >= 0) {
    throw ArgumentError('$lower is not before $upper');
  }
  final key = _between(lower, upper);
  final source = random ?? Random();
  final withRandom =
      key +
      String.fromCharCodes([
        for (var i = 0; i < _randomDigits - 1; i++)
          _digits.codeUnitAt(source.nextInt(_digits.length)),
        // A key never ends in 0, or nothing would fit just before it.
        _digits.codeUnitAt(1 + source.nextInt(_digits.length - 1)),
      ]);
  return upper == null || withRandom.compareTo(upper) < 0 ? withRandom : key;
}

/// Whether [key] has the form this app makes.
bool isOrderKey(String key) {
  if (!_form.hasMatch(key)) return false;
  final length = _wholeLength(key);
  return key.length >= length &&
      key != _smallestWhole &&
      !(key.length > length && key.endsWith('0'));
}

final _smallestWhole = 'A${'0' * 26}';

int _wholeLength(String key) {
  final head = key.codeUnitAt(0);
  return head >= 0x61 ? head - 0x61 + 2 : 0x5a - head + 2;
}

String _between(String? lower, String? upper) {
  if (lower == null && upper == null) return 'a0';
  if (lower == null) {
    final whole = upper!.substring(0, _wholeLength(upper));
    if (whole == _smallestWhole) {
      return whole + _middle('', upper.substring(whole.length));
    }
    return whole.compareTo(upper) < 0 ? whole : _decrement(whole);
  }
  final lowerWhole = lower.substring(0, _wholeLength(lower));
  final lowerFraction = lower.substring(lowerWhole.length);
  if (upper == null) {
    return _increment(lowerWhole) ?? lowerWhole + _middle(lowerFraction, null);
  }
  final upperWhole = upper.substring(0, _wholeLength(upper));
  if (lowerWhole == upperWhole) {
    return lowerWhole +
        _middle(lowerFraction, upper.substring(upperWhole.length));
  }
  final next = _increment(lowerWhole);
  return next != null && next.compareTo(upper) < 0
      ? next
      : lowerWhole + _middle(lowerFraction, null);
}

/// A fraction between two others; null as [upper] means 1.
String _middle(String lower, String? upper) {
  if (upper != null) {
    var same = 0;
    while (same < upper.length &&
        (same < lower.length ? lower[same] : '0') == upper[same]) {
      same++;
    }
    if (same > 0) {
      return upper.substring(0, same) +
          _middle(
            same < lower.length ? lower.substring(same) : '',
            upper.substring(same),
          );
    }
  }
  final low = lower.isEmpty ? 0 : _digits.indexOf(lower[0]);
  final high = upper == null ? _digits.length : _digits.indexOf(upper[0]);
  if (high - low > 1) return _digits[(low + high) ~/ 2];
  if (upper != null && upper.length > 1) return upper[0];
  return _digits[low] + _middle(lower.isEmpty ? '' : lower.substring(1), null);
}

/// The next whole number, or null after the highest.
String? _increment(String whole) {
  final digits = whole.substring(1).split('');
  for (var i = digits.length - 1; i >= 0; i--) {
    if (digits[i] != 'z') {
      digits[i] = _digits[_digits.indexOf(digits[i]) + 1];
      return whole[0] + digits.join();
    }
    digits[i] = '0';
  }
  if (whole[0] == 'Z') return 'a0';
  if (whole[0] == 'z') return null;
  final head = whole.codeUnitAt(0) + 1;
  return String.fromCharCode(head) +
      '0' * (_wholeLength(String.fromCharCode(head)) - 1);
}

/// The previous whole number. Never called for the smallest.
String _decrement(String whole) {
  final digits = whole.substring(1).split('');
  for (var i = digits.length - 1; i >= 0; i--) {
    if (digits[i] != '0') {
      digits[i] = _digits[_digits.indexOf(digits[i]) - 1];
      return whole[0] + digits.join();
    }
    digits[i] = 'z';
  }
  if (whole[0] == 'a') return 'Zz';
  final head = whole.codeUnitAt(0) - 1;
  return String.fromCharCode(head) +
      'z' * (_wholeLength(String.fromCharCode(head)) - 1);
}
