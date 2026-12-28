import 'dart:convert';
import 'dart:math';

import 'package:family_todo/st1/note_format.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';

Object? clean(List<Object?> ops) => cleanNote(ops);

void main() {
  test("ADR 0012's example is stored exactly as written there", () {
    const stored =
        '[{"insert":"Bring "},{"insert":"both","attributes":{"bold":true}},'
        '{"insert":" forms\\nSchool office"},'
        '{"insert":"\\n","attributes":{"list":"ordered"}}]';
    expect(jsonEncode(cleanNote(jsonDecode(stored) as List)), stored);
  });

  test('unsupported formatting goes and its text stays', () {
    expect(
      clean([
        {
          'insert': 'red',
          'attributes': {'color': '#f00', 'bold': true, 'size': 'huge'},
        },
        {
          'insert': '\n',
          'attributes': {'header': 1},
        },
        {
          'insert': {'image': 'https://example.com/cat.png'},
        },
        {'insert': 'a'},
        {
          'insert': '\n',
          'attributes': {'list': 'bullet'},
        },
        {'insert': 'b'},
        {
          'insert': '\n',
          'attributes': {'list': 'ordered', 'indent': 1},
        },
      ]),
      [
        {
          'insert': 'red',
          'attributes': {'bold': true},
        },
        {'insert': '\na\nb'},
        {
          'insert': '\n',
          'attributes': {'list': 'ordered'},
        },
      ],
    );
  });

  test(
    'equal neighbours are joined and attributes are in alphabetical order',
    () {
      expect(
        jsonEncode(
          clean([
            {
              'insert': 'on',
              'attributes': {'underline': true, 'italic': true, 'bold': true},
            },
            {
              'insert': 'e',
              'attributes': {'bold': true, 'underline': true, 'italic': true},
            },
            {'insert': '\n'},
          ]),
        ),
        '[{"insert":"one","attributes":{"bold":true,"italic":true,"underline":true}},{"insert":"\\n"}]',
      );
    },
  );

  test('line ends and control characters are tidied', () {
    expect(
      clean([
        {'insert': 'a\r\nb\rc\td\u0007\u0000\n\n\n'},
      ]),
      [
        {'insert': 'a\nb\nc\td\n'},
      ],
    );
  });

  test('an empty note is no note', () {
    expect(clean([]), null);
    expect(
      clean([
        {'insert': '\n\n'},
      ]),
      null,
    );
    expect(
      clean([
        {
          'insert': '\n',
          'attributes': {'list': 'ordered'},
        },
      ]),
      null,
    );
  });

  group('links', () {
    List<Object?> linked(String text, String link) => [
      {
        'insert': text,
        'attributes': {'link': link},
      },
      {'insert': '\n'},
    ];

    for (final link in [
      'http://example.com',
      'https://example.com/a?b=c',
      'mailto:maya@example.com',
      'tel:+15550100',
    ]) {
      test('$link is kept', () {
        expect(clean(linked('here', link)), linked('here', link));
      });
    }

    for (final link in [
      'javascript:alert(1)',
      'JavaScript:alert(1)',
      'file:///etc/passwd',
      'data:text/html,x',
      'example.com',
      '',
    ]) {
      test('"$link" becomes plain text', () {
        expect(clean(linked('here', link)), [
          {'insert': 'here\n'},
        ]);
      });
    }

    test('a typed address is plain text, also when half of it is bold', () {
      const address = 'https://example.com';
      expect(clean(linked(address, address)), [
        {'insert': '$address\n'},
      ]);
      expect(
        clean([
          {
            'insert': 'https://',
            'attributes': {'link': address, 'bold': true},
          },
          {
            'insert': 'example.com',
            'attributes': {'link': address},
          },
          {'insert': '\n'},
        ]),
        [
          {
            'insert': 'https://',
            'attributes': {'bold': true},
          },
          {'insert': 'example.com\n'},
        ],
      );
    });
  });

  test('random notes come back from the editor byte for byte', () {
    final random = Random(79);
    const texts = [
      'a',
      'crèche ',
      '🎂',
      'שלום',
      '\n',
      'x\ny',
      '\t',
      '👨‍👩‍👧 ',
    ];
    const inline = {
      'bold': true,
      'italic': true,
      'underline': true,
      'link': 'https://example.com',
      'color': '#123456',
    };
    for (var i = 0; i < 500; i++) {
      final first = cleanNote([
        for (var n = random.nextInt(12); n >= 0; n--)
          random.nextInt(4) == 0
              ? {
                  'insert': '\n',
                  'attributes': {
                    'list': random.nextBool() ? 'ordered' : 'bullet',
                  },
                }
              : {
                  'insert': texts[random.nextInt(texts.length)],
                  'attributes': {
                    for (final MapEntry(:key, :value) in inline.entries)
                      if (random.nextInt(3) == 0) key: value,
                  },
                },
      ]);
      if (first == null) continue;
      final editor = Document.fromJson(jsonDecode(jsonEncode(first)) as List);
      expect(
        jsonEncode(cleanNote(editor.toDelta().toJson())),
        jsonEncode(first),
      );
    }
  });
}
