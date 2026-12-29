import 'package:family_todo_engine/family_todo_engine.dart';
import 'package:test/test.dart';

void main() {
  test('SE-4: times only go up, also when the clock goes back', () {
    var now = 1000;
    final clock = HlcClock(() => now);
    final times = [clock.next(), clock.next()];
    now = 500;
    times.add(clock.next());
    clock.observe(const Hlc(2000, 3));
    times.add(clock.next());
    clock.observe(const Hlc(10));
    now = 3000;
    times.add(clock.next());
    expect(times, const [
      Hlc(1000),
      Hlc(1000, 1),
      Hlc(1000, 2),
      Hlc(2000, 4),
      Hlc(3000),
    ]);
  });

  test('a clock goes on from the time stored before a restart', () {
    final clock = HlcClock(() => 1, last: const Hlc(2000, 3));
    expect(clock.next(), const Hlc(2000, 4));
  });

  test('one change with two contents still gives one winner', () {
    // Only a hand edit does this.
    const stamp = Stamp(Hlc(1), 'x');
    final a = Register('a', stamp);
    final b = Register('b', stamp);
    expect([a.join(b).value, b.join(a).value], ['b', 'b']);
    final sets = [
      for (final values in ['ab', 'ba'])
        AddWinsSet()
          ..add('x', values[0])
          ..add('x', values[1]),
    ];
    expect([for (final s in sets) s.entries['x']], ['b', 'b']);
  });

  test('IDs are 128 bits of hex and differ', () {
    final ids = {for (var i = 0; i < 1000; i++) newId()};
    expect(ids, hasLength(1000));
    expect(ids, everyElement(matches(RegExp(r'^[0-9a-f]{32}$'))));
  });

  test('SE-15: a version vector keeps gaps until they close', () {
    final a = VersionVector()
      ..add('x', 1)
      ..add('x', 3);
    expect(
      [a.upTo('x'), a.beyond('x')],
      [
        1,
        [3],
      ],
    );
    expect(a.contains('x', 2), isFalse);
    final b = VersionVector()
      ..add('x', 2)
      ..add('y', 1);
    a.joinFrom(b);
    expect([a.upTo('x'), a.beyond('x'), a.upTo('y')], [3, isEmpty, 1]);
    expect(b.upTo('x'), 0);
    expect(() => a.add('x', 0), throwsArgumentError);
  });
}
