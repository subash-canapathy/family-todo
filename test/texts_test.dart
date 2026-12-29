import 'dart:io';

import 'package:family_todo/texts.dart';
import 'package:flutter_test/flutter_test.dart';

/// Files without words for people: what is stored, names of icons, and test pages that go away.
const _exempt = [
  'lib/texts.dart',
  'lib/design/gallery.dart',
  'lib/design/icons.dart',
  'lib/probe/',
  'lib/st1/note_format.dart',
  'lib/st1/print_list.dart',
  'lib/st1/sample_list.dart',
  'lib/test_build_label.dart',
];

/// Texts nobody sees, by what is right before them. Others that are not for people get a
/// `// not shown` at the end of their line.
final _notShown = RegExp(r"(\b(import|export|part) |debugLabel: *|Key\(\s*)$");

/// The texts in Dart code that have a word in them, without what is filled in, each with its line.
List<(int, String)> wordsIn(String code) {
  final found = <(int, String)>[];
  var at = 0;

  void skipTo(String end) {
    final next = code.indexOf(end, at);
    at = next < 0 ? code.length : next;
  }

  late void Function(String? end) read;

  void readText() {
    final start = at;
    final raw = at > 0 && code[at - 1] == 'r';
    final quote = code.startsWith(code[at] * 3, at) ? code[at] * 3 : code[at];
    at += quote.length;
    final words = StringBuffer();
    while (at < code.length && !code.startsWith(quote, at)) {
      if (!raw && code[at] == r'\') {
        words.write(' ');
        at += 2;
      } else if (!raw && code.startsWith(r'${', at)) {
        at += 2;
        read('}');
        words.write(' ');
      } else if (!raw && code[at] == r'$') {
        at += RegExp(r'\$\w*').matchAsPrefix(code, at)!.group(0)!.length;
        words.write(' ');
      } else {
        words.write(code[at++]);
      }
    }
    at += quote.length;
    if (RegExp(r'\p{L}{2}', unicode: true).hasMatch('$words') &&
        !'$words'.startsWith('assets/') &&
        !_notShown.hasMatch(code.substring(0, start))) {
      found.add(('\n'.allMatches(code.substring(0, start)).length, '$words'));
    }
  }

  read = (end) {
    var open = 0;
    while (at < code.length) {
      if (code.startsWith('//', at)) {
        skipTo('\n');
      } else if (code.startsWith('/*', at)) {
        skipTo('*/');
      } else if (code[at] == "'" || code[at] == '"') {
        readText();
        continue;
      } else if (end != null && code[at] == '{') {
        open++;
      } else if (code[at] == end && open-- == 0) {
        at++;
        return;
      }
      at++;
    }
  };
  read(null);
  final lines = code.split('\n');
  return [
    for (final (line, words) in found)
      if (!lines[line].contains('// not shown')) (line + 1, words),
  ];
}

void main() {
  test('no screen keeps words for itself: they belong in lib/texts.dart', () {
    final files =
        [
            for (final file in Directory('lib').listSync(recursive: true))
              if (file is File && file.path.endsWith('.dart'))
                file.path.replaceAll(r'\', '/'),
          ]
          ..sort()
          ..removeWhere((path) => _exempt.any(path.startsWith));
    expect(files, contains('lib/st1/st1_screen.dart'));
    expect([
      for (final path in files)
        for (final (line, words) in wordsIn(File(path).readAsStringSync()))
          '$path:$line: $words',
    ], isEmpty);
  });

  test('one task is not "1 tasks"', () {
    expect(Texts.spokenList('House', 1), 'House, 1 open task');
    expect(Texts.spokenList('House', 0), 'House, 0 open tasks');
    expect(Texts.spokenCompleted(1), '1 completed task');
  });

  test('finds words, and nothing else', () {
    const code = r'''
import 'package:a/words.dart';
// A 'comment' isn't shown.
final a = 'Save';
final b = "Couldn't ${done ? 'close {it}' : '$name'} today";
final c = '$count: ${items.map((item) => '${item.x}').join(', ')}';
final d = FocusNode(debugLabel: 'Lists');
final e = 'unknown'; // not shown
/* 'also not' */
final f = Text('über', key: ValueKey('row'));
''';
    expect(
      [for (final (line, words) in wordsIn(code)) (line, words.trim())],
      [(3, 'Save'), (4, 'close {it}'), (4, "Couldn't   today"), (9, 'über')],
    );
  });
}
