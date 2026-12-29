part of 'shared_doc.dart';

/// A document as the body of `list.json`. The place of a value says which shape it has: `fields`
/// are registers, `sets` are add-wins sets. The same state always gives the same text.
///
/// A register is `[value, change, millis, counter, by]`. Parts at the end that are zero or missing
/// are left out, and everything after the value is, if the change that made the item set it.
Map<String, Object?> docToJson(SharedDoc doc) => {
  'items': {
    for (final id in _sorted(doc._items.keys)) id: _itemToJson(doc._items[id]!),
  },
  if (doc._removed.isNotEmpty)
    'removed': {
      for (final id in _sorted(doc._removed.keys))
        id: {
          'in': _sorted(doc._removed[id]!._parents),
          if (doc._removed[id]!._marker case final marker?)
            'marker': _registerToJson(marker, null),
        },
    },
  'seen': {
    for (final device in _sorted(doc._seen.devices))
      device: [doc._seen.upTo(device), ...doc._seen.beyond(device)],
  },
  if (doc._marks.isNotEmpty)
    'marks': {for (final key in _sorted(doc._marks.keys)) key: doc._marks[key]},
  'recent': {
    'from': doc._recentFrom,
    'changes': [
      for (final op
          in doc._recent.values.toList()
            ..sort((a, b) => a.stamp.compareTo(b.stamp)))
        opToJson(op),
    ],
  },
};

/// The items of [doc] that count for a list's size limit: not what is deleted, nor recent changes.
Map<String, Object?> countedItemsToJson(SharedDoc doc) => {
  for (final MapEntry(key: id, value: item) in doc._items.entries)
    if (!doc._withParents(id).any((i) => doc._items[i]?.isDeleted ?? true))
      id: _itemToJson(item),
};

/// Reads what [docToJson] writes. Throws for anything else.
///
/// [lenient] is for a file this app may show but not write: a newer app may have used shapes in it
/// that this one can't read, and they are left out.
SharedDoc docFromJson(
  Map<String, Object?> json, {
  required String id,
  required String ownerKey,
  required FormatNumbers numbers,
  Map<String, Object?> moreInHeader = const {},
  Hlc latest = Hlc.zero,
  bool lenient = false,
}) {
  final doc = SharedDoc(id: id, ownerKey: ownerKey)
    .._numbers = numbers
    .._latest = latest
    .._moreInHeader.addAll(moreInHeader);
  onlyKnown(json, const {
    'items',
    'removed',
    'seen',
    'marks',
    'recent',
  }, lenient: lenient);
  void part(void Function() read) => readPart(read, lenient: lenient);

  void saw(Stamp stamp) {
    if (stamp.hlc > doc._latest) doc._latest = stamp.hlc;
  }

  Register register(Object? value, Stamp? made) {
    final read = _registerFromJson(value, made);
    saw(read.stamp);
    return read;
  }

  (json['items']! as Map<String, Object?>).forEach((itemId, value) {
    part(() {
      final map = value! as Map<String, Object?>;
      onlyKnown(map, const {
        'made',
        'fields',
        'sets',
        'life',
        'forGood',
      }, lenient: lenient);
      final item = Item._();
      for (final origin in map['made'] as List<Object?>? ?? const []) {
        final [parentId as String, type as String, ...stamp] =
            origin! as List<Object?>;
        final created = _stampFromJson(stamp);
        saw(created);
        item._origins.join(parentId, (created: created, type: type));
      }
      if (item._origins.isEmpty != (itemId == id)) {
        throw const FormatException('an item must be inside another');
      }
      final made = item.created;
      (map['fields'] as Map<String, Object?>? ?? const {}).forEach(
        (name, value) => part(() => item._fields[name] = register(value, made)),
      );
      (map['sets'] as Map<String, Object?>? ?? const {}).forEach(
        (name, value) => part(() {
          final set = value! as Map<String, Object?>;
          onlyKnown(set, const {'entries', 'removed'}, lenient: lenient);
          item._set(name)
            ..remove(
              (set['removed'] as List<Object?>? ?? const []).cast<String>(),
            )
            ..addAll(set['entries'] as Map<String, Object?>? ?? const {});
        }),
      );
      if (map['life'] case final life?) item._life = register(life, made);
      if (map['forGood'] case final marker?) {
        item._forGood = register(marker, made);
      }
      doc._items[itemId] = item;
    });
  });
  (json['removed'] as Map<String, Object?>? ?? const {}).forEach((
    itemId,
    value,
  ) {
    part(() {
      final map = value! as Map<String, Object?>;
      onlyKnown(map, const {'in', 'marker'}, lenient: lenient);
      final gone = RemovedItem._()
        .._parents.addAll((map['in']! as List<Object?>).cast<String>());
      if (map['marker'] case final marker?) {
        gone._joinMarker(register(marker, null));
      }
      if (itemId == id || doc._items.containsKey(itemId)) {
        throw const FormatException('an item is both there and removed');
      }
      doc._removed[itemId] = gone;
    });
  });
  part(() {
    (json['seen']! as Map<String, Object?>).forEach((device, value) {
      final [upTo as int, ...beyond] = value! as List<Object?>;
      doc._seen.addAll(device, upTo, beyond.cast<int>().toList());
    });
  });
  part(() {
    final marks = json['marks'] ?? const <String, Object?>{};
    doc._marks.addAll(freezeJson(marks)! as Map<String, Object?>);
  });
  part(() {
    final recent = json['recent']! as Map<String, Object?>;
    onlyKnown(recent, const {'from', 'changes'}, lenient: lenient);
    doc._recentFrom = recent['from']! as int;
    for (final change in recent['changes']! as List<Object?>) {
      part(() {
        final op = opFromJson(change! as Map<String, Object?>);
        if (op.hlc > doc._latest) doc._latest = op.hlc;
        doc._recent[op.id] = op;
      });
    }
  });
  return doc;
}

