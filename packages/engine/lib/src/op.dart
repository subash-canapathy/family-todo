import 'hlc.dart';
import 'json_value.dart';
import 'rules.dart';

/// One change to one item, made on one device. It says what it does in terms of the fixed shapes,
/// so an older app can apply a change of a kind it doesn't know (ADR 0011).
class Op {
  Op({
    required this.id,
    required this.deviceId,
    required this.seq,
    required this.actor,
    required this.hlc,
    required this.itemId,
    required this.kind,
    this.format = 1,
    this.create,
    Map<String, Write> writes = const {},
    this.life,
    this.lifeBase,
    Map<String, Object?> marks = const {},
    Map<String, Object?> unknown = const {},
  }) : writes = Map.unmodifiable(writes),
       marks = freezeJson(marks)! as Map<String, Object?>,
       unknown = freezeJson(unknown)! as Map<String, Object?> {
    if (seq < 1) throw ArgumentError.value(seq, 'seq', 'starts at 1');
  }

  final String id;
  final String deviceId;

  /// Counts this device's changes to this document, from 1 and without gaps.
  final int seq;

  /// The member who made it. Whoever takes a change from an inbox has to check that it names the
  /// member the inbox belongs to.
  final String actor;

  final Hlc hlc;
  final String itemId;

  /// A label for people and logs. Never decides what the change does or whether it is allowed.
  final String kind;

  /// The newest format this change needs.
  final int format;

  /// Set if the change makes the item.
  final Create? create;

  /// What it writes, by field name. At most one write per field.
  final Map<String, Write> writes;

  final Life? life;

  /// The change that had last deleted or restored the item, as this device saw it.
  final String? lifeBase;

  /// [Marks] for fields and items that format 1 doesn't have, so that older apps know what to do
  /// with them. By [Marks.keyOf].
  final Map<String, Object?> marks;

  /// Whatever else the change does that this app can't read, by name and exactly as it came. If
  /// there is any, the whole change waits for a newer app.
  final Map<String, Object?> unknown;

  Stamp get stamp => Stamp(hlc, id);

  bool get hasUnknownShape =>
      unknown.isNotEmpty ||
      writes.values.any((w) => w is UnknownWrite || w is OmittedValue);

  /// This change as kept in the record of recent changes: it says that a note changed, but not to
  /// what, so long notes aren't stored once per edit (ADR 0012).
  Op forRecentChanges() {
    final write = writes[Field.note];
    if (write is! SetField) return this;
    return Op(
      id: id,
      deviceId: deviceId,
      seq: seq,
      actor: actor,
      hlc: hlc,
      itemId: itemId,
      kind: kind,
      format: format,
      create: create,
      writes: {
        ...writes,
        Field.note: OmittedValue(base: write.base),
      },
      life: life,
      lifeBase: lifeBase,
      marks: marks,
      unknown: unknown,
    );
  }
}

/// What tells a new change apart from all others. The store gives them out.
class ChangeStart {
  const ChangeStart({
    required this.id,
    required this.deviceId,
    required this.seq,
    required this.actor,
    required this.hlc,
  });

  final String id;
  final String deviceId;
  final int seq;
  final String actor;
  final Hlc hlc;

  /// The change itself. A [kind] is only a label, see [Op.kind].
  Op edit(
    String itemId,
    String kind,
    Map<String, Write> writes, {
    Create? create,
    Life? life,
  }) => Op(
    id: id,
    deviceId: deviceId,
    seq: seq,
    actor: actor,
    hlc: hlc,
    itemId: itemId,
    kind: kind,
    create: create,
    writes: writes,
    life: life,
  );

  bool isOf(Op op) =>
      op.id == id &&
      op.deviceId == deviceId &&
      op.seq == seq &&
      op.actor == actor &&
      op.hlc == hlc;
}

/// Makes an item inside [parentId]. Making an item that exists already is not a second item.
class Create {
  const Create(this.type, this.parentId);

  final String type;
  final String parentId;
}

/// Deletes or restores an item.
enum Life {
  deleted,
  restored,

  /// Can't be restored any more. Only the owner's devices may do this, and never to the list itself.
  deletedForGood,
}

sealed class Write {
  const Write();
}

/// Sets a [Register].
class SetField extends Write {
  SetField(Object? value, {this.base}) : value = freezeJson(value);

  final Object? value;

  /// The change that had set the value this device saw before editing.
  final String? base;
}

/// In the record of recent changes: a field was set, but the value isn't kept there. Can never be
/// applied.
class OmittedValue extends Write {
  const OmittedValue({this.base});

  final String? base;
}

/// Adds an entry to an add-wins set. The entry is known by the ID of the change.
class AddEntry extends Write {
  AddEntry(Object? value) : value = freezeJson(value);

  final Object? value;
}

/// Removes the entries this device has seen, by their IDs.
class RemoveEntries extends Write {
  RemoveEntries(Iterable<String> opIds) : opIds = Set.unmodifiable(opIds);

  final Set<String> opIds;
}

/// A write in a shape this app doesn't know. The whole change waits for a newer app.
class UnknownWrite extends Write {
  UnknownWrite(Object? raw) : raw = freezeJson(raw);

  final Object? raw;
}
