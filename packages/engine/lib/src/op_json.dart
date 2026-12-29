import 'hlc.dart';
import 'json_value.dart';
import 'op.dart';

/// A change as it is stored in an inbox and in the record of recent changes.
///
/// Reading and writing give back exactly the same, also for what this app doesn't know.
Map<String, Object?> opToJson(Op op) => {
  'id': op.id,
  'device': op.deviceId,
  'seq': op.seq,
  'by': op.actor,
  'at': [op.hlc.millis, if (op.hlc.counter != 0) op.hlc.counter],
  'item': op.itemId,
  'kind': op.kind,
  'format': op.format,
  if (op.create case final create?)
    'create': {'type': create.type, 'in': create.parentId},
  if (op.writes.isNotEmpty)
    'writes': {
      for (final MapEntry(:key, :value) in op.writes.entries)
        key: _writeToJson(value),
    },
  if (op.life case final life?) 'life': {'to': life.name, 'base': ?op.lifeBase},
  if (op.marks.isNotEmpty) 'marks': op.marks,
  ...op.unknown,
};

/// Throws if the parts every change has aren't there.
Op opFromJson(Map<String, Object?> json) {
  final unknown = {...json};
  T take<T>(String name) => unknown.remove(name) as T;

  /// Leaves the part among the unknown ones if [read] can't make sense of it.
  T? tryTake<T extends Object>(
    String name,
    T? Function(Map<String, Object?>) read,
  ) {
    final value = json[name];
    final result = value is Map<String, Object?> ? read(value) : null;
    if (result != null) unknown.remove(name);
    return result;
  }

  final at = take<List<Object?>>('at');
  if (at.isEmpty || at.length > 2) throw const FormatException('at');
  final life = tryTake('life', _lifeFromJson);
  return Op(
    id: take('id'),
    deviceId: take('device'),
    seq: _positive(take('seq')),
    actor: take('by'),
    hlc: Hlc(at[0]! as int, at.length > 1 ? at[1]! as int : 0),
    itemId: take('item'),
    kind: take('kind'),
    format: take('format'),
    create: tryTake('create', _createFromJson),
    writes:
        tryTake(
          'writes',
          (json) => {
            for (final MapEntry(:key, :value) in json.entries)
              key: _writeFromJson(value),
          },
        ) ??
        const {},
    life: life?.$1,
    lifeBase: life?.$2,
    marks: tryTake('marks', (json) => json) ?? const {},
    unknown: unknown,
  );
}

int _positive(int seq) =>
    seq > 0 ? seq : throw const FormatException('seq starts at 1');

(Life, String?)? _lifeFromJson(Map<String, Object?> json) {
  final to = Life.values.asNameMap()[json['to']];
  return switch (json) {
    {'to': _, 'base': final String base} when json.length == 2 && to != null =>
      (to, base),
    {'to': _} when json.length == 1 && to != null => (to, null),
    _ => null,
  };
}

Create? _createFromJson(Map<String, Object?> json) => switch (json) {
  {'type': final String type, 'in': final String parent}
      when json.length == 2 =>
    Create(type, parent),
  _ => null,
};

Object? _writeToJson(Write write) => switch (write) {
  SetField() => {'set': write.value, 'base': ?write.base},
  OmittedValue() => {'omitted': true, 'base': ?write.base},
  AddEntry() => {'add': write.value},
  RemoveEntries() => {'remove': write.opIds.toList()..sort()},
  UnknownWrite() => write.raw,
};

Write _writeFromJson(Object? json) {
  if (json is Map<String, Object?>) {
    final base = json['base'];
    final onlyBase = json.length == (json.containsKey('base') ? 2 : 1);
    final baseIsRight = !json.containsKey('base') || base is String;
    if (json.containsKey('set') && onlyBase && baseIsRight) {
      return SetField(json['set'], base: base as String?);
    }
    if (json['omitted'] == true && onlyBase && baseIsRight) {
      return OmittedValue(base: base as String?);
    }
    if (json.containsKey('add') && json.length == 1) {
      return AddEntry(json['add']);
    }
    if (json['remove'] case final List<Object?> ids
        when json.length == 1 && ids.every((id) => id is String)) {
      return RemoveEntries(ids.cast());
    }
  }
  return UnknownWrite(json);
}

/// Two copies of one change; only a faulty app or a hand edit makes them differ.
Op sameOp(Op a, Op b) =>
    identical(a, b) ||
        compareJson(freezeJson(opToJson(a)), freezeJson(opToJson(b))) >= 0
    ? a
    : b;
