import 'dart:convert';
import 'dart:io';

import 'package:family_todo/design/icons.dart';
import 'package:family_todo/design/theme.dart';
import 'package:family_todo/design/tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart' show TtfParser;

import 'support.dart';

final _doc = File('docs/design/design-system.md').readAsStringSync();

String _hex(Color colour) =>
    '#${(colour.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

Map<String, Color> _named(AppColours c) => {
  'ground': c.ground,
  'surface': c.surface,
  'text': c.text,
  'textQuiet': c.textQuiet,
  'line': c.line,
  'controlEdge': c.controlEdge,
  'primary': c.primary,
  'onPrimary': c.onPrimary,
  'selected': c.selected,
  'star': c.star,
  'overdue': c.overdue,
};

void main() {
  test('DS-1: colours are those of design-system.md', () {
    final light = _named(AppColours.light);
    final dark = _named(AppColours.dark);
    for (final name in light.keys) {
      expect(
        _doc,
        contains(
          '| `$name` | `${_hex(light[name]!)}` | `${_hex(dark[name]!)}` |',
        ),
      );
    }
    String pair(AppColours c) => '`${_hex(c.notice)}` / `${_hex(c.onNotice)}`';
    expect(
      _doc,
      contains(
        '| `notice` / `onNotice` | ${pair(AppColours.light)} | ${pair(AppColours.dark)} |',
      ),
    );
    final colours = RegExp(
      r'^\| (\w+)(?: \(default\))? \| `(#\w{6})` \| `(#\w{6})` \|$',
      multiLine: true,
    ).allMatches(_doc);
    expect(
      [for (final m in colours) m[1]],
      [for (final colour in ListColour.values) colour.label],
    );
  });

  testWidgets('DS-1: list colours are those of design-system.md', (
    tester,
  ) async {
    for (final theme in [lightTheme, darkTheme]) {
      late BuildContext context;
      await tester.pumpWidget(
        Theme(
          data: theme,
          child: Builder(
            builder: (inside) {
              context = inside;
              return const SizedBox();
            },
          ),
        ),
      );
      for (final colour in ListColour.values) {
        final row = _doc
            .split('\n')
            .singleWhere(
              (line) => RegExp('^\\| ${colour.label}[ |]').hasMatch(line),
            )
            .split('|');
        final dark = theme.brightness == Brightness.dark;
        expect(row[2].trim(), '`${_hex(colour.field)}`');
        expect(
          row[dark ? 3 : 2].trim(),
          '`${_hex(colour.mark(context))}`',
          reason: '${colour.label} ${theme.brightness}',
        );
        final c = AppColours.of(context);
        expect(
          contrast(colour.mark(context), c.selected),
          greaterThanOrEqualTo(4.5),
        );
        expect(contrast(onListColour, colour.field), greaterThanOrEqualTo(4.5));
      }
    }
  });

  for (final (name, c) in [
    ('light', AppColours.light),
    ('dark', AppColours.dark),
  ]) {
    test('DS-2: contrast, $name', () {
      for (final behind in [c.ground, c.surface, c.selected]) {
        for (final text in [c.text, c.textQuiet, c.primary, c.overdue]) {
          expect(contrast(text, behind), greaterThanOrEqualTo(4.5));
        }
        for (final shape in [c.star, c.controlEdge]) {
          expect(contrast(shape, behind), greaterThanOrEqualTo(3));
        }
      }
      expect(contrast(c.onPrimary, c.primary), greaterThanOrEqualTo(4.5));
      expect(contrast(c.onNotice, c.notice), greaterThanOrEqualTo(4.5));
    });
  }

  test('DS-4: text styles', () {
    expect(
      [
        for (final style in [
          AppText.listTitle,
          AppText.listTitlePhone,
          AppText.paneTitle,
          AppText.body,
          AppText.taskTitlePhone,
          AppText.label,
          AppText.detail,
          AppText.smallest,
        ])
          (style.fontFamily, style.fontSize, style.fontWeight!.value),
      ],
      [
        (appFont, 32, 700),
        (appFont, 30, 700),
        (appFont, 21, 700),
        (appFont, 16, 400),
        (appFont, 17, 400),
        (appFont, 15, 600),
        (appFont, 14, 400),
        (appFont, 13, 400),
      ],
    );
  });

  testWidgets('DS-4: the app brings its fonts and their licences', (
    tester,
  ) async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    Map<String, dynamic> family(String name) => manifest
        .cast<Map<String, dynamic>>()
        .singleWhere((family) => family['family'] == name);
    expect(
      {
        for (final font in family(appFont)['fonts'] as List)
          ((font as Map)['weight'] ?? 400, font['style'] ?? 'normal'),
      },
      {
        (400, 'normal'),
        (400, 'italic'),
        (600, 'normal'),
        (700, 'normal'),
        (700, 'italic'),
      },
    );
    expect(family('FamilyToDoIcons')['fonts'], hasLength(1));
    for (final licence in ['OFL-AtkinsonHyperlegibleNext', 'LICENSE-Lucide']) {
      expect(
        await rootBundle.loadString('assets/fonts/$licence.txt'),
        isNotEmpty,
      );
    }
  });

  test('DS-5: the icon font has every icon', () {
    final font = TtfParser(
      ByteData.sublistView(
        File('assets/fonts/FamilyToDoIcons.ttf').readAsBytesSync(),
      ),
    );
    final used = RegExp(r'IconData\(0x(\w+)')
        .allMatches(File('lib/design/icons.dart').readAsStringSync())
        .map((match) => int.parse(match[1]!, radix: 16))
        .toList();
    expect(used, hasLength(greaterThan(30)));
    expect(font.charToGlyphIndexMap.keys, containsAll(used));
    expect(AppIcons.star, isNot(AppIcons.starFilled));
  });
}
