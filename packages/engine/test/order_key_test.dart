import 'dart:math';

import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:test/test.dart';

void main() {
  test('SE-12: a key always fits, wherever items are put', () {
    for (var seed = 0; seed < 50; seed++) {
      final random = Random(seed);
      final keys = <String>[];
      for (var i = 0; i < 300; i++) {
        final index = switch (seed % 4) {
          0 => random.nextInt(keys.length + 1),
          1 => 0,
          2 => keys.length,
          _ => keys.length ~/ 2,
        };
        final key = orderKeyAt(keys, index, random);
        expect(isOrderKey(key), isTrue, reason: key);
        keys.insert(index, key);
      }
      expect(keys, [...keys]..sort(), reason: 'seed $seed');
      expect(keys.toSet(), hasLength(300), reason: 'seed $seed');
    }
  });

  test('keys stay short when 5,000 tasks are added at one end', () {
    for (final atEnd in [true, false]) {
      final random = Random(1);
      String? last;
      for (var i = 0; i < 5000; i++) {
        last = atEnd
            ? orderKeyBetween(last, null, random)
            : orderKeyBetween(null, last, random);
      }
      expect(last!.length, lessThanOrEqualTo(7));
    }
  });

  test('two people who insert at the same place get different keys', () {
    final keys = {for (var i = 0; i < 100; i++) orderKeyBetween('a1', 'a2')};
    expect(keys.length, greaterThan(95));
  });

  test('works next to the smallest and largest whole numbers', () {
    final smallest = 'A${'0' * 26}V';
    final largest = 'z${'z' * 26}';
    final before = orderKeyBetween(null, smallest);
    final after = orderKeyBetween(largest, null);
    expect(before.compareTo(smallest), lessThan(0));
    expect(after.compareTo(largest), greaterThan(0));
    expect(isOrderKey(before) && isOrderKey(after), isTrue);
  });

  test('keys this app cannot read are skipped', () {
    final key = orderKeyAt(['a1', '!', 'a20', 'a3'], 2);
    expect(key.compareTo('a1'), greaterThan(0));
    expect(key.compareTo('a3'), lessThan(0));
    for (final bad in ['', '!', 'b1', 'a10', 'a1 ', 'A${'0' * 26}']) {
      expect(isOrderKey(bad), isFalse, reason: bad);
      expect(() => orderKeyBetween(bad, null), throwsArgumentError);
    }
    expect(() => orderKeyBetween('a2', 'a1'), throwsArgumentError);
    expect(() => orderKeyBetween('a1', 'a1'), throwsArgumentError);
  });
}
