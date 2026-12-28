import 'dart:convert';
import 'dart:io';

import 'package:family_todo/st1/print_list.dart';
import 'package:family_todo/st1/sample_list.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// What a separate program reads back from a PDF, or null where that program is missing.
String? read(String program, List<String> arguments) {
  try {
    final result = Process.runSync(program, arguments, stdoutEncoding: utf8);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    return result.stdout as String;
  } on ProcessException {
    // CI's Linux jobs install it, so there a missing program is a mistake.
    if (Platform.isLinux && Platform.environment.containsKey('CI')) rethrow;
    markTestSkipped('$program is not installed: the PDF was not checked fully');
    return null;
  }
}

Future<File> makePdf(SampleList list, String name) async {
  final bytes = await listAsPdf(list, printFonts());
  expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  final file = File('build/st1/$name.pdf')..createSync(recursive: true);
  return file..writeAsBytesSync(bytes);
}

/// The text of each page.
List<String>? pagesOf(File pdf) =>
    read('pdftotext', ['-enc', 'UTF-8', '-layout', pdf.path, '-'])?.split('\f')
      ?..removeLast();

void main() {
  test('open tasks, steps and formatted notes are in the PDF', () async {
    final list = sample();
    list.tasks.firstWhere((task) => task.steps.isNotEmpty).note = [
      {'insert': 'No '},
      {
        'insert': 'nuts',
        'attributes': {'bold': true},
      },
      {
        'insert': ' or eggs',
        'attributes': {'italic': true, 'underline': true},
      },
      {'insert': '\nCandles'},
      {
        'insert': '\n',
        'attributes': {'list': 'ordered'},
      },
      {'insert': 'Plates'},
      {
        'insert': '\n',
        'attributes': {'list': 'ordered'},
      },
      {'insert': 'Thanks\n'},
    ];
    final pdf = await makePdf(list, 'groceries');
    final pages = pagesOf(pdf);
    if (pages == null) return;
    final text = pages.single;
    for (final expected in [
      'Groceries',
      'Oat milk',
      "Birthday cake for Priya's mum",
      'Important · Due Sat, Jan 9',
      'Order it',
      'Pick it up',
      'No nuts or eggs',
      '1. Candles',
      '2. Plates',
      'Thanks',
    ]) {
      expect(text, contains(expected));
    }
    expect(text, isNot(contains('Eggs')), reason: 'Eggs is completed');

    // Only fonts that were used are in the file.
    final fonts = read('pdffonts', [pdf.path]);
    if (fonts == null) return;
    expect(fonts, contains('Next-Bold '), reason: 'bold');
    expect(fonts, contains('Next-Italic '), reason: 'italic');
  });

  test(
    'a long list and a long note go over several pages, all of it',
    () async {
      final list = SampleList(
        name: 'Crèche 🎂 list',
        today: DateTime(2027, 1, 6),
        tasks: [
          for (var i = 1; i <= 100; i++) SampleTask(title: 'Task number $i.'),
          SampleTask(
            title: 'Long note',
            note: [
              {
                // One line that is longer than a page.
                'insert':
                    '${[for (var i = 1; i <= 1500; i++) 'word$i'].join(' ')}\n',
              },
            ],
          ),
        ],
      );
      final pages = pagesOf(await makePdf(list, 'long'));
      if (pages == null) return;
      expect(pages.length, greaterThan(4));
      final words = pages.join(' ').split(RegExp(r'\s+')).toSet();
      expect(words, containsAll(['Crèche', '🎂']));
      expect(words, containsAll([for (var i = 1; i <= 1500; i++) 'word$i']));
      for (var i = 1; i <= 100; i++) {
        expect(pages.join(), contains('Task number $i.'));
      }
    },
  );
}
