import 'dart:math';

/// The moment of a change: UTC milliseconds, and a counter for changes in the same millisecond.
class Hlc implements Comparable<Hlc> {
  const Hlc(this.millis, [this.counter = 0]);

  static const zero = Hlc(0);

  final int millis;
  final int counter;

  @override
  int compareTo(Hlc other) => millis != other.millis
      ? millis.compareTo(other.millis)
      : counter.compareTo(other.counter);

  bool operator >(Hlc other) => compareTo(other) > 0;

  @override
  bool operator ==(Object other) =>
      other is Hlc && other.millis == millis && other.counter == counter;

  @override
  int get hashCode => Object.hash(millis, counter);

  @override
  String toString() => '$millis.$counter';
}

/// Gives each change on this device a time above everything the device has seen, so an edit made
/// after seeing a value beats it even if this device's clock is behind.
class HlcClock {
  HlcClock(this._nowUtcMillis, {this.last = Hlc.zero});

  final int Function() _nowUtcMillis;

  /// The highest time given out or seen. Has to be stored and passed in again after a restart.
  Hlc last;

  Hlc next() {
    final now = _nowUtcMillis();
    return last = now > last.millis
        ? Hlc(now)
        : Hlc(last.millis, last.counter + 1);
  }

  /// Call with the time of every change and document that arrives, also those that can't be
  /// applied yet.
  void observe(Hlc seen) {
    if (seen > last) last = seen;
  }
}

/// Which change set a value: ordered by time, then by the change's ID.
class Stamp implements Comparable<Stamp> {
  const Stamp(this.hlc, this.opId);

  final Hlc hlc;
  final String opId;

  @override
  int compareTo(Stamp other) {
    final byTime = hlc.compareTo(other.hlc);
    return byTime != 0 ? byTime : opId.compareTo(other.opId);
  }

  @override
  bool operator ==(Object other) =>
      other is Stamp && other.hlc == hlc && other.opId == opId;

  @override
  int get hashCode => Object.hash(hlc, opId);

  @override
  String toString() => '$hlc/${opId.substring(0, min(6, opId.length))}';
}
