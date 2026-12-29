import 'dart:collection';
import 'dart:typed_data';

import 'file_envelope.dart';
import 'format.dart';
import 'json_value.dart';
import 'op.dart';
import 'op_json.dart';

const _kind = 'inbox';

/// The format a device understands, and when it said so by the drive's clock (ADR 0011).
class DeviceFormat {
  DeviceFormat({
    required this.format,
    required this.asOf,
    Map<String, Object?> more = const {},
  }) : more = freezeJson(more)! as Map<String, Object?>;

  final int format;
  final int asOf;

  /// What a newer app says about the device besides.
  final Map<String, Object?> more;

  Map<String, Object?> toJson() => {'format': format, 'asOf': asOf, ...more};
}

/// One member's `inbox-<memberKey>.json`: their changes, kept until long after they are in the
/// list. Only that member can write it, so it proves who made them.
class Inbox {
  Inbox({required this.listId, required this.memberKey});

  final String listId;

  /// Whose inbox it is. It comes from the provider, never from the file.
  final String memberKey;

  final Map<String, Op> _ops = {};
  final Map<String, DeviceFormat> _devices = {};
  final Map<String, Object?> _moreInHeader = {};
  FormatNumbers _numbers = const FormatNumbers();

  /// The changes in it, by ID.
  Map<String, Op> get ops => UnmodifiableMapView(_ops);

  Map<String, DeviceFormat> get devices => UnmodifiableMapView(_devices);
  Map<String, Object?> get moreInHeader => UnmodifiableMapView(_moreInHeader);
  FormatNumbers get numbers => _numbers;

  void add(Op op) {
    if (op.actor != memberKey) {
      throw ArgumentError('a change by someone else than $memberKey');
    }
    _add(op);
  }

  void setDevice(String deviceId, DeviceFormat device) {
    final mine = _devices[deviceId];
    final newer =
        mine == null ||
        device.asOf > mine.asOf ||
        device.asOf == mine.asOf &&
            compareJson(
                  freezeJson(device.toJson()),
                  freezeJson(mine.toJson()),
                ) >
                0;
    if (newer) _devices[deviceId] = device;
  }

  /// Takes in everything another copy contains, as two devices of one member can write at once.
  void joinFrom(Inbox other) {
    if (other.listId != listId || other.memberKey != memberKey) {
      throw ArgumentError('another inbox');
    }
    other._ops.values.forEach(_add);
    other._devices.forEach(setDevice);
    _numbers = _numbers.join(other._numbers);
    other._moreInHeader.forEach((key, value) {
      if (!_moreInHeader.containsKey(key) ||
          compareJson(value, _moreInHeader[key]) > 0) {
        _moreInHeader[key] = value;
      }
    });
  }

  void _add(Op op) {
    final mine = _ops[op.id];
    _ops[op.id] = mine == null ? op : sameOp(mine, op);
  }
}

/// Throws a [StateError] if this app is too old to write the inbox.
Uint8List writeInboxFile(
  Inbox inbox, {
  required String writtenBy,
  int understands = currentFormat,
}) {
  if (!inbox._numbers.mayWrite(understands)) {
    throw StateError('needs format ${inbox._numbers.minWriter} to write');
  }
  return writeEnvelope(
    FileHeader(
      kind: _kind,
      numbers: inbox._numbers,
      more: {
        ...inbox._moreInHeader,
        'listId': inbox.listId,
        'memberKey': inbox.memberKey,
        'writtenBy': writtenBy,
      },
    ),
    {
      'changes': [
        for (final op
            in inbox._ops.values.toList()
              ..sort((a, b) => a.stamp.compareTo(b.stamp)))
          opToJson(op),
      ],
      'devices': {
        for (final id in inbox._devices.keys.toList()..sort())
          id: inbox._devices[id]!.toJson(),
      },
    },
  );
}

FileRead<Inbox> readInboxFile(
  Uint8List bytes, {
  required String memberKey,
  FormatNumbers? remembered,
  int understands = currentFormat,
}) => readEnvelope(
  bytes,
  kind: _kind,
  understands: understands,
  remembered: remembered,
  parse: (header, body) {
    final numbers = remembered?.join(header.numbers) ?? header.numbers;
    final lenient = !numbers.mayWrite(understands);
    void part(void Function() read) => readPart(read, lenient: lenient);
    onlyKnown(body, const {'changes', 'devices'}, lenient: lenient);
    final inbox =
        Inbox(listId: header.more['listId']! as String, memberKey: memberKey)
          .._numbers = numbers
          .._moreInHeader.addAll(
            {...header.more}
              ..remove('listId')
              ..remove('memberKey')
              ..remove('writtenBy'),
          );
    part(() {
      for (final change in body['changes']! as List<Object?>) {
        part(() {
          final op = opFromJson(change! as Map<String, Object?>);
          // Only a faulty app puts someone else's change here, and it proves nothing.
          if (op.actor == memberKey) inbox._add(op);
        });
      }
    });
    part(() {
      (body['devices']! as Map<String, Object?>).forEach((id, value) {
        part(() {
          final more = {...value! as Map<String, Object?>};
          inbox.setDevice(
            id,
            DeviceFormat(
              format: more.remove('format')! as int,
              asOf: more.remove('asOf')! as int,
              more: more,
            ),
          );
        });
      });
    });
    return inbox;
  },
);
