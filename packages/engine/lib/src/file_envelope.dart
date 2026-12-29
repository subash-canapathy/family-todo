/// What every shared file has around its content (ADR 0011, section 1).
///
/// A file is JSON in exactly three lines, so that a checksum covers the exact bytes and an app can
/// check the header without being able to read the body:
///
///     {"header":{...},
///     "headerSha256":"...",
///     "body":{...}}
///
/// The first checksum is over the header's bytes, and `bodySha256` in the header over the body's.
/// THIS NEVER CHANGES, nor do the header's places and names below: every app, however old, has to
/// be able to read the version numbers.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'format.dart';
import 'json_value.dart';

const _headerStart = '{"header":';
const _checksumStart = '"headerSha256":"';
const _bodyStart = '"body":';

/// The header's names that this format knows. Others are kept as they are.
const _known = {'kind', 'format', 'minWriter', 'minReader', 'bodySha256'};

class FileHeader {
  FileHeader({required this.kind, required this.numbers, Object? more})
    : more =
          freezeJson(more ?? const <String, Object?>{})!
              as Map<String, Object?>;

  /// What the file is: a list, an inbox or something newer.
  final String kind;
  final FormatNumbers numbers;

  /// Everything else in the header, also what this app doesn't know.
  final Map<String, Object?> more;
}

/// What came of reading a shared file.
sealed class FileRead<T> {
  const FileRead();
}

/// The content, and whether this app may write the file.
class FileContent<T> extends FileRead<T> {
  const FileContent(this.header, this.content, {required this.mayWrite});

  final FileHeader header;
  final T content;
  final bool mayWrite;
}

/// Not damaged, but this app is too old to show it. It must not be repaired or written.
class FileTooNew<T> extends FileRead<T> {
  const FileTooNew(this.header);

  final FileHeader header;
}

/// The file isn't what an app wrote: cut off, edited by hand, or something else entirely.
class FileDamaged<T> extends FileRead<T> {
  const FileDamaged(this.reason, {this.header});

  /// For the problem report. Never holds content.
  final String reason;

  /// Set if only the body is damaged. Its numbers still say who may repair the file.
  final FileHeader? header;
}

Uint8List writeEnvelope(FileHeader header, Map<String, Object?> body) {
  final bodyBytes = utf8.encode(jsonEncode(body));
  final headerBytes = utf8.encode(
    jsonEncode({
      ...header.more,
      'kind': header.kind,
      'format': header.numbers.format,
      'minWriter': header.numbers.minWriter,
      'minReader': header.numbers.minReader,
      'bodySha256': '${sha256.convert(bodyBytes)}',
    }),
  );
  return (BytesBuilder(copy: false)
        ..add(utf8.encode(_headerStart))
        ..add(headerBytes)
        ..add(
          utf8.encode(',\n$_checksumStart${sha256.convert(headerBytes)}",\n'),
        )
        ..add(utf8.encode(_bodyStart))
        ..add(bodyBytes)
        ..add(utf8.encode('}')))
      .takeBytes();
}

/// Checks and reads a file in the order ADR 0011 needs: the header's checksum, the version
/// numbers, and only then the body.
///
/// [remembered] are the highest valid numbers this device has seen for the file. They count even
/// if the file shows lower ones after an overwrite. [parse] may throw anything for a body no
/// app of this format writes.
FileRead<T> readEnvelope<T>(
  Uint8List bytes, {
  required String kind,
  required T Function(FileHeader header, Map<String, Object?> body) parse,
  required int understands,
  FormatNumbers? remembered,
}) {
  final FileHeader header;
  final Uint8List bodyBytes;
  final String bodySha256;
  try {
    final first = bytes.indexOf(0x0a);
    final second = first < 0 ? -1 : bytes.indexOf(0x0a, first + 1);
    if (second < 0) return const FileDamaged('not a Family ToDo file');
    final headerBytes = _between(bytes, 0, first, _headerStart, ',');
    final checksum = _between(bytes, first + 1, second, _checksumStart, '",');
    bodyBytes = _between(bytes, second + 1, bytes.length, _bodyStart, '}');
    if (utf8.decode(checksum) != '${sha256.convert(headerBytes)}') {
      return const FileDamaged('header checksum');
    }
    final json = jsonDecode(utf8.decode(headerBytes)) as Map<String, Object?>;
    bodySha256 = json['bodySha256']! as String;
    header = FileHeader(
      kind: json['kind']! as String,
      numbers: FormatNumbers(
        format: json['format']! as int,
        minWriter: json['minWriter']! as int,
        minReader: json['minReader']! as int,
      ),
      more: {
        for (final MapEntry(:key, :value) in json.entries)
          if (!_known.contains(key)) key: value,
      },
    );
  } catch (_) {
    return const FileDamaged('header');
  }
  final numbers = remembered?.join(header.numbers) ?? header.numbers;
  if (!numbers.mayShow(understands)) return FileTooNew(header);
  if (header.kind != kind) {
    return FileDamaged('a file of another kind', header: header);
  }
  if ('${sha256.convert(bodyBytes)}' != bodySha256) {
    return FileDamaged('body checksum', header: header);
  }
  try {
    final body = jsonDecode(utf8.decode(bodyBytes)) as Map<String, Object?>;
    return FileContent(
      header,
      parse(header, body),
      mayWrite: numbers.mayWrite(understands),
    );
  } catch (_) {
    // Whatever goes wrong here, down to nesting too deep for the stack, is the file's fault. It
    // comes from other people's apps, so it must never stop this one.
    return FileDamaged('body', header: header);
  }
}

/// Runs [read] for one part of a file. If the file is [lenient], one this app may show but not write,
/// a part in a shape only a newer app knows is left out.
void readPart(void Function() read, {required bool lenient}) {
  if (!lenient) return read();
  try {
    read();
  } catch (_) {
    return;
  }
}

/// A shape this app doesn't know would be lost when it writes the file, so it can't be passed over.
/// A correct app raises `minWriter` before it uses one.
void onlyKnown(
  Map<String, Object?> map,
  Set<String> known, {
  required bool lenient,
}) {
  if (!lenient && !map.keys.every(known.contains)) {
    throw const FormatException('unknown shape');
  }
}

Uint8List _between(
  Uint8List bytes,
  int start,
  int end,
  String before,
  String after,
) {
  final from = start + before.length;
  final to = end - after.length;
  if (from > to ||
      String.fromCharCodes(bytes, start, from) != before ||
      String.fromCharCodes(bytes, to, end) != after) {
    throw const FormatException('unexpected layout');
  }
  return Uint8List.sublistView(bytes, from, to);
}
