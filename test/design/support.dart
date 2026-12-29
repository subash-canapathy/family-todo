import 'dart:io';
import 'dart:math';

import 'package:family_todo/design/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Tests draw every letter as a box unless the real fonts are loaded.
Future<void> loadAppFonts() async {
  ByteData file(String name) =>
      ByteData.sublistView(File('assets/fonts/$name.ttf').readAsBytesSync());
  final text = FontLoader(appFont);
  for (final style in ['Regular', 'Italic', 'SemiBold', 'Bold', 'BoldItalic']) {
    text.addFont(Future.value(file('AtkinsonHyperlegibleNext-$style')));
  }
  await text.load();
  final icons = FontLoader('FamilyToDoIcons')
    ..addFont(Future.value(file('FamilyToDoIcons')));
  await icons.load();
}

Future<void> showInApp(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(1280, 800),
  double text = 1,
  Brightness brightness = Brightness.light,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher
    ..textScaleFactorTestValue = text
    ..platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    MaterialApp(theme: lightTheme, darkTheme: darkTheme, home: home),
  );
  await tester.pumpAndSettle();
}

double contrast(Color a, Color b) {
  final light = [a.computeLuminance(), b.computeLuminance()];
  return (light.reduce(max) + 0.05) / (light.reduce(min) + 0.05);
}

/// Every text and icon on screen against the nearest colour painted behind it. Flutter's own check
/// skips rows that are said in other words than they show, and measures the soft edges of letters.
void expectReadable(WidgetTester tester) {
  var checked = 0;
  for (final element in find.byType(RichText).evaluate()) {
    final text = (element.widget as RichText).text;
    if (text.toPlainText().trim().isEmpty) continue;
    Color? behind;
    element.visitAncestorElements((ancestor) {
      final colour = switch (ancestor.widget) {
        Material(:final color, :final type)
            when type != MaterialType.transparency =>
          color,
        ColoredBox(:final color) => color,
        DecoratedBox(
          decoration: BoxDecoration(:final color),
          position: DecorationPosition.background,
        ) =>
          color,
        _ => null,
      };
      if (colour != null && colour.a == 1) behind = colour;
      return behind == null;
    });
    final icon = text.style?.fontFamily == 'FamilyToDoIcons';
    expect(
      contrast(text.style!.color!, behind!),
      greaterThanOrEqualTo(icon ? 3 : 4.5),
      reason: icon ? 'an icon' : text.toPlainText(),
    );
    checked++;
  }
  expect(checked, greaterThan(10));
}
