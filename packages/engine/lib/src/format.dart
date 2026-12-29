import 'dart:math';

/// The format this app writes and understands. A counter, not the app's version (ADR 0011).
///
/// It can change freely until the first real list is kept on a real drive. From then on, every
/// change to stored data follows ADR 0011, section 3.
const currentFormat = 1;

/// The three version numbers in the header of every shared file.
class FormatNumbers {
  const FormatNumbers({
    this.format = currentFormat,
    this.minWriter = 1,
    int minReader = 1,
  }) : minReader = minReader < minWriter ? minReader : minWriter;

  /// The newest format whose additions may be in the file. For information only.
  final int format;

  /// The oldest format an app must understand to write the file.
  final int minWriter;

  /// The oldest format an app must understand to show it. Never above [minWriter].
  final int minReader;

  FormatNumbers join(FormatNumbers other) => FormatNumbers(
    format: max(format, other.format),
    minWriter: max(minWriter, other.minWriter),
    minReader: max(minReader, other.minReader),
  );

  bool mayWrite(int understands) => understands >= minWriter;
  bool mayShow(int understands) => understands >= minReader;

  @override
  bool operator ==(Object other) =>
      other is FormatNumbers &&
      other.format == format &&
      other.minWriter == minWriter &&
      other.minReader == minReader;

  @override
  int get hashCode => Object.hash(format, minWriter, minReader);

  @override
  String toString() => '$format/$minWriter/$minReader';
}
