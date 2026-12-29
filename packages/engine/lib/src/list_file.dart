import 'dart:typed_data';

import 'file_envelope.dart';
import 'format.dart';
import 'hlc.dart';
import 'shared_doc.dart';

const _kind = 'list';

/// [doc] as the content of `list.json`. The same state and [writtenBy] always give the same
/// bytes.
///
/// Throws a [StateError] if this app is too old to write the list.
Uint8List writeListFile(
  SharedDoc doc, {
  required String writtenBy,
  int understands = currentFormat,
}) {
  if (!doc.numbers.mayWrite(understands)) {
    throw StateError('needs format ${doc.numbers.minWriter} to write');
  }
  return writeEnvelope(
    FileHeader(
      kind: _kind,
      numbers: doc.numbers,
      more: {
        ...doc.moreInHeader,
        'listId': doc.id,
        'ownerKey': doc.ownerKey,
        'writtenBy': writtenBy,
        'at': [doc.latest.millis, doc.latest.counter],
      },
    ),
    docToJson(doc),
  );
}

/// Reads a `list.json`. [ownerKey] comes from the provider; the one in the file is for people who
/// look inside. Its content is only for joining into this device's own copy, which leaves out
/// owner-only values written by someone else; never show or save it directly. [remembered] are the highest valid numbers this device has seen for the list.
FileRead<SharedDoc> readListFile(
  Uint8List bytes, {
  required String ownerKey,
  FormatNumbers? remembered,
  int understands = currentFormat,
}) => readEnvelope(
  bytes,
  kind: _kind,
  understands: understands,
  remembered: remembered,
  parse: (header, body) {
    final numbers = remembered?.join(header.numbers) ?? header.numbers;
    final at = header.more['at']! as List<Object?>;
    return docFromJson(
      body,
      id: header.more['listId']! as String,
      ownerKey: ownerKey,
      numbers: numbers,
      latest: Hlc(at[0]! as int, at[1]! as int),
      moreInHeader: {...header.more}
        ..remove('listId')
        ..remove('ownerKey')
        ..remove('writtenBy')
        ..remove('at'),
      lenient: !numbers.mayWrite(understands),
    );
  },
);