List<String> _sorted(Iterable<String> keys) => keys.toList()..sort();

Map<String, Object?> _itemToJson(Item item) {
  final made = item.created;
  return {
    if (item._origins.isNotEmpty)
      'made': [
        for (final parentId in _sorted(item._origins.keys))
          [
            parentId,
            item._origins[parentId]!.type,
            ..._stampToJson(item._origins[parentId]!.created),
          ],
      ],
    if (item._fields.isNotEmpty)
      'fields': {
        for (final name in _sorted(item._fields.keys))
          name: _registerToJson(item._fields[name]!, made),
      },
    if (item._sets.isNotEmpty)
      'sets': {
        for (final name in _sorted(item._sets.keys))
          name: {
            if (item._sets[name]!.entries.isNotEmpty)
              'entries': {
                for (final opId in _sorted(item._sets[name]!.entries.keys))
                  opId: item._sets[name]!.entries[opId],
              },
            if (item._sets[name]!.removed.isNotEmpty)
              'removed': _sorted(item._sets[name]!.removed),
          },
      },
    if (item._life case final life?) 'life': _registerToJson(life, made),
    if (item._forGood case final marker?)
      'forGood': _registerToJson(marker, made),
  };
}

List<Object?> _registerToJson(Register register, Stamp? made) => [
  register.value,
  if (register.stamp != made || register.by != null)
    ..._stampToJson(register.stamp, by: register.by),
];

Register _registerFromJson(Object? json, Stamp? made) {
  final [value, ...rest] = json! as List<Object?>;
  if (rest.isNotEmpty) {
    return Register(
      value,
      _stampFromJson(rest),
      by: rest.length > 3 ? rest[3]! as String : null,
    );
  }
  if (made == null) throw const FormatException('a value without its change');
  return Register(value, made);
}

List<Object?> _stampToJson(Stamp stamp, {String? by}) => [
  stamp.opId,
  stamp.hlc.millis,
  if (stamp.hlc.counter != 0 || by != null) stamp.hlc.counter,
  ?by,
];

Stamp _stampFromJson(List<Object?> json) {
  if (json.length < 2 || json.length > 4) {
    throw const FormatException('unknown shape');
  }
  return Stamp(
    Hlc(json[1]! as int, json.length > 2 ? json[2]! as int : 0),
    json[0]! as String,
  );
}
