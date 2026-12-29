/// Which changes a document contains: for each device all up to a number, plus single ones beyond
/// a gap. A gap is a change that hasn't arrived or can't be applied yet.
abstract interface class SeenChanges {
  Iterable<String> get devices;

  /// Every change of [device] from 1 to this number is contained.
  int upTo(String device);

  /// Contained changes of [device] after the first gap, in order.
  List<int> beyond(String device);

  bool contains(String device, int seq);
}

class VersionVector implements SeenChanges {
  VersionVector();

  final Map<String, int> _upTo = {};
  final Map<String, Set<int>> _beyond = {};

  @override
  Iterable<String> get devices => {..._upTo.keys, ..._beyond.keys};

  @override
  int upTo(String device) => _upTo[device] ?? 0;

  @override
  List<int> beyond(String device) => [...?_beyond[device]]..sort();

  @override
  bool contains(String device, int seq) =>
      seq <= upTo(device) || (_beyond[device]?.contains(seq) ?? false);

  void add(String device, int seq) {
    if (seq < 1) throw ArgumentError.value(seq, 'seq', 'starts at 1');
    if (contains(device, seq)) return;
    (_beyond[device] ??= {}).add(seq);
    _closeGap(device);
  }

  /// Adds every change up to [upTo], and the single ones in [beyond].
  void addAll(String device, int upTo, Iterable<int> beyond) {
    if (upTo > this.upTo(device)) _upTo[device] = upTo;
    (_beyond[device] ??= {}).addAll(beyond);
    _closeGap(device);
  }

  void joinFrom(VersionVector other) {
    for (final device in other.devices.toList()) {
      addAll(device, other.upTo(device), {...?other._beyond[device]});
    }
  }

  void _closeGap(String device) {
    final beyond = _beyond[device];
    if (beyond == null) return;
    var end = upTo(device);
    beyond.removeWhere((seq) => seq <= end);
    while (beyond.remove(end + 1)) {
      end++;
    }
    if (end > 0) _upTo[device] = end;
    if (beyond.isEmpty) _beyond.remove(device);
  }
}
