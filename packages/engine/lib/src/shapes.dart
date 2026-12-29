/// The fixed shapes all data is stored in (ADR 0011). Each has a join that gives the same result
/// in any order, grouping and repetition, whether or not this app knows what the data means.
library;

import 'dart:collection';

import 'hlc.dart';
import 'json_value.dart';

/// A field: the latest change wins (Amendment 5c).
class Register {
  Register(Object? value, this.stamp, {this.by}) : value = freezeJson(value);

  final Object? value;
  final Stamp stamp;

  /// Who wrote it. Only kept where it decides whether the value counts: owner-only fields.
  final String? by;

  Register join(Register? other) {
    if (other == null) return this;
    var order = stamp.compareTo(other.stamp);
    if (order == 0) order = compareJson(value, other.value);
    if (order == 0) order = (by ?? '').compareTo(other.by ?? '');
    return order >= 0 ? this : other;
  }
}

/// A set where adding wins over a removal that didn't see it. Each entry is known by the ID of the
/// change that added it, and a removal names the entries it saw.
///
/// It serves both as a set of values (a task's categories) and as a set of records (completions).
class AddWinsSet {
  AddWinsSet();

  final Map<String, Object?> _entries = {};
  final Set<String> _removed = {};

  /// The entries that haven't been removed, by the ID of the change that added them.
  Map<String, Object?> get entries => UnmodifiableMapView(_entries);

  /// The IDs of removed entries. Kept, so that a late copy of one doesn't bring it back.
  Set<String> get removed => UnmodifiableSetView(_removed);

  void add(String opId, Object? value) {
    if (_removed.contains(opId)) return;
    final frozen = freezeJson(value);
    if (_entries.containsKey(opId) &&
        compareJson(_entries[opId], frozen) >= 0) {
      return;
    }
    _entries[opId] = frozen;
  }

  void remove(Iterable<String> opIds) {
    for (final opId in opIds) {
      _removed.add(opId);
      _entries.remove(opId);
    }
  }

  void addAll(Map<String, Object?> entries) => entries.forEach(add);

  void joinFrom(AddWinsSet other) {
    remove(other._removed);
    addAll(other._entries);
  }
}
