import 'dart:io';

import 'package:test/test.dart';

/// Matches an import or export of Flutter or of the libraries only Flutter has.
final _flutter = RegExp(
  r'''^\s*(import|export)\s+['"](package:flutter|dart:ui)''',
  multiLine: true,
);

void main() {
  test('the engine does not use Flutter', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);
    for (final file in files) {
      expect(
        _flutter.hasMatch(file.readAsStringSync()),
        isFalse,
        reason:
            '${file.path} imports Flutter, but the engine is pure Dart (ADR 0001)',
      );
    }
    expect(
      File('pubspec.yaml').readAsStringSync(),
      isNot(contains('sdk: flutter')),
    );
  });
}
